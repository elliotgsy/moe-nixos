{ config, inputs, osConfig, pkgs, ... }:

let
  theme = import ../../theme;

  # Local plugins plus community ones pinned in flake.lock. Grabit gains a
  # launcher entry on the way in: only an entry inside the plugin can reach its
  # state channels.
  plugins = pkgs.runCommand "noctalia-plugins" { } ''
    mkdir $out
    cp -r ${../../plugins}/. $out/
    cp -r ${inputs.noctalia-community-plugins}/mullvad $out/
    cp -r ${inputs.noctalia-community-plugins}/grabit $out/
    cp -r ${inputs.noctalia-community-plugins}/claude-sessions $out/
    chmod -R u+w $out/grabit
    cp ${../../patches/grabit/plugin/launcher.luau} $out/grabit/launcher.luau
    cat ${../../patches/grabit/plugin/launcher.toml} >> $out/grabit/plugin.toml
    patch -d $out/grabit -p1 < ${../../patches/grabit/plugin/widget-clicks.patch}
  '';
in
{
  imports = [
    inputs.noctalia.homeModules.default
    inputs.luciole.homeModules.default
  ];

  # Its Settings window and view menu write settings.toml, which takes
  # precedence: scripts/drift.sh lists what that file changes from this
  programs.luciole = {
    enable = true;
    package = null;
    settings.browser = {
      background_opacity = 0.78;
      reduce_animations = true;
      view_mode = "list";
      sort_by = "modified";
      sort_descending = true;
      directories_first = true;
      show_hidden = true;
      hidden_last = true;
      show_sidebar = true;
      show_preview = true;
    };
  };

  # Read after the config.toml its settings panel writes, so this wins
  xdg.configFile."grabit/config.d/90-local-only.toml".text = ''
    default_action = "copy"
    also_save = false
    notifications = true
    save_state = true

    [log]
    enabled = true
  '';

  # A stable path: Noctalia saves the current wallpaper by path, and a store
  # path changes whenever an image is added
  xdg.dataFile."wallpapers" = {
    source = theme.wallpapers;
    recursive = true;
  };

  xdg.configFile."noctalia/palettes/Abyss.json".text = builtins.toJSON theme.palette;

  # The Settings window writes ~/.local/state/noctalia/settings.toml, which
  # takes precedence
  programs.noctalia = {
    enable = true;
    # The patched build from modules/desktop.nix
    package = osConfig.programs.noctalia.package;

    settings = {
      theme = {
        mode = "dark";
        source = "custom";
        custom_palette = "Abyss";
        templates = {
          enable_builtin_templates = true;
          builtin_ids = [ "umbriel" "kitty" "luciole" "gtk3" "gtk4" "qt" "kcolorscheme" ];
          enable_community_templates = true;
          community_ids = [ "pywalfox" ];
        };
      };

      shell.corner_radius_scale = theme.cornerRadiusScale;
      shell.settings_window_translucent = true;
      shell.panel.transparency_mode = "glass";
      notification.background_opacity = 0.8;
      notification.position = "bottom_right";
      notification.offset_x = 8;
      osd.background_opacity = 0.8;
      osd.kinds.lock_keys = false;

      shell.animation.enabled = false;
      shell.launcher = {
        compact = true;
        default_view = "all";
        width = 700;
      };

      shell.polkit_agent = true;

      shell.panel = {
        open_near_click_control_center = true;
        open_near_click_wallpaper = true;
        open_near_click_session = true;
      };
      # A position other than auto would pin them
      plugin_settings = {
        "3dprogramin/mullvad" = {
          panel_position = "auto";
          panel_open_near_click = true;
        };
        "elliotgsy/audio-mixer" = {
          mixer_position = "auto";
          mixer_open_near_click = true;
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
          record_upload = false;
        };
      };

      # A wallpaper chosen in the picker wins over this default
      wallpaper = {
        directory = "${config.xdg.dataHome}/wallpapers";
        default.path = "${config.xdg.dataHome}/wallpapers/${theme.wallpaper}";
      };

      bar.default = {
        position = "bottom";
        background_opacity = 0.6;
        thickness = 40;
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
          "claude-sessions"
          "onepassword"
          "grabit"
          "volume"
          "notifications"
          "clock-gap"
          "clock"
        ];
      };
      widget = {
        clock = {
          format = "{:%d/%m/%Y %-I:%M %p}";
          tooltip_format = "{:%A, %-d %B %Y}";
          font_scale = 1.1;
        };
        clock-gap = {
          type = "spacer";
          length = 14;
        };
        taskbar = {
          show_all_outputs = true;
          show_window_title = true;
          window_title_max_width = 160;
          # Room for the patched tab background, which reaches 9px before and 6px
          # after each tile
          item_spacing = 19;
        };
        mullvad.type = "3dprogramin/mullvad:status";
        onepassword.type = "elliotgsy/onepassword:status";
        grabit.type = "snowballons/grabit:widget";
        claude-sessions.type = "lfdominguez/claude-sessions:bar";
        # The built-in volume tile, opening the audio-mixer plugin instead of the
        # control center's Audio tab
        volume.actions.left = "panel-toggle elliotgsy/audio-mixer:mixer";
      };

      # Noctalia only fetches git-source plugins enabled in Settings, so these
      # come from a path source. Listing sources replaces the defaults, so the
      # two built-in ones are repeated to keep the plugin store working.
      plugins = {
        enabled = [
          "3dprogramin/mullvad"
          "elliotgsy/audio-mixer"
          "elliotgsy/onepassword"
          "lfdominguez/claude-sessions"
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
            name = "nixos";
            kind = "path";
            location = "${plugins}";
            enabled = true;
          }
        ];
      };

      lockscreen = {
        transition = [ "fade" ];
        transition_duration = 200;
      };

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
