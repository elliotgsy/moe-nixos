{
  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
    # https://determinate.systems/blog/changelog-determinate-nix-352/
    lazy-trees = true;
    trusted-users = [ "root" "@wheel" ];
    # https://docs.noctalia.dev/noctalia/getting-started/nixos/#binary-cache
    substituters = [
      "https://cache.nixos.org"
      "https://noctalia.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };

  # Everything comes from the flake, no channels
  nix.channel.enable = false;

  programs.nh = {
    enable = true;
    flake = "/etc/nixos";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 14d --keep 5";
    };
  };

  nixpkgs.config.allowUnfree = true;
}
