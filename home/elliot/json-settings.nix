{ config, lib, pkgs, ... }:

# Merges declared keys into JSON files that apps also write to themselves,
# leaving every other key untouched. Apps that hold their config in memory
# overwrite the file on exit, so quit them before a rebuild that changes them.
let
  jsonFormat = pkgs.formats.json { };
  jq = lib.getExe pkgs.jq;
  cfg = config.jsonSettings;

  merge = file: entry:
    let
      keys = jsonFormat.generate "json-settings-keys.json" entry.settings;
    in
    ''
      (
        target=${lib.escapeShellArg file}
        dir=$(dirname "$target")
        if [ ! -e "$target" ] || ! ${jq} -e -s '(.[0] * .[1]) == .[0]' "$target" ${keys} >/dev/null; then
          run mkdir -p "$dir"
          if [[ ! -v DRY_RUN ]]; then
            staged=$(mktemp "$dir/.$(basename "$target").XXXXXX")
            trap 'rm -f "$staged"' EXIT
            if [ -e "$target" ]; then
              chmod --reference="$target" "$staged"
              ${jq} --indent ${toString entry.indent} -s '.[0] * .[1]' "$target" ${keys} > "$staged"
            else
              ${jq} --indent ${toString entry.indent} '.' ${keys} > "$staged"
            fi
            mv "$staged" "$target"
          else
            echo "update $target"
          fi
        fi
      )
    '';
in
{
  options.jsonSettings = lib.mkOption {
    description = "JSON files to merge keys into on Home Manager activation.";
    default = { };
    type = lib.types.attrsOf (lib.types.submodule {
      options = {
        settings = lib.mkOption {
          type = jsonFormat.type;
          description = "Attrset recursively merged into the target JSON file.";
        };
        indent = lib.mkOption {
          type = lib.types.ints.between 0 7;
          default = 2;
          description = "Spaces per indentation level passed to jq.";
        };
      };
    });
  };

  config = lib.mkIf (cfg != { }) {
    home.activation.jsonSettings = lib.hm.dag.entryAfter [ "writeBoundary" ]
      (lib.concatStrings (lib.mapAttrsToList merge cfg));
  };
}
