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
      # No built-in password manager, and no saved addresses, cards or form
      # entries. PasswordManagerEnabled also blocks about:logins
      PasswordManagerEnabled = false;
      OfferToSaveLogins = false;
      PrimaryPassword = false;
      AutofillAddressEnabled = false;
      AutofillCreditCardEnabled = false;
      DisableFormHistory = true;
      DisableFirefoxAccounts = true;
      # Keep lookups on Mullvad's DNS instead of going around it
      DNSOverHTTPS = {
        Enabled = false;
        Locked = true;
      };
      FirefoxSuggest = {
        WebSuggestions = false;
        SponsoredSuggestions = false;
        ImproveSuggest = false;
        Locked = true;
      };
      UserMessaging = {
        ExtensionRecommendations = false;
        FeatureRecommendations = false;
        MoreFromMozilla = false;
        SkipOnboarding = true;
      };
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
        # Pop-up dictionary; dictionaries are imported in its settings page
        "{6b733b82-9261-47ee-a595-2dda294a4d08}" = {
          install_url = "https://addons.mozilla.org/firefox/downloads/latest/yomitan/latest.xpi";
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
        # Middle-click is for autoscroll, not pasting the clipboard
        "middlemouse.paste" = false;
        # No chatbot sidebar or local-model features
        "browser.ml.chat.enabled" = false;
        "browser.ml.enable" = false;
        # File dialogs from the desktop portal. 0 = never, 1 = always, 2 = automatic
        "widget.use-xdg-desktop-portal.file-picker" = 1;
        "browser.aboutConfig.showWarning" = false;
        # Always start with a fresh window. 1 = home page, 3 = previous session.
        # A reboot that kills Firefox counts as a crash
        "browser.startup.page" = 1;
        "browser.sessionstore.resume_from_crash" = false;
        "signon.autofillForms" = false;
        "signon.generation.enabled" = false;
        # Firefox's own decoding test fails on NVIDIA and blocklists hardware
        # video decoding, though the driver works (`vainfo`). See also
        # MOZ_DISABLE_RDD_SANDBOX in modules/nvidia.nix
        "media.hardware-video-decoding.force-enabled" = true;
      };
    };
  };
}
