{
  pkgs,
  lib ? pkgs.lib,
}: rec {
  mkAutostart = {
    name,
    command,
  }: {
    source = "${
      pkgs.makeDesktopItem {
        name = "${name}-autostart";
        desktopName = "${name}-autostart";
        exec = command;
        noDisplay = true;
      }
    }/share/applications/${name}-autostart.desktop";
  };

  helloWorld = pkgs.writers.writeBashBin "hello-world" {} ''
    echo "hello world"
    echo "two"
  '';

  writeAmberApplication = {
    name,
    text,
    runtimeInputs ? [],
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
        echo "export PATH="${lib.makeBinPath (runtimeInputs ++ [pkgs.bc])}:$PATH"" > "$out/bin/${name}"
        sed --in-place '1d;4d' "main.sh" # remove interpreter and date information for reproducibility
        cat "main.sh" >> "$out/bin/${name}"
        chmod +x "$out/bin/${name}"
      '';
    };

  pdf-threshold = writeAmberApplication {
    name = "pdf-threshold";
    runtimeInputs = with pkgs; [
      imagemagick
      ghostscript
    ];
    text = ''
      import { parse } from "std/text"
      import { error, echo_info } from "std/env"
      import { includes } from "std/array"
      import { file_exist, dir_exist } from "std/fs"

      fun array_len(array): Num? {
          let size = 0
          if {
              // unsupported data types
              array is Num: fail 1
              array is Bool: fail 1
              array is Null: fail 1
              array is Text: fail 1

              // cannot put all array types into type signature
              array is [Num]: loop _ in array { size += 1 }
              array is [Bool]: loop _ in array { size += 1 }
              array is [Null]: loop _ in array { size += 1 }
              array is [Text]: loop _ in array { size += 1 }
          }
          return size
      }

      fun text_len(array: Text): Num {
          return unsafe parse(unsafe $ echo {array} | wc -m $)
      }

      fun mk_tempdir(): Text {
          return unsafe $ mktemp -d $
      }

      fun rm_tempdir(tempdir: Text): Null {
          if dir_exist(tempdir):
              unsafe $ rm -r "{tempdir}" $
      }

      fun run(tempdir: Text, filename: Text, threshold: Num): Null? {
          if file_exist("./out.pdf"):
              fail 10

          $ magick -density 600 "{filename}"  "{tempdir}/output-%02d.jpg" $?
          $ magick "{tempdir}/output*.jpg" -normalize -threshold {threshold}% "{tempdir}/final-%02d.jpg" $?
          $ magick "{tempdir}/final*.jpg" "./out.pdf" $?
      }

      main (args) {
          // Parse Args //
          let help = "pdf-contrast filename [threshold = 80]"
          if {
              includes(args, "--help"): echo_info(help)
              unsafe array_len(args) < 2: echo_info(help)
              unsafe array_len(args) > 3: error("Too many arguments")
          }

          // Filename
          let filename = args[1]
          if not file_exist(filename):
              error("File '{filename}' does not exist.")

          // Threshold
          if unsafe array_len(args) < 3:
              let threshold = 80
          else:
              let threshold = parse(args[2]) failed { error("[threshold] Number expected.") }

          // Run Program //
          let tempdir = mk_tempdir()
          run(tempdir, filename, threshold) failed {
              let error_code = status
              rm_tempdir(tempdir)
              if {
                  error_code == 10: error("File 'out.pdf' already exists")
                  else: error("Program Failed!")
              }
          }
          rm_tempdir(tempdir)
      }
    '';
  };
}
