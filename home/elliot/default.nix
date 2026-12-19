{ config, pkgs, ... }:

{
  imports = [
    ./umbriel.nix
    ./noctalia.nix
    ./terminal.nix
    ./firefox.nix
    ./discord.nix
    ./steam.nix
    ./sillytavern.nix
    ./vrchat.nix
    ./codex.nix
    ./antigravity.nix
  ];

  programs.claude-code.enable = true;

  home.packages = with pkgs; [
    gnome-text-editor
    fsearch

    # Development and Content Creation
    # rustup fetches the toolchains and needs gcc to link; libraries a project
    # links against belong in that project's dev shell
    blender
    rustup
    gcc
    python3
    ffmpeg
    # T3 Code puts its own Codex first on PATH. Use the build from codex.nix.
    (t3code.override { codex = config.programs.codex.package; })
  ];
  programs.mpv.enable = true;
  programs.obs-studio = {
    enable = true;
    # NVENC encoding; built from source, as the binary cache has no CUDA builds
    package = pkgs.obs-studio.override { cudaSupport = true; };
  };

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
    # Pinned folders in Luciole and GTK file dialogs. The file is read-only, so
    # pinning from either one fails; where a pin sits is Luciole's own state
    gtk3.bookmarks = [ "file:///etc/nixos nixos" ];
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
