{ lib, pkgs, ... }:

let
  # Upstream's release build, as nixpkgs trails the releases by a few days and
  # new models need a new catalog. To bump: set version, then hash from
  #   nix store prefetch-file <url>
  codex = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "codex";
    version = "0.177.4";

    src = pkgs.fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-x86_64-unknown-linux-musl.tar.gz";
      hash = "sha256-VyPFHHFTLtSxT4QqE3ixZi7IkxZGE/Y5qmGmvbEySOk=";
    };
    sourceRoot = ".";

    nativeBuildInputs = [ pkgs.installShellFiles ];

    # Static binaries, and a voice runtime that ships its own libraries
    dontStrip = true;
    dontPatchELF = true;

    # codex finds codex-path and codex-resources next to bin through
    # codex-package.json, and its background server refuses a package with
    # links leading out of it, so rg and bwrap stay the shipped static ones
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r bin codex-package.json codex-path codex-resources $out/
      installShellCompletion --cmd codex \
        --bash <($out/bin/codex completion bash) \
        --fish <($out/bin/codex completion fish) \
        --zsh <($out/bin/codex completion zsh)
      runHook postInstall
    '';

    meta = {
      description = "Lightweight coding agent that runs in your terminal";
      homepage = "https://github.com/openai/codex";
      license = lib.licenses.asl20;
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = "codex";
    };
  });
in
{
  programs.codex = {
    enable = true;
    package = codex;
  };
}
