{ config, ... }:

let
  cfg = config.services.sillytavern;
in
{
  # Web UI at http://127.0.0.1:8000, chats and characters in /var/lib/SillyTavern.
  # Launcher entry: home/elliot/sillytavern.nix
  services.sillytavern = {
    enable = true;
    port = 8000;
    # Localhost only: no other machine can reach it
    listenAddressIPv4 = "127.0.0.1";
    # The module's default names <package>/config.yaml, which 1.19 moved to
    # default/: the link dangles and the service exits. Linked read-only, so
    # change settings here, not from the UI
    configFile = "${cfg.package}/lib/node_modules/sillytavern/default/config.yaml";
  };
}
