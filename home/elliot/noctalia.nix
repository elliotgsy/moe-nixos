{ config, inputs, pkgs, lib, ... }:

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

  # The Abyss colours, see palette.nix
  palette = (import ./palette.nix).dark;

  # "#f29bcf" -> "38;2;242;155;207", the escape code for that colour as
  # text, for the programs that take a terminal colour rather than a hex
  ansi = colour:
    let
      hex = lib.removePrefix "#" colour;
      channel = at: toString (lib.fromHexString (builtins.substring at 2 hex));
    in
    "38;2;${channel 0};${channel 2};${channel 4}";

  # The plugins in local/noctalia-plugins, plus the ones picked from the
  # community repository at the revision in flake.lock. Update those with
  # `nix flake update noctalia-community-plugins`.
  #
  # Grabit gets a launcher entry of its own on the way in: the plugin has a
  # bar widget and a menu but nothing in the launcher, and only an entry
  # inside the plugin can reach its state channels.
  plugins = pkgs.runCommand "noctalia-plugins" { } ''
    mkdir $out
    cp -r ${../../local/noctalia-plugins}/. $out/
    cp -r ${inputs.noctalia-community-plugins}/mullvad $out/
    cp -r ${inputs.noctalia-community-plugins}/grabit $out/
    chmod -R u+w $out/grabit
    cp ${../../local/noctalia-patches/grabit/launcher.luau} $out/grabit/launcher.luau
    cat ${../../local/noctalia-patches/grabit/launcher.toml} >> $out/grabit/plugin.toml
    # Left click opens the menu, right click captures: the plugin has them
    # the other way round. The widget also opens the menu itself instead of
    # asking the service to, or the menu cannot open above the widget.
    patch -d $out/grabit -p1 < ${../../local/noctalia-patches/grabit/widget-clicks.patch}
  '';
