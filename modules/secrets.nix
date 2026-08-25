{ config, ... }:

{
  sops = {
    defaultSopsFile = ../secrets/secrets.yaml;
    age.keyFile = "/var/lib/sops-nix/key.txt";
    secrets."elliot-password".neededForUsers = true;
  };

  users.mutableUsers = false;
  users.users.elliot.hashedPasswordFile = config.sops.secrets."elliot-password".path;
}
