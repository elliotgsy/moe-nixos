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

  environment.systemPackages = with pkgs; [
    kitty
    wl-clipboard
    pavucontrol
    p7zip
    unrar
    # Spellcheck in Firefox
    hunspellDicts.en_GB-large
  ];
}
