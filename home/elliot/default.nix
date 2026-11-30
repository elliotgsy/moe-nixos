{ pkgs, ... }:

{
  imports = [ ./noctalia.nix ./firefox.nix ];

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
    theme = {
      name = "Adwaita-dark";
      package = pkgs.gnome-themes-extra;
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
