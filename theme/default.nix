{
  palette = import ./palette.nix;

  # A multiple of Noctalia's own radii
  cornerRadiusScale = 0.5;

  wallpapers = ./wallpapers;
  # Behind the passphrase and login screens, and the default for a fresh session
  wallpaper = "wallpaper0.png";
}
