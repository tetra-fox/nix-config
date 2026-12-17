# TODO

## workstations

- openrgb revival: shelved, one reboot-check from done
  - remaining: two warm reboots checking systemd-analyze firmware time (~12s ok / ~40s+ = index dp bus wedged), then add `openrgb` to both import lists in modules/hosts/hara/{hara.nix,_home.nix} (the commented lines didn't survive the refactor), rebuild, reboot (the module sets acpi_enforce_resources=lax), verify ene dram + suspend hook
  - k100 detector has to stay off (crashes the keyboard) with ckb-next driving it instead. neither is in the repo: ckb-next isn't installed, and ~/.config/OpenRGB/OpenRGB.json has both k100 detectors on

- vrcx vr overlay: blocked upstream on xrizer (no overlay-only support), nothing to do until it ships or i switch to opencomposite per-app

- replace hyprshutdown with our quickshell. hyprshutdown is uggy and gwoss and we can make it pwetty and nice :3
  - the bigger project here is our own entire shell.
  - left: Power.session in _quickshell/shell/lib/Power.qml still execs it and hyprland.nix still installs it. the confirm dialogs and the lock screen power menu are already ours

## servers

- authentik/LDAP auth for samba shares
  - really fucking finicky i cant get it to work... someday though.
  - per user shares exist: `store` and `timemachine` are %U subdirs, but plain dirs inside one dataset each, on sops passwords
  - separate datasets? eg: `megamax/store/tetra` `megamax/store/mel` `megamax/backup/timemachine/tetra` etc etc.
  - when this lands we can update timemachine with auth n stuff.
  - BUT ALSO...... <https://docs.goauthentik.io/endpoint-devices/> maybe?

- fairlane-mon-01: HA has no node exporter yet, so it isn't scraped. once the addon is
  installed, set haosNodeExporterPort in modules/sites/fairlane.nix like mesa does

- /etc overlay on the servers. hara runs it, the servers are still classic /etc
  - per host: enable it, `colmena apply boot`, seed /.rw-etc/upper, reboot with the proxmox console open
  - seed = `cp -a --parents` from /etc: ssh_host_ed25519_key(.pub), passwd group shadow subuid subgid, machine-id
  - skip the seed and it boots with a fresh host key, sops can't decrypt anything
  - mon first, db + vrrp pairs last. nixos-init after that

- more alerts: db tier internals. etcd needs listen-metrics-urls on a separate port, and
  patroni's rest api is unauthed incl switchover -- think before opening either to mon
- loki-based alert rules need a per-rule datasource field in mkRule first

- move alert rules from grafana to prometheus, keep grafana as the window. was NOT WORTH IT
  at 7 rules. it's 20 now (14 on fairlane), so the revisit is due. the other trigger is a rule
  that needs a condition gt/lt can't express
  - why: grafana copies the provisioning file into its own db, so removing a rule from config
    doesn't remove it. that's what retiredAlerts is, a tombstone list you add a name to and
    then later have to take back out. `prune = true` solves this for datasources, but the
    option doesn't exist for alert rules
  - prometheus reads rule files live, so deleting the lines deletes the rule. also kills the
    gt/lt condition enum (comparisons become plain promql, so >=, ==, and ranges work),
    mkRule's A-reduce-C pipeline, and the sha256 uid hashing
  - keep the grafana UI: alertmanager as a grafana datasource gives back the firing list and
    the silence button, and the prometheus datasource surfaces the rules read-only (vanilla
    prom has no ruler write api, which is what we want since nix owns them)
  - cost: alertmanager becomes a new unit + routing tree, telegram moves to its bot_token_file
  - verify grafana's alertmanager-datasource option names before building this, don't trust memory

## general

- audit service listen addresses. the fw half is done: nftables rules come from config (route ports from the edge hosts, exporter ports from mon, fleet.allow-from for the rest)
  - dont eagerly listen on all interfaces, just what we need. known wildcard binds: sabnzbd (`::`), ollama on mesa-gpu-01 (deliberate, it serves two vlans)
  - if we can limit to vlan 11 (10.x.11.0/24) we should for eastwest
