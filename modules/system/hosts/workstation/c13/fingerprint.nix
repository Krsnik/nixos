{ self, ... }: {
  flake = {
    # The C13's fingerprint sensor sits behind the ChromeOS EC (/dev/cros_fp). Released libfprint has no driver for it;
    # the crfpmoc driver lives on a branch that is being prepared for upstream (https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/512).
    # Drop this module once a libfprint release in nixpkgs ships crfpmoc.
    nixosModules.c13-fingerprint =
      { lib, pkgs, ... }:
      let
        # The nixpkgs libfprint release this workaround was checked against.
        checkedLibfprintVersion = "1.94.100";

        libfprint-crfpmoc = pkgs.libfprint.overrideAttrs (old: {
          version = "1.94.8-unstable-2026-07-24";

          src = pkgs.fetchgit {
            url = "https://gitlab.freedesktop.org/Xelef2000/libfprint.git";
            rev = "56442591a5c302a906289f30988fb50fc3d82ed6"; # feature/crfpmoc
            hash = "sha256-Tpxsp/3VMBPZQBtuTgB7NBBxh7pZRB+vLLnN6IF9dTk=";
          };

          # Fixes for: FP_MODE replies rejected by the kernel ("Message too long"),
          # wrong poll callback signature (fprintd crash),
          # and a random seed/context per open, which makes stored prints unusable once fprintd restarts.
          patches = (old.patches or [ ]) ++ [ (self.lib.rootPath "patches/libfprint-crfpmoc-fixes.patch") ];

          # This branch has no tests/test-runner.sh.
          postPatch = ''
            patchShebangs \
              tests/unittest_inspector.py \
              tests/virtual-image.py \
              tests/umockdev-test.py \
              tests/test-generated-hwdb.sh
          '';

          # The recorded crfpmoc umockdev test expects the unpatched FP_MODE calls.
          doInstallCheck = false;
          # meson still runs the test inspector at configure time.
          nativeBuildInputs = old.nativeBuildInputs ++ old.nativeInstallCheckInputs;
        });
      in
      {
        services.fprintd.package = pkgs.fprintd.override { libfprint = libfprint-crfpmoc; };

        # Only fires once nixpkgs moves past the checked release, so it stays quiet until there is something to check.
        warnings = lib.optional (lib.versionOlder checkedLibfprintVersion pkgs.libfprint.version) ''
          c13-fingerprint: nixpkgs now has libfprint ${pkgs.libfprint.version} (this workaround was checked against ${checkedLibfprintVersion}).
          Check whether the release ships the crfpmoc driver (libfprint/drivers/crfpmoc, https://gitlab.freedesktop.org/libfprint/libfprint/-/merge_requests/512)
          and whether its seed/context and FP_MODE bugs (see patches/libfprint-crfpmoc-fixes.patch) are fixed.
          If so, drop nixosModules.c13-fingerprint and the patch; until then the override replaces it with an older libfprint.
          If not, set checkedLibfprintVersion to ${pkgs.libfprint.version}.
        '';
      };
  };
}
