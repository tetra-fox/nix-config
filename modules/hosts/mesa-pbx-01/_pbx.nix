{
  config,
  lib,
  pkgs,
  inputs,
  topo,
  ...
}: let
  inherit (config.lab) site appliances;
  secret = name: config.lib.asterisk.secret config.sops.secrets."pbx/${name}".path;
  extensionSecret = number: kind: "extensions/${number}/${kind}";

  # vlan 100, the phones' own, so calls don't depend on the router's inter-vlan routing
  voip = let
    prefix = "10.${toString config.lab.net.siteId}.100";
  in {
    interface = "ens20";
    address = "${prefix}.${toString site.hostOctet}";
    cidr = "${prefix}.0/24";
  };

  extensions = {
    "273" = {
      name = "creek";
      model = "grandstream-ht801";
      mac = "ec:74:d7:29:d7:e8";
    };
    "567" = {
      name = "lori";
      model = "cisco-7962g";
      mac = "3c:0e:23:6d:3e:50";
    };
    "838" = {
      name = "tetra";
      model = "cisco-7962g";
      mac = "3c:0e:23:6c:b6:d1";
    };
    "839" = {
      name = "tetra_2";
      model = "cisco-7962g";
      mac = "1c:1d:86:c4:b5:39";
    };
  };
  # the ciscos answer pages on a line of their own, the ht801s have no speaker to answer on
  ciscos = lib.filterAttrs (_: e: lib.hasPrefix "cisco-" e.model) extensions;

  # home assistant's voip integration, which answers with assist and calls phones itself
  haNumber = "2";

  # the stock recorded voice instead of flite. a prompt takes one file, so the attendant's
  # three clips are joined: "if you know the extension of the party you wish to reach, dial
  # it now. otherwise, please stay on the line to be connected"
  recordedPrompts =
    pkgs.runCommand "pbx-recorded-prompts" {
      nativeBuildInputs = [pkgs.sox];
      src = pkgs.fetchurl {
        url = "https://downloads.asterisk.org/pub/telephony/sounds/releases/asterisk-extra-sounds-en-wav-1.5.2.tar.gz";
        hash = "sha256-hQVChILE/QeQknqe9jreDO/a+Vp2lXVEOnoKHOVosqM=";
      };
    } ''
      attendant="if-u-know-ext-dial.wav otherwise.wav privacy-please-stay-on-line-to-be-connected.wav"
      tar xzf $src $attendant no-911-2.wav
      mkdir -p $out/sounds/en/custom
      sox $attendant $out/sounds/en/custom/attendant.wav
      cp no-911-2.wav $out/sounds/en/custom/no-911.wav
    '';

  radio = import ../common/_fc05-radio.nix;
  radioNumber = "05";
  radioControl = path: "http://${(topo.provider "radio").ip}:${toString radio.control.port}${path}";
  radioKey = path: [
    "NoOp(\${CURL(${radioControl path})})"
    "Goto(s,listen)"
  ];
  # asterisk restarts a program that exits, but can crash reloading music on hold while it is
  # down, so this keeps retrying the stream instead of exiting.
  # the stream is receive-only, so a peer that vanishes (the edge vip moving) sends no reset
  # and only a read timeout ends the connection. rw_timeout is in microseconds
  radioHold = pkgs.writeShellScript "fc05-hold" ''
    while true; do
      ${lib.getExe pkgs.ffmpeg-headless} -nostdin -loglevel error \
        -rw_timeout 10000000 \
        -i https://${radio.subdomain}.${site.domain}/${radio.mount} \
        -f s16le -ar 16000 -ac 1 -
      ${pkgs.coreutils}/bin/sleep 5
    done
  '';
