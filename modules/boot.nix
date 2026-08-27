{ pkgs, ... }:

{
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.initrd.systemd.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  # Swap is compressed RAM: cheap to page, no readahead, reclaim early
  # https://wiki.archlinux.org/title/Zram#Optimizing_swap_on_zram
  zramSwap.enable = true;
  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.page-cluster" = 0;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
  };

  # Store /tmp in RAM speeding up temp file access, but /tmp is not persistent across reboots
  boot.tmp.useTmpfs = true;
  # Store nixos builds in /var/tmp, not /tmp, to avoid filling up RAM
  systemd.services.nix-daemon.environment.TMPDIR = "/var/tmp";
  # Discards unused blocks on SSD
  services.fstrim.enable = true;
}
