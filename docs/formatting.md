# Formatting

To auto-format the files in this project do:

```sh
nix run path:.#formatter.x86_64-linux
```

Bare `nix fmt` (and `just fmt`, which calls it) doesn't work in this repo, see [SHA-256](sha-256.md).

This command can also be used to verify syntax.
It is necessary to execute this before each deployment as `nix flake check` runs the formatter and treats a formatting error as a failed check.
