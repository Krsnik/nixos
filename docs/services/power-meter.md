# Power Meter

A myStrom WiFi Switch v2 EU (`inventory.power-meter`), moved between devices to measure what they draw.
The monitoring VM reads it every 10 s (`modules/system/modules/monitoring/server/power-meter.nix`); Grafana shows it in the dashboard ["Energy"](energy.md), section "Power meter".

## Mark a Measurement

Hold Ctrl and drag over the graph "Power at the meter", choose "Add annotation", enter the device's name as the description and add the tag `device`.
Reload the dashboard after about a minute.

- The table "Devices" adds up a device's measurements (the same name, upper and lower case matter) within the dashboard's time range. One that is only partly in it counts with that part.
- Selecting one or more devices at the top limits the section to its measurements.

The oldest metrics are deleted once Prometheus reaches its size limit, and drop out of these numbers. Annotations are not deleted.

## Set the Price for a Time Range

The same way, with the price per kWh as the description (`0.27`) and the tag `price`.
The costs use it for that range, and the panel "Price per kWh" shows what applies when.
It applies to every cost on the dashboard, not only to the power meter's.
Edit or delete the annotation to change it.

Everywhere else the price at the top of the dashboard applies. It is not saved; its initial value is `monitoring.server.powerMeter.pricePerKWh`.

## Set the API Token

Without a token, everyone in the network can switch the relay.

1. Create it: `just generate-secrets monitoring`
1. Deploy hypervisor. The switch ignores the token until it has one itself, so the metrics go on.
1. Show it: `sops decrypt --extract '["power-meter"]["token"]' secrets/services/monitoring.sops.yaml`
1. Enter it at <http://10.0.0.183> under Settings → Advanced → Token.

A factory reset (button held for 10 s) is expected to remove the token.

## API

The requests go over plain HTTP, with the token as a header.

> Switching off cuts the power of whatever is plugged in, immediately.

```sh
token=$(sops decrypt --extract '["power-meter"]["token"]' secrets/services/monitoring.sops.yaml)
# The header comes from stdin, so the token isn't in the process list.
switch() { printf 'Token: %s' "$token" | curl -sS -H @- "$@"; }

switch http://10.0.0.183/report            # power (W), relay, temperature, energy_since_boot (Ws)
switch 'http://10.0.0.183/relay?state=1'   # on, no response body
switch 'http://10.0.0.183/relay?state=0'   # off, no response body
switch http://10.0.0.183/toggle            # toggle, returns {"relay": true|false}

# Off, and on again after 10 s (at most 3600). Only works while the switch is on.
switch 'http://10.0.0.183/power_cycle?time=10'

# On now, off after 60 s (at most 3600). mode: on, off, toggle, or none to cancel.
switch -X POST 'http://10.0.0.183/timer?mode=on&time=60'
```

A browser can't switch the relay by opening these addresses while the switch's request protection is on.

The vendor's documentation: <https://api.mystrom.ch>
