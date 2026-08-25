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
    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs@{ nixpkgs, disko, lanzaboote, home-manager, plasma-manager, sops-nix, ... }:
    let
      mkHost = extraModules:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                backupFileExtension = "backup";
                sharedModules = [ plasma-manager.homeModules.plasma-manager ];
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
