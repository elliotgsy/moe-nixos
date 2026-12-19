{ config, lib, pkgs, ... }:

let
  projects = "${config.home.homeDirectory}/Projects/VRChat";
  data = "${config.xdg.dataHome}/VRChatCreatorCompanion";

  # ALCOM keeps its own state (known editors, repositories, window size) in the
  # same files, so the keys below are merged in rather than the files replaced
  settings = {
    "${data}/settings.json" = {
      # ALCOM only looks in /usr/bin and /opt on its own
      pathToUnityHub = "${config.home.profileDirectory}/bin/unityhub";
      defaultProjectPath = "${projects}/Projects";
      projectBackupPath = "${projects}/Backups";
    };
    "${data}/vrc-get/gui-config.json" = {
      # The editor crashes on NVIDIA under OpenGL
      defaultUnityArguments = [ "-force-vulkan" ];
    };
  };

  merge = file: keys: ''
    run mkdir -p "${dirOf file}"
    if [ ! -e "${file}" ]; then
      run sh -c 'echo "{}" > "$1"' sh "${file}"
    fi
    if [ -e "${file}" ]; then
      wanted=$(${lib.getExe pkgs.jq} --argjson keys ${lib.escapeShellArg (builtins.toJSON keys)} '. * $keys' "${file}")
      if [ "$wanted" != "$(cat "${file}")" ]; then
        run sh -c 'printf "%s\n" "$1" > "$2"' sh "$wanted" "${file}"
      fi
    fi
  '';

  # The editor is a generic Linux binary that only starts inside Unity Hub's
  # FHS sandbox. ALCOM launches it directly, so ALCOM runs in that sandbox too
  #
  # The editor is an X11 app drawn at real pixels (see umbriel.nix) and only
  # scales its interface by a whole GDK_SCALE. GDK_DPI_SCALE undoes the 1.6
  # font scale the session already announces, which would double up in menus.
  # ALCOM inherits both and, being a Wayland app, only shrinks from the second
  alcom = pkgs.symlinkJoin {
    name = "alcom-fhs-${pkgs.alcom.version}";
    paths = [ pkgs.alcom ];
    postBuild = ''
      rm $out/bin/ALCOM
      cat > $out/bin/ALCOM <<EOF
      #!${pkgs.runtimeShell}
      export GDK_SCALE=2 GDK_DPI_SCALE=0.625
      exec ${lib.getExe pkgs.unityhub.fhsEnv} ${pkgs.alcom}/bin/ALCOM "\$@"
      EOF
      chmod +x $out/bin/ALCOM
    '';
  };
in
{
  # ALCOM stands in for the Windows-only Creator Companion. The editor itself
  # (2022.3.22f1) is installed by Unity Hub into ~/Unity
  home.packages = [ alcom pkgs.unityhub ];

  # ALCOM writes both files back from memory: quit it before a rebuild that
  # changes them
  home.activation.alcomSettings = lib.hm.dag.entryAfter [ "writeBoundary" ]
    (lib.concatStrings (lib.mapAttrsToList merge settings));
}
