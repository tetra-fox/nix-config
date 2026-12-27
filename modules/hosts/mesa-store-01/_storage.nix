# megamax is a hand-created raidz1 pool, zfs mounts its datasets itself:
#   megamax                        /mnt/megamax, the NFS v4 root, holds only the mountpoint dirs
#   megamax/media                  library/ torrents/ nzb/ soulseek/ as dirs in one dataset, arr hardlinks can't cross datasets
#   megamax/music                  hand-curated library, edited over samba, read by services over NFS
#   megamax/store                  per-user %U subdirs
#   megamax/backup/homeassistant   HA backups pushed over NFS by HAOS
#   megamax/backup/timemachine     per-user %U subdirs
#   megamax/backup/postgres        pg_dumpall pushed over NFS by the db leader
#   megamax/immich                 immich library + db dumps
{fleet}: {
  config,
  lib,
  pkgs,
  topo,
  ...
}: let
  # whoever writes the library: the arrs import into it, the media server keeps its metadata
  mediaWriterIps = lib.unique ((topo.provider "arr").ips ++ (topo.provider "media").ips);
  immich = topo.provider "immich";
  # HAOS's internal-VLAN leg, so HAOS must mount this box's internal IP
  haIp = config.lab.appliances.haosIp;
  # every host that can run the dump: the single server, or any patroni member since each can lead
  dbIps = (topo.provider "db-server").ips ++ (topo.provider "db-ha-node").ips;

  # store/timemachine are per-user 0700 subdirs owned via samba root preexec, a recursive
  # chgrp would fight that
  groupSharedTrees = [
    "/mnt/megamax/media"
    "/mnt/megamax/music"
  ];

  # mount ordering only
  servedTrees = groupSharedTrees ++ ["/mnt/megamax/store" "/mnt/megamax/backup/timemachine"];

  # zfs snapshots and the b2 backup. media is excluded on purpose, it's re-acquirable. a
  # snapshot of megamax/backup doesn't capture its child datasets, so each is listed
  protectedDatasets =
    map (name: {
      inherit name;
      mountpoint = "/mnt/${name}";
    }) [
      "megamax/store"
      "megamax/music"
      "megamax/immich"
      "megamax/backup/homeassistant"
      "megamax/backup/timemachine"
      "megamax/backup/postgres"
    ];

  # big files read start to finish. store stays at the default, it holds small files too
  largeFileDatasets = [
    "megamax/media"
    "megamax/music"
    "megamax/immich"
    "megamax/backup/homeassistant"
    "megamax/backup/timemachine"
    "megamax/backup/postgres"
  ];

  # on top of the pool's zstd, atime=off, xattr=sa. recordsize and dnodesize only apply to new
  # writes
  datasetProperties = lib.recursiveUpdate (lib.genAttrs largeFileDatasets (_: {recordsize = "1M";})) {
    # inherited by every dataset. samba's xattrs overflow a legacy dnode into a spill block
    "megamax".dnodesize = "auto";
    # time machine keeps its own history and rewrites the bundle all the time, so every snapshot
    # pins the bands it replaced. dailies stay as a rollback for a corrupted bundle
    "megamax/backup/timemachine" = {
      refquota = timeMachineCap;
      "com.sun:auto-snapshot:hourly" = "false";
      "com.sun:auto-snapshot:weekly" = "false";
      "com.sun:auto-snapshot:monthly" = "false";
    };
  };

  # samba only advises the mac of it, the refquota enforces it
  timeMachineCap = "1T";

  nfs = fleet.nfs-exports "/mnt/megamax" {
    media = {
      ips = mediaWriterIps;
      options = "rw,sync,no_subtree_check";
    };
    # services only read the library, writes go through samba
    music = {
      ips = lib.unique ((topo.provider "media").ips ++ (topo.provider "radio").ips);
      options = "ro,sync,no_subtree_check";
    };
    immich = {
      inherit (immich) ips;
      options = "rw,sync,no_subtree_check";
    };
    # HAOS connects as root, and patroni's uid differs per node
    "backup/homeassistant" = {
      ips = [haIp];
      options = "rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=100";
    };
    "backup/postgres" = {
      ips = dbIps;
      options = "rw,sync,no_subtree_check,all_squash,anonuid=1000,anongid=100";
    };
  };

  # samba needs a linux user to map uids, no login. lab.samba.accounts lists who has a password
  sambaUsers = ["tetra" "melody" "riley" "lori"];
