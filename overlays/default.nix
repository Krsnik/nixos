{inputs}: rec {
  lib = final: prev: inputs.self.lib;

  mkAutostart = final: prev: {
    mkAutostart = inputs.self.packages.${final.system}.mkAutostart;
  };

  # Explose all package overlays as one overlay
  pkgs = inputs.nixpkgs.lib.composeManyExtensions [mkAutostart];

  unstable = {
    allowUnfreePredicate ? _: false,
    allowUnfree ? false,
  }: final: prev: {
    # https://github.com/nix-community/home-manager/issues/1538#issuecomment-706627100
    unstable = import inputs.nixpkgs-unstable {
      system = final.system;
      config = {
        inherit allowUnfree allowUnfreePredicate;
      };
    };
  };

  citrix_workspace = final: prev: {
    citrix_workspace = prev.citrix_workspace.overrideAttrs {
      src =
        if final.system == "x86_64-linux"
        then ./citrix_workspace/linuxx64-24.5.0.76.tar.gz
        else throw "No matching file for '${final.system}'";
    };
  };
}
