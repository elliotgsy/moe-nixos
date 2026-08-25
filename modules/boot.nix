{ pkgs, ... }:

{
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.initrd.systemd.enable = true;

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  zramSwap.enable = true;
  # https://docs.kernel.org/admin-guide/blockdev/zram.html
  boot.kernel.sysctl."vm.swappiness" = 180;

  boot.tmp.useTmpfs = true;
  services.fstrim.enable = true;
}
