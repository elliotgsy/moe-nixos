{ pkgs, ... }:

{
  imports = [ ./noctalia.nix ./firefox.nix ./discord.nix ];

  programs.claude-code.enable = true;

  programs.git = {
    enable = true;
    settings.user = {
      name = "elliotgsy";
      email = "8456801+elliotgsy@users.noreply.github.com";
    };
  };

  home.pointerCursor = {
    enable = true;
    package = pkgs.adwaita-icon-theme;
    name = "Adwaita";
    size = 24;
    gtk.enable = true;
    x11.enable = true;
  };

  gtk = {
    enable = true;
    # The theme Noctalia's GTK templates recolour: they write the palette to
    # ~/.config/gtk-{3,4}.0/noctalia.css, which this theme picks up.
    # https://docs.noctalia.dev/noctalia/templates/official/gtk-qt/
    theme = {
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "adwaita";
    style = {
      name = "adwaita-dark";
      package = pkgs.adwaita-qt;
    };
  };

  dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

  # Home Manager master still declares release 26.11 while nixpkgs-unstable
  # has branched to 27.05; this is upstream lag, not an old pin
  home.enableNixpkgsReleaseCheck = false;

  home.stateVersion = "26.11";
}
