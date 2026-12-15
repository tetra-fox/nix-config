# a site's nfs store. what it exports, and so who the firewall admits, follows its own layout
{nixos}: {config, ...}: {
  imports = [
    nixos.server

    nixos.restic
    nixos.tools-disk
    nixos.tools-hardware
    nixos.tools-observe
  ];

  users.groups.${config.lab.media.group}.gid = config.lab.media.gid;

  lab = {
    site.dataDirGroup = config.lab.media.group;
    topology.provides = ["storage"];
    backup.restic.enable = true;
  };

  # nfsd's v4 client records
  environment.persistence.main.directories = ["/var/lib/nfs"];

  services.nfs.server.enable = true;

  system.stateVersion = "26.11";
}
