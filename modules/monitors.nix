{ lib, ... }:

# The monitors of a host, left to right. Set by the host (hosts/moe); read by
# the compositor, the login screen and the passphrase screen, so the three
# agree on modes and scales.
{
  options.monitors = lib.mkOption {
    description = "The monitors, left to right.";
    type = lib.types.listOf (lib.types.submodule {
      options = {
        name = lib.mkOption {
          type = lib.types.str;
          description = "Output name, as `umbriel outputs` prints it.";
        };
        width = lib.mkOption { type = lib.types.ints.positive; };
        height = lib.mkOption { type = lib.types.ints.positive; };
        refresh = lib.mkOption { type = lib.types.ints.positive; };
        scale = lib.mkOption { type = lib.types.number; default = 1; };
      };
    });
  };
}
