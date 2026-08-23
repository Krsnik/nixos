# Secrets

Secrets are managed with sops via [sops-nix](https://github.com/mic92/sops-nix).

## Development Key

Create a _age_ key with:

```sh
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
```

The file contains a private key.
Back it up!

## References

- [NixOS Secrets Management](https://youtu.be/6EMNHDOY-wo) by [EmergentMind](https://www.youtube.com/@Emergent_Mind)
- [NixOS Secrets Management | Sops-Nix](https://youtu.be/G5f6GC7SnhU) by [Vimjoyer](https://www.youtube.com/@vimjoyer)
