# Usage: nvme-of-prune [DESIRED_NQN...]
# Disconnects every NVMe-oF connection whose subsystem is not one of the given NQNs.

shopt -s nullglob

declare -A desired=()
for nqn in "$@"; do
  desired[$nqn]=1
done

for ctrl in /sys/class/nvme/nvme*; do
  # A controller disappears from sysfs once a disconnect of its subsystem has removed it.
  transport=$(< "$ctrl/transport") || continue
  # Local PCIe drives are listed here too; only fabrics connections are ours to manage.
  [[ $transport != pcie ]] || continue
  nqn=$(< "$ctrl/subsysnqn") || continue

  if [[ -z ${desired[$nqn]+x} ]]; then
    echo "Disconnecting stale NVMe-oF target: $nqn"
    nvme-of-disconnect "$nqn"
  fi
done
