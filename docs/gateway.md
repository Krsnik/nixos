# Gateway

The home router, a GL.iNet Flint 2 (GL-MT6000) with plain OpenWrt (`inventory.gateway`, `10.0.0.1`).
It is the way to the internet, the Wi-Fi and the DHCP server. It is not managed by this repository: its settings are made by hand in its web interface (<https://gateway.krsnik.at>) or over ssh:

```sh
just remote gateway
```

Its own packages on top of OpenWrt's defaults: `luci-ssl`, `luci-app-acme` and `acme-acmesh-dnsapi` (the web interface's certificate), `luci-app-attendedsysupgrade` and `owut` (upgrades).

## What This Repository Expects of It

These are declared here but have to be set up on the router by hand, for every new machine or service.

- **Static leases.** Every microVM's `mac` maps to its `ip`:

  ```sh
  nix eval --raw path:.#inventory --apply 'i: builtins.concatStringsSep "\n" (map (n: "${i.${n}.mac} ${i.${n}.ip} ${n}") (builtins.filter (n: i.${n} ? mac && i.${n} ? ip) (builtins.attrNames i)))'
  ```

  The [power meter](services/power-meter.md) needs one too (`84:0D:8E:3D:9C:70` → `10.0.0.183`). It should have no internet access: it only has to be reachable from the LAN.

- **Port forwards.** The sandboxes' `forwarded` ports (see [Micro VMs](microvms.md)); without a port, the service's module says which:

  ```sh
  nix eval --raw path:.#nixosConfigurations --apply 'hosts: builtins.concatStringsSep "\n" (builtins.concatLists (map (h: builtins.concatLists (map (s: map (n: "${s.name} ${n} ${toString s.forwarded.${n}.port}") (builtins.attrNames s.forwarded)) (builtins.filter (s: s.enable) (builtins.attrValues (h.config.sandboxes or { }))))) (builtins.attrValues hosts)))'
  ```

  The ssh forward to forgejo is also the way in when the tailnet is down.

## Back Up the Settings

System → Backup / Flash Firmware → Generate archive. Or:

```sh
(umask 077; ssh root@10.0.0.1 'sysupgrade -b -' > ~/gateway-$(date +%F).tar.gz)
```

The archive holds passwords and private keys: never commit it.

## Upgrade

Back up the settings first, have the recovery instructions below and the image on the computer, and don't deploy meanwhile: internet and Wi-Fi are gone for a few minutes. Read the release notes on <https://openwrt.org/releases/start>.

### Attended Sysupgrade

System → Attended Sysupgrade. OpenWrt's server builds an image with the installed packages; check that the new version is selected, not the running one. "Server overload" means its queue is full: try later, or build the image yourself.

### Build the Image Yourself

The ImageBuilder puts OpenWrt's prebuilt packages together, as the server does. Nothing is compiled.

```sh
version=25.12.7
mkdir -p owrt-out
podman run --rm --userns=keep-id:uid=1000,gid=1000 -v ./owrt-out:/out \
  docker.io/openwrt/imagebuilder:mediatek-filogic-$version \
  bash -c '[ -f Makefile ] || ./setup.sh; make image PROFILE=glinet_gl-mt6000 BIN_DIR=/out \
    PACKAGES="luci luci-ssl luci-app-attendedsysupgrade luci-app-acme acme-acmesh-dnsapi owut"'
sha256sum owrt-out/*-squashfs-sysupgrade.bin
```

Add packages installed since to `PACKAGES`, or they are gone after the upgrade. Run it outside this repository.

Flash the `-squashfs-sysupgrade.bin` under System → Backup / Flash Firmware → Flash image: compare the checksum, leave "Keep settings" on. If it says the image isn't supported, stop; don't force it. Never cut the power.

### Only One Package

For an urgent fix, a single package can be upgraded without a new image, if the release's feed has it:

```sh
apk update
apk upgrade uhttpd uhttpd-mod-ubus
reboot
```

The kernel and its modules only come with a new image.

### Afterwards

- System → Overview shows the new version.
- Internet, both Wi-Fi bands and DNS (blocky on homebase) work.
- The static leases and port forwards are still there.

## Recovery

If it doesn't boot, its bootloader (U-Boot) has a web page that takes an image over a cable. This removes all settings. From [GL.iNet's instructions](https://docs.gl-inet.com/router/en/4/faq/debrick/):

1. Before an upgrade, while there is internet: download the GL-MT6000's U-Boot firmware from GL.iNet's [download center](https://dl.gl-inet.com/), and have the OpenWrt image at hand.
1. Connect the computer to LAN 2, 3 or 4, not LAN 1, and give it a static address in `192.168.1.0/24`, e.g. `192.168.1.2`.
1. Hold the reset button while powering the router on, until the blue LED has flashed 6 times and turns solid white.
1. Open <http://192.168.1.1> (any VPN turned off, Tailscale too) and upload GL.iNet's firmware.
1. Flash OpenWrt from there, without keeping the settings. Only then restore the backup, which is OpenWrt's, under System → Backup / Flash Firmware.
