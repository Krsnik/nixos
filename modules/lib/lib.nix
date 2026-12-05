{ lib, ... }: {
  # flake.lib, defined across files. raw: the functions are taken as they are, not merged into (as `anything` would).
  options.flake.lib = lib.mkOption {
    type = lib.types.lazyAttrsOf lib.types.raw;
    default = { };
  };
}
