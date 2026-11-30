{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # disko's rolling `latest` tag and lanzaboote's release tags both lag
    # months behind their default branches, so track those instead
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Noctalia desktop: shell, Umbriel compositor, Luciole file manager, greeter
    # Overriding their nixpkgs invalidates the binary cache; the cachix
    # branches track the newest commit CI has already cached
    # https://docs.noctalia.dev/noctalia/getting-started/nixos/#binary-cache
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    umbriel.url = "github:noctalia-dev/umbriel/cachix";
    luciole.url = "github:noctalia-dev/luciole/cachix";
    noctalia-greeter.url = "github:noctalia-dev/noctalia-greeter/cachix";
    # Source of the community plugins enabled in home/elliot/noctalia.nix.
    # Plugins are trusted scripts, so the revision is pinned in flake.lock
    noctalia-community-plugins = {
      url = "github:noctalia-dev/community-plugins";
      flake = false;
    };
    # Screenshots, recording and OCR, driven by the Grabit plugin enabled in
    # home/elliot/noctalia.nix. Not in nixpkgs, built from upstream's flake
    grabit = {
      url = "git+https://heliopolis.live/creations/grabit.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Overriding nixpkgs here causes cache misses
    determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
  };

  outputs = inputs@{ nixpkgs, disko, lanzaboote, home-manager, sops-nix, determinate, ... }:
    let
      mkHost = extraModules:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = { inherit inputs; };
          modules = [
            determinate.nixosModules.default
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "backup";
                extraSpecialArgs = { inherit inputs; };
                users.elliot = ./home/elliot;
              };
            }
            ./hosts/moe
          ] ++ extraModules;
        };
    in
    {
      nixosConfigurations = {
        moe = mkHost [ lanzaboote.nixosModules.lanzaboote ./modules/secure-boot.nix ];
        # First install / recovery target without Secure Boot signing (sbctl keys don't exist yet)
        moe-install = mkHost [ ];
      };
    };
}
