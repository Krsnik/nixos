{}: {
  python = {
    path = ./python;

    description = "A flake template for a Python program unsing poetry.";

    welcomeText = ''
      Created a Python project with poetry.

      1. Change your information in `/pyproject.toml`.

      2. Generate a `.lock` file:
        * `nix develop`
        * `poetry lock`
        * `exit`

      3. Enter an environment with the project's dependencies:
        * `nix develop`
    '';
  };

  typst = {
    path = ./typst;

    description = "A flake template for a typeset PDF with Typst.";

    welcomeText = ''
      Created a minimal Typst project.

      * Compile with:
        * `nix build .#example1`

      * Watch with:
        * `nix run .#example1`

      * Enter an environment with the project's dependencies:
        * `nix develop .#example`
    '';
  };

  zig = {
    path = ./zig;

    description = "A flake template for a Zig program.";

    welcomeText = ''
      Created a Zig project.

      1. Enter an environment with the project's dependencies:
        * `nix develop`
    '';
  };
}
