{ inputs, ... }:

let
  # Mod+1..9 and Mod+0 for workspaces 1-10, with Shift to send the window there
  workspaces = builtins.listToAttrs (builtins.concatLists (builtins.genList
    (i:
      let
        ws = toString (i + 1);
        key = if i == 9 then "0" else ws;
      in
      [
        { name = "Mod+${key}"; value = "workspace-switch ${ws}"; }
        { name = "Mod+Shift+${key}"; value = "window-move-to-workspace ${ws}"; }
      ])
    10));

  # Routed through the shell so its OSDs show, and safe on the lock screen
  locked = action: { inherit action; allow_when_locked = true; };
  once = action: { inherit action; repeat = false; };
in
{
  imports = [
    inputs.umbriel.homeModules.default
    inputs.noctalia.homeModules.default
  ];

  # Written to ~/.config/umbriel/config.toml, applied on save.
  # A config file replaces the packaged one, so everything needed is listed.
  # Reference: https://github.com/noctalia-dev/umbriel/blob/main/examples/config.toml
  programs.umbriel = {
    enable = true;
    # Provided by the NixOS module
    package = null;

    settings = {
      general.autostart = [ "noctalia" ];

      # Names and modes come from `umbriel outputs`
      # https://docs.noctalia.dev/umbriel/outputs/
      # The scales give both the same physical UI size: the 4K panel is
      # 1.28x denser than the 1440p one (139 vs 109 PPI), as is 1.6 / 1.25.
      output = {
        # Left: Dell G2724D, 27" 1440p
        "DP-1" = {
          mode = "2560x1440@165";
          scale = 1.25;
        };
        # Right: Samsung Odyssey G7, 32" 4K. Its preferred mode is 60 Hz
        "DP-2" = {
          mode = "3840x2160@165";
          scale = 1.6;
        };
      };

      input = {
        keyboard = {
          layout = "gb";
          # Bottom row is Ctrl, Win, Alt, Space. Swapped so the key beside
          # Space is Super (Mod) and the middle one is Alt.
          options = "altwin:swap_lalt_lwin";
        };
        focus.follows_mouse = "sloppy";
        # Home Manager's cursor variables don't reach a greetd session
        cursor = {
          theme = "Adwaita";
          size = 24;
        };
      };

      # Windows float at their own size and overlap, like a traditional desktop.
      # Dragging one to an edge or corner snaps it to that half or quarter.
      # https://docs.noctalia.dev/umbriel/layout-stacking/
      layout = {
        mode = "stacking";
        gap = 8;
      };

      appearance = {
        prefer_no_csd = true;
        # Something to drag and a maximize button, without holding Mod
        title_bar.mode = "on";
        border_width = 2;
        corner_radius = 6;
        blur.enabled = false;
      };

      # Mod is Super, the key beside Space. Mod+drag moves a window,
      # Mod+right-drag resizes it.
      # https://docs.noctalia.dev/umbriel/actions/
      keybinds = {
        # Tapping the middle key alone opens the launcher. Holding it with
        # another key is still a normal Alt chord.
        "Alt" = "spawn noctalia msg panel-toggle launcher";
        "Mod+Return" = once "spawn kitty";
        "Mod+D" = "spawn noctalia msg panel-toggle launcher";
        "Mod+E" = once "spawn luciole";
        "Mod+S" = "spawn noctalia msg panel-toggle control-center";
        "Mod+Comma" = "spawn noctalia msg settings-toggle";
        "Mod+L" = once "spawn noctalia msg session lock";
        # Asks for confirmation
        "Mod+Shift+Q" = "session-quit";

        "Mod+Q" = once "window-close";
        "Mod+F" = once "window-toggle-fullscreen";
        "Mod+M" = once "window-toggle-maximize";
        # Undo a snap to a half or quarter
        "Mod+V" = once "window-clear-region";
        "Mod+C" = once "window-center";
        "Mod+O" = once "overview-toggle";
        "Alt+Tab" = "spawn noctalia msg window-switcher hold";
        "Alt+Shift+Tab" = "spawn noctalia msg window-switcher hold reverse";

        "Mod+Left" = "window-focus-left";
        "Mod+Right" = "window-focus-right";
        "Mod+Up" = "window-focus-up";
        "Mod+Down" = "window-focus-down";
        "Mod+Shift+Left" = "window-move-left";
        "Mod+Shift+Right" = "window-move-right";
        "Mod+Shift+Up" = "window-move-up";
        "Mod+Shift+Down" = "window-move-down";

        "Print" = once "spawn noctalia msg screenshot-region";
        "Mod+Print" = once "spawn noctalia msg screenshot-fullscreen";

        "XF86AudioRaiseVolume" = locked "spawn noctalia msg volume-up";
        "XF86AudioLowerVolume" = locked "spawn noctalia msg volume-down";
        "XF86AudioMute" = locked "spawn noctalia msg volume-mute";
        "XF86AudioPlay" = locked "spawn noctalia msg media toggle";
        "XF86AudioNext" = locked "spawn noctalia msg media next";
        "XF86AudioPrev" = locked "spawn noctalia msg media previous";
        "XF86MonBrightnessUp" = locked "spawn noctalia msg brightness-up";
        "XF86MonBrightnessDown" = locked "spawn noctalia msg brightness-down";
      } // workspaces;

      window_rule = [
        # Open centred with a wide margin rather than at the size the app asks
        # for. Later rules override this one.
        {
          match.is_dialog = false;
          default_floating_size = { width = 0.6; height = 0.7; };
        }
        {
          match.app_id = "^dev.noctalia.Noctalia$";
          default_floating = true;
          default_floating_size_px = { width = 1020; height = 900; };
        }
        {
          match.app_id = "^dev.noctalia.UmbrielSharePicker$";
          default_floating = true;
          default_floating_size_px = { width = 800; height = 600; };
        }
        {
          match.title = "^(Picture-in-Picture|Picture in picture)$";
          default_floating = true;
        }
      ];
    };
  };

  # Declarative base in ~/.config/noctalia/config.toml, validated at build time.
  # Changes made in the Settings window go to ~/.local/state/noctalia/settings.toml
  # and take precedence over this.
  # https://docs.noctalia.dev/noctalia/configuration/
  programs.noctalia = {
    enable = true;

    settings = {
      theme.mode = "dark";

      # Authentication prompts, no separate agent is running
      shell.polkit_agent = true;

      wallpaper.default.path = "${./wallpaper.jpg}";

      # The lock screen also locks before suspend by default
      # https://docs.noctalia.dev/noctalia/services/idle/
      idle.behavior = {
        lock = {
          action = "lock";
          timeout = 900;
          enabled = true;
        };
        screen-off = {
          action = "screen_off";
          timeout = 1200;
          enabled = true;
        };
      };
    };
  };
}
