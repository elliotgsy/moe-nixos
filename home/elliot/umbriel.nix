{ inputs, osConfig, ... }:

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

  theme = import ../../theme;
  palette = theme.palette.dark;

  # Set by the host, see modules/monitors.nix
  inherit (osConfig) monitors;
in
{
  imports = [ inputs.umbriel.homeModules.default ];

  # A config file replaces the packaged one, so everything needed is listed.
  programs.umbriel = {
    enable = true;
    package = null;

    settings = {
      general.autostart = [ "noctalia" ];
      general.show_cheatsheet = false;
      # X11 apps (Steam, games) see real pixels and draw sharp instead of being
      # stretched; those that listen draw their UI at the largest scale, 1.6.
      # Needs a new login.
      general.xwayland_native_resolution = true;

      output = builtins.listToAttrs (map
        (m: {
          inherit (m) name;
          value = {
            mode = "${toString m.width}x${toString m.height}@${toString m.refresh}";
            inherit (m) scale;
          };
        })
        monitors);

      input = {
        keyboard = {
          layout = "gb";
          # The key beside Space is Super (Mod), the middle one Alt
          options = "altwin:swap_lalt_lwin";
        };
        # No pointer acceleration: the pointer moves 1:1 with the mouse
        mouse.accel_profile = "flat";
        focus.follows_mouse = "off";
        # Home Manager's cursor variables don't reach a greetd session
        cursor = {
          theme = "Adwaita";
          size = 24;
        };
      };

      layout = {
        mode = "stacking";
        gap = 8;
        client_maximize = "edges";
      };

      appearance = {
        prefer_no_csd = true;
        title_bar.mode = "on";
        title_bar.title_align = "center";
        border_width = 2;
        corner_radius = builtins.floor (12 * theme.cornerRadiusScale + 0.5);
        blur = {
          enabled = true;
          passes = 3;
          radius = 7;
          noise = 0.03;
          brightness = 0.85;
          contrast = 0.95;
          saturation = 1.3;
        };
        shadow = {
          softness = 70;
          offset_x = 0;
          offset_y = 18;
        };
      };

      colors.shadow = "${palette.shadow}F2";

      # Springs are damping,stiffness: the defaults made about twice as stiff
      animation = {
        duration_ms = 150;
        windows_in.curve = "spring:1,1800";
        windows_out.curve = "spring:1,2800";
        windows_move.curve = "spring:1,1600";
        windows_resize.curve = "spring:1,1800";
      };

      # Colours from Noctalia's Umbriel template. This file is read-only, so the
      # include the template would add is declared here.
      include.optional.files = [ "~/.config/umbriel/noctalia.toml" ];

      # The bar only covers wallpaper, so it uses the cheap cached blur; panels
      # open over windows and blur what is really behind them
      layer_rule = [
        {
          match.namespace = "^noctalia-bar-";
          blur = true;
          blur_ignore_alpha = 0.3;
          blur_popups = true;
        }
        {
          match.namespace = "^noctalia-(panel|attached-panel|notification|osd|dock|window-switcher|plugin:.*)$";
          blur = true;
          blur_ignore_alpha = 0.3;
          blur_optimized = false;
          blur_popups = true;
        }
      ];

      keybinds = {
        # A tap alone; held with another key it is a normal Alt chord
        "Alt" = "spawn noctalia msg panel-toggle launcher";
        "Mod+Return" = once "spawn kitty";
        "Mod+D" = "spawn noctalia msg panel-toggle launcher";
        "Mod+E" = once "spawn luciole";
        "Mod+S" = "spawn noctalia msg panel-toggle control-center";
        "Mod+Comma" = "spawn noctalia msg settings-toggle";
        "Mod+L" = once "spawn noctalia msg session lock";
        "Mod+Shift+Q" = "session-quit";

        "Mod+Q" = once "window-close";
        "Mod+F" = once "window-toggle-fullscreen";
        "Mod+M" = once "window-toggle-maximize-to-edges";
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

        "Print" = once "spawn noctalia msg plugin snowballons/grabit:service all capture copy";
        "Mod+Print" = once "spawn noctalia msg plugin snowballons/grabit:service all capture fullscreen";
        "Shift+Print" = once "spawn noctalia msg screenshot-region";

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
        # A default size; later rules override it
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
        # Apps that draw a translucent background. Windows overlap here, so blur
        # what is really behind them, not the cached wallpaper.
        {
          match.app_id = "^(kitty|vesktop|dev\\.noctalia\\..*)$";
          blur = true;
          blur_optimized = false;
        }
      ];
    };
  };
}
