# moe-nixos

NixOS (unstable) config for `moe`: LUKS2 FDE (passphrase at every boot, no TPM), btrfs,
Secure Boot via [Lanzaboote](https://wiki.nixos.org/wiki/Secure_Boot),
the [Noctalia](https://noctalia.dev/) desktop (Umbriel compositor, Noctalia shell,
Luciole file manager, Noctalia greeter), NVIDIA open drivers, Home Manager.

## Layout

```
flake.nix                 inputs + hosts (moe, moe-install)
hosts/moe/                host config and its user, disko layout, generated hardware config,
                          monitors.nix (the host's `monitors` option)
modules/                  system: boot, secure-boot, btrfs, nix, secrets, nvidia,
                          monitors (option read by compositor, login and boot screens),
                          desktop, greeter (login screen), audio, plymouth/
                          (passphrase and boot screen), gaming, vr
home/elliot/              Home Manager: umbriel (compositor), noctalia (shell),
                          terminal, firefox, discord, steam
theme/                    palette, corner rounding and wallpapers, shared by the
                          boot screen, the login screen and the desktop
plugins/                  own Noctalia plugins (onepassword, audio-mixer)
patches/grabit/           patches to Grabit: package/ for the program, plugin/
                          for its Noctalia plugin
secrets/                  sops-encrypted secrets (see below)
scripts/                  day-to-day helpers (+ install/ for one-time setup)
```

## Secrets (one-time, before first install)

Your login password hash is stored age-encrypted in the repo via
[sops-nix](https://github.com/Mic92/sops-nix); the decryption key lives only on
the machine (and your backups), never in git.

```
./scripts/install/001-setup-secrets.sh
```

Generates the age key, fills `.sops.yaml`, prompts for your login password and
encrypts its hash into `secrets/secrets.yaml`. Commit those two files. Keep the
age key (`key.txt`) safe and offline — it is gitignored and the installer asks
for it. Change password later by re-running the script (reusing the same key)
and rebuilding.

## Install

1. Boot the NixOS installer ISO.
2. `git clone https://github.com/elliotgsy/moe-nixos && cd moe-nixos`
3. `./scripts/install/002-install-moe-nixos.sh`

Prompts for the target disk (any path works — the installed system mounts by
partlabel, so the config is portable across machines), partitions/encrypts
(prompts for LUKS2 passphrase), generates the hardware config, copies the repo
to `/etc/nixos` on the new system, and installs the `moe-install` target
(Secure Boot off). Reboot when done.

## Enable Secure Boot (after first boot)

```
./scripts/install/003-enroll-secure-boot.sh
```

Creates sbctl keys, switches to the signed `moe` target, then prints the
firmware Setup Mode + `sbctl enroll-keys --microsoft` steps. Confirm afterwards
with `bootctl status`. From then on always use `moe`, not `moe-install`.

## Day to day

```
./scripts/rebuild.sh    # apply config changes
./scripts/update.sh     # flake update + rebuild (bleeding edge refresh)
./scripts/gc.sh         # deep clean beyond the automatic weekly nh clean
./scripts/drift.sh      # what is on this machine but not in the repo (read-only)
```
