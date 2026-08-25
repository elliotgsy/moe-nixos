{
  # https://github.com/nix-community/plasma-manager
  # Dump current KDE settings as nix: `nix run github:nix-community/plasma-manager`
  programs.plasma = {
    enable = true;

    workspace = {
      # Windows-style double-click to open
      clickItemTo = "select";
      lookAndFeel = "org.kde.breezedark.desktop";
    };

    # Plasma defaults numlock to off
    input.keyboard.numlockOnStartup = "on";
  };
}
