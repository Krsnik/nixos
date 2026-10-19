# Formatting

## 1 Scope

This document specifies how the files of this repository are formatted.

## 2 Normative references

The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document.

- [Git SHA-256](sha-256.md)

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Requirements

All files shall be formatted before each deployment, because `nix flake check` runs the formatter and treats a formatting error as a failed check.

The formatter also verifies syntax.

## 5 Procedure

Run the formatter:

```sh
nix run path:.#formatter.x86_64-linux
```

NOTE 1 Bare `nix fmt` fails in this repository, see [Git SHA-256](sha-256.md).

NOTE 2 `just fmt` (alias of `just format`) regenerates the topology diagrams in `docs/topology` and then calls bare `nix fmt`, so its formatting step fails for the same reason.
