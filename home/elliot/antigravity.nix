{ pkgs, ... }:

let
  # Use Google's stable CLI until the locked nixpkgs catches up.
  # The linux-x64 URL and SHA-512 come from antigravity-cli/<version>/manifest.json.
  agyVersion = "1.6.1";
  antigravityCli =
    if pkgs.lib.versionAtLeast pkgs.antigravity-cli.version agyVersion then
      pkgs.antigravity-cli
    else
      pkgs.antigravity-cli.overrideAttrs {
        version = agyVersion;
        src = pkgs.fetchurl {
          url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${agyVersion}-5833254750781440/linux-x64/cli_linux_x64.tar.gz";
          hash = "sha512-MLn0a401dPayZOpFmdmO8CbjK0bgvLFgUiHY4nlpaK33q15fr+/ec3Gbyl/DzEgf3CcWBh0EY8dpYVM+PrzywA==";
        };
      };
in
{
  home.packages = [ antigravityCli ];
}
