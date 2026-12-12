# Suspend Freeze Fix (FUSE / `ntfs-3g`)

A fix for intermittent system freezes when suspending (e.g., pressing `Fn + 4`)
on the Lenovo ThinkPad E14 Gen 2 running Arch Linux.

## Problem

When triggering suspend (`Fn + 4` or `systemctl suspend`), the system sometimes
freezes completely instead of going to sleep—the screen and input become
unresponsive, requiring a hard shutdown.

## Cause

By default, `systemd-sleep` freezes `user.slice` before writing to
`/sys/power/state`. If a FUSE filesystem is mounted from a user session (for
example, mounting a Windows partition from a terminal via
`sudo mount -t ntfs-3g /dev/nvme0n1p3 /mnt/win`), its FUSE daemon runs inside
`user.slice` and gets frozen along with the desktop session.

Immediately after entering suspend (`PM: suspend entry (s2idle)`), the kernel
runs `Filesystems sync` (`sync()`), which waits for the FUSE daemon to respond.
Because the FUSE daemon is already frozen in `user.slice`, this causes a
deadlock:

- `Filesystems sync` never completes, so the laptop never finishes suspending.
- `user.slice` remains frozen, leaving the desktop completely unresponsive.
- Services in `system.slice` continue running in the background until hard
  shutdown.

## Fix

Disable user session freezing in `systemd-suspend.service` using a systemd
drop-in so the kernel performs `Filesystems sync` before freezing processes
itself.

### Option 1: Copy the included drop-in

```bash
sudo mkdir -p /etc/systemd/system/systemd-suspend.service.d
sudo cp disable-freeze.conf /etc/systemd/system/systemd-suspend.service.d/
sudo systemctl daemon-reload
```

### Option 2: Create the drop-in directly

```bash
sudo systemctl edit systemd-suspend.service
```

Add:

```ini
[Service]
Environment=SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false
```

No reboot is required; the change takes effect immediately after reloading
systemd.

## Verification

Confirm the drop-in is loaded:

```bash
systemctl cat systemd-suspend.service
```

The output should include:

```ini
# /etc/systemd/system/systemd-suspend.service.d/disable-freeze.conf
[Service]
Environment=SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false
```

After suspending and resuming with a FUSE filesystem mounted, verify in the
journal that `Filesystems sync` completed cleanly:

```bash
journalctl -b -k | grep -E "PM: suspend|Filesystems sync"
```

## Notes

- If you also use `hibernate` or `suspend-then-hibernate`, apply the same
  drop-in to `systemd-hibernate.service` and
  `systemd-suspend-then-hibernate.service`.
- Alternative workarounds if you prefer keeping `user.slice` freezing enabled:
  - Unmount FUSE filesystems (`sudo umount /mnt/win`) before suspending.
  - Mount FUSE filesystems inside `system.slice` instead of `user.slice`:
    ```bash
    sudo systemd-run --system --scope mount -t ntfs-3g /dev/nvme0n1p3 /mnt/win
    ```
  - Disable Windows Fast Startup and clear the NTFS dirty bit so the in-kernel
    `ntfs3` driver can be used instead of FUSE `ntfs-3g`.
