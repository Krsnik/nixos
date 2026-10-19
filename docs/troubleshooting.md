# Troubleshooting

All machines (physical and virtual) can be accessed via SSH.

To list all available machines use:

```sh
just remote
```

To connect to a machine with a login session use:

```sh
just remote <hostname>
```

To issue a one-shot command use:

```sh
just remote <hostname> <arg1> <arg2> ...
```

Example:

Enter an oci container:

```sh
just remote <hostname> sudo -u <service-user> podman exec -it <service-container> /bin/bash
```

Only pass one command per call: in `just remote <hostname> 'a; b'` only `a` runs remotely, `b` runs locally.
From a non-interactive shell, append `</dev/null` or it hangs.
