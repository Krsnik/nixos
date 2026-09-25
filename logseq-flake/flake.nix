{
  description = "Logseq for Linux: desktop client, web app, sync server and Android app";

  inputs = {
    # nixpkgs is the only dependency that matters: everything in ./modules is
    # a plain callPackage-able derivation, so this flake can move to its own
    # repository as-is.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:denful/import-tree";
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
    };
}
