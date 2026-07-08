{ inputs, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.mkUnfreeModule = { config, lib, ... }: {
      key = __curPos.file;
      options = {
        allowedUnfreePackageNames = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Names of unfree packages to allow.";
        };
      };

      config.nixpkgs.config.allowUnfreePredicate =
        pkg: builtins.elem (lib.getName pkg) config.allowedUnfreePackageNames;
    };
  };
}
