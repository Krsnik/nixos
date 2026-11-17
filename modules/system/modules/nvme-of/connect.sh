# Usage: nvme-of-connect
# Settings come from the environment:
#   NQN, TRANSPORT, ADDRESS, PORT, MAX_ATTEMPTS, RETRY_DELAY
#   PORT_OPTIONS: further libnvme JSON port attributes, as a JSON object
#   HOST_NQN, DHCHAP_SECRET_FILE, DHCHAP_CTRL_SECRET_FILE (empty when unset)
#   RUNTIME_DIRECTORY (set by systemd)

# sysfs shows an unset secret as "none".
read_secret() {
  if [[ -n $1 ]]; then
    cat "$1"
  else
    echo none
  fi
}

shopt -s nullglob
fabrics_ctrls=()
for ctrl in /sys/class/nvme/nvme*; do
  [[ $(< "$ctrl/transport") == pcie ]] || fabrics_ctrls+=("$ctrl")
done

# Without a configured host NQN, use the one `nvme connect` would: that of the first existing fabrics connection,
# else libnvme's default (from the DMI or device-tree UUID, else random). Taking an existing one keeps a random default
# the same for every target, and lets the check below recognise this target's own connection.
if [[ -z $HOST_NQN ]]; then
  if ((${#fabrics_ctrls[@]})); then
    HOST_NQN=$(< "${fabrics_ctrls[0]}/hostnqn")
  else
    HOST_NQN=$(nvme show-hostnqn)
  fi
fi

want_address="traddr=$ADDRESS,trsvcid=$PORT"
want_secret=$(read_secret "$DHCHAP_SECRET_FILE")
want_ctrl_secret=$(read_secret "$DHCHAP_CTRL_SECRET_FILE")

# The stop disconnects, so a connection found here was made outside this unit,
# e.g. by an older version of it that did not disconnect on stop, or by hand.
# Keep it if it matches the configuration: reconnecting would pull the device away from
# a mount start (and its fsck) queued in the same transaction, which then fails.
# The kernel exposes each controller's settings and secrets in sysfs.
# ponytail: PORT_OPTIONS (timeouts, queues) are not compared; a restart applies them.
found=0
matches=1
for ctrl in "${fabrics_ctrls[@]}"; do
  [[ $(< "$ctrl/subsysnqn") == "$NQN" ]] || continue
  found=1
  ctrl_address=$(< "$ctrl/address")
  if [[ $(< "$ctrl/state") != live ]] ||
    [[ $ctrl_address != "$want_address" && $ctrl_address != "$want_address",* ]] ||
    [[ $(< "$ctrl/hostnqn") != "$HOST_NQN" ]] ||
    [[ $(< "$ctrl/dhchap_secret") != "$want_secret" ]] ||
    [[ $(< "$ctrl/dhchap_ctrl_secret") != "$want_ctrl_secret" ]]; then
    matches=0
  fi
done

if ((found && matches)); then
  echo "NVMe-oF target $NQN is already connected as configured; keeping the connection"
  exit 0
fi

if ((found)); then
  echo "Disconnecting NVMe-oF target $NQN: the existing connection does not match the configuration"
  nvme-of-disconnect "$NQN"
fi

# The secrets reach nvme-cli through a config file only it (root) can read: as `--dhchap-secret=` arguments,
# every local user could read them from /proc/<pid>/cmdline while nvme runs. jq gets the file names, not the values.
jq_args=(
  --arg hostnqn "$HOST_NQN"
  --arg nqn "$NQN"
  --arg transport "$TRANSPORT"
  --arg traddr "$ADDRESS"
  --arg trsvcid "$PORT"
  --argjson options "$PORT_OPTIONS"
)
# A host in the config file gets no host ID of its own, and the kernel then falls back to a random one, which it
# rejects next to existing connections of the same host NQN. So take the ID those connections already use,
# else the UUID in the NQN (as libnvme does), else libnvme's generated default.
hostid=
for ctrl in "${fabrics_ctrls[@]}"; do
  if [[ $(< "$ctrl/hostnqn") == "$HOST_NQN" ]]; then
    hostid=$(< "$ctrl/hostid")
    break
  fi
done
if [[ -z $hostid ]]; then
  if [[ $HOST_NQN == *uuid:* ]]; then
    hostid=${HOST_NQN##*uuid:}
  else
    generated=$(nvme gen-hostnqn)
    hostid=${generated##*uuid:}
  fi
fi
jq_args+=(--arg hostid "$hostid")
if [[ -n $DHCHAP_SECRET_FILE ]]; then
  jq_args+=(--rawfile key "$DHCHAP_SECRET_FILE")
else
  jq_args+=(--arg key "")
fi
if [[ -n $DHCHAP_CTRL_SECRET_FILE ]]; then
  jq_args+=(--rawfile ctrl_key "$DHCHAP_CTRL_SECRET_FILE")
else
  jq_args+=(--arg ctrl_key "")
fi

config=$RUNTIME_DIRECTORY/config.json
trap 'rm -f "$config"' EXIT
(
  umask 077
  jq --null-input "${jq_args[@]}" '
    def optional(key; value): if value == "" then {} else {(key): value} end;
    [
      {hostnqn: $hostnqn, hostid: $hostid}
      + optional("dhchap_key"; $key | rtrimstr("\n"))
      + {
        subsystems: [{
          nqn: $nqn,
          ports: [
            {transport: $transport, traddr: $traddr, trsvcid: $trsvcid}
            + $options
            + optional("dhchap_ctrl_key"; $ctrl_key | rtrimstr("\n"))
          ]
        }]
      }
    ]
  ' > "$config"
)

# Retry within a bounded window so mount dependencies keep waiting
# on one start job instead of failing after a transient first attempt.
for ((attempt = 1; attempt <= MAX_ATTEMPTS; attempt++)); do
  # Connects every controller in the file (only this one); already connected ones elsewhere are skipped.
  if nvme connect --config "$config"; then
    echo "Connected NVMe-oF target $NQN on attempt $attempt/$MAX_ATTEMPTS"
    exit 0
  fi

  if ((attempt < MAX_ATTEMPTS)); then
    echo "Connect attempt $attempt/$MAX_ATTEMPTS failed for $NQN; retrying in ${RETRY_DELAY}s"
    sleep "$RETRY_DELAY"
  fi
done

echo "Failed to connect NVMe-oF target $NQN after $MAX_ATTEMPTS attempts"
exit 1
