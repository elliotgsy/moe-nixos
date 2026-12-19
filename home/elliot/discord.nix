{ config, lib, pkgs, ... }:

let
  palette = (import ../../theme).palette.dark;
in
{
  imports = [ ./json-settings.nix ];

  programs.vesktop.enable = true;

  # Replaces the package's own entry, hence the same file name
  xdg.desktopEntries.vesktop = {
    name = "Discord";
    genericName = "Internet Messenger";
    comment = "Voice, video and text chat";
    exec = "vesktop %U";
    icon = "${./icons/discord.svg}";
    categories = [ "Network" "InstantMessaging" "Chat" ];
    mimeType = [ "x-scheme-handler/discord" ];
    settings = {
      Keywords = "discord;vesktop;vencord;chat;";
      StartupWMClass = "Vesktop";
    };
  };

  # Not Vesktop's own switch: its entry names store paths and goes stale
  xdg.autostart.entries = [
    "${pkgs.writeTextDir "vesktop.desktop" ''
      [Desktop Entry]
      Type=Application
      Name=Discord
      Exec=${lib.getExe config.programs.vesktop.package}
      Icon=${./icons/discord.svg}
      StartupNotify=false
      Terminal=false
    ''}/vesktop.desktop"
  ];

  # Vesktop's replacement tray images: PNGs without an extension, the second
  # shown while there are unread messages
  xdg.configFile."vesktop/userAssets".source = pkgs.runCommand "vesktop-tray-icons"
    { nativeBuildInputs = [ pkgs.resvg pkgs.imagemagick ]; } ''
    mkdir $out
    resvg --width 128 --height 128 ${./icons/discord.svg} logo.png
    cp logo.png $out/tray
    magick logo.png -fill '${palette.error}' -draw 'circle 102,102 102,80' png:$out/trayUnread
  '';

  # Vesktop's own settings file: "Use native titlebar". Vesktop writes the file
  # back from memory: quit Discord before a rebuild that changes it.
  jsonSettings."${config.xdg.configHome}/vesktop/settings.json" = {
    indent = 4;
    settings.nativeTitleBar = true;
  };
}
