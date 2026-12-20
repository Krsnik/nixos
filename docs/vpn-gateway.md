# VPN Gateway

One microvm, `vpn-gateway` (`10.0.0.172`), holds one WireGuard tunnel to a VPN provider for every microvm that needs one.
The gateway also enforces the kill switch.

- A client keeps the LAN direct: NFS, NVMe-oF, homebase and the other VMs.
- All other traffic from a client goes to the gateway, because DHCP gives the client no default route via the router.
- The gateway forwards the clients only into the tunnel and drops everything else. Its `FORWARD` policy is `DROP`, and its routing table for the clients ends in a blackhole.
- If the tunnel is down, the clients' internet traffic is dropped. It never goes out through the router.
- Clients resolve through a DNS forwarder (dnsmasq) on the gateway, which only they may query. It forwards to the provider's resolver through the tunnel, so with the tunnel down DNS fails too. Clients have IPv6 turned off.
  The exception is the reverse proxy's domains (`krsnik.at`): blocky on homebase resolves those over the LAN, because the private vhosts only exist there. No other queries go to it.
- The gateway's own traffic (deploys, the tunnel itself) stays on the LAN.

## Setup

The tunnel's values are account-specific, so all of them are secrets.
They're stored in `secrets/services/vpn-gateway.sops.yaml`, and sops-nix renders the WireGuard config from them at activation.

1. At the VPN provider, create a WireGuard configuration for the gateway (Linux, any server).

1. Copy its values into the secrets file (`sops secrets/services/vpn-gateway.sops.yaml`):

   ```yaml
   tunnel:
     privateKey: <[Interface] PrivateKey>
     address: <[Interface] Address, the IPv4 one only, e.g. 10.99.0.2/32>
     publicKey: <[Peer] PublicKey>
     endpoint: <[Peer] Endpoint, an IP with port, e.g. 203.0.113.1:51820>
     dns: <the provider's resolver, from the config's DNS line or its documentation>
   ```

Changing a value reconnects the tunnel on the next deploy.

## Adding a Client

Set `vpnGateway = "vpn-gateway";` in the service's sandbox declaration (`self.lib.sandbox "<name>" { … }`).
That imports `vpn-gateway-client` into its microvm, and the gateway lets every enabled sandbox that names it through.
The gateway itself only runs while at least one enabled sandbox names it.

## Testing

On a client:

```sh
curl https://ifconfig.me   # the provider's exit IP, not your home connection's
```

Then stop the tunnel on the gateway (`systemctl stop wg-quick-wg-vpn`).
Now the same `curl` must time out, while the client can still reach the LAN, e.g. the NAS.
