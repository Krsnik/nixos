{
  self,
  nixpkgs,
  nixpkgs-unstable,
}:
rec {
  lib = final: prev: self.lib;

  mkAutostart = final: prev: {
    mkAutostart = self.pkgs-lib.${prev.stdenv.hostPlatform.system}.mkAutostart;
  };

  writeAmberApplication = final: prev: {
    writeAmberApplication = self.pkgs-lib.${prev.stdenv.hostPlatform.system}.writeAmberApplication;
  };

  pdf-threshold = final: prev: {
    pdf-threshold = self.packages.${prev.stdenv.hostPlatform.system}.pdf-threshold;
  };

  marked = final: prev: {
    marked = self.packages.${prev.stdenv.hostPlatform.system}.marked;
  };

  # Expose all package overlays as one overlay
  pkgs = nixpkgs.lib.composeManyExtensions [
    mkAutostart
    writeAmberApplication
    pdf-threshold
    marked
  ];

  unstable = final: prev: {
    # https://github.com/nix-community/home-manager/issues/1538#issuecomment-706627100
    unstable = import nixpkgs-unstable {
      inherit (prev) config;
      inherit (prev.stdenv.hostPlatform) system;
    };
  };

  # TODO: marked as broken
  # citrix_workspace = final: prev: {
  #   citrix_workspace = prev.citrix_workspace.overrideAttrs {
  #     src =
  #       if prev.stdenv.hostPlatform.system == "x86_64-linux" then
  #         ./citrix_workspace/linuxx64-24.5.0.76.tar.gz
  #       else
  #         throw "No matching file for '${prev.stdenv.hostPlatform.system}'";
  #   };
  # };
}
