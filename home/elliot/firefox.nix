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
        # Takes the browser's colours from Noctalia's palette. Noctalia is
        # the extension's native host; press "Fetch Pywal colors" in the
        # extension once.
        # https://docs.noctalia.dev/noctalia/theming/app-theming/#firefox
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
        # No window buttons of Firefox's own in the tab strip: it asks the
        # compositor for a title bar instead, so Umbriel draws the same
        # themed one every other window has. 0 = off, 1 = on, 2 = automatic
        "browser.tabs.inTitlebar" = 0;
        # Middle click on a page, then move the mouse to scroll. Off by
        # default on Linux. Middle click on a link still opens it in a tab
        "general.autoScroll" = true;
      };
    };
  };
}
