# VPN Setup

## Server

## Add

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

On the node offering the subnet routes do

- `sudo tailscale set --advertise-routes 10.0.0.0/24`
- Check that the route exists with
  `sudo headscale nodes list-routes`
- `sudo headscale nodes approve-routes -i <ID> -r 10.0.0.0/24`
- On the other nodes enable the routes with
  `sudo tailscale set --accept-routes`

On the Tailscale Android app the routing should work automatically.

Now all traffic should flow normally except for calls to the specified subnet, which get tunneled through the node offering itself as the server.

## References

- [NixOS Wiki - Tailscale](https://wiki.nixos.org/wiki/Tailscale)
- [Headscale Documentation](https://headscale.net/stable/ref/routes)
