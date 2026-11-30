{ pkgs, inputs, ... }:

let
  luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
  theme = import ../theme;
  palette = theme.palette.dark;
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
  };

  # Also the Open/Save dialog; Umbriel's portal config already prefers it
  programs.luciole.enable = true;
  xdg.portal.extraPortals = [ luciole ];
  xdg.mime.defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";
  services.gvfs.enable = true;

  fonts = {
    packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
    ];
    fontconfig.defaultFonts = {
      serif = [ "Noto Serif" "Noto Sans CJK JP" ];
      sansSerif = [ "Noto Sans" "Noto Sans CJK JP" ];
      monospace = [ "Noto Sans Mono" "Noto Sans Mono CJK JP" ];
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
    p7zip
    unrar
    # Spellcheck in Firefox
    hunspellDicts.en_GB-large
  ];
}
