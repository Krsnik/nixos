# Energy

The Grafana dashboard "Energy" has all known power draw in one place (`modules/system/modules/monitoring/server/energy.nix`):

- **NAS CPU**: the processor of the physical machine, so it includes the work of all its VMs. The VMs can't measure their own.
- **Server GPU**: from the exporter on hypervisor-gpu.
- **PC CPU and GPU**: scraped over the tailnet (`pc-power`). While the PC is off, or not in the tailnet, it counts as nothing and raises no alert.

"Source" at the top limits everything but the power meter to the selected ones.

Its section "Power meter" shows the [power meter](power-meter.md). That is not part of the sum, as it may be plugged into anything.

The sources are the chips only. Disks, fans, mainboards, memory, screens and the power supplies' losses can only be measured at the wall.

Laptops are left out: their battery tells the consumption only while discharging.

## Prices

[Mark a time range](power-meter.md#set-the-price-for-a-time-range) with its price, and every cost on the dashboard uses it.

## Send the NAS' CPU Power

TrueNAS measures it nowhere and its settings aren't in this repository, so something on the NAS has to read the counter, which only root may. A cron job does, and pushes it to the monitoring VM once a minute. Create it once:

```sh
ssh nas 'midclt call cronjob.create "$(cat)"' <<'EOF'
{
  "description": "CPU energy to the monitoring",
  "user": "root",
  "schedule": {"minute": "*", "hour": "*", "dom": "*", "month": "*", "dow": "*"},
  "command": "bash -c 'echo \"nas.nas.rapl.package.energy_uj $(</sys/class/powercap/intel-rapl:0/energy_uj) $EPOCHSECONDS\" > /dev/tcp/10.0.0.182/9109'"
}
EOF
```

It then shows in TrueNAS under System → Advanced Settings → Cron Jobs, and is part of its configuration backup.
The dashboard shows the NAS after two or three minutes, once hypervisor is deployed.
