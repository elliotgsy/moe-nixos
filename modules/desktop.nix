{ pkgs, inputs, ... }:

let
  luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  imports = [
    inputs.umbriel.nixosModules.default
    inputs.noctalia.nixosModules.default
    inputs.luciole.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
  ];

  # Compositor. Registers the login session, its user services and
  # xdg-desktop-portal-umbriel with GTK as fallback
  # https://docs.noctalia.dev/umbriel/installation/
  programs.umbriel.enable = true;

  # Bar, launcher, notifications, lock screen, idle, wallpaper, polkit agent.
  # Started by Umbriel, settings live in home/elliot/noctalia.nix
  # https://docs.noctalia.dev/noctalia/getting-started/nixos/
  programs.noctalia = {
    enable = true;
    # UPower and power-profiles-daemon for the battery and power widgets
    recommendedServices.enable = true;
  };

  # File manager, also the Open/Save dialog: Umbriel's portal config already
  # prefers it, the backend only has to be registered
  # https://docs.noctalia.dev/luciole/file-picker/#file-picker-on-nixos
  programs.luciole.enable = true;
  xdg.portal.extraPortals = [ luciole ];
  xdg.mime.defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";
  # Trash and remote folders in Luciole
  services.gvfs.enable = true;

  # Login screen on greetd, replaces any other display manager
  # https://docs.noctalia.dev/greeter/installation/#nixos-declarative-setup
  services.displayManager.noctalia-greeter = {
    enable = true;
    settings = {
      user.default = "elliot";
      keyboard.layout = "gb";
      cursor = {
        theme = "Adwaita";
        size = 24;
        path = "${pkgs.adwaita-icon-theme}/share/icons";
      };
    };
  };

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
  # The text console in the desktop's colours: the 16 terminal colours of the
  # Abyss palette, with its background and text in place of black and white
  console.colors =
    let
      terminal = (import ../home/elliot/palette.nix).dark.terminal;
      order = [ "black" "red" "green" "yellow" "blue" "magenta" "cyan" "white" ];
      strip = builtins.replaceStrings [ "#" ] [ "" ];
      row = set: map (name: strip set.${name}) order;
    in
    row (terminal.normal // { black = terminal.background; white = terminal.foreground; })
    ++ row terminal.bright;

  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  hardware.bluetooth = {
    enable = true;
    # https://wiki.nixos.org/wiki/Bluetooth#Showing_battery_charge_of_bluetooth_devices
    # Experimental bluez features, may cause bugs
    settings.General.Experimental = true;
  };

  services.printing.enable = true;

  # Daemon, CLI and app. Driven from the bar by the Mullvad plugin enabled
  # in home/elliot/noctalia.nix; the daemon starts at boot
  services.mullvad-vpn = {
    enable = true;
    # The app as well, the plugin's Advanced tab opens it
    gui.enable = true;
  };

  # op, the 1Password CLI. Used by the plugin in local/noctalia-plugins
  programs._1password.enable = true;

  environment.systemPackages = with pkgs; [
    wl-clipboard
    # JSON from op for the 1Password plugin
    jq
    # Region selector, annotator, recorder and OCR behind the Grabit plugin.
    # Wrapped with ffmpeg and tesseract; the plugin also wants xdg-open.
    # Patched so dragging a region is smooth on fractionally scaled monitors
    (inputs.grabit.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../local/patches/grabit-cache-scaled-background.patch ];
    }))
    xdg-utils
    pavucontrol
    p7zip
    unrar
    # Spellcheck in Firefox
    hunspellDicts.en_GB-large
  ];
}
