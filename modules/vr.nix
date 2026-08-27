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
  };
}
