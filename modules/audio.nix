{ pkgs, ... }:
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

  # Headphones that connect on their own at power-on set up the music stream
  # themselves, and BlueZ then refuses to hand it to PipeWire, so there is no
  # sound. A connection started from this side works, so redo it from here.
  systemd.user.services.bluetooth-audio-reconnect = {
    description = "Reconnect Bluetooth headphones that set up their own audio stream";
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Restart = "always";
      RestartSec = 5;
      ExecStart = pkgs.lib.getExe (
        pkgs.writeShellApplication {
          name = "bluetooth-audio-reconnect";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.dbus
            pkgs.systemd
          ];
          text = ''
            last=0
            stdbuf -oL dbus-monitor --system \
              "type='signal',sender='org.bluez',interface='org.freedesktop.DBus.ObjectManager',member='InterfacesAdded'" |
              while read -r line; do
                # A stream this side set up sits under .../sepN/fdN; one the
                # headphones set up sits directly under the device
                [[ $line =~ ^object\ path\ \"(/org/bluez/hci[0-9]+/dev_[0-9A-F_]+)/fd[0-9]+\"$ ]] || continue
                dev=''${BASH_REMATCH[1]}
                path=''${line#*\"}
                path=''${path%\"}
                # Playback to the headphones only
                uuid=$(busctl --system get-property org.bluez "$path" org.bluez.MediaTransport1 UUID 2>/dev/null || true)
                [[ $uuid == *0000110a-* ]] || continue
                # Never loop if the headphones win the race again
                now=$(date +%s)
                ((now - last < 30)) && continue
                last=$now
                echo "headphones set up the stream themselves, reconnecting $dev"
                sleep 2
                busctl --system call org.bluez "$dev" org.bluez.Device1 Disconnect || true
                sleep 4
                busctl --system call org.bluez "$dev" org.bluez.Device1 Connect || true
              done
          '';
        }
      );
    };
  };
}
