{ lib, ... }:

{
  # https://wiki.nixos.org/wiki/Secure_Boot
  boot.loader.systemd-boot.enable = lib.mkForce false;

  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
  };
}
