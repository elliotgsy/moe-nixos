{ pkgs, ... }:

{
  services.wivrn = {
    enable = true;
    openFirewall = true;
    autoStart = true;
    # CAP_SYS_NICE for async reprojection, relaxes service hardening
    highPriority = true;
    package = pkgs.wivrn.override { cudaSupport = true; };
    # Replaces ~/.config/wivrn/config.json: dashboard changes do not apply
    config = {
      enable = true;
      json = {
        encoder = "nvenc";
        openvr-compat-path = "${pkgs.xrizer}/lib/xrizer";
      };
    };
  };
}
