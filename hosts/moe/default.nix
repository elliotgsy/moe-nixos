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
    ../../modules/nvidia.nix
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
  # Only wheel group can run the sudo binary
  security.sudo.execWheelOnly = true;

  # CPU microcode at boot
  hardware.cpu.amd.updateMicrocode = true;
  # UEFI/device firmware updates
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
