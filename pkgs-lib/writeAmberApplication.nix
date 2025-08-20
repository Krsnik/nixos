{
  lib,
  stdenv,
  amber-lang,
  bc,
}:
let
  inherit (lib.strings) makeBinPath;
in
{
  name,
  text,
  runtimeInputs ? [ ],
}:
stdenv.mkDerivation {
  inherit name;
  src = builtins.toFile "main.ab" text;

  dontUnpack = true;

  nativeBuildInputs = [
    amber-lang
  ];

  buildPhase = ''
    mkdir -p $out/bin
    amber "$src" "main.sh"
    echo "export PATH="${makeBinPath (runtimeInputs ++ [ bc ])}:$PATH"" > "$out/bin/${name}"
    sed --in-place '1d;4d' "main.sh" # remove interpreter and date information for reproducibility
    cat "main.sh" >> "$out/bin/${name}"
    chmod +x "$out/bin/${name}"
  '';
}
