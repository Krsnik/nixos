# Formatting

To auto-format the files int his project do:

```sh
nix fmt
```

or

```sh
just fmt
```

This command can also be used to verify syntax.
It is necessary to execute this before each deployment as `nix flake check` calls `nix fmt` internally and treats a formatting error as a failed check.
