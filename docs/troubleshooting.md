# Troubleshooting

## 1 Scope

This document describes how machines are accessed for troubleshooting.

## 2 Normative references

There are no normative references in this document.

## 3 Terms and definitions

No terms and definitions are listed in this document.

## 4 Access

All physical and virtual machines can be accessed over SSH.

List all machines:

```sh
just remote
```

Open a login session on a machine:

```sh
just remote <hostname>
```

Run a single command on a machine:

```sh
just remote <hostname> <arg1> <arg2> ...
```

EXAMPLE Enter an OCI container:

```sh
just remote <hostname> sudo -u <service-user> podman exec -it <service-container> /bin/bash
```

NOTE 1 Arguments are split before they are sent, so in `just remote <hostname> 'a; b'` only `a` runs on the remote machine and `b` runs locally. One command should be passed per call.

NOTE 2 When run from a non-interactive shell, standard input should be redirected (`</dev/null`), otherwise the command can hang.
