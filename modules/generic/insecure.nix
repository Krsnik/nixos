{ inputs, ... }: {
  imports = [
    inputs.flake-parts.flakeModules.modules
  ];

  flake = {
    # nixpkgs.config is merged with recursiveUpdate, so permittedInsecurePackages set in two modules would not add up.
    modules.generic.insecure = { config, lib, ... }: {
      key = "insecure";
      options = {
        allowedInsecurePackages = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Names with version (e.g. \"electron-41.10.7\") of insecure packages to allow.";
        };
      };

      config.nixpkgs.config.permittedInsecurePackages = config.allowedInsecurePackages;
    };
  };
}
