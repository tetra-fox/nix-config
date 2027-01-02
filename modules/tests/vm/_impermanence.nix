# boots the impermanence feature on a tmpfs root twice. the host's identity (machine-id,
# ssh host key, userborn's passwd) and a persisted directory must be the same on the second
# boot, a file outside the persisted paths must be gone, and a persisted directory missing
# from the volume must come back without an activation error
{
  nodeBase,
  nixos,
}: {
  name = "impermanence";

  nodes.machine = {lib, ...}: {
    # the base carries the contract, which holds the persistence volume's location
    imports = with nixos; [
      nodeBase
      impermanence
      sshd
    ];

    environment.persistence.main.directories = ["/var/lib/kept" "/var/lib/recreated"];

    lab.user = "admin";

    services.userborn.enable = true;
    users = {
      users.admin.isNormalUser = true;
      # no uid, so userborn allocates one and has to remember it
      users.dyn = {
        isSystemUser = true;
        group = "dyn";
      };
      groups.dyn = {};
    };

    # the disk the test driver would mount at / is the persistent volume instead
    virtualisation.fileSystems = {
      "/" = {
        device = lib.mkForce "none";
        fsType = lib.mkForce "tmpfs";
        options = ["mode=755"];
        neededForBoot = true;
      };
      "/persist" = {
        device = "/dev/vda";
        fsType = "ext4";
        neededForBoot = true;
      };
    };
  };

  testScript = ''
    identity = "cat /etc/machine-id /persist/etc/ssh/ssh_host_ed25519_key.pub && id dyn"

    machine.wait_for_unit("multi-user.target")
    # sshd is socket activated, nothing has connected to make it generate the keys
    machine.succeed("systemctl start sshd-keygen.service")
    machine.succeed("test $(readlink -f /etc/passwd) = /persist/etc/passwd")
    before = machine.succeed(identity)
    machine.succeed("touch /var/lib/kept/file /root/file")
    machine.succeed("rmdir /persist/var/lib/recreated")

    machine.shutdown()
    machine.start()

    machine.wait_for_unit("multi-user.target")
    after = machine.succeed(identity)
    assert before == after, f"identity changed across the reboot:\n{before}\n{after}"
    machine.succeed("test -e /var/lib/kept/file")
    machine.fail("test -e /root/file")
    machine.succeed("test -d /persist/var/lib/recreated")
    # rootless podman maps its ids from these
    machine.succeed("grep ^admin: /etc/subuid && grep ^admin: /etc/subgid")
    machine.fail("journalctl -b | grep 'Activation script snippet .* failed'")
  '';
}
