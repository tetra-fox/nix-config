# the server's grafana alerting: every site host's registered rules as one provisioned group,
# and telegram as the contact point
{promDsUid}: {
  config,
  lib,
  nixosConfigurations,
  topo,
  ...
}: let
  cfg = config.lab.monitoring;

  # identical registrations collapse, a reused name with a different body trips the assertion.
  # sorted so the provisioned file doesn't depend on host order
  siteAlerts = lib.sort (a: b: a.name < b.name) (lib.unique (lib.concatMap (name: nixosConfigurations.${name}.config.lab.monitoring.alerts) topo.hostsInSite));

  dupAlertNames = let
    names = map (a: a.name) siteAlerts;
  in
    lib.unique (lib.filter (n: lib.count (x: x == n) names > 1) names);

  # keyed on the name: edits update the rule in place, a rename is a new rule
  alertUid = name: builtins.substring 0 14 (builtins.hashString "sha256" name);

  # the grafana rule shape: A instant promql, B reduce(last), C threshold. the reduce
  # step exists so summaries can template the measured value as {{ $values.B }}
  mkRule = a: {
    uid = alertUid a.name;
    title = a.name;
    condition = "C";
    data = [
      {
        refId = "A";
        relativeTimeRange = {
          from = 600;
          to = 0;
        };
        datasourceUid = promDsUid;
        model = {
          refId = "A";
          inherit (a) expr;
          instant = true;
          range = false;
          intervalMs = 1000;
          maxDataPoints = 43200;
        };
      }
      {
        refId = "B";
        datasourceUid = "__expr__";
        model = {
          refId = "B";
          type = "reduce";
          expression = "A";
          reducer = "last";
        };
      }
      {
        refId = "C";
        datasourceUid = "__expr__";
        model = {
          refId = "C";
          type = "threshold";
          expression = "B";
          conditions = [
            {
              evaluator = {
                type = a.condition.op;
                params = [a.condition.value];
              };
              operator.type = "and";
              query.params = ["C"];
              reducer.type = "last";
              type = "query";
            }
          ];
        };
      }
    ];
    inherit (a) for noDataState;
    execErrState = "Error";
    annotations.summary = a.summary;
    inherit (a) labels;
    isPaused = false;
  };
in {
  options.lab.monitoring = {
    telegram.enable =
      lib.mkEnableOption "declaratively provisioned telegram contact point + notification policy (needs the telegram/bot_token and telegram/chat_id sops secrets)";

    retiredAlerts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "names of alert rules to delete from grafana. provisioned rules that simply vanish from the config are kept by grafana, so removing a rule means moving its name here (set on the server host)";
    };
  };

  config = lib.mkIf cfg.server.enable {
    assertions = [
      {
        assertion = dupAlertNames == [];
        message = "lab.monitoring.alerts: rule name(s) registered more than once with differing bodies: ${lib.concatStringsSep ", " dupAlertNames}";
      }
    ];

    sops.secrets = lib.mkIf cfg.telegram.enable {
      "telegram/bot_token" = {};
      "telegram/chat_id" = {};
    };
    # grafana interpolates these into the contact point
    sops.templates."grafana-telegram.env" = lib.mkIf cfg.telegram.enable {
      restartUnits = ["grafana.service"];
      content = ''
        TELEGRAM_BOT_TOKEN=${config.sops.placeholder."telegram/bot_token"}
        TELEGRAM_CHAT_ID=${config.sops.placeholder."telegram/chat_id"}
      '';
    };
    systemd.services.grafana.serviceConfig.EnvironmentFile =
      lib.mkIf cfg.telegram.enable config.sops.templates."grafana-telegram.env".path;

    services.grafana.provision.alerting = {
      rules.settings = {
        apiVersion = 1;
        groups = lib.optional (siteAlerts != []) {
          orgId = 1;
          name = "fleet";
          folder = "fleet";
          interval = "60s";
          rules = map mkRule siteAlerts;
        };
        deleteRules =
          map (n: {
            orgId = 1;
            uid = alertUid n;
          })
          cfg.retiredAlerts;
      };

      # html parse mode, keep < > & out of rule summaries
      templates.settings = {
        apiVersion = 1;
        templates = [
          {
            orgId = 1;
            name = "homelab";
            template = ''
              {{ define "homelab.message" -}}
              {{ if .Alerts.Firing }}🔥 <b>{{ with .CommonLabels.alertname }}{{ . }}{{ else }}alert{{ end }}</b>{{ with .CommonLabels.severity }} [{{ . }}]{{ end }}{{ if gt (len .Alerts.Firing) 1 }} ({{ len .Alerts.Firing }} firing){{ end }}{{ with (index .Alerts.Firing 0).GeneratorURL }} | <a href="{{ . }}">view</a>{{ end }}
              {{ range .Alerts.Firing }}• {{ .Annotations.summary }}{{ with .SilenceURL }} <a href="{{ . }}">silence</a>{{ end }}
              {{ end }}{{ end -}}
              {{ if .Alerts.Resolved }}✅ <b>{{ with .CommonLabels.alertname }}{{ . }}{{ else }}alert{{ end }}</b> resolved{{ if gt (len .Alerts.Resolved) 1 }} ({{ len .Alerts.Resolved }}){{ end }}
              {{ range .Alerts.Resolved }}• {{ .Annotations.summary }}
              {{ end }}{{ end -}}
              {{ end }}
            '';
          }
        ];
      };

      # bottoken/chatid resolve from the env file at provisioning time, never in the store
      contactPoints.settings = lib.mkIf cfg.telegram.enable {
        apiVersion = 1;
        contactPoints = [
          {
            orgId = 1;
            name = "telegram";
            receivers = [
              {
                uid = "telegram";
                type = "telegram";
                settings = {
                  bottoken = "$TELEGRAM_BOT_TOKEN";
                  chatid = "$TELEGRAM_CHAT_ID";
                  message = ''{{ template "homelab.message" . }}'';
                  parse_mode = "HTML";
                  disable_web_page_preview = true;
                };
              }
            ];
          }
        ];
      };

      # replaces grafana's default policy tree
      policies.settings = lib.mkIf cfg.telegram.enable {
        apiVersion = 1;
        policies = [
          {
            orgId = 1;
            receiver = "telegram";
            group_by = ["grafana_folder" "alertname"];
            group_wait = "30s";
            group_interval = "5m";
            repeat_interval = "4h";
          }
        ];
      };
    };
  };
}
