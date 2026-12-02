{ lib, pkgs, inputs, ... }:

let
  luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
  theme = import ../theme;
  palette = theme.palette.dark;

  # Every audio and video type mpv's own desktop entry claims, read from the
  # package at evaluation time so the list follows mpv
  mpvTypes = lib.pipe "${pkgs.mpv}/share/applications/mpv.desktop" [
    builtins.readFile
    (lib.splitString "\n")
    (builtins.filter (lib.hasPrefix "MimeType="))
    builtins.head
    (lib.removePrefix "MimeType=")
    (lib.splitString ";")
    (builtins.filter (type: type != ""))
  ];
in
{
  imports = [
    inputs.umbriel.nixosModules.default
    inputs.noctalia.nixosModules.default
    inputs.luciole.nixosModules.default
  ];

  programs.umbriel.enable = true;
  environment.sessionVariables = {
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
    NIXOS_OZONE_WL = "1";
  };

  programs.noctalia = {
    enable = true;
    recommendedServices.enable = true;
    # Patched: the focused window's taskbar tab is filled, not underlined.
    # Builds locally instead of coming from the cachix cache.
    package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../patches/noctalia/taskbar-active-tab.patch ];
    });
  };

  # File manager, archive viewer (zip, rar, 7z, tar) and the Open/Save dialog;
  # Umbriel's portal config already prefers it
  programs.luciole.enable = true;
  xdg.portal.extraPortals = [ luciole ];
  services.gvfs.enable = true;

  # The packages are in home/elliot; other text types fall back to text/plain
  xdg.mime.defaultApplications = {
    "inode/directory" = "dev.noctalia.luciole.desktop";
    "text/plain" = "org.gnome.TextEditor.desktop";
    "text/html" = "firefox.desktop";
    "application/pdf" = "firefox.desktop";
    "x-scheme-handler/http" = "firefox.desktop";
    "x-scheme-handler/https" = "firefox.desktop";
  }
  // lib.genAttrs [
    "application/zip"
    "application/vnd.rar"
    "application/x-rar"
    "application/x-rar-compressed"
    "application/x-7z-compressed"
    "application/x-tar"
    "application/x-compressed-tar"
    "application/x-bzip2-compressed-tar"
    "application/x-xz-compressed-tar"
    "application/x-zstd-compressed-tar"
    "application/gzip"
  ] (_: "dev.noctalia.luciole.desktop")
  // lib.genAttrs mpvTypes (_: "mpv.desktop");

  fonts = {
    # Inter and JetBrains Mono first; Noto covers the scripts they lack
    packages = with pkgs; [
      inter
      jetbrains-mono
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
    fontconfig.defaultFonts = {
      serif = [ "Noto Serif" "Noto Sans CJK JP" ];
      sansSerif = [ "Inter" "Noto Sans" "Noto Sans CJK JP" ];
      monospace = [ "JetBrains Mono" "Noto Sans Mono" "Noto Sans Mono CJK JP" ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  services.xserver.xkb.layout = "gb";
  # The console (LUKS prompt, TTYs) defaults to us
  console.useXkbConfig = true;
  console.colors =
    let
      terminal = palette.terminal;
      order = [ "black" "red" "green" "yellow" "blue" "magenta" "cyan" "white" ];
      strip = builtins.replaceStrings [ "#" ] [ "" ];
      row = set: map (name: strip set.${name}) order;
    in
    row (terminal.normal // { black = terminal.background; white = terminal.foreground; })
    ++ row terminal.bright;

  # Outside Plasma, KDE apps apply Breeze over kdeglobals unless a scheme is
  # named. This names the one Noctalia's "kcolorscheme" template writes.
  environment.etc."xdg/kdeglobals".text = ''
    [UiSettings]
    ColorScheme=noctalia
  '';

  services.printing.enable = true;

  services.mullvad-vpn = {
    enable = true;
    gui.enable = true;
  };

  programs._1password.enable = true;

  environment.systemPackages = with pkgs; [
    wl-clipboard
    jq
    # Patched: smooth region dragging on fractionally scaled monitors
    (inputs.grabit.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../patches/grabit/package/cache-scaled-background.patch ];
    }))
    xdg-utils
    pavucontrol
    # amixer, for the hardware controls in the audio-mixer plugin
    alsa-utils
    p7zip
    unrar
    # Spellcheck in Firefox
    hunspellDicts.en_GB-large
  ];
}
