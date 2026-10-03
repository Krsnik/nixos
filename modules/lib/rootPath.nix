{ inputs, self, ... }: {
  imports = [
    inputs.flake-parts-lib-module.flakeModule
  ];

  flake = {
    # NOTE: "${self}/<path>" depends on the whole flake source, so any repo change would change every consumer.
    # builtins.path copies just this file into its own store path.
    lib.rootPath = path: builtins.path { path = "${self}/${path}"; };
  };
}
