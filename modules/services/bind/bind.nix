# services.bind has no views, so it gets a whole named.conf via configFile
{
  fleet.caps.dns.description = "a bind resolver, one of a keepalived pair or alone";

  flake.modules.nixos.bind = {
    config,
    lib,
    pkgs,
    topo,
    ...
  }: let
    cfg = config.lab.bind;
    inherit (config.lab.site) domain;

    zoneFile = pkgs.replaceVars ./site.zone.in {
      inherit domain;
      inherit (cfg.zone) extraRecords;
      nsIp = config.lab.site.hostIp;
      edgeVip = (topo.provider "edge").endpoint;
      # hostIp, not ipOf's internal-VLAN pick: direct ssh/smb/nfs clients are on the server VLAN.
      # without these, host names fall through to the zone's wildcard-to-edge record
      hostRecords =
        lib.concatMapStrings (h: lib.optionalString (h.value != null) "${h.host} IN A ${h.value}\n")
        (topo.siteValues ["lab" "site" "hostIp"]);
    };

    inherit (import ./_rpz-common.nix) rpzDir rpzStubText;
    rpzStub = pkgs.writeText "rpz-empty.zone" rpzStubText;

    rpzZones =
      map (l: {
        inherit (l) name;
        file = "${rpzDir}/${l.name}";
      })
      cfg.rpzLists;

    # no allow-query { none; }: it also refuses the rpz engine's own lookups into the zone
    rpzZoneClauses =
      lib.concatMapStrings (z: ''
        zone "${z.name}" {
          type master;
          file "${z.file}";
        };
      '')
      rpzZones;

    responsePolicy = lib.optionalString (rpzZones != []) ''
      response-policy {
        ${lib.concatMapStrings (z: ''zone "${z.name}";'' + "\n      ") rpzZones}
      } qname-wait-recurse no;
    '';

    internalAcl = ''
      acl internal {
        127.0.0.0/8;
        ::1;
        ${lib.concatMapStrings (r: r + ";\n      ") (cfg.trustedRanges ++ cfg.extraTrustedRanges)}
      };
    '';

    peerZoneClauses = lib.concatStrings (lib.mapAttrsToList (name: resolver: ''
        zone "${name}" {
          type forward;
          forward only;
          forwarders { ${resolver}; };
        };
      '')
      cfg.peerZones);

    # a peer's zone is unsigned under a signed parent, so validation would reject its answers
    peerZoneValidation = lib.optionalString (cfg.peerZones != {}) ''
      validate-except { ${lib.concatMapStrings (name: ''"${name}"; '') (lib.attrNames cfg.peerZones)}};
    '';

    namedConf = pkgs.writeText "named.conf" ''
      # configFile drops the module's controls clause, which `rndc reload` needs.
      # the module still generates rndc.key
      include "/etc/bind/rndc.key";
      controls {
        inet 127.0.0.1 allow { localhost; } keys { "rndc-key"; };
      };

      ${internalAcl}

      options {
        directory "${config.services.bind.directory}";
        pid-file "/run/named/named.pid";

        listen-on { any; };
        listen-on-v6 { any; };

        # no forwarders: the router's upstream DNS is this host, forwarding would loop
        recursion yes;
        dnssec-validation auto;

        # default is any, letting every RFC1918 client AXFR the fleet inventory.
        # both hosts are masters of the same generated zone, nothing transfers
        allow-transfer { none; };

        # picks up a newly floated VIP without a restart
        interface-interval 60;
      };

      # allow-recursion and allow-query-cache belong here: in options they conflict with the
      # external view's `recursion no`, and their localhost default denies internal clients
      view "internal" {
        match-clients { internal; };
        recursion yes;
        allow-recursion { internal; };
        allow-query-cache { internal; };
        ${responsePolicy}

        ${rpzZoneClauses}

        ${peerZoneValidation}
        ${peerZoneClauses}

        zone "${domain}" {
          type master;
          file "${zoneFile}";
        };

        zone "." { type hint; file "${pkgs.dns-root-data}/root.hints"; };
      };

      view "external" {
        match-clients { any; };
        recursion no;
        allow-query { none; };
      };
    '';
  in {
    imports = [
      ./_rpz.nix
      ./_keepalived.nix
    ];

    options.lab.bind = {
      enable = lib.mkEnableOption "a bind9 split-horizon resolver on this host";

      zone.extraRecords = lib.mkOption {
        type = lib.types.lines;
        default = "";
        example = "unifi IN A 192.0.2.1";
        description = "the site's own records, appended to the generated zone for lab.site.domain";
      };

      peerZones = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = {};
        example = {"site-b.example.com" = "10.2.10.53";};
        description = "another site's internal domain to the resolver there that answers for it, reached over the site-to-site vpn";
      };

      trustedRanges = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = config.lab.net.privateRanges;
        defaultText = lib.literalExpression "config.lab.net.privateRanges";
        description = "client ranges that get the internal view (recursion + the authoritative zone + RPZ)";
      };

      extraTrustedRanges = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "ranges appended to trustedRanges, so a site can add (e.g. v6) ranges without restating the defaults";
      };

      rpzLists = lib.mkOption {
        default = [];
        description = "RPZ blocklists that _rpz.nix fetches and the internal view applies, empty for no blocking";
        type = lib.types.listOf (lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "the policy zone name + on-disk filename (e.g. \"oisd.rpz\")";
            };
            url = lib.mkOption {
              type = lib.types.str;
              description = "where to fetch the list";
            };
            format = lib.mkOption {
              type = lib.types.enum ["rpz" "hosts"];
              description = "rpz is an RPZ zone taken verbatim, hosts is a 0.0.0.0 hosts file converted to one";
            };
          };
        });
      };

      dualStack = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          whether the site's WAN routes IPv6

          false runs bind with -4, since on a v4-only WAN it stalls recursion trying v6 upstreams
          over a non-routable LAN. true lets bind open v6 sockets, the v6 VIP included.
        '';
      };

      ha = {
        enable = lib.mkEnableOption "keepalived floating the resolver VIP on this host";
        vip = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            floating IP on the server VLAN that keepalived parks on a live resolver

            the router's upstream DNS points here. both resolver hosts declare the same value.
          '';
        };
        vip6 = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            floating IPv6 VIP for a dual-stack site, null for a v4-only one

            use a ULA (fd00:...). a residential ISP prefix rotates, and a GUA VIP breaks on every
            rotation. each resolver host also sets lab.bind.ha.hostV6, a static ULA on the
            server-VLAN NIC that sources the v6 VRRP heartbeat and holds the VIP.
          '';
        };
        hostV6 = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "this resolver's static ULA on the server-VLAN NIC, the v6 heartbeat source when vip6 is set";
        };

        virtualRouterId = lib.mkOption {
          type = lib.types.int;
          default = 53;
          description = "VRRP router id for the resolver VIP, unique per L2 segment (see lab.vrrp.virtualRouterId)";
        };

        virtualRouterId6 = lib.mkOption {
          type = lib.types.int;
          default = 63;
          description = "VRRP router id for the v6 VIP instance, read only when vip6 is set";
        };
      };
    };

    config = lib.mkIf cfg.enable {
      lab.topology.provides = ["dns"];

      services.bind = {
        enable = true;
        configFile = namedConf;
        # on a v4-only WAN bind tries v6 servers over the LAN ULA and stalls recursion.
        # -4 on a dual-stack site refuses every v6 socket, the v6 VIP included
        ipv4Only = !cfg.dualStack;
      };

      # configFile skips the module's own check. no -z: the rpz files don't exist at build.
      # directory and rndc.key are swapped for sandbox-local stand-ins
      system.checks = lib.mkIf config.services.bind.checkConfig [
        (pkgs.runCommand "named-checkconf" {} ''
          ${lib.getExe' pkgs.bind "rndc-confgen"} -a -c rndc.key >/dev/null 2>&1
          sed -e 's#directory "${config.services.bind.directory}";#directory ".";#' \
              -e 's#include "/etc/bind/rndc.key";#include "rndc.key";#' \
              ${namedConf} > named.conf
          ${lib.getExe' pkgs.bind "named-checkconf"} named.conf && touch $out
        '')
      ];

      # C only copies when absent, never clobbering a fetched list
      systemd.tmpfiles.rules =
        ["d ${rpzDir} 0755 named named -"]
        ++ map (z: "C ${z.file} 0644 named named - ${rpzStub}") rpzZones;

      networking.firewall = {
        allowedTCPPorts = [53];
        allowedUDPPorts = [53];
      };

      assertions = [
        {
          assertion = !cfg.ha.enable || cfg.ha.vip != null;
          message = "lab.bind.ha.enable requires lab.bind.ha.vip (the floating resolver endpoint)";
        }
      ];
    };
  };
}
