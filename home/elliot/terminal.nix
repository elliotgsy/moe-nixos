{ lib, ... }:

let
  palette = (import ../../theme).palette.dark;

  # "#f29bcf" -> "38;2;242;155;207", the colour as an ANSI escape
  ansi = colour:
    let
      hex = lib.removePrefix "#" colour;
      channel = at: toString (lib.fromHexString (builtins.substring at 2 hex));
    in
    "38;2;${channel 0};${channel 2};${channel 4}";
in
{
  programs.kitty = {
    enable = true;
    settings.background_opacity = 0.78;
    # Noctalia's kitty template leaves this read-only file alone if the include
    # is already here
    extraConfig = "include themes/noctalia.conf";
  };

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
      PS1='\n\[\e[1;35m\]\w \[\e[0;33m\]\$\[\e[0m\] '

      # Once per kitty window or tab, not in nested shells
      if [[ -n ''${KITTY_WINDOW_ID-} && ''${FASTFETCH_SHOWN-} != "$KITTY_PID:$KITTY_WINDOW_ID" ]]; then
        export FASTFETCH_SHOWN="$KITTY_PID:$KITTY_WINDOW_ID"
        fastfetch
      fi
    '';
  };

  programs.dircolors = {
    enable = true;
    settings = {
      DIR = "01;${ansi palette.tertiary}";
      LINK = ansi palette.secondary;
    };
  };
}
