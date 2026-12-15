# identical on all three nodes, any one can be leader and must be able to bootstrap
{
  imports = [./mesa-db.nix];

  lab.postgres.ha = {
    enable = true;
    vip = "10.10.0.115";
  };
}
