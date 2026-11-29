# Formatting

To auto-format the files in this project do:

```sh
just fmt
```

It runs `nix run path:.#formatter.<system>`. Bare `nix fmt` doesn't work in this repo, see [SHA-256](sha-256.md).

This command can also be used to verify syntax.
It is necessary to execute this before each deployment as `nix flake check` runs the formatter and treats a formatting error as a failed check.
