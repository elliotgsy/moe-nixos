{ pkgs, ... }:

{
  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];
    protontricks.enable = true;
  };

  # For games launched with `gamemoderun %command%`. The user needs the
  # gamemode group, see the host config
  programs.gamemode.enable = true;

  boot.kernelModules = [ "ntsync" ];

  programs.gamescope.enable = true;

  environment.systemPackages = with pkgs; [
    mangohud
  ];
}
