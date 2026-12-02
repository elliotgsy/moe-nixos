{
  security.rtkit.enable = true;

  # Save every sound card's hardware mixer levels (the EVO4 preamp gains) at
  # shutdown and put them back at boot
  hardware.alsa.enablePersistence = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;

    wireplumber.extraConfig."10-bluetooth" = {
      "monitor.bluez.properties" = {
        # Full 990 kbps rather than dropping with signal quality
        "bluez5.a2dp.ldac.quality" = "hq";
        "bluez5.a2dp.aac.bitratemode" = 5;
        "bluez5.enable-sbc-xq" = true;
        "bluez5.enable-hw-volume" = true;
      };
      # Stay on the music profile when an app opens a microphone
      "wireplumber.settings"."bluetooth.autoswitch-to-headset-profile" = false;
    };
  };

  hardware.bluetooth = {
    enable = true;
    settings.General = {
      Experimental = true;
      # Classic Bluetooth only: headphones bonded over low energy as well get
      # connected from both ends at once, which leaves the audio stream stuck
      ControllerMode = "bredr";
    };
  };
}
