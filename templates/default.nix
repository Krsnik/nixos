{}: {
  python = {
    path = ./python;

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

  zig = {
    path = ./zig;

    welcomeText = ''
      Created a Zig project.

      1. Enter an environment with the project's dependencies:
        * `nix develop`
    '';
  };
}
