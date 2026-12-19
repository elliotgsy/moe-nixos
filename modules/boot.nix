{ pkgs, ... }:

{
  boot.kernelPackages = pkgs.linuxPackages_latest;

  boot.loader.systemd-boot.enable = true;
  # The boot partition is 1 GB, a generation is about 132 MB, and a rebuild
  # writes the new one before removing the oldest
  boot.loader.systemd-boot.configurationLimit = 5;
  boot.loader.efi.canTouchEfiVariables = true;
  # Hold Space at boot for the menu
  boot.loader.timeout = 0;

  # Zram is the only swap device (no disk swapfile):
  # https://wiki.archlinux.org/title/Zram#Optimizing_swap_on_zram
  zramSwap.enable = true;
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.page-cluster" = 0;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
  };

  boot.tmp.useTmpfs = true;
  # Builds go to /var/tmp, so they do not fill the RAM-backed /tmp
  systemd.services.nix-daemon.environment.TMPDIR = "/var/tmp";
  services.fstrim.enable = true;
}
