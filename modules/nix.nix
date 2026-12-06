{ inputs, ... }:

{
  # `nixpkgs` in `nix run nixpkgs#...`, `nix shell` and `<nixpkgs>` is the
  # nixpkgs this system was built from, pinned in flake.lock. Without this the
  # Determinate module points it at a nixpkgs of its own that moves weekly.
  nix.registry.nixpkgs.flake = inputs.nixpkgs;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    auto-optimise-store = true;
    lazy-trees = true;
    substituters = [
      "https://cache.nixos.org"
      "https://noctalia.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };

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
