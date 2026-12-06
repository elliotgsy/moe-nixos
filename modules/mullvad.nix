{ config, lib, ... }:

let
  mullvad = "${config.services.mullvad-vpn.package}/bin/mullvad";

  # Each line is the arguments of one `mullvad` command
  settings = [
    "auto-connect set on"
    # With the LAN blocked, Steam Remote Play's broadcasts fail and the client
    # corrupts its heap and hangs at startup; WiVRn streaming needs it as well
    "lan set allow"
  ];
in
{
  services.mullvad-vpn = {
    enable = true;
    gui.enable = true;
  };

  # Mullvad keeps its settings in its own state and the module has no options
  # for them, so this applies them through the CLI whenever the daemon starts.
  # Settings not listed here stay as the app last left them.
  systemd.services.mullvad-settings = {
    description = "Apply the declared Mullvad settings";
    wantedBy = [ "mullvad-daemon.service" ];
    after = [ "mullvad-daemon.service" ];
    partOf = [ "mullvad-daemon.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = map (args: "${mullvad} ${args}") settings;
      # The daemon's socket is not up the moment its unit starts
      Restart = "on-failure";
      RestartSec = 2;
    };
  };
}
