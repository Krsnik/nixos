# Upgrading NixOS releases

What to do when `nixpkgs` moves to a new release (e.g. `nixos-26.05` → `nixos-26.11`), learned from the 26.11 upgrade.

## `stateVersion` stays where it is

Every machine's `system.stateVersion` lives in [`modules/inventory.nix`](../modules/inventory.nix) (`stateVersion` per host and per microvm).
`modules/nixosConfigurations.nix` sets it for hosts (looked up by `networking.hostName`), `modules/system/modules/microvm-services.nix` for microvms (by name).

It is the release a machine's state was created with, and it must not follow the running release.
Defaults for stateful things depend on it, the PostgreSQL major version in particular.
Until 26.11 the microvms and the homebase-hardware hosts (homebase, hypervisor, hypervisor-gpu) used `config.system.nixos.release`.
On 26.11 that moved PostgreSQL from 17 to 18:

- attic and forgejo (fixed `dataDir`) refused to start: "initialized by PostgreSQL version 17, which is not compatible with this version 18".
- keycloak (default, versioned `dataDir`) silently started an empty cluster in `/var/lib/postgresql/18`; its real data stayed in `/17`.

Raising a `stateVersion` is a migration, not an upgrade step: read the release notes for everything that depends on it (`git grep stateVersion` in nixpkgs' `nixos/modules`) and migrate the data first (e.g. `pg_upgrade`).
To see which microvms depend on it at all, compare their system with two values:

```sh
nix eval --raw path:.#nixosConfigurations.hypervisor.config.microvm.vms.<name>.config --apply 'c: let t = sv: (c.extendModules { modules = [ { system.stateVersion = c.lib.mkForce sv; } ]; }).config.system.build.toplevel.drvPath; in "${t "26.05"} ${t "26.11"}"'
```

Equal paths mean independent (on 26.11: all but attic, forgejo, keycloak, which depend through PostgreSQL).

## Before deploying

- Evaluate and build every host: `nix flake check path:.` and `just build-all`.
- Check the [Home Manager release notes](https://nix-community.github.io/home-manager/release-notes/) as well: removed options fail evaluation, `home.stateVersion` changes only apply when raised.
- Bump the `home-manager` input's `release-YY.MM` branch together with `nixpkgs`, or every profile warns about the version mismatch.
- Check free space on the servers (`just remote <host> df -h /`): a release closure is several GiB.
  `nixosModules.server-nix` collects garbage weekly and during builds (`min-free`); `nixosModules.podman-prune` removes unused podman images weekly, for root and for every rootless `oci-containers` user (`podman-prune-<user>`), which `autoPrune` alone misses

## Deploying servers

- Use `deploy --boot` and reboot for a release jump on hypervisor instead of `switch`: switching live re-executes systemd across a major version (260 → 262 on 26.11) and restarts every microvm, which can hit their stop timeout.
- Never start a second deploy while one is still running. The second one fails with `Could not acquire lock`, and deploy-rs then rolls the profile back while the first switch is still activating the new system.
- A new Nix migrates the store database the first time it runs as root, during a switch in the bootloader step, and needs exclusive access to the store for that.
  `attic-watch-store` keeps a nix-daemon connection open forever, so a pre-switch check stops it first (see [Nix cache](nix-cache.md)).
  If a deploy still hangs at `waiting for exclusive access to the Nix store...`, look for another long-lived nix-daemon client.

## Workstations

- `sudo nixos-rebuild boot` (the `nrb` alias) needs a real terminal for the password, not Claude Code's `!` prefix.
- VS Code settings are a read-only home-manager file: when VS Code reports "Unable to write into user settings", it is migrating a setting whose type changed; `extensions.autoUpdate` became `"on"`/`"off"` in VS Code 1.125 and is chosen by version in `modules/home/configuration/vscode.nix`.
- GNOME 51 + NVIDIA `legacy_580` crashed GDM (black screen) until nixpkgs carried the mutter patch (`nixos-26.11` from `dd3cfca`); debug such crashes with a headless shell: `dbus-run-session -- gnome-shell --headless --wayland --virtual-monitor 1280x720`.
