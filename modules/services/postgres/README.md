# postgres

the site's postgres, as one server or a patroni cluster. `lab.postgres.roles` declares each role, the sops secret holding its password and the databases it owns.

`server.enable` runs a single `services.postgresql` on this host. `ha.enable` makes it a member of
a patroni cluster (see `README-ha.md`).

a client host sets `lab.postgres.client.enable` (a contract option, no import) and publishes its
roles as `lab.topology.publish.db-client.roles`. the db host allows every client's address in
pg_hba and creates the published roles, so neither side keeps a list of the other.

```nix
# the db host
{
  imports = [nixos.postgres]; # config.flake.modules.nixos
  lab.postgres = {
    server.enable = true;
    extraAllowedCidrs = [config.lab.net.trustedCidr]; # non-fleet sources only
  };
}

# a client host
{
  lab.postgres.client.enable = true;
  lab.topology.publish.db-client.roles.myapp = {
    passwordSecret = "postgres/roles/myapp/password";
    owns = ["myapp_db"];
  };
}
```

## options (`lab.postgres.*`)

| Option | Default | Description |
|---|---|---|
| `server.enable` | `false` | a single postgres server on this host, found by clients through `db-server` |
| `ha.enable` | `false` | this host as one member of the site's patroni cluster, see `README-ha.md` |
| `ha.vip` | `null` | the floating IP HAProxy binds and clients reach, on the internal VLAN |
| `ha.scope` | `"<site>-pg"` | patroni cluster name, also names the etcd cluster token `<scope>-etcd` |
| `ha.virtualRouterId` | `51` | VRRP router id for the db VIP, unique per L2 segment |
| `ha.bootstrapHold` | `false` | install the HA stack but leave etcd, patroni, haproxy and keepalived stopped |
| `client.enable` (contract) | `false` | this host connects to the site's db, so the db allows its address in pg_hba |
| `package` | `pkgs.postgresql_17` | the postgres package both modes run |
| `extraAllowedCidrs` | `[]` | pg_hba CIDRs beyond the site's db clients (admin VLAN, external tools) |
| `openFirewall` | `true` | 5432/tcp on the interfaces clients reach postgres on |
| `passwordUnits` | read-only | role -> the unit that sets its password, for a consumer's `requires`/`after` |
| `backup.enable` | `false` | a nightly pg_dumpall of every database + globals into `backup.dir` |
| `backup.dir` | `<lab.site.dataDir>/postgres-dumps` | where dumps land |
| `backup.keep` | `14` | dump generations to keep |
| `backup.onCalendar` | `"14:00"` | systemd `OnCalendar` expression for the dump, in UTC |
| `admin.enable` | `false` | an `admin` superuser role (superuser, createdb, createrole, replication) |
| `admin.passwordSecret` | `"postgres/admin/password"` | sops path of the admin password |
| `roles.<name>.passwordSecret` (contract) | none | sops path of the role's password |
| `roles.<name>.clauses` | `{}` | role attributes, forwarded to `ensureUsers[].ensureClauses` |
| `roles.<name>.owns` | `[]` | databases the role owns, created if missing |

- the db allows the address the topology resolves for a client: its `internalIp`, else its `hostIp`. a netns client has to be SNAT'd to that address
- a role a client publishes is created too. a host that defines the same role with a different `passwordSecret` fails the eval
- `extraAllowedCidrs` is for non-fleet sources. a fleet client sets `client.enable`, and nixpkgs already puts localhost in a single server's pg_hba
- `backup.dir` is created by the module unless it sits on a store mount, which the store host creates
- in ha mode every member runs the dump timer and only the leader dumps

## gotchas

- on pg 15+ a role can `CREATE TABLE` in `public` only when it owns the schema, `GRANT ALL ON DATABASE` does not cover it. the role sql runs `ALTER SCHEMA public OWNER TO <role>` for every db in `owns`
- password-set oneshots require and order after `postgresql-setup.service`, the unit that runs `ensureUsers`. ordered after `postgresql.service` alone, the `ALTER ROLE` races the `CREATE ROLE`
