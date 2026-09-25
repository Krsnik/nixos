{
  description = "Logseq for Linux: desktop client, web app, sync server and Android app";

  inputs = {
    # nixpkgs is the only dependency that matters: everything here is a plain
    # callPackage-able derivation, so this flake can move to its own
    # repository as-is.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      # One module per package, each registering its own output; ./common.nix
      # is shared build machinery, not a module.
      imports = [
        ./desktop.nix
        ./webapp.nix
        ./sync.nix
        ./android.nix
        ./checks.nix
      ];
    };
}
