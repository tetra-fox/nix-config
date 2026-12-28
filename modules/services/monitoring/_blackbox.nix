# probes the paths users hit rather than per-box health: https through the edge for every
# published route, dns against the resolver endpoint, tcp to the db endpoint
{statsHost}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  cfg = config.lab.monitoring;
  inherit (topo) routesInSite;

  dnsEndpoint = (topo.provider "dns").endpoint;

  # a single server is the site's db while one exists, else the patroni cluster's vip
  dbEndpoint = topo.endpointOf ["db-server" "db-ha-node"];

  blackboxPort = config.services.prometheus.exporters.blackbox.port;

  urlsOf = routes: lib.unique (map (r: "https://${r.host}${r.probePath}") routes);
  routes = lib.partition (r: lib.elem "forward_auth" r.middlewares) routesInSite;
  probeUrls = urlsOf routes.wrong;
  gatedProbeUrls = urlsOf routes.right;

  # prometheus scrapes the exporter, the real target travels as a query param
  probeJob = {
    name,
    module,
    targets,
  }: {
    job_name = name;
    metrics_path = "/probe";
    params.module = [module];
    static_configs = [{inherit targets;}];
    relabel_configs = [
      {
        source_labels = ["__address__"];
        target_label = "__param_target";
      }
      {
        source_labels = ["__param_target"];
        target_label = "instance";
      }
      # the community dashboard (14928) filters on a `target` label
      {
        source_labels = ["__param_target"];
        target_label = "target";
      }
      {
        target_label = "__address__";
        replacement = "127.0.0.1:${toString blackboxPort}";
      }
    ];
  };

  blackboxConfig = (pkgs.formats.yaml {}).generate "blackbox.yml" {
    modules = {
      # no ipv6 wan, force v4 everywhere
      https = {
        prober = "http";
        timeout = "10s";
        http = {
          preferred_ip_protocol = "ip4";
          fail_if_not_ssl = true;
        };
      };
      # a forward_auth route answers a probe with the outpost's redirect to the login flow.
      # following it starts a flow on authentik every scrape and only proves the login page
      https_gated = {
        prober = "http";
        timeout = "10s";
        http = {
          preferred_ip_protocol = "ip4";
          fail_if_not_ssl = true;
          follow_redirects = false;
          valid_status_codes = [302];
        };
      };
      dns = {
        prober = "dns";
        timeout = "5s";
        dns = {
          preferred_ip_protocol = "ip4";
          query_name = statsHost config.lab.site.domain;
          query_type = "A";
        };
      };
      tcp = {
        prober = "tcp";
        timeout = "5s";
        tcp.preferred_ip_protocol = "ip4";
      };
    };
  };
in {
  config = lib.mkIf cfg.server.enable {
    services.prometheus.exporters.blackbox = {
      enable = true;
      # only the same-box prometheus talks to it
      listenAddress = "127.0.0.1";
      configFile = blackboxConfig;
    };

    lab.monitoring = {
      extraScrapeConfigs =
        lib.optional (probeUrls != []) (probeJob {
          name = "blackbox-https";
          module = "https";
          targets = probeUrls;
        })
        ++ lib.optional (gatedProbeUrls != []) (probeJob {
          name = "blackbox-https-gated";
          module = "https_gated";
          targets = gatedProbeUrls;
        })
        ++ lib.optional (dnsEndpoint != null) (probeJob {
          name = "blackbox-dns";
          module = "dns";
          targets = ["${dnsEndpoint}:53"];
        })
        # 5432 for both plain postgres and the ha haproxy
        ++ lib.optional (dbEndpoint != null) (probeJob {
          name = "blackbox-tcp";
          module = "tcp";
          targets = ["${dbEndpoint}:5432"];
        });

      dashboards = [pkgs.grafana-dashboards.prometheus-blackbox-exporter];

      alerts = [
        {
          name = "probe failed";
          expr = "probe_success == bool 0";
          summary = "{{ $labels.job }} probe of {{ $labels.instance }} is failing";
          labels.severity = "critical";
        }
        {
          # acme renews 30 days out, so at 14 renewal has been broken for two weeks
          name = "tls certificate expiring";
          expr = "round((probe_ssl_earliest_cert_expiry - time()) / 86400, 0.1)";
          condition = {
            op = "lt";
            value = 14;
          };
          summary = "cert for {{ $labels.instance }} expires in {{ $values.B }} days";
          labels.severity = "critical";
        }
      ];
    };
  };
}
