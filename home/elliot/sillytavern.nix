{ osConfig, pkgs, ... }:

let
  st = osConfig.services.sillytavern;
in
{
  # Opens the web UI of the service in modules/sillytavern.nix in the default browser
  xdg.desktopEntries.sillytavern = {
    name = "SillyTavern";
    genericName = "AI Roleplay Chat";
    comment = "Chat and roleplay with LLMs";
    exec = "${pkgs.xdg-utils}/bin/xdg-open http://127.0.0.1:${toString st.port}";
    icon = "${st.package}/lib/node_modules/sillytavern/public/img/apple-icon-512x512.png";
    categories = [ "Network" "Chat" ];
    settings.Keywords = "sillytavern;tavern;ai;llm;roleplay;rp;chat;";
  };
}
