# postgres ha mode

the patroni mode of the postgres feature: Patroni, etcd, HAProxy and keepalived on every db node.
a node sets `lab.postgres.ha.enable` in place of `lab.postgres.server.enable`, and
`lab.postgres.ha.vip`. peers, addresses and the pg_hba allow-list derive from the site topology.

## components

```
client ---> VIP:5432 (keepalived floats it across the 3 nodes)
            |
            HAProxy (on whichever node holds the VIP)
            | GET /primary -> 200 only on the leader
            v
            current primary's postgres :5432
                |  Patroni manages: bootstrap, postgresql.conf,
                |  pg_hba (from the DCS), streaming replication, failover
                v
            etcd (3-node consensus, quorum 2/3)
```

- **etcd** - the consensus store Patroni uses for leader election. 3 nodes co-located on the
  db boxes, tolerates 1 node down. static bootstrap (`initialClusterState = "new"`).
- **Patroni** - runs the postmaster itself. `services.postgresql` stays off and the module
  asserts the two modes are exclusive. Patroni owns pg_hba through the DCS, so the allow-list
  goes into `settings.bootstrap.dcs.postgresql.pg_hba`.
- **HAProxy** - on every node, routes `VIP:5432` to whichever backend answers Patroni's REST
  `/primary` with 200 (the leader). failover is invisible to keepalived.
- **keepalived** - floats the VIP. unicast VRRP (no L2 multicast reliance), all `BACKUP` +
  `noPreempt` so a recovered node doesn't flap the VIP. tracks HAProxy liveness only.

## clients

both modes read the same `lab.postgres.roles` (the host's own plus the ones db clients publish
with `db-client`) and the same `extraAllowedCidrs`.

a leader-gated `patroni-role-reconcile` oneshot applies role creation, passwords and db
ownership. it is the HA counterpart of the single-server
`postgresql-set-<role>-password.service`. it acts only where `pg_is_in_recovery()` is false, so
the work happens once on the primary and replicates out.

clients never name a node. every member publishes `lab.postgres.ha.vip` as the `vip` fact of
`db-ha-node`, so `(topo.provider "db-ha-node").endpoint` is the VIP, and a single server is
found through `db-server`. the single-node -> HA cutover swaps the resolved address without
touching any client.

## watchdog

`softwareWatchdog = true` makes Patroni hold `/dev/watchdog` (kernel softdog) and force-reboot
a primary that loses its etcd lease but can't demote itself. that is the split-brain guard.

the server profile's systemd `RuntimeWatchdogSec` is disabled on these nodes (`mkForce "0"`)
because a stock VM has a single watchdog device and the two would contend.

softdog is a software watchdog, so a full kernel lockup is outside its reach. a hardware
watchdog would cover it.

## recovery

etcd persists cluster membership (peer addresses) in its data dir's raft state. `initialCluster`
and `initialClusterState = "new"` are read only on the very first start of an empty data dir.
after that etcd ignores them and uses what it persisted.

an etcd wipe leaves postgres data alone. it lives in `<lab.site.dataDir>/patroni/pgdata/<major>`
(`/var/lib/<site>/patroni/pgdata/17`), separate from `<lab.site.dataDir>/etcd`.

### one node wiped or replaced

the fresh node bootstraps a one-member cluster of its own (its `initialClusterState = "new"` is
honored against an empty data dir), while the survivors still list the dead member. re-add it:

1. on a healthy node: `etcdctl member remove <old-member-id>`, then
   `etcdctl member add <name> --peer-urls=http://<node-ip>:2380`.
2. on the new node: wipe its etcd data dir (`/var/lib/<site>/etcd`) if it already
   mis-bootstrapped, and deploy it with
   `services.etcd.initialClusterState = lib.mkForce "existing"` in its host file for the first
   start. etcd ignores the value once joined, so remove the line afterwards.
3. start etcd, check `etcdctl endpoint health` across all three, then start patroni.

### all three lose quorum

renumbering the nodes is the usual cause. a config IP change moves the listen addresses, but
every node keeps dialing its peers at the old IPs out of persisted membership. the result is
total quorum loss with Patroni frozen: its units are active but blind.

1. back up first: start postgres standalone as the patroni user with
   `pg_ctl -D /var/lib/<site>/patroni/pgdata/17 start`, run
   `pg_dumpall -h /run/postgresql -U postgres`, pull the dumps off-box, then
   `pg_ctl -D /var/lib/<site>/patroni/pgdata/17 stop`.
2. stop patroni and etcd on all three, and verify they stopped. go node by node: stop, verify,
   wipe, verify. wiping while etcd is still shutting down lets it rewrite `member/` on the way
   out.
3. wipe: `rm -rf /var/lib/<site>/etcd`, then recreate the dir with
   `install -d -o etcd -g etcd -m 0700 /var/lib/<site>/etcd`. a plain `systemctl start` does
   not re-run tmpfiles, so a missing dir dies with "mkdir ... permission denied".
4. start etcd on all three. that forms a fresh cluster on the current IPs.
5. start patroni on the known-good-data node first. it adopts the existing pgdata and promotes:
   the log says "promoted self to leader" and shows no initdb. verify the data, then start the
   others, which join as streaming replicas.
6. if the VIP changed too, restart haproxy and keepalived. a stale haproxy stays bound to the
   old VIP.

### a replica away too long

Patroni keeps a replication slot per member so the leader holds the WAL an absent member needs.

- the slot is dropped `member_slots_ttl` (1d) after the member leaves
- it is invalidated earlier if it pins more than `max_slot_wal_keep_size` (2GB, about 16h at
  the 2MB/min this cluster writes)
- there is no WAL archive, so past either limit the replica can't catch up

such a replica stays `running` in `patronictl list` where a healthy one shows `streaming`. it
sits on an old LSN and logs `requested WAL segment ... has already been removed`. Patroni does
not rebuild it on its own:

```
patronictl reinit <site>-pg <member> --force --wait
```

that wipes the member's pgdata and takes a fresh basebackup from the leader (seconds at this
size).

## maintenance

### dcs settings

`settings.bootstrap.dcs` is read once, when the cluster is first initialised. on a running
cluster the same change also has to go into the DCS by hand, on any member:

```
patronictl edit-config -s member_slots_ttl=1d -p max_slot_wal_keep_size=2GB --force
```

### etcd db size

Patroni rewrites its lease keys every loop and etcd keeps every revision until compacted, so
the module sets hourly periodic auto-compaction.

compaction frees space inside the bolt file but never shrinks it. that takes a defrag, which
runs per member and blocks that member for the duration (sub-second at hundreds of MB). one
member at a time, followers first, checking health between:

```
etcdctl --endpoints=http://<node-ip>:2379 defrag
etcdctl --endpoints=http://<node-1-ip>:2379,http://<node-2-ip>:2379,http://<node-3-ip>:2379 endpoint health
```

`etcdctl endpoint status -w table` shows DB SIZE and IN USE per member. a large gap means a
defrag is due.

## gotchas

- no TLS or auth on etcd or the Patroni REST API. the internal VLAN carries the site's
  other hosts too, so the firewall admits 2379, 2380 and 8008 from cluster members only.
  `etcdctl` and `/primary` probes work from a db node and nowhere else
- no read pool. the arr/authentik workload doesn't read-scale, so haproxy only fronts the
  writer. a read pool is a second `listen` on the VIP that checks `/replica`, for clients that
  accept replica staleness
