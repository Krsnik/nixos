{ inputs, self, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    # Container images pinned in docker-images.json, keyed by "name:tag" (update with `just pin-image`).
    # Nix fetches the image at build time, so podman never pulls from a registry.
    lib.dockerImage =
      pkgs: image:
      let
        pin = (builtins.fromJSON (builtins.readFile (self.lib.rootPath "docker-images.json"))).${image};
        parts = builtins.match "(.*):([^:/]+)" image;
      in
      {
        inherit image;
        imageFile = pkgs.dockerTools.pullImage {
          inherit (pin) hash;
          imageName = builtins.elemAt parts 0;
          finalImageTag = builtins.elemAt parts 1;
          imageDigest = pin.digest;
        };
      };
  };
}
