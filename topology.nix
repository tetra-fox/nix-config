# render: `just update-topology`
{config, ...}: let
  inherit (config.lib.topology) mkInternet mkRouter mkSwitch mkConnection;
  # every host of a site carries the site's lab values, the store hosts are an arbitrary anchor
  mesa = config.nixosConfigurations.mesa-store-01.config.lab;
  # iot has no fleet hosts, so the contract doesn't carry it
  mesaIotVlan = 30;
  mesaIotPrefix = "10.${toString mesa.net.siteId}.${toString mesaIotVlan}";
  mesaBridge = vlan: "vmbr0.${toString vlan}";
  mesaServerBridge = mesaBridge mesa.net.vlans.server;
  mesaInternalBridge = mesaBridge mesa.net.vlans.internal;
  mesaTrustedBridge = mesaBridge mesa.net.vlans.trusted;
  mesaIotBridge = mesaBridge mesaIotVlan;
  fairlane = config.nixosConfigurations.fairlane-store-01.config.lab;
  fairlaneServerBridge = "vmbr0.${toString fairlane.net.vlans.server}";
  fairlaneInternalBridge = "vmbr0.${toString fairlane.net.vlans.internal}";
in {
  networks = {
    mesa-server-vlan = {
      name = "mesa Server VLAN";
      cidrv4 = "${mesa.net.serverPrefix}.0/24";
    };
    mesa-trusted-vlan = {
      name = "mesa Trusted VLAN";
      cidrv4 = mesa.net.trustedCidr;
    };
    mesa-iot-vlan = {
      name = "mesa IoT VLAN";
      cidrv4 = "${mesaIotPrefix}.0/24";
    };
    # no WAN or inter-vlan routing
    mesa-internal-vlan = {
      name = "mesa Internal VLAN (${toString mesa.net.vlans.internal}, isolated)";
      cidrv4 = mesa.site.internalCidr;
    };

    fairlane-server-vlan = {
      name = "fairlane Server VLAN";
      cidrv4 = "${fairlane.net.serverPrefix}.0/24";
    };

    fairlane-internal-vlan = {
      name = "fairlane Internal VLAN (${toString fairlane.net.vlans.internal}, isolated)";
      cidrv4 = fairlane.site.internalCidr;
    };
  };

  nodes = {
    internet = mkInternet {
      connections = [
        (mkConnection "jimmybeast" "sfp1")
        (mkConnection "fairlane-udm" "eth8")
      ];
    };

    jimmybeast = mkRouter "JimmyBeast" {
      info = "UDM Beast";
      interfaceGroups = [
        ["port1" "port2" "port3" "port4" "port5" "port6" "port7" "port8" "port9" "port10"]
        ["sfp1" "sfp2"]
        ["sfp28-1" "sfp28-2"]
      ];
      interfaces = {
        sfp2 = {
          addresses = [mesa.net.gateway "${mesa.net.trustedPrefix}.1"];
          network = "mesa-server-vlan";
        };
      };
      connections = {
        sfp2 = mkConnection "tengigablort" "sfp1";
        "sfp28-1" = mkConnection "milkfish" "nic2";
      };
    };

    tengigablort = mkSwitch "TenGigaBlort" {
      info = "USW-Pro-XG-10-PoE";
      interfaceGroups = [["port1" "port2" "port3" "port4" "port5" "port6" "port7" "port8" "port9" "port10"] ["sfp1" "sfp2"]];
      connections = {
        port4 = mkConnection "bickle" "nic1";
        port9 = mkConnection "xg-8" "sfp2";
      };
    };

    xg-8 = mkSwitch "Pro XG 8 PoE" {
      info = "USW-Pro-XG-8-PoE";
      interfaceGroups = [["port1" "port2" "port3" "port4" "port5" "port6" "port7" "port8"] ["sfp1" "sfp2"]];
      connections.sfp2 = mkConnection "tengigablort" "port9";
    };

    milkfish = {
      name = "milkfish";
      deviceType = "server";
      hardware.info = "Proxmox VE 9";
      icon = ./images/icons/proxmox.svg;
      interfaces = {
        nic2 = {
          addresses = [];
        };
        ${mesaServerBridge} = {
          addresses = [mesa.appliances.proxmoxNodes.milkfish];
          network = "mesa-server-vlan";
          virtual = true;
        };
        ${mesaTrustedBridge} = {
          addresses = [];
          network = "mesa-trusted-vlan";
          virtual = true;
        };
        ${mesaIotBridge} = {
          addresses = [];
          network = "mesa-iot-vlan";
          virtual = true;
        };
        # no host address: milkfish doesn't participate, it just bridges the segment
        ${mesaInternalBridge} = {
          addresses = [];
          network = "mesa-internal-vlan";
          virtual = true;
        };
      };
    };

    bickle = {
      name = "bickle";
      deviceType = "server";
      hardware.info = "Proxmox VE 9";
      icon = ./images/icons/proxmox.svg;
      interfaces = {
        nic1 = {
          addresses = [];
        };
        ${mesaServerBridge} = {
          addresses = [mesa.appliances.proxmoxNodes.bickle];
          network = "mesa-server-vlan";
          virtual = true;
        };
        ${mesaInternalBridge} = {
          addresses = [];
          network = "mesa-internal-vlan";
          virtual = true;
        };
      };
    };

    homeassistant = {
      name = "homeassistant";
      deviceType = "vm";
      parent = "milkfish";
      guestType = "vm";
      icon = ./images/icons/home-assistant.svg;
      hardware.info = "Home Assistant OS";
      interfaces = {
        enp0s18 = {
          addresses = ["${mesa.net.serverPrefix}.5"];
          network = "mesa-server-vlan";
          virtual = true;
          physicalConnections = [(mkConnection "milkfish" mesaServerBridge)];
        };
        enp0s19 = {
          addresses = [mesa.appliances.haosIp];
          network = "mesa-internal-vlan";
          virtual = true;
          physicalConnections = [(mkConnection "milkfish" mesaInternalBridge)];
        };
        enp0s20 = {
          addresses = ["${mesaIotPrefix}.5"];
          network = "mesa-iot-vlan";
          virtual = true;
          physicalConnections = [(mkConnection "milkfish" mesaIotBridge)];
        };
        enp0s21 = {
          addresses = ["${mesa.net.trustedPrefix}.5"];
          network = "mesa-trusted-vlan";
          virtual = true;
          physicalConnections = [(mkConnection "milkfish" mesaTrustedBridge)];
        };
      };
    };

    fairlane-udm = mkRouter "Fairlane" {
      info = "UDM-SE";
      interfaceGroups = [
        ["eth0" "eth1" "eth2" "eth3" "eth4" "eth5" "eth6" "eth7"]
        ["eth8"]
        ["sfp0" "sfp1"]
      ];
      interfaces = {
        "port10" = {
          addresses = [fairlane.net.gateway];
          network = "fairlane-server-vlan";
        };
      };
      connections."port10" = mkConnection "fairlane-usw" "port27";
    };

    fairlane-usw = mkSwitch "USW Pro HD 24 PoE" {
      info = "USW-Pro-HD-24-PoE";
      interfaceGroups = [
        ["port1" "port2" "port3" "port4" "port5" "port6" "port7" "port8" "port9" "port10" "port11" "port12" "port13" "port14" "port15" "port16" "port17" "port18" "port19" "port20" "port21" "port22" "port23" "port24"]
        ["port25" "port26" "port27" "port28"]
      ];
      connections = {
        "port27" = mkConnection "fairlane-udm" "port10";
        "port17" = mkConnection "plush" "nic0";
        "port20" = mkConnection "pooltoy" "enp89s0";
      };
    };

    plush = {
      name = "plush";
      deviceType = "server";
      hardware.info = "Proxmox VE 9";
      icon = ./images/icons/proxmox.svg;
      interfaces = {
        nic0 = {
          addresses = [];
        };
        ${fairlaneServerBridge} = {
          addresses = [fairlane.appliances.proxmoxNodes.plush];
          network = "fairlane-server-vlan";
          virtual = true;
        };
        # no host address: plush just bridges the isolated segment for its VMs' ens19
        ${fairlaneInternalBridge} = {
          addresses = [];
          network = "fairlane-internal-vlan";
          virtual = true;
        };
      };
    };

    pooltoy = {
      name = "pooltoy";
      deviceType = "server";
      hardware.info = "Proxmox VE 9";
      icon = ./images/icons/proxmox.svg;
      interfaces = {
        enp89s0 = {
          addresses = [];
        };
        ${fairlaneServerBridge} = {
          addresses = [fairlane.appliances.proxmoxNodes.pooltoy];
          network = "fairlane-server-vlan";
          virtual = true;
        };
        ${fairlaneInternalBridge} = {
          addresses = [];
          network = "fairlane-internal-vlan";
          virtual = true;
        };
      };
    };

    # fairlane VMs come from each host's topology.self (modules/sites/_common.nix)

    fairlane-homeassistant = {
      name = "homeassistant";
      deviceType = "vm";
      parent = "plush";
      guestType = "vm";
      icon = ./images/icons/home-assistant.svg;
      hardware.info = "Home Assistant OS";
      interfaces.ens18 = {
        addresses = [fairlane.appliances.haosIp];
        network = "fairlane-internal-vlan";
        virtual = true;
        physicalConnections = [(mkConnection "plush" fairlaneInternalBridge)];
      };
    };
  };
}
