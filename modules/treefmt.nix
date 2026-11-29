{ inputs, ... }: {
  imports = [
    inputs.treefmt-nix.flakeModule
  ];

  perSystem = {
    treefmt = {
      # sops writes these itself, on every edit.
      settings.global.excludes = [ "secrets/*.sops.yaml" ];

      programs = {
        nixfmt.enable = true;
        mdformat.enable = true;
        yamlfmt.enable = true;
        stylua.enable = true;
      };
    };
  };
}
