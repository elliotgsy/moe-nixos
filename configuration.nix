{ config, pkgs, ... }:

{
    imports =
    [ 
      ./hardware-configuration.nix # Include the results of the hardware scan.
      ./disko.nix
    ];

    # Enable experimental features
    nix.settings.experimental-features = [ "nix-command" "flakes" ];

    # Enable fstrim services
    services.fstrim.enable = true;

    # Setup boot loader
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;

    # Setup timezone
    time.timeZone = "Europe/London";

    # Networking
    networking.hostName = "moe";
    networking.networkmanager.enable = true;

    # system.stateVersion = "24.05";
}