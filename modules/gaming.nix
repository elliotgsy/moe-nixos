{ pkgs, ... }:

{
  programs.steam = {
    enable = true;
    extraCompatPackages = [ pkgs.proton-ge-bin ];
    protontricks.enable = true;
  };

  # For games launched with `gamemoderun %command%`; needs the gamemode group
  programs.gamemode.enable = true;
  users.users.elliot.extraGroups = [ "gamemode" ];

  boot.kernelModules = [ "ntsync" ];

  programs.gamescope.enable = true;

  environment.systemPackages = with pkgs; [
    mangohud
  ];
}