in {
  boot.zfs.extraPools = ["megamax"];

  users.users = lib.genAttrs sambaUsers (_name: {
    isSystemUser = true;
    group = config.lab.media.group;
    extraGroups = ["users"];
  });

  # `d` not `Z`: don't recurse, service-written files keep their owner.
  # setgid so new files inherit group media
  systemd = {
    tmpfiles.rules =
      [
        "d /mnt/megamax/media/library 2775 admin media -"
        "d /mnt/megamax/media/torrents 2775 admin media -"
        "d /mnt/megamax/media/nzb 2775 admin media -"
        "d /mnt/megamax/media/soulseek 2775 admin media -"
        "d /mnt/megamax/media/soulseek/downloads 2775 admin media -"
        "d /mnt/megamax/media/soulseek/incomplete 2775 admin media -"
        "d /mnt/megamax/music 2775 admin media -"
        "d /mnt/megamax/store 2775 admin media -"
        "d /mnt/megamax/backup/timemachine 2775 admin media -"
        # admin:users matches the NFS all_squash anonuid/anongid
        "d /mnt/megamax/backup/homeassistant 0700 admin users -"
        "d /mnt/megamax/backup/postgres 0700 admin users -"
      ]
      # owned by the immich host's pinned uid, the export doesn't squash
      ++ lib.optionals (immich.hosts != []) (let
        uid = toString immich.facts.uid;
      in [
        "d /mnt/megamax/immich 0700 ${uid} ${uid} -"
        "d /mnt/megamax/immich/library 0700 ${uid} ${uid} -"
        "d /mnt/megamax/immich/backups 0700 ${uid} ${uid} -"
      ]);

    # group and mode only, never chown: the arrs own their files
    services.megamax-fix-perms = {
      description = "reassert group ownership + setgid on the megamax group-shared trees";
      wantedBy = ["multi-user.target"];
      before = ["nfs-server.service" "samba-smbd.service"];
      after = ["zfs-mount.service"];
      unitConfig.RequiresMountsFor = servedTrees;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = [
          "${pkgs.coreutils}/bin/chgrp -R media ${lib.escapeShellArgs groupSharedTrees}"
          "${pkgs.coreutils}/bin/chmod -R g+rwX ${lib.escapeShellArgs groupSharedTrees}"
          "${pkgs.findutils}/bin/find ${lib.escapeShellArgs groupSharedTrees} -type d -exec ${pkgs.coreutils}/bin/chmod g+s {} +"
        ];
      };
    };

    # ordered before zfs-mount instead, unrelated things break and sshd dies
    services.megamax-dataset-properties = {
      description = "assert zfs properties on the megamax datasets";
      wantedBy = ["multi-user.target"];
      after = ["zfs-mount.service"];
      before = ["nfs-server.service" "samba-smbd.service"];
      unitConfig.RequiresMountsFor = ["/mnt/megamax/store"];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = let
          zfsSet = ds: prop: value: "${config.boot.zfs.package}/bin/zfs set ${prop}=${value} ${ds}";
        in
          map (ds: zfsSet ds.name "com.sun:auto-snapshot" "true") protectedDatasets
          ++ lib.concatLists (lib.mapAttrsToList (ds: lib.mapAttrsToList (zfsSet ds)) datasetProperties);
      };
    };
  };

  lab = {
    samba = {
      localSid = "S-1-5-21-3417838047-1076818958-320801294";
      accounts = ["tetra" "lori"];
    };
    backup.restic.datasets = protectedDatasets;
  };

  services.nfs.server = {inherit (nfs) exports;};

  # with the pool root unmounted the v4 root is a directory on the tmpfs /, see fleet.nfs-exports
  systemd.services.nfs-server.unitConfig.AssertPathIsMountPoint = "/mnt/megamax";

  networking.firewall.extraInputRules = fleet.allow-from nfs.ips [2049];

  services.samba.settings = {
    global = {
      "fruit:model" = "MacPro7,1@ECOLOR=226,226,224"; # rack pro icon in finder
    };

    media = {
      path = "/mnt/megamax/media";
      browseable = "yes";
      "read only" = "no";
      "valid users" = "@users";
      "write list" = "@users";
      "create mask" = "0664";
      "directory mask" = "0775";
      "force group" = config.lab.media.group;
    };

    # the hand-curated library. group media and group-readable so services can read what is added
    music = {
      path = "/mnt/megamax/music";
      browseable = "yes";
      "read only" = "no";
      "valid users" = "@users";
      "write list" = config.lab.user;
      "create mask" = "0664";
      "directory mask" = "0775";
      "force group" = config.lab.media.group;
      # finder litter, it would also end up shared on soulseek
      "veto files" = "/.DS_Store/._*/Thumbs.db/";
      "delete veto files" = "yes";
    };

    # per-user private subdir
    store = {
      path = "/mnt/megamax/store/%U";
      browseable = "yes";
      "read only" = "no";
      "valid users" = "@users";
      "write list" = "@users";
      "create mask" = "0600";
      "directory mask" = "0700";
      "root preexec" = "${pkgs.bash}/bin/sh -c '${pkgs.coreutils}/bin/mkdir -p -m 0700 /mnt/megamax/store/%U && ${pkgs.coreutils}/bin/chown %U /mnt/megamax/store/%U'";
    };

    timemachine = {
      path = "/mnt/megamax/backup/timemachine/%U";
      browseable = "no";
      "read only" = "no";
      "valid users" = "@users";
      "write list" = "@users";
      "root preexec" = "${pkgs.bash}/bin/sh -c '${pkgs.coreutils}/bin/mkdir -p -m 0700 /mnt/megamax/backup/timemachine/%U && ${pkgs.coreutils}/bin/chown %U /mnt/megamax/backup/timemachine/%U'";
      "create mask" = "0600";
      "directory mask" = "0700";
      "fruit:time machine" = "yes";
      "fruit:time machine max size" = timeMachineCap;
    };
  };
}
