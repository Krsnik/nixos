{ inputs, ... }: {
  imports = [
    inputs.flake-parts.flakeModules.modules
  ];

  flake = {
    modules.generic.unfree = { config, lib, ... }: {
      key = "unfree";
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
