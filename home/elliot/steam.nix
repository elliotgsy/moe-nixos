{ pkgs, ... }:

{
  # Not Steam's own autostart switch: the autostart folder is read-only
  xdg.autostart.entries = [
    "${pkgs.writeTextDir "steam.desktop" ''
      [Desktop Entry]
      Type=Application
      Name=Steam
      Exec=steam -silent
      Icon=steam
      StartupNotify=false
      Terminal=false
    ''}/steam.desktop"
  ];

  # The file "Client Beta Participation" writes. Remove for the stable client.
  home.file.".local/share/Steam/package/beta" = {
    text = "publicbeta";
    force = true;
  };
}
