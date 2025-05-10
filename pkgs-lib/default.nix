{
  pkgs,
  lib ? pkgs.lib,
}:
{
  mkAutostart =
    {
      name,
      command,
    }:
    {
      source = "${
        pkgs.makeDesktopItem {
          name = "${name}-autostart";
          desktopName = "${name}-autostart";
          exec = command;
          noDisplay = true;
        }
      }/share/applications/${name}-autostart.desktop";
    };

  writeAmberApplication =
    {
      name,
      text,
      runtimeInputs ? [ ],
    }:
    pkgs.stdenv.mkDerivation {
      inherit name;
      src = builtins.toFile "main.ab" text;

      dontUnpack = true;

      nativeBuildInputs = with pkgs; [
        amber-lang
      ];

      buildPhase = ''
        mkdir -p $out/bin
        amber "$src" "main.sh"
        echo "export PATH="${lib.makeBinPath (runtimeInputs ++ [ pkgs.bc ])}:$PATH"" > "$out/bin/${name}"
        sed --in-place '1d;4d' "main.sh" # remove interpreter and date information for reproducibility
        cat "main.sh" >> "$out/bin/${name}"
        chmod +x "$out/bin/${name}"
      '';
    };
}
