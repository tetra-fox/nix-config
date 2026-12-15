# the postgres feature's options, in a file of their own because arr-stack imports it to declare
# the options it reads, and importing one path twice dedups
# TODO: fold into postgres.nix once arr-stack drops its import
{
  config,
  lib,
  pkgs,
  topo,
  ...
}: {
  options.lab.postgres = {
    server.enable = lib.mkEnableOption "a single postgres server on this host";

    ha = {
      enable = lib.mkEnableOption "this host as one member of the site's patroni cluster (instead of server.enable)";

      vip = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          the floating virtual IP HAProxy binds and clients reach, on the internal VLAN. every
          member declares the same value. published with db-ha-node, so clients find the
          current primary without naming a node
        '';
      };

      scope = lib.mkOption {
        type = lib.types.str;
        default = "${topo.mySite}-pg";
        description = "Patroni cluster name (scope). shared by every node in the cluster. also names the etcd cluster token (<scope>-etcd).";
      };

      virtualRouterId = lib.mkOption {
        type = lib.types.int;
        default = 51;
        description = "VRRP router id for the db VIP, unique per L2 segment (see lab.vrrp.virtualRouterId).";
      };

      bootstrapHold = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "install the HA stack but leave etcd/patroni/haproxy/keepalived stopped (for a coordinated cluster bootstrap)";
      };
    };

    openFirewall =
      lib.mkEnableOption "5432/tcp on the interfaces clients reach postgres on"
      // {default = true;};

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.postgresql_17;
    };

    extraAllowedCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "additional pg_hba CIDRs beyond the site's db clients (admin VLAN, external tools)";
    };

    passwordUnits = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      readOnly = true;
      description = "role -> the unit that sets its password, for consumers that order after it";
    };

    # replication isn't backup: a dropped db is dropped on every standby too
    backup = {
      enable = lib.mkEnableOption "a nightly pg_dumpall of every database + globals into backup.dir";

      dir = lib.mkOption {
        type = lib.types.str;
        default = "${config.lab.site.dataDir}/postgres-dumps";
        description = "where dumps land. created here, unless it's on a store mount: the store host makes those";
      };

      keep = lib.mkOption {
        type = lib.types.ints.positive;
        default = 14;
        description = "dump generations to keep in dir; older ones are pruned after each run";
      };

      onCalendar = lib.mkOption {
        type = lib.types.str;
        default = "14:00";
        description = "dump time (servers run UTC). the default lands before the store box's 14:30 restic run, see SCHEDULE.md";
      };
    };

    admin = {
      enable = lib.mkEnableOption "an `admin` superuser role for dbeaver/psql access";
      passwordSecret = lib.mkOption {
        type = lib.types.str;
        default = "postgres/admin/password";
      };
    };
  };
}
