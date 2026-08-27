{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.1.0";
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
    # Overriding this input invalidates the binary cache
    # https://wiki.hypr.land/Nix/Cachix/
    hyprland.url = "github:hyprwm/Hyprland";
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
