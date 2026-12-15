# the server options both postgres modes read, split out so postgres-ha declares them without
# the single-server module
# TODO: fold into the postgres feature once postgres and postgres-ha are one
{
  config,
  lib,
  pkgs,
  fleet,
  ...
}: let
  cfg = config.lab.postgres;
in {
  options.lab.postgres = {
    server.enable = lib.mkEnableOption "run the postgres server on this host";

    openFirewall = lib.mkEnableOption "5432/tcp in the host firewall";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.postgresql_17;
    };

    extraAllowedCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "additional pg_hba CIDRs beyond the derived fleet clients (admin VLAN, external tools)";
    };

    passwordUnits = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      readOnly = true;
    };

    # replication isn't backup: a dropped db is dropped on every standby too
    backup = {
      enable = lib.mkEnableOption "a nightly pg_dumpall of every database + globals into backup.dir";

      dir = lib.mkOption {
        type = lib.types.str;
        default = "${config.lab.site.dataDir}/postgres-dumps";
        description = "where dumps land. the single-server module creates it; an NFS-backed dir must already exist on the export";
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

  config.lab = {
    topology.provides = lib.optional cfg.server.enable fleet.caps.dbServer.name;

    # a role, so both the single-server unit and the HA reconcile create it
    postgres.roles = lib.mkIf cfg.admin.enable {
      admin = {
        inherit (cfg.admin) passwordSecret;
        clauses = {
          superuser = true;
          createdb = true;
          createrole = true;
          replication = true;
        };
      };
    };
  };
}
