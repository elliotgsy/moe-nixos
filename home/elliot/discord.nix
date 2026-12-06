{ config, lib, pkgs, ... }:

let
  palette = (import ../../theme).palette.dark;
in
{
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
  home.activation.vesktopNativeTitleBar = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    vesktop="${config.xdg.configHome}/vesktop"
    run mkdir -p "$vesktop"
    host="$vesktop/settings.json"
    if [ ! -e "$host" ]; then
      run sh -c 'echo "{}" > "$1"' sh "$host"
    fi
    if [ -e "$host" ]; then
      wanted=$(${lib.getExe pkgs.jq} --indent 4 '.nativeTitleBar = true' "$host")
      if [ "$wanted" != "$(cat "$host")" ]; then
        run sh -c 'printf "%s\n" "$1" > "$2"' sh "$wanted" "$host"
      fi
    fi
  '';
}
