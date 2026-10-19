# VPN

## 1 Scope

This document describes how clients and subnet routes are added to the Headscale VPN.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

### 3.1

**subnet route**

route through which a node forwards traffic for a whole subnet to the other nodes of the VPN

## 4 Adding a client

### 4.1 Linux client

1. Create a user on the server:

   ```sh
   sudo headscale users create <USER>
   ```

1. Create a pre-authentication key on the server:

   ```sh
   sudo headscale preauthkeys create -e 1h -u <USER>
   ```

1. Connect the client with the key:

   ```sh
   sudo tailscale up --login-server <SERVER_URL> --authkey <KEY> --accept-routes
   ```

### 4.2 Android client

1. Install the Tailscale app [1] from F-Droid.
1. Tap the three-dot menu in the upper-right corner repeatedly until `Change server` appears.
1. Tap `Change server`, enter the full server URL and tap `Save`.
1. Tap `Sign in`. A browser opens and shows a command of the form `sudo headscale nodes register --user USERNAME --key nodekey:<KEY>`.
1. Replace `USERNAME` with the user name and run the command on the server.

## 5 Subnet routes

1. On the node that offers the route, advertise it:

   ```sh
   sudo tailscale set --advertise-routes 10.0.0.0/24
   ```

1. On the server, check that the route exists and enable it:

   ```sh
   sudo headscale routes list
   sudo headscale routes enable -r <ID>
   ```

1. On the other nodes, accept the routes:

   ```sh
   sudo tailscale set --accept-routes
   ```

Traffic to the subnet is then tunnelled through the offering node; all other traffic is unaffected.

NOTE The Android app accepts routes without further configuration.

## Bibliography

[1] [Tailscale](https://f-droid.org/packages/com.tailscale.ipn/), F-Droid

[2] [Tailscale](https://wiki.nixos.org/wiki/Tailscale), NixOS Wiki

[3] [Routes](https://headscale.net/stable/ref/routes), Headscale documentation
