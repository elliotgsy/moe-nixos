{ ... }:

{
  programs.firefox = {
    enable = true;

    policies = {
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      DisablePocket = true;
      DisableFeedbackCommands = true;
      DontCheckDefaultBrowser = true;
      EnableTrackingProtection = {
        Value = true;
        Locked = true;
        Cryptomining = true;
        Fingerprinting = true;
      };
      ExtensionSettings = {
        "uBlock0@raymondhill.net" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
          installation_mode = "force_installed";
        };
        # Colours from Noctalia; press "Fetch Pywal colors" in the extension once
        "pywalfox@frewacom.org" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/pywalfox/latest.xpi";
          installation_mode = "force_installed";
        };
      };
    };

    profiles.default = {
      settings = {
        "privacy.globalprivacycontrol.enabled" = true;
        "browser.newtabpage.activity-stream.showSponsored" = false;
        "browser.newtabpage.activity-stream.showSponsoredTopSites" = false;
        "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
        "dom.security.https_only_mode" = true;
        # The compositor draws the title bar. 0 = off, 1 = on, 2 = automatic
        "browser.tabs.inTitlebar" = 0;
        "general.autoScroll" = true;
        # Firefox's own decoding test fails on NVIDIA and blocklists hardware
        # video decoding, though the driver works (`vainfo`). See also
        # MOZ_DISABLE_RDD_SANDBOX in modules/nvidia.nix
        "media.hardware-video-decoding.force-enabled" = true;
      };
    };
  };
}
