{ ... }:

{
  imports = [ ./plasma.nix ./firefox.nix ];

  programs.git = {
    enable = true;
    userName = "elliotgsy";
    userEmail = "8456801+elliotgsy@users.noreply.github.com";
  };

  home.stateVersion = "26.11";
}
