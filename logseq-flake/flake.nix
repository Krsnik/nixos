{
  description = "Logseq for Linux: desktop client, web app, sync server and Android app";

  inputs = {
    # nixpkgs is the only dependency that matters: everything in ./modules is
    # a plain callPackage-able derivation, so this flake can move to its own
    # repository as-is.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:denful/import-tree";

    # Upstream's source, following its `nightly` tag: `nix flake update`
    # (scripts/update.sh, run daily by .woodpecker/nightly.yaml) is how the
    # packages track it. Reaches the packages as `pkgs.logseq-src`, below.
    logseq-src = {
      url = "github:logseq/logseq/nightly";
      flake = false;
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      # Every ./modules/*.nix is a flake-parts module and imports itself;
      # files whose path contains `/_` (./modules/_common.nix) are skipped,
      # which is how shared build machinery lives beside the modules without
      # being mistaken for one.
      imports = [ (inputs.import-tree ./modules) ];

      # The one thing the packages take from outside nixpkgs, as a package set
      # attribute so callPackage hands it to ./modules/_common.nix and no call
      # site changes. An overlay user outside this flake supplies it the same way.
      perSystem =
        { system, ... }:
        {
          _module.args.pkgs = import inputs.nixpkgs {
            inherit system;
            overlays = [ (_: _: { logseq-src = inputs.logseq-src; }) ];
          };
        };
    };
}
