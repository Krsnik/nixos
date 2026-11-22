{
  inputs,
  config,
  lib,
  ...
}:
{
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    lib.filterShellBySupportedSystems = system: {
      any = shell: {
        # config.flake, not self: self.devShells is the output this filter produces (infinite recursion).
        enable =
          lib.elem system.attrName
            config.flake.devShells.${system.attrName}.${shell.attrName}.passthru.supportedSystems;
      };
    };
  };
}
