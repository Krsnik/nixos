{ inputs, ... }: {
  imports = [
    inputs.treefmt-nix.flakeModule
  ];

  perSystem = { self', ... }: {
    treefmt = {
      programs = {
        nixfmt.enable = true;
        mdformat.enable = true;
        yamlfmt.enable = true;
      };
    };
  };
}
