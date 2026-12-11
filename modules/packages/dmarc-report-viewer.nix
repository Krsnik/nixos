{ inputs, lib, ... }: {
  systems = lib.systems.flakeExposed;

  perSystem = { pkgs, ... }: {
    packages.dmarc-report-viewer = pkgs.rustPlatform.buildRustPackage (finalAttrs: {
      pname = "dmarc-report-viewer";
      inherit ((lib.importTOML "${finalAttrs.src}/Cargo.toml").package) version;

      src = inputs.dmarc-report-viewer;

      cargoHash = "sha256-bbKzDpyoQkyLXymr5OmKsZHOOanMkifBicQzhMkBGKQ=";

      nativeBuildInputs = [ pkgs.pkg-config ];
      buildInputs = [ pkgs.aws-lc ];

      meta = {
        description = "Standalone DMARC and SMTP TLS report viewer that reads the reports from an IMAP mailbox";
        homepage = "https://github.com/cry-inc/dmarc-report-viewer";
        license = lib.licenses.mit;
        mainProgram = "dmarc-report-viewer";
      };
    });
  };
}
