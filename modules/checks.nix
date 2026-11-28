{
  inputs,
  self,
  lib,
  ...
}:
let
  declared = lib.remove "self" (lib.attrNames inputs);

  # Reads `nix-instantiate --parse` output, which has no comments and normalizes every access to
  # `(inputs).name`, `(inputs) ? name` or `inherit (inputs) a b;`. String literals are dropped first,
  # so only real expressions count; a dynamic `inputs.${x}` is not seen and shows up as unused.
  script = ''
    import json, re, subprocess, sys

    declared = set(json.loads(sys.argv[1]))
    used = set()
    for path in sys.argv[2:]:
        parsed = subprocess.run(
            ["nix-instantiate", "--parse", "--store", "dummy://", path],
            check=True, capture_output=True, text=True,
        ).stdout
        code = re.sub(r'"(?:[^"\\]|\\.)*"', '""', parsed)
        used |= set(re.findall(r"\(inputs\)(?:\.| \? )([A-Za-z0-9_'-]+)", code))
        for names in re.findall(r"inherit \(inputs\) ([^;]*);", code):
            used |= set(names.split())

    unused = sorted(declared - used)
    if unused:
        sys.exit("inputs in flake.nix that nothing uses: " + " ".join(unused))
  '';
in
{
  flake.checks = builtins.mapAttrs (
    system: deployLib: deployLib.deployChecks self.deploy
  ) inputs.deploy-rs.lib;

  perSystem = { pkgs, ... }: {
    # Deleting a module tells you which input it leaves unused.
    checks.inputs =
      pkgs.runCommand "check-inputs"
        {
          nativeBuildInputs = with pkgs; [
            nix
            python3
          ];
        }
        ''
          export HOME=$TMPDIR NIX_STATE_DIR=$TMPDIR/nix
          python3 ${pkgs.writeText "check-inputs.py" script} ${lib.escapeShellArg (builtins.toJSON declared)} \
            ${self.lib.rootPath "flake.nix"} $(find ${self.lib.rootPath "modules"} -name '*.nix')
          touch $out
        '';

    # Fails when `just follow` would add or remove a follows declaration.
    checks.follows =
      pkgs.runCommand "check-follows"
        {
          nativeBuildInputs = with pkgs; [
            flake-edit
            nixfmt
            diffutils
          ];
        }
        ''
          cp ${self.lib.rootPath "flake.nix"} flake.nix
          cp ${self.lib.rootPath "flake.lock"} flake.lock
          chmod u+w flake.nix flake.lock
          flake-edit --no-lock --non-interactive --no-cache --config ${self.lib.rootPath "flake-edit.toml"} follow
          nixfmt flake.nix
          diff -u ${self.lib.rootPath "flake.nix"} flake.nix
          touch $out
        '';
  };
}
