{ config, lib, pkgs, ... }:

let
  palette = (import ../../theme).palette.dark;

  localTheme = "abyss.theme.css";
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

  # A second theme, because Noctalia rewrites its own file
  xdg.configFile."vesktop/themes/${localTheme}".text = ''
    /**
     * @name Abyss
     * @description Glass, on top of Noctalia Midnight
     * @author elliotgsy
     * @version 1.0.0
     */

    /* Glass: the window is transparent and Umbriel blurs behind it. Gaps
       between panels are 60% opaque, the panels on top 80% in all. */
    html:root {
      --bg-3: ${palette.surface_container}99;
      --bg-4: ${palette.surface}80;
    }
    /* Menus and tooltips open over text, so nearly opaque */
    html body {
      --transparency-tweaks: on;
      --panel-blur: on;
      --bg-floating: ${palette.surface_container}f2;
    }
  '';

  # Noctalia only themes clients whose config folder exists, so it is made and
  # seeded here. The two settings the glass needs are then set on every
  # rebuild. Vesktop writes the file back from memory: quit Discord before a
  # rebuild that changes either.
  home.activation.vesktopNoctaliaTheme = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    vesktop="${config.xdg.configHome}/vesktop"
    settings="$vesktop/settings/settings.json"
    run mkdir -p "$vesktop/themes" "$vesktop/settings"
    if [ ! -e "$settings" ]; then
      run install -m 644 ${pkgs.writeText "vesktop-settings.json" (builtins.toJSON {
        enabledThemes = [ "noctalia.theme.css" ];
      })} "$settings"
    fi
    if [ -e "$settings" ]; then
      wanted=$(${lib.getExe pkgs.jq} --arg theme ${localTheme} '
        .transparent = true
        | .enabledThemes = ((.enabledThemes // []) | if index($theme) then . else . + [$theme] end)
      ' "$settings")
      if [ "$wanted" != "$(cat "$settings")" ]; then
        run sh -c 'printf "%s\n" "$1" > "$2"' sh "$wanted" "$settings"
      fi
    fi

    # Vesktop's own settings file: "Use native titlebar". Same caveat as above.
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
