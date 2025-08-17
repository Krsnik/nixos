{
  imagemagick,
  ghostscript,
  writeAmberApplication,
}:
writeAmberApplication {
  name = "pdf-threshold";
  runtimeInputs = [
    imagemagick
    ghostscript
  ];
  text = ''
    import { parse_number } from "std/text"
    import { echo_error, echo_info } from "std/env"
    import { array_contains } from "std/array"
    import { file_exists, dir_exists } from "std/fs"

    fun array_len(array): Num? {
        let size = 0
        if {
            // unsupported data types
            array is Num: fail 1
            array is Bool: fail 1
            array is Null: fail 1
            array is Text: fail 1

            // cannot put all array types into type signature
            array is [Num]: for _ in array { size += 1 }
            array is [Bool]: for _ in array { size += 1 }
            array is [Null]: for _ in array { size += 1 }
            array is [Text]: for _ in array { size += 1 }
        }
        return size
    }

    fun text_len(array: Text): Num {
        return trust parse_number(trust $ echo {array} | wc -m $)
    }

    fun mk_tempdir(): Text {
        return trust $ mktemp -d $
    }

    fun rm_tempdir(tempdir: Text): Null {
        if dir_exists(tempdir):
            trust $ rm -r "{tempdir}" $
    }

    fun run(tempdir: Text, filename: Text, threshold: Num): Null? {
        if file_exists("./out.pdf"):
            fail 10

        $ magick -density 600 "{filename}"  "{tempdir}/output-%02d.jpg" $?
        $ magick "{tempdir}/output*.jpg" -normalize -threshold {threshold}% "{tempdir}/final-%02d.jpg" $?
        $ magick "{tempdir}/final*.jpg" "./out.pdf" $?
    }

    main (args) {
        // Parse Args //
        let help = "pdf-contrast filename [threshold = 80]"
        if {
            array_contains(args, "--help"): echo_info(help)
            trust array_len(args) < 2: echo_info(help)
            trust array_len(args) > 3: echo_error("Too many arguments")
        }

        // Filename
        let filename = args[1]
        if not file_exists(filename):
            echo_error("File '{filename}' does not exist.")

        // Threshold
        if trust array_len(args) < 3:
            let threshold = 80
        else:
            let threshold = parse_number(args[2]) failed { echo_error("[threshold] Number expected.") }

        // Run Program //
        let tempdir = mk_tempdir()
        run(tempdir, filename, threshold) failed {
            let error_code = status
            rm_tempdir(tempdir)
            if {
                error_code == 10: echo_error("File 'out.pdf' already exists")
                else: echo_error("Program Failed!")
            }
        }
        rm_tempdir(tempdir)
    }
  '';
}
