{ pkgs, ... }:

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
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;

  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_GB.UTF-8";

  users.users.elliot = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ];
  };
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
