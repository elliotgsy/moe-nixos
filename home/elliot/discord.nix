{ config, lib, pkgs, ... }:

let
  # The Abyss colours, see palette.nix
  palette = (import ./palette.nix).dark;

  # Loaded after Noctalia's theme, and written with more specific selectors
  # than Midnight's, so these win
  localTheme = "abyss.theme.css";
in
{
  # Discord, through Vencord's own client: screen sharing with audio works
  # on Wayland. Settings are left to the app, so its own Settings window
  # can change them, apart from the two that activation sets below. Colours
  # come from Noctalia's discord template, see noctalia.nix
  programs.vesktop.enable = true;

  # It is Discord, so the launcher and the taskbar call it that, with a plain
  # white logo. Same file name as the package's own entry, which this
  # replaces; the window's app id is still vesktop, so the two stay matched.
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

  # Started with the session, and so in the tray from login. Declared here
  # rather than with the switch in Vesktop's settings, which writes an entry
  # naming the store paths of that day's build and goes stale on an update.
  # The folder is a read-only link into the store, so no app can add itself:
  # anything that should start with the session is listed here.
  xdg.autostart = {
    enable = true;
    readOnly = true;
    entries = [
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
  };

  # What Noctalia's Midnight theme leaves out. It is a second theme rather
  # than an edit of the first because Noctalia rewrites its own file.
  # https://github.com/refact0r/midnight-discord
  xdg.configFile."vesktop/themes/${localTheme}".text = ''
    /**
     * @name Abyss
     * @description Glass and Umbriel's window buttons, on top of Noctalia Midnight
     * @author elliotgsy
     * @version 1.0.0
     */

    /* Glass. The window itself is transparent (Vencord's "transparent"
       setting) and Umbriel blurs what is behind it, so the two background
       layers only need to let some of that through: the gaps between panels
       60% opaque, the panels on top of them 80% in all. Text stays opaque. */
    html:root {
      --bg-3: ${palette.surface_container}99;
      --bg-4: ${palette.surface}80;
    }
    /* Menus, popouts and tooltips open over text, so they are nearly opaque
       and blur what is under them */
    html body {
      --transparency-tweaks: on;
      --panel-blur: on;
      --bg-floating: ${palette.surface_container}f2;
    }

    /* Window buttons like the ones Umbriel draws on every other title bar:
       amber, orchid and coral at the same size, with the glyph showing while
       the pointer is over one. Midnight hides the glyphs and uses its own
       status colours. */
    #app-mount [class*="winButton_"] {
      position: relative;
    }
    #app-mount [class*="winButton_"]::after {
      width: 18px;
      height: 18px;
      filter: none;
    }
    #app-mount [class*="winButton_"] > svg {
      display: block;
      position: absolute;
      inset: 0;
      margin: auto;
      width: 12px;
      height: 12px;
      z-index: 1;
      opacity: 0;
      pointer-events: none;
    }
    #app-mount [class*="winButton_"]:hover > svg {
      opacity: 1;
    }
    /* Minimize */
    #app-mount [class*="winButtonMinMax_"]:nth-child(1) {
      color: ${palette.on_secondary} !important;
    }
    #app-mount [class*="winButtonMinMax_"]:nth-child(1)::after {
      background-color: ${palette.secondary} !important;
    }
    /* Maximize */
    #app-mount [class*="winButtonMinMax_"]:nth-child(2) {
      color: ${palette.on_primary} !important;
    }
    #app-mount [class*="winButtonMinMax_"]:nth-child(2)::after {
      background-color: ${palette.primary} !important;
    }
    /* Close */
    #app-mount [class*="winButtonClose_"] {
      color: ${palette.on_error} !important;
    }
    #app-mount [class*="winButtonClose_"]::after {
      background-color: ${palette.error} !important;
    }
  '';

  # Themed from the first launch on a fresh install. Noctalia only writes
  # its Discord themes for clients whose config folder exists, and Vesktop
  # only creates that when first run, so the folder is made here and the
  # settings file is seeded with Noctalia's theme switched on.
  #
  # Two settings are then set on every rebuild, as the glass above needs
  # both: the transparent window and the local theme. Everything else in the
  # file is left alone. Vesktop reads it at launch and writes it back from
  # memory when a setting changes, so quit Discord from the tray before a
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
  '';
}
