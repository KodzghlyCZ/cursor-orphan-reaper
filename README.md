# cursor-orphan-reaper

Userspace reaper for **orphaned Cursor Private Workers**.

Cursor starts one `cursor-agent … worker start` daemon per project folder and often **does not stop it** when you leave that folder. Workers call `setsid`, reparent to `systemd --user`, and pile up (multi‑GB RAM). This is a known Cursor issue; a kernel module is the wrong fix.

This tool runs a small **systemd --user timer** every 5 minutes and kills only **safe orphans**.

## Safety rules

A process is killed only if **all** of these hold:

1. Command line matches `cursor-agent` + `worker start`
2. Parent is `systemd --user` (or PID 1) — detached orphan
3. PID is **not** in the process tree of a live Cursor / Electron window

Workers still attached to an open Cursor session are left alone. Stale `/tmp/cursor-agent-worker-*.sock` files are removed after a reap.

## Install (this machine)

```bash
./install.sh
```

Installs:

| Path | Role |
|------|------|
| `~/.local/lib/cursor-orphan-reaper/reap-cursor-orphans.sh` | Script |
| `~/.local/bin/reap-cursor-orphans` | Symlink |
| `~/.config/systemd/user/cursor-orphan-reaper.{service,timer}` | Timer |

Enable check:

```bash
systemctl --user status cursor-orphan-reaper.timer
journalctl --user -u cursor-orphan-reaper.service -n 50
reap-cursor-orphans --dry-run --verbose
```

## Uninstall

```bash
./uninstall.sh
```

## Manual use

```bash
reap-cursor-orphans --dry-run --verbose   # see candidates
reap-cursor-orphans                      # TERM then KILL after 3s
reap-cursor-orphans --force-after 1
```

## Why not a kernel module?

Process identity and Cursor lifecycle live in userspace. Killing by cmdline from the kernel is racey, privileged, and panic-prone. A oneshot user timer is enough.

## License

MIT
