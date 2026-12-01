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

  # The login shell, see the user in the host config
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set -g fish_greeting

      # Once per kitty window or tab, not in nested shells
      if set -q KITTY_WINDOW_ID; and test "$FASTFETCH_SHOWN" != "$KITTY_PID:$KITTY_WINDOW_ID"
        set -gx FASTFETCH_SHOWN "$KITTY_PID:$KITTY_WINDOW_ID"
        fastfetch
      end
    '';
  };

  # Kept for scripts and `bash` typed by hand; Starship draws its prompt too
  programs.bash.enable = true;

  # Named colours, so the prompt follows the terminal's palette
  programs.starship = {
    enable = true;
    settings = {
      format = "$directory$git_branch$git_status$nix_shell$cmd_duration$character";
      directory = {
        style = "bold purple";
        truncation_length = 5;
        truncate_to_repo = false;
      };
      git_branch = {
        format = "[$branch]($style) ";
        style = "cyan";
      };
      git_status.style = "red";
      nix_shell = {
        format = "[nix:$name]($style) ";
        style = "blue";
      };
      cmd_duration = {
        format = "[$duration]($style) ";
        style = "bright-black";
      };
      character = {
        success_symbol = "[❯](yellow)";
        error_symbol = "[❯](red)";
      };
    };
  };

  programs.dircolors = {
    enable = true;
    settings = {
      DIR = "01;${ansi palette.tertiary}";
      LINK = ansi palette.secondary;
    };
  };
}
