# Usage: nvme-of-disconnect NQN
# Disconnects every controller of the subsystem NQN (a no-op when none is connected).

nvme disconnect --nqn "$1"

# Wait for udev to drop the device units, so a start that follows sees no device until the reconnect.
# Bounded and non-fatal: the connect service's stop timeout is 20s, and a stop that times out or fails
# leaves a failed unit, which makes switch-to-configuration exit non-zero and deploy-rs roll back.
udevadm settle --timeout=10 || echo "udev did not settle within 10s; continuing"