in {
  imports = [inputs.asterix.nixosModules.default];

  lab.topology.provides = ["pbx"];

  # astdb, voicemail
  environment.persistence.main.directories = ["/var/lib/asterisk"];

  # on-link only: the phones are on this subnet, everything else goes out the server vlan
  networking.interfaces.${voip.interface}.ipv4.addresses = [
    {
      inherit (voip) address;
      prefixLength = 24;
    }
  ];

  sops.secrets =
    lib.listToAttrs (map (name: {
        name = "pbx/${name}";
        value = {
          reloadUnits = ["asterisk.service"];
          # the provisioning files embed the passwords
          restartUnits = ["asterix-provisioning.service"];
        };
      })
      (map (number: extensionSecret number "sip") (lib.attrNames extensions)
        ++ map (number: extensionSecret number "page") (lib.attrNames ciscos)))
    // lib.mapAttrs' (number: _: {
      name = "pbx/${extensionSecret number "voicemail"}";
      value.reloadUnits = ["asterisk.service"];
    })
    extensions
    // {
      "pbx/trunks/voipms".reloadUnits = ["asterisk.service"];
    };

  services = {
    asterix = {
      enable = true;
      openFirewall = true;

      # one transport on every address, so the kernel picks the source of each reply by route.
      # with one per address, pjsip answers a request without rport (the 7962g's) from the first udp
      # transport it finds, and a phone ignores a 401 that comes from the internal address
      # TODO: split per address again if asterisk pins replies to the receiving transport
      networks.voip = {
        inherit (voip) interface;
        # home assistant reaches the pbx on its internal leg
        subnets = [voip.cidr "${appliances.haosIp}/32"];
      };

      extensions =
        lib.mapAttrs (number: e: {
          inherit (e) name;
          password = secret (extensionSecret number "sip");
          voicemail.pin = secret (extensionSecret number "voicemail");
          pagingLine = lib.mkIf (ciscos ? ${number}) {password = secret (extensionSecret number "page");};
        })
        extensions;

      # also the ciscos' messages button
      voicemailMenu = "*97";

      featureCodes = {
        dnd = "*76";
        record = "*1";
        forward = {
          always = {
            on = "*72";
            off = "*73";
          };
          busy = {
            on = "*90";
            off = "*91";
          };
          noAnswer = {
            on = "*52";
            off = "*53";
          };
        };
      };

      parking.number = "70";

      paging.all = {
        number = "*80";
        members = lib.attrNames ciscos;
      };

      trunks.voipms = {
        host = "seattle1.voip.ms";
        username = "579864_pbx";
        password = secret "trunks/voipms";
        # the codec the sub-account allows
        allow = ["ulaw"];
        # seattle1.voip.ms, which the sip acl needs as an address. calls to a number come from
        # the pop it is routed to, so the numbers stay on seattle1
        identify.match = ["208.100.60.42"];
      };

      # no prefix, 10 digits go out as dialled
      outbound = {
        prefix = "";
        trunk = "voipms";
      };

      ringGroups.house = {
        members = lib.attrNames extensions;
        # under the 60 s voip.ms rings a number for, so the mailbox answers first
        ringTime = 20;
        # the caller named nobody, so everyone gets the message
        noAnswer.context.context = "house-voicemail";
      };

      # one pass, so a caller who dials nothing rings the house after a single wait
      ivrs.attendant = {
        prompt.sound = "custom/attendant";
        directDial = true;
        attempts = 1;
        noInput.ringGroup = "house";
        invalid.ringGroup = "house";
      };

      # voip.ms names the number dialled. any number of the account gets the attendant, which
      # also keeps the numbers out of this public repo
      inbound."_X." = {
        trunk = "voipms";
        destination.ivr = "attendant";
      };

      # no number has an address registered for 911
      emergency.numbers = [];

      # without this 911 goes out as a number outside, which voip.ms bills
      announcements.no-emergency-calls = {
        number = "911";
        # "this line does not support nine one one services"
        prompt.sound = "custom/no-911";
        repeat = 2;
      };

      phones = {
        listenAddress = voip.address;
        allowedNetworks = [voip.cidr];
        cisco = {
          timeZone = "Pacific Standard/Daylight Time";
          # so sccp and factory reset phones flash to sip. cisco's license keeps it out of this
          # public repo, so it is added to the store by hand
          firmware = {
            load = "SIP42.9-4-2SR3-1S";
            directory = pkgs.requireFile {
              name = "cisco-7962-sip-9.4.2SR3";
              hashMode = "recursive";
              hash = "sha256-OVsE++6cBetYQ5FVVvc8X1CPKrqsn6zQd5CZ/Vv+Flo=";
              message = "add cmterm-7942_7962-sip.9-4-2SR3-1.zip's files with: nix-store --add-fixed --recursive sha256 cisco-7962-sip-9.4.2SR3";
            };
          };
        };
        grandstream.timeZone = "PST8PDT,M3.2.0/02:00:00,M11.1.0/02:00:00";
        # config over tftp, the protocol the adapters came set to, so they never switch
        grandstream.settings.P212 = 0;

        devices =
          lib.mapAttrs (number: e: {
            inherit (e) model mac;
            # the paging line on the last button
            lines =
              if ciscos ? ${number}
              then [number null null null null "${number}-page"]
              else [number];
          })
          extensions;

        # the grandstreams fetch their files over tftp, see P212 above
        files =
          lib.mapAttrs' (_: e: {
            name = "cfg${lib.toLower (lib.replaceStrings [":"] [""] e.mac)}.xml";
            value.tftp = true;
          })
          (lib.filterAttrs (_: e: lib.hasPrefix "grandstream-" e.model) extensions);
      };
    };

    asterisk = {
      # home assistant has no sip account, so it is let in by address
      pjsip.endpoints.homeassistant = {
        context = "pbx-internal";
        allow = ["opus"];
        identify.match = [appliances.haosIp];
        aor = {
          contacts = ["sip:${appliances.haosIp}:5060"];
          qualifyFrequency = 0;
        };
      };

      # the network's interface, plus home assistant's leg
      firewallInterfaces = [voip.interface site.internalInterface];

      dialplan.contexts = {
        pbx-internal.extensions = {
          ${haNumber} = [
            "Dial(PJSIP/homeassistant)"
            "Hangup()"
          ];
          ${radioNumber} = ["Goto(radio,s,1)"];
        };

        # one recording, copied to every mailbox. a greeting of its own, since voicemail
        # would play the first mailbox's, which names one person
        house-voicemail.extensions.s = [
          "Playback(vm-nobodyavail)"
          "VoiceMail(${lib.concatMapStringsSep "&" (number: "${number}@default") (lib.attrNames extensions)})"
          "Hangup()"
        ];

        # a context of its own, so a key press matches only these extensions
        radio.extensions = {
          s = [
            "Answer()"
            # the caller hears nothing while CURL waits
            "Set(CURLOPT(httptimeout)=2)"
            {
              app = "WaitExten";
              args = [3600 "m(default)"];
              label = "listen";
            }
            "Goto(listen)"
          ];
          "4" = radioKey radio.control.previous;
          "6" = radioKey radio.control.next;
          # asterisk hangs up on a key with no extension
          i = ["Goto(s,listen)"];
        };
      };

      sounds.packages = [recordedPrompts];

      modules.needed."the radio's keypad" = ["res_curl.so" "func_curl.so"];

      # the host runs on utc, so messages give their time in the house's zone
      voicemail.settings.tz = "pacific";
      settings."voicemail.conf".zonemessages.pacific = "America/Los_Angeles|'vm-received' Q 'digits/at' IMp";

      # holds, parking and the radio number all play the default class
      musicOnHold.classes.default = {
        mode = "custom";
        # spawn_mp3 passes the files of the directory to the program, which takes none
        directory = "nodir";
        application = "${radioHold}";
        # 16 khz to match the program's output, so g722 calls hear wideband
        settings.format = "slin16";
      };
    };
  };
}
