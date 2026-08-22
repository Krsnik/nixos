# Secure Boot

## Setup

When using an impermanence setup you need to persist the `/var/lib/sbctl` directory.

1. Enable secure boot _setup mode_ in your BIOS. Setup mode can be verified with:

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

2. Generate the secure boot keys with:

    ```sh
    $ sudo sbctl create-keys
    Created Owner UUID 3a1fb28d-6b97-4070-8183-61a9bad6fdcb
    ✓ 
    Secure boot keys created!
    ```

3. Enroll the keys with

    ```sh
    $ sudo sbctl enroll-keys --microsoft --firmware-builtin
    Enrolling keys to EFI variables...
    With vendor keys from microsoft...
    With vendor certificates built into the firmware...✓ 
    Enrolled keys to the EFI variables!
    ```

4. Reload the NixOS configuration for the bootloader module to sign the relevant entries. This can be verified with:

    ```sh
    $ sudo sbctl verify
    Verifying file database and EFI images in /boot...
    ✗ /boot/EFI/BOOT/BOOTX64.EFI is not signed
    ✓ /boot/EFI/limine/BOOTX64.EFI is signed
    ✗ /boot/EFI/nixos/98i6h7v6flxw4xrnqpb22qymlgdjdpmp-linux-6.18.38-bzImage.efi is not signed
    ✗ /boot/EFI/systemd/systemd-bootx64.efi is not signed
    ✗ /boot/limine/kernels/98i6h7v6flxw4xrnqpb22qymlgdjdpmp-linux-6.18.38-bzImage is not signed
    ```

    Only the `/boot/EFI/limine/BOOTX64.EFI` entry needs to be signed.

5. Reboot.  
   Secure boot should now be enabled by default.
   If not check the BIOS if it needs to be enabled manually.
   This can be verified with:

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

Steps 2 and 3 can be skipped when the [`boot.loader.limine.secureBoot.autoGenerateKeys`](https://search.nixos.org/options?channel=unstable&query=boot.loader.limine.secureBoot&type=options#show=option%253Aboot.loader.limine.secureBoot.autoGenerateKeys) and [`boot.loader.limine.secureBoot.autoEnrollKeys.enable`](https://search.nixos.org/options?channel=unstable&query=boot.loader.limine.secureBoot&type=options#show=option%253Aboot.loader.limine.secureBoot.autoEnrollKeys.enable) options are set to `true`.
However there is a [bug](https://github.com/NixOS/nixpkgs/issues/514756) which currently prevents this behaviour.

## Additional Security Measure

These are some additional recommended security measures to make secure boot more effective:

- Set a BIOS password

## References

- [NixOS Wiki](https://wiki.nixos.org/wiki/Secure_Boot)
