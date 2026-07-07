{ inputs, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkUnfreeModule = { config, lib, ... }: {
      key = __curPos.file;
      options.allowedUnfreePackages = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = "Unfree packages to allow (matched by lib.getName).";
      };

      config.nixpkgs.config.allowUnfreePredicate =
        let
          allowedPkgNames = map lib.getName config.allowedUnfreePackages;
        in
        pkg: builtins.elem (lib.getName pkg) allowedPkgNames;
    };
  };
}
