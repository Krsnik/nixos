# Secrets

## 1 Scope

This document describes how secrets are managed in this repository.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 General

Secrets are managed with sops via sops-nix [1].

## 5 Development key

Create an age key:

```sh
mkdir -p ~/.config/sops/age
age-keygen -o ~/.config/sops/age/keys.txt
```

The file contains a private key and shall be backed up.

## Bibliography

[1] [sops-nix](https://github.com/mic92/sops-nix)

[2] EmergentMind, [NixOS Secrets Management](https://youtu.be/6EMNHDOY-wo)

[3] Vimjoyer, [NixOS Secrets Management | Sops-Nix](https://youtu.be/G5f6GC7SnhU)
