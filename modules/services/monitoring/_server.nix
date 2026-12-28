# the site's server: prometheus scraping every site host's registered exporters, and the
# grafana behind stats.<domain>
{statsHost}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  cfg = config.lab.monitoring;
  hn = config.networking.hostName;
  siteData = config.lab.site.dataDir;
  inherit (cfg) bindAddr;

  servers = (topo.provider "monitoring").hosts;
  statsFqdn = statsHost config.lab.site.domain;
  grafanaPort = config.services.grafana.settings.server.http_port;

  # read only input options from other hosts, a derived value makes the cross-host eval cycle
  scrapeTuples =
    lib.concatMap (
      h: let
        addr =
          if h.host == hn
          then bindAddr
          else h.ip;
      in
        lib.optionals (addr != null) (map (e: {
            inherit (e) name port;
            inherit (h) host;
            inherit addr;
          })
          h.value)
    )
    (topo.siteValues ["lab" "monitoring" "exporters"]);

  scrapeConfigs =
    lib.mapAttrsToList (exporterName: members: {
      job_name = exporterName;
      static_configs =
        map (t: {
          targets = ["${t.addr}:${toString t.port}"];
          labels.instance = t.host;
        })
        members;
    })
    (lib.groupBy (t: t.name) scrapeTuples);

  # cross-host copies of one dashboard are distinct attrsets with the same outPath
  # (lib.unique can't compare derivations), so dedupe on the store path
  siteDashboards = lib.foldl' (
    acc: p:
      if lib.any (q: q.outPath == p.outPath) acc
      then acc
      else acc ++ [p]
  ) [] (lib.concatMap (h: h.value) (topo.siteValues ["lab" "monitoring" "dashboards"]));
in {
  config = lib.mkIf cfg.server.enable {
    lab.topology.provides = ["monitoring"];

    # agents throw on two servers, but each server would happily run its own grafana and loki
    assertions = [
      {
        assertion = lib.length servers <= 1;
        message = "site '${topo.mySite}' has more than one monitoring server (${lib.concatStringsSep ", " servers}), keep lab.monitoring.server.enable on one";
      }
    ];
    lab.topology.routes = [
      {
        host = statsFqdn;
        port = grafanaPort;
      }
    ];

    sops.secrets = let
      ownedByGrafana = {
        owner = "grafana";
        group = "grafana";
      };
    in {
      "grafana/secret_key" = ownedByGrafana // {restartUnits = ["grafana.service"];};

      # nixpkgs defaults this to "admin", and a server without oauth keeps the login form.
      # grafana only reads it when creating the admin user, grafana-admin-password applies it after
      "grafana/admin/password" = ownedByGrafana // {restartUnits = ["grafana-admin-password.service"];};
    };

    # grafana can't declaratively change an existing admin password, so reset it on every start
    systemd.services.grafana-admin-password = {
      description = "reconcile the grafana admin password from sops";
      after = ["grafana.service"];
      requires = ["grafana.service"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        Type = "oneshot";
        User = "grafana";
        Group = "grafana";
        RemainAfterExit = true;
        LoadCredential = "adminpass:${config.sops.secrets."grafana/admin/password".path}";
        # bounds the health wait loop
        TimeoutStartSec = 180;
      };
      # /api/health answers only after the db migration the cli needs.
      # password on stdin, argv is readable from /proc/<pid>/cmdline
      script = ''
        until ${pkgs.curl}/bin/curl -sf http://${bindAddr}:${toString grafanaPort}/api/health >/dev/null; do
          sleep 2
        done
        ${config.services.grafana.package}/bin/grafana cli \
          --homepath ${config.services.grafana.dataDir} \
          admin reset-admin-password --password-from-stdin \
          < "$CREDENTIALS_DIRECTORY/adminpass"
      '';
    };

    services = {
      grafana-dashboards.community = siteDashboards;

      prometheus = {
        enable = true;
        stateDir = "${lib.removePrefix "/var/lib/" siteData}/prometheus";
        # nothing remote reads prometheus itself, only the same-box grafana datasource
        listenAddress = "127.0.0.1";
        # time retention alone grows with the series count, on a 20G disk that also needs
        # room for the nix store and a second closure during deploys
        extraFlags = ["--storage.tsdb.retention.size=8GB"];

        # the size cap is the retention, so the interval decides how far back it reaches.
        # alert rules evaluate once a minute, nothing reads finer than this
        globalConfig = {
          scrape_interval = "60s";
          evaluation_interval = "60s";
        };

        scrapeConfigs = scrapeConfigs ++ cfg.extraScrapeConfigs;
      };

      grafana = {
        dataDir = "${siteData}/grafana";

        settings = {
          server = {
            http_addr = bindAddr;
            # grafana expects the trailing slash
            root_url = "https://${statsFqdn}/";
          };
          security = {
            secret_key = "$__file{${config.sops.secrets."grafana/secret_key".path}}";
            admin_password = "$__file{${config.sops.secrets."grafana/admin/password".path}}";
          };

          # basic auth on /api/* is separate from the login form and defaults on, it would
          # expose the local admin on every published vhost
          "auth.basic".enabled = false;
        };
      };
    };
  };
}
