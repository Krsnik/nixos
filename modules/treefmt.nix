{ inputs, ... }: {
  imports = [
    inputs.treefmt-nix.flakeModule
  ];

  perSystem = {
    treefmt = {
      programs = {
        nixfmt.enable = true;
        mdformat.enable = true;
        yamlfmt.enable = true;
        stylua.enable = true;
      };
    };
  };
}
