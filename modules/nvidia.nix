{ config, pkgs, ... }:

{
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = [ pkgs.nvidia-vaapi-driver ];
  };

  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    nvidiaSettings = true;
    powerManagement.enable = true;
    package = config.boot.kernelPackages.nvidiaPackages.latest;
  };

  # In the initrd, so the passphrase screen has both monitors at native
  # resolution. Adds about 100 MB of firmware to the initrd.
  boot.initrd.kernelModules = [ "nvidia" "nvidia_modeset" "nvidia_uvm" "nvidia_drm" ];

  boot.kernelParams = [ "nvidia.NVreg_PreserveVideoMemoryAllocations=1" ];

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "nvidia";
    __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    NVD_BACKEND = "direct";
    # Firefox's decoder sandbox blocks the driver's access to the GPU
    MOZ_DISABLE_RDD_SANDBOX = "1";
    # 10 GiB shader cache: large games overflow the 1 GiB default and stutter
    __GL_SHADER_DISK_CACHE_SIZE = "10737418240";
  };
}