in
{
  imports = [
    inputs.umbriel.homeModules.default
    inputs.noctalia.homeModules.default
    inputs.luciole.homeModules.default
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
        # Click to focus, hovering a window leaves focus where it is
        focus.follows_mouse = "off";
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
        # A maximized window fills the screen right up to the bar: no gap
        # around it and no border. Applies to the title bar button and a
        # double click on the title bar; Mod+M is bound to the same below.
        # https://docs.noctalia.dev/umbriel/window-states/#maximize-and-fullscreen
        client_maximize = "edges";
      };

      appearance = {
        prefer_no_csd = true;
        # Something to drag and a maximize button, without holding Mod
        title_bar.mode = "on";
        title_bar.title_align = "center";
        border_width = 2;
        corner_radius = 12;
        # Only windows and layers with a blur rule get it, see below. Tuned
        # for glass: wide and soft, a little darker so text stays readable,
        # more saturated so the wallpaper's colours survive the blur.
        # https://docs.noctalia.dev/umbriel/appearance/#blur
        blur = {
          enabled = true;
          passes = 3;
          radius = 7;
          noise = 0.03;
          brightness = 0.85;
          contrast = 0.95;
          saturation = 1.3;
        };
        # Wide, dark and cast straight down, so it is obvious which of two
        # overlapping windows is on top. The colour is set in `colors` below.
        shadow = {
          softness = 70;
          offset_x = 0;
          offset_y = 18;
        };
      };

      # Nearly opaque black for window shadows; the default is half that.
      # The other colours come from the include below.
      colors.shadow = "#000000F2";

      # Quick and springy. A spring is damping,stiffness: damping 1 lands
      # without overshoot and more stiffness settles sooner, so these are
      # the default springs made roughly twice as stiff. Everything timed
      # by a duration instead takes 150 ms rather than 250.
      # https://docs.noctalia.dev/umbriel/animation/
      animation = {
        duration_ms = 150;
        windows_in.curve = "spring:1,1800";
        windows_out.curve = "spring:1,2800";
        windows_move.curve = "spring:1,1600";
        windows_resize.curve = "spring:1,1800";
      };

      # Border, title bar and overview colours, written by Noctalia's Umbriel
      # template from the palette. This file is read-only, so the include
      # the template would add itself is declared here.
      # https://docs.noctalia.dev/noctalia/templates/official/umbriel/
      include.optional.files = [ "~/.config/umbriel/noctalia.toml" ];

      # Blur behind Noctalia's own surfaces, which are drawn translucent
      # (see programs.noctalia below). The bar only ever covers wallpaper,
      # so it uses the cheap cached blur; panels and toasts open over
      # windows and blur what is really behind them.
      # https://docs.noctalia.dev/umbriel/layer-rules/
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
        "Mod+M" = once "window-toggle-maximize-to-edges";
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

        # Grabit: a region to the clipboard, or the whole monitor. More
        # modes on the bar widget and under /shot in the launcher.
        "Print" = once "spawn noctalia msg plugin snowballons/grabit:service all capture copy";
        "Mod+Print" = once "spawn noctalia msg plugin snowballons/grabit:service all capture fullscreen";
        # Noctalia's own region screenshot, should Grabit ever misbehave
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
        # Frosted glass behind the apps that draw a translucent background
        # themselves: kitty, Discord (see discord.nix) and everything from
        # Noctalia (its Settings window, Luciole, the share picker). Windows
        # overlap in the stacking layout, so blur what is really behind them
        # instead of the cached wallpaper blur.
        # https://docs.noctalia.dev/umbriel/window-rules-appearance/
        {
          match.app_id = "^(kitty|vesktop|dev\\.noctalia\\..*)$";
          blur = true;
          blur_optimized = false;
        }
      ];
    };
  };

  programs.kitty = {
    enable = true;
    # Text stays fully opaque, only the background lets the blur through
    settings.background_opacity = 0.78;
    # Colours from Noctalia's kitty template, enabled below.
    # Its hook leaves this read-only file alone if the include is already here.
    extraConfig = "include themes/noctalia.conf";
  };

  # System summary at the top of each new kitty window or tab, in the theme's
  # colours: the six arms of the NixOS logo alternate orchid, lilac and amber,
  # labels are amber and the title is orchid.
  # https://github.com/fastfetch-cli/fastfetch/wiki/Configuration
  programs.fastfetch = {
    enable = true;
    settings = {
      logo = {
        source = "nixos";
        color = {
          "1" = ansi palette.primary;
          "2" = ansi palette.tertiary;
          "3" = ansi palette.secondary;
          "4" = ansi palette.primary;
          "5" = ansi palette.tertiary;
          "6" = ansi palette.secondary;
        };
        padding = {
          top = 1;
          right = 3;
        };
      };
      display = {
        separator = "  ";
        color = {
          keys = ansi palette.secondary;
          title = ansi palette.primary;
          output = ansi palette.on_surface;
          separator = ansi palette.outline_variant;
        };
      };
      modules = [
        "title"
        "separator"
        "os"
        "kernel"
        "uptime"
        "packages"
        "shell"
        "wm"
        "terminal"
        "cpu"
        "gpu"
        "memory"
        "disk"
        "break"
        {
          type = "colors";
          symbol = "circle";
        }
      ];
    };
  };

  programs.bash = {
    enable = true;
    initExtra = ''
      # Prompt: the folder in orchid, then an amber mark. These are the
      # terminal's own magenta and yellow, so the prompt follows the palette
      # in kitty and on the console alike.
      PS1='\n\[\e[1;35m\]\w \[\e[0;33m\]\$\[\e[0m\] '

      # fastfetch once per kitty window or tab. The marker keeps it to the
      # first shell there, so a nested bash stays quiet.
      if [[ -n ''${KITTY_WINDOW_ID-} && ''${FASTFETCH_SHOWN-} != "$KITTY_PID:$KITTY_WINDOW_ID" ]]; then
        export FASTFETCH_SHOWN="$KITTY_PID:$KITTY_WINDOW_ID"
        fastfetch
      fi
    '';
  };

  # ls: folders in lilac and links in amber instead of the stock blue and cyan
  programs.dircolors = {
    enable = true;
    settings = {
      DIR = "01;${ansi palette.tertiary}";
      LINK = ansi palette.secondary;
    };
  };

  # Written to ~/.config/luciole/config.toml. Changes made in its Settings
  # window go to ~/.config/luciole/settings.toml and take precedence.
  # https://docs.noctalia.dev/luciole/configuration/
  programs.luciole = {
    enable = true;
    # Provided by the NixOS module
    package = null;
    # Menus and dialogs stay opaque
    settings.browser = {
      background_opacity = 0.78;
      # No fade-ins, smooth scrolling or sliding drawer
      reduce_animations = true;
      # Newest first, without the preview pane
      sort_by = "modified";
      sort_descending = true;
      show_preview = false;
    };
  };

  # Grabit reads this after its own config.toml, which its settings panel
  # writes, so these win. No upload service is configured and none is wanted:
  # a plain capture always goes to the clipboard, never to an uploader.
  # https://heliopolis.live/creations/grabit/src/branch/main/OPTIONS.md
  xdg.configFile."grabit/config.d/90-local-only.toml".text = ''
    default_action = "copy"
  '';

  # The wallpapers, linked to ~/.local/share/wallpapers so their path stays
  # the same across rebuilds. Noctalia saves the wallpaper it is showing by
  # path, and a store path changes whenever an image is added.
  xdg.dataFile."wallpapers" = {
    source = ./wallpapers;
    recursive = true;
  };

  # The palette Noctalia is told to use below
  xdg.configFile."noctalia/palettes/Abyss.json".text = builtins.toJSON (import ./palette.nix);

  # Declarative base in ~/.config/noctalia/config.toml, validated at build time.
  # Changes made in the Settings window go to ~/.local/state/noctalia/settings.toml
  # and take precedence over this.
  # https://docs.noctalia.dev/noctalia/configuration/
  programs.noctalia = {
    enable = true;

    settings = {
      # Colours: the Abyss palette in palette.nix, taken from the default
      # wallpaper. The templates write the same palette into each app's own
      # theme file whenever it changes, so everything matches the shell.
      # https://docs.noctalia.dev/noctalia/theming/
      theme = {
        mode = "dark";
        source = "custom";
        custom_palette = "Abyss";
        templates = {
          enable_builtin_templates = true;
          # Umbriel borders and title bars, kitty, Luciole, GTK apps
          builtin_ids = [ "umbriel" "kitty" "luciole" "gtk3" "gtk4" ];
          # Firefox, through the Pywalfox extension installed in firefox.nix.
          # Vesktop: written to ~/.config/vesktop/themes and switched on by
          # discord.nix, which adds a theme of its own on top
          enable_community_templates = true;
          community_ids = [ "pywalfox" "discord" ];
        };
      };

      # Glass: panels, the bar, toasts and the Settings window let what is
      # behind them show through, blurred by the Umbriel rules above.
      shell.corner_radius_scale = 1.25;
      shell.settings_window_translucent = true;
      shell.panel.transparency_mode = "glass";
      notification.background_opacity = 0.8;
      # Toasts stack up from the bottom right, above the bar's status icons
      # https://docs.noctalia.dev/noctalia/services/notifications/
      notification.position = "bottom_right";
      # As close to the side of the screen as to the bar; the default is 20
      notification.offset_x = 8;
      osd.background_opacity = 0.8;

      # No shell animations: panels and menus appear at once
      shell.animation.enabled = false;
      # A narrow launcher that opens on everything rather than apps only
      shell.launcher = {
        compact = true;
        default_view = "all";
        width = 700;
      };

      # Authentication prompts, no separate agent is running
      shell.polkit_agent = true;

      # Panels opened from the bar appear above the widget that was clicked
      # instead of in the middle of the bar. Opened any other way they keep
      # their usual place.
      # https://docs.noctalia.dev/noctalia/configuration/panels/#placement
      shell.panel = {
        open_near_click_control_center = true;
        open_near_click_wallpaper = true;
        open_near_click_session = true;
      };
      # The same for plugin panels. A position other than auto would pin them.
      plugin_settings = {
        "3dprogramin/mullvad" = {
          panel_position = "auto";
          panel_open_near_click = true;
        };
        "elliotgsy/onepassword" = {
          vault_position = "auto";
          vault_open_near_click = true;
          unlock_position = "auto";
          unlock_open_near_click = true;
        };
        "snowballons/grabit" = {
          menu_position = "auto";
          menu_open_near_click = true;
          # Recordings stay on disk; they start with --no-upload
          record_upload = false;
        };
      };

      # Every image in home/elliot/wallpapers shows in the wallpaper picker;
      # add a file there and rebuild. The first is what a fresh session
      # starts with. A wallpaper chosen in the picker is saved to
      # settings.toml and wins over this default from then on.
      # https://docs.noctalia.dev/noctalia/desktop/wallpaper/
      wallpaper = {
        directory = "${config.xdg.dataHome}/wallpapers";
        default.path = "${config.xdg.dataHome}/wallpapers/wallpaper0.png";
      };

      # One bar along the bottom edge, laid out like a Windows taskbar: the
      # launcher and the running windows on the left, status and the clock on
      # the right, after the tray icons of apps that keep running when closed
      # (Vesktop). The control centre, session and wallpaper buttons are left
      # out. Mod+S still opens the control centre.
      # https://docs.noctalia.dev/noctalia/bar/
      bar.default = {
        position = "bottom";
        # See-through, with the blurred wallpaper behind
        background_opacity = 0.6;
        thickness = 40;
        # Edge to edge with square corners instead of a floating pill
        margin_ends = 0;
        radius = 0;
        start = [
          "launcher"
          "workspaces"
          "taskbar"
        ];
        center = [ ];
        end = [
          "tray"
          "mullvad"
          "network"
          "bluetooth"
          "onepassword"
          "grabit"
          "volume"
          "notifications"
          "clock-gap"
          "clock"
        ];
      };
      widget = {
        # Last on the right, 12-hour with am/pm, set apart by a gap. Hovering
        # shows the date.
        # https://docs.noctalia.dev/noctalia/bar/widgets/clock/
        clock = {
          format = "{:%-I:%M %p}";
          tooltip_format = "{:%A, %-d %B %Y}";
          font_scale = 1.1;
        };
        clock-gap = {
          type = "spacer";
          length = 14;
        };
        # One tile per window with its title; the focused one is underlined.
        # Click focuses or minimises, middle click closes, right click pins.
        # https://docs.noctalia.dev/noctalia/bar/widgets/taskbar/
        taskbar = {
          show_window_title = true;
          window_title_max_width = 160;
          item_spacing = 6;
        };
        mullvad.type = "3dprogramin/mullvad:status";
        onepassword.type = "elliotgsy/onepassword:status";
        # Click: the menu of every mode. Right click: region to the clipboard.
        # Middle click: the last region again. Scroll: whole screen or one
        # window.
        grabit.type = "snowballons/grabit:widget";
      };

      # Plugins enabled here are read from a path source built at the top of
      # this file: Noctalia only fetches a plugin from a git source when it
      # is enabled in Settings, so one enabled in this file would never load.
      # Listing sources replaces the defaults, so the two built-in ones are
      # repeated; they keep the plugin store in Settings working.
      # https://docs.noctalia.dev/noctalia/getting-started/nixos/#plugins
      plugins = {
        enabled = [
          "3dprogramin/mullvad"
          "elliotgsy/onepassword"
          "snowballons/grabit"
        ];
        source = [
          {
            name = "official";
            kind = "git";
            location = "https://github.com/noctalia-dev/official-plugins";
            enabled = true;
          }
          {
            name = "community";
            kind = "git";
            location = "https://github.com/noctalia-dev/community-plugins";
            enabled = true;
          }
          {
            # Read-only in the Nix store, rebuild to pick up edits or updates
            name = "nixos";
            kind = "path";
            location = "${plugins}";
            enabled = true;
          }
        ];
      };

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
