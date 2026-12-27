# VPN Setup

## Server

Headscale runs on homebase (`vpn-server.nix`), at `https://vpn.krsnik.at`.

Its ACL policy is in the same file:

- kristian's devices (workstations, phone, homebase) may reach everything, the LAN route included.
- The vps joins tagged `tag:vps` and may open only two kinds of connections: mail to the mailserver at home (`tag:mail:25`), and its journal and probes to the monitoring VM (`tag:monitoring:3100`, `:9090`).
  It faces the internet, so a break-in there must not reach the LAN behind homebase.
  Anything else it should reach needs its own rule.
- The mail VM joins tagged `tag:mail`, only to send through the vps (`tag:vps:2525`).
- The monitoring VM joins tagged `tag:monitoring`, only to scrape the vps (`tag:vps:*`).
  Their tailnet addresses are `tailnetIp` in `modules/inventory.nix`.

## Add a NixOS machine

NixOS machines join on their own (`nixosModules.tailnet-client`):
when a machine isn't logged in (first boot, reinstall, lost `/var/lib/tailscale`), it signs in with a pre-auth key from sops.

- Workstations and homebase share the key in `secrets/shared/tailnet.sops.yaml`.
  A new workstation can read it once it is declared with its `age` in the inventory and `just secrets-sync` ran.
- The vps has its own key, tagged `tag:vps`, in `secrets/hosts/vps.sops.yaml`.
- The monitoring VM has its own key, tagged `tag:monitoring`, in `secrets/services/monitoring.sops.yaml`; the mail VM likewise (`tag:mail`, `mail.sops.yaml`).

Their tailscale settings are in the config (`services.tailscale.extraSetFlags`), applied on every start,
so changes made by hand don't last; among them the node's MagicDNS name (`--hostname`, the NixOS hostname),
`--accept-routes` on the workstations and `--accept-dns=false` on the vps.

Once in the tailnet, a machine never needs the key again, and its node doesn't expire.

### Key expiry

The pre-auth keys are valid for **one year** (created 2026-12-15, so they expire around **2027-12-15**).
An expired key doesn't disconnect anything; it only stops machines from joining.
Before it runs out, or once a machine fails to join, create new ones and deploy:

```sh
just new-tailnet-keys
```

`sudo headscale preauthkeys list` on homebase shows the keys and their expiry.

## Add a machine by hand

1. Create a user on the server

   ```sh
   sudo headscale users create <USER>
   ```

1. Generate the preauthkey on the server:

   ```sh
   sudo headscale preauthkeys create -e 1h -u <USER>
   ```

1. Use the key to connect a client

   ```sh
   sudo tailscale up --login-server <SERVER_URL> --authkey <KEY> --accept-routes
   ```

## Android Phone

- Download the [Tailscale](https://f-droid.org/packages/com.tailscale.ipn/) app from F-Droid.
- Click on the upper-right 3-dots menu several times until the option `Change server` appears.
- Click on `Change server` and enter the full url.
- Click `Save`.
- Click `Sign in`.
  This will open a browser and give a command like this:
  `sudo headscale nodes register --user USERNAME --key nodekey:<KEY>`
- Replace `USERNAME` with the right username and enter it on the server.

## Configure a subnet route

homebase advertises the LAN (`10.0.0.0/8`) declaratively (`--advertise-routes` in `vpn-server.nix`),
the policy's `autoApprovers` approve it, and the workstations accept it (`--accept-routes`).

- Check that the route exists and is approved with
  `sudo headscale nodes list-routes`
- A route the policy doesn't cover needs approving by hand:
  `sudo headscale nodes approve-routes -i <ID> -r <ROUTE>`
- On a node that joined by hand, enable the routes with
  `sudo tailscale set --accept-routes`

On the Tailscale Android app the routing should work automatically.

Now all traffic should flow normally except for calls to the specified subnet, which get tunneled through the node offering itself as the server.

## References

- [NixOS Wiki - Tailscale](https://wiki.nixos.org/wiki/Tailscale)
- [Headscale Documentation](https://headscale.net/stable/ref/routes)
