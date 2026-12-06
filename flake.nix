{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # Default branches: disko's `latest` tag and lanzaboote's releases lag by months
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
    # The cachix branches track the newest commit CI has cached. No nixpkgs
    # override: it would miss that cache
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    umbriel.url = "github:noctalia-dev/umbriel/cachix";
    luciole.url = "github:noctalia-dev/luciole/cachix";
    noctalia-greeter.url = "github:noctalia-dev/noctalia-greeter/cachix";
    noctalia-community-plugins = {
      url = "github:noctalia-dev/community-plugins";
      flake = false;
    };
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
                # A file an app wrote where Home Manager wants its own is moved
                # aside, replacing the one moved aside before
                backupFileExtension = "backup";
                overwriteBackup = true;
                extraSpecialArgs = { inherit inputs; };
              };
            }
            ./hosts/moe
          ] ++ extraModules;
        };
    in
    {
      nixosConfigurations = {
        moe = mkHost [ lanzaboote.nixosModules.lanzaboote ./modules/secure-boot.nix ];
        # No Secure Boot signing: first install and recovery, before sbctl keys exist
        moe-install = mkHost [ ];
      };
    };
}
