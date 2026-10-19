# Secure Boot

## 1 Scope

This document describes how Secure Boot is set up with the Limine bootloader and `sbctl`.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

### 3.1

**setup mode**

firmware state in which Secure Boot keys can be enrolled without authentication

## 4 Prerequisites

On hosts with impermanence, the `/var/lib/sbctl` directory shall be persisted.

## 5 Procedure

1. Enable Secure Boot setup mode in the firmware settings. Verify it:

   ```sh
   $ sudo bootctl status
   System:
         Firmware: n/a (n/a)
    Firmware Arch: x64
      Secure Boot: disabled (setup)
     TPM2 Support: yes
     Measured UKI: no
     Boot into FW: supported
   ```

1. Generate the Secure Boot keys:

   ```sh
   $ sudo sbctl create-keys
   Created Owner UUID 3a1fb28d-6b97-4070-8183-61a9bad6fdcb
   ✓
   Secure boot keys created!
   ```

1. Enroll the keys:

   ```sh
   $ sudo sbctl enroll-keys --microsoft --firmware-builtin
   Enrolling keys to EFI variables...
   With vendor keys from microsoft...
   With vendor certificates built into the firmware...✓
   Enrolled keys to the EFI variables!
   ```

1. Activate the NixOS configuration again, so that the bootloader module signs the boot entries. Verify it:

   ```sh
   $ sudo sbctl verify
   Verifying file database and EFI images in /boot...
   ✗ /boot/EFI/BOOT/BOOTX64.EFI is not signed
   ✓ /boot/EFI/limine/BOOTX64.EFI is signed
   ✗ /boot/EFI/nixos/98i6h7v6flxw4xrnqpb22qymlgdjdpmp-linux-6.18.38-bzImage.efi is not signed
   ✗ /boot/EFI/systemd/systemd-bootx64.efi is not signed
   ✗ /boot/limine/kernels/98i6h7v6flxw4xrnqpb22qymlgdjdpmp-linux-6.18.38-bzImage is not signed
   ```

   Only `/boot/EFI/limine/BOOTX64.EFI` needs to be signed.

1. Reboot. Secure Boot is then enabled; if not, it shall be enabled in the firmware settings. Verify it:

   ```sh
   $ sudo bootctl status
   System:
         Firmware: n/a (n/a)
    Firmware Arch: x64
      Secure Boot: enabled (user)
     TPM2 Support: yes
     Measured UKI: no
     Boot into FW: supported
   ```

NOTE Steps 2 and 3 can be skipped when `boot.loader.limine.secureBoot.autoGenerateKeys` [2] and `boot.loader.limine.secureBoot.autoEnrollKeys.enable` [3] are set to `true`. A bug [4] currently prevents this.

## 6 Additional measures

A firmware (BIOS) password should be set, otherwise Secure Boot can be disabled in the firmware settings.

## Bibliography

[1] [Secure Boot](https://wiki.nixos.org/wiki/Secure_Boot), NixOS Wiki

[2] [boot.loader.limine.secureBoot.autoGenerateKeys](https://search.nixos.org/options?channel=unstable&query=boot.loader.limine.secureBoot&type=options#show=option%253Aboot.loader.limine.secureBoot.autoGenerateKeys), NixOS options

[3] [boot.loader.limine.secureBoot.autoEnrollKeys.enable](https://search.nixos.org/options?channel=unstable&query=boot.loader.limine.secureBoot&type=options#show=option%253Aboot.loader.limine.secureBoot.autoEnrollKeys.enable), NixOS options

[4] [NixOS/nixpkgs issue 514756](https://github.com/NixOS/nixpkgs/issues/514756)
