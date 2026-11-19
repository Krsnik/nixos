{ lib, ... }: {
  systems = lib.systems.flakeExposed;

  # `nix run path:. -- <recipe> [args]` runs the justfile with every tool its recipes need.
  perSystem = { pkgs, ... }: {
    packages.default = pkgs.writeShellApplication {
      name = "just";
      runtimeInputs = with pkgs; [
        just
        jq
        nix-prefetch-docker
        openssh
        skopeo
        ssh-to-age
      ];
      text = ''exec just "$@"'';
    };
  };
}
