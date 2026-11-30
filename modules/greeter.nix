{ pkgs, inputs, ... }:

let
  theme = import ../theme;
  palette = theme.palette.dark;

  monitors = import ../hosts/moe/monitors.nix;

  # "DP-1:1.25; DP-2:1.6": one value per monitor
  perMonitor = value:
    builtins.concatStringsSep "; " (map (m: "${m.name}:${value m}") monitors);
  # Left edge of each monitor in scaled pixels, side by side
  leftEdge = (builtins.foldl'
    (acc: m: {
      x = acc.x + builtins.floor (m.width / m.scale);
      at = acc.at // { ${m.name} = acc.x; };
    })
    { x = 0; at = { }; }
    monitors).at;
in
{
  imports = [ inputs.noctalia-greeter.nixosModules.default ];

  # The greeter runs as its own user and sees none of the desktop's theme, so
  # all of it is declared here. This wins over a synced sync.toml.
  services.displayManager.noctalia-greeter = {
    enable = true;
    settings = {
      user.default = "elliot";
      keyboard.layout = "gb";

      appearance = {
        scheme = "Synced";
        scheme_selector_position = "hidden";
        theme_mode = "dark";
        corner_radius_scale = theme.cornerRadiusScale;
        # The shell's colours under the greeter's names. All 16 are required or the
        # palette is ignored.
        palette = {
          inherit (palette)
            primary on_primary
            secondary on_secondary
            tertiary on_tertiary
            error on_error
            surface on_surface
            on_surface_variant
            shadow
            hover on_hover;
          surface_variant = palette.surface_container;
          outline = palette.outline_variant;
        };
        # From the Nix store, where the greeter's user can read it
        wallpaper = {
          path = "${theme.wallpapers + "/${theme.wallpaper}"}";
          fill_mode = "crop";
        };
      };

      # Same as the compositor, so nothing resizes or switches mode at login
      output = {
        use_synced_settings = false;
        layout = perMonitor (m: "${toString leftEdge.${m.name}},0");
        scales = perMonitor (m: builtins.toJSON m.scale);
        refresh_rate = perMonitor (m: toString m.refresh);
      };

      cursor = {
        theme = "Adwaita";
        size = 24;
        path = "${pkgs.adwaita-icon-theme}/share/icons";
      };
    };
  };
}
