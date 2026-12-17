# postgres

shared postgres with a `lab.postgres.roles` abstraction for declarative role + password + db-ownership management.

one feature, two modes: `server.enable` runs a single `services.postgresql` here, `ha.enable`
makes this host a patroni cluster member (see `README-ha.md`). client hosts set
`lab.postgres.client.enable` (a contract option, no import) and publish the roles they need as
`lab.topology.publish.db-client.roles`; the db host allow-lists every client's address in pg_hba
and creates the published roles, so neither side keeps a list of the other.

```nix
# the db server:
{ modules, ... }: {
  imports = [modules.services.postgres.system];
  lab.postgres = {
    server.enable = true;
    extraAllowedCidrs = ["192.168.20.0/24"]; # non-fleet sources only (admin VLAN, tools)
  };
}

# a client host:
{
  lab.postgres.client.enable = true;
  lab.topology.publish.db-client.roles.myapp = {
    passwordSecret = "postgres/roles/myapp/password";
    owns = ["myapp_db"];
  };
}
```

## options (`lab.postgres.*`)

- `server.enable` - run a single postgres server here, found by clients through `db-server`
- `ha.enable`, `ha.vip`, `ha.scope`, `ha.virtualRouterId`, `ha.bootstrapHold` - patroni mode
- `client.enable` (contract) - this host connects to the site's db; the server folds its
  address into pg_hba. assumes the client reaches the db from that address
  (true for direct LAN clients and netns clients SNAT'd to their hostIp)
- `package` (default `pkgs.postgresql_17`)
- `extraAllowedCidrs` - pg_hba CIDRs beyond the derived fleet clients: non-fleet sources
  like the admin VLAN or external tooling. fleet clients should set `client.enable` instead.
  localhost is added by upstream, don't list it here
- `openFirewall` (default true) - 5432/tcp on the interfaces clients reach postgres on
- `passwordUnits` (read-only) - `role -> generated unit name`. use this in `requires`/`after` so consumers don't hardcode unit names
- `admin.enable` - shorthand for an `admin` superuser role (superuser, createdb, createrole, replication)
- `admin.passwordSecret` (default `"postgres/admin/password"`)
- `roles.<name>.passwordSecret` (contract) - sops path. a role a client publishes is created too, the host's own definition wins
- `roles.<name>.clauses` - forwarded to `ensureUsers[].ensureClauses`
- `roles.<name>.owns` - dbs this role owns; auto-added to `ensureDatabases`

## gotchas

- pg 15+ tightened the public schema. `GRANT ALL ON DATABASE` is no longer enough to `CREATE TABLE` in `public`; the schema's owner has to be the role that wants to create. the per-role oneshot also runs `ALTER SCHEMA public OWNER TO <role>` for every db in `owns`
- password-set oneshots depend on `postgresql-setup.service` (the unit that runs `ensureUsers`), not `postgresql.service` itself. otherwise the `ALTER USER` races against the `CREATE ROLE`
- `passwordUnits` exists so consumers reference `config.lab.postgres.passwordUnits.<role>` instead of typing `"postgresql-set-foo-password.service"` literally
