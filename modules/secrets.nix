{ ... }:

{
  sops = {
    defaultSopsFile = ../secrets/secrets.yaml;
    age.keyFile = "/var/lib/sops-nix/key.txt";
  };

  # Passwords come from the secrets file, see the user in the host config
  users.mutableUsers = false;
}
