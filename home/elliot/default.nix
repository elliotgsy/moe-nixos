{ config, pkgs, ... }:

{
  imports = [ ./umbriel.nix ./noctalia.nix ./terminal.nix ./firefox.nix ./discord.nix ./steam.nix ];

  programs.claude-code.enable = true;

  home.packages = [ pkgs.gnome-text-editor pkgs.fsearch ];
  programs.mpv.enable = true;

  # Read-only, so no app can add itself. Entries: discord.nix, steam.nix
  xdg.autostart = {
    enable = true;
    readOnly = true;
  };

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
      name = "adw-gtk3-dark";
      package = pkgs.adw-gtk3;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme.override { color = "pink"; };
    };
  };

  # qt5ct/qt6ct with the colour scheme Noctalia's "qt" template writes. Fusion,
  # because it draws in whatever colours it is given.
  qt =
    let
      qtct = name: {
        Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path = "${config.xdg.configHome}/${name}/colors/noctalia.conf";
          icon_theme = "Papirus-Dark";
          standard_dialogs = "xdgdesktopportal";
        };
      };
    in
    {
      enable = true;
      platformTheme.name = "qtct";
      qt5ctSettings = qtct "qt5ct";
      qt6ctSettings = qtct "qt6ct";
    };

  dconf.settings = {
    "org/gnome/desktop/interface".color-scheme = "prefer-dark";
    "org/gnome/TextEditor" = {
      show-line-numbers = true;
      highlight-current-line = true;
    };
  };

  # Home Manager master lags nixpkgs-unstable by a release
  home.enableNixpkgsReleaseCheck = false;

  home.stateVersion = "26.11";
}
