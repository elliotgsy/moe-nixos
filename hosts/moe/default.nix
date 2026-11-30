{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./disko.nix
    ../../modules/boot.nix
    ../../modules/btrfs.nix
    ../../modules/nix.nix
    ../../modules/secrets.nix
    ../../modules/desktop.nix
    ../../modules/greeter.nix
    ../../modules/audio.nix
    ../../modules/nvidia.nix
    ../../modules/plymouth
    ../../modules/gaming.nix
    ../../modules/vr.nix
  ];

  networking.hostName = "moe";

  monitors = import ./monitors.nix;

  networking.networkmanager.enable = true;
  networking.firewall.enable = true;

  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_GB.UTF-8";

  # The one user of this machine: the account, its password, its desktop
  # (home/elliot) and the name the login screen starts on
  users.users.elliot = {
    isNormalUser = true;
    # gamemode: for `gamemoderun`, see modules/gaming.nix
    extraGroups = [ "wheel" "networkmanager" "gamemode" ];
    hashedPasswordFile = config.sops.secrets."elliot-password".path;
  };
  sops.secrets."elliot-password".neededForUsers = true;
  home-manager.users.elliot = ../../home/elliot;
  services.displayManager.noctalia-greeter.settings.user.default = "elliot";

  security.sudo.execWheelOnly = true;

  hardware.cpu.amd.updateMicrocode = true;
  services.fwupd.enable = true;

  environment.systemPackages = with pkgs; [
    git
    sbctl
    sops
    age
    mkpasswd
  ];

  system.stateVersion = "26.11";
}
