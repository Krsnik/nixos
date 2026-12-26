{ self, ... }: {
  flake = {
    # Container images pinned in docker-images.json, keyed by "name:tag" (update with `just pin-image`).
    # Nix fetches the image at build time, so podman never pulls from a registry.
    # `image` is a local name with the file's store hash, which podman-load-once gives the loaded image.
    lib.dockerImage =
      pkgs: image:
      let
        pin = (builtins.fromJSON (builtins.readFile (self.lib.rootPath "docker-images.json"))).${image};
        parts = builtins.match "(.*):([^:/]+)" image;
      in
      rec {
        image = "localhost/${baseNameOf (builtins.elemAt parts 0)}:${
          builtins.substring 0 32 (baseNameOf (builtins.unsafeDiscardStringContext imageFile.outPath))
        }";
        imageFile = pkgs.dockerTools.pullImage {
          inherit (pin) hash;
          imageName = builtins.elemAt parts 0;
          finalImageTag = builtins.elemAt parts 1;
          imageDigest = pin.digest;
        };
      };
  };
}
