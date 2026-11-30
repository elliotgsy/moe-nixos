{ pkgs, ... }:

{
  services.wivrn = {
    enable = true;
    openFirewall = true;
    autoStart = true;
    # CAP_SYS_NICE for async reprojection, relaxes service hardening
    highPriority = true;
    # WIVRN_USE_NVENC, builds from source
    package = pkgs.wivrn.override { cudaSupport = true; };
    # The server reads this instead of ~/.config/wivrn/config.json, so
    # settings changed in the dashboard do not apply; change them here.
    # https://github.com/WiVRn/WiVRn/blob/master/docs/configuration.md
    config = {
      enable = true;
      json = {
        encoder = "nvenc";
        # OpenVR games (most of SteamVR's library) run on xrizer. Named here
        # so the path follows the package on every rebuild
        openvr-compat-path = "${pkgs.xrizer}/lib/xrizer";
      };
    };
  };
}
