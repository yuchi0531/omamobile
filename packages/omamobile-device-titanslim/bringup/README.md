# Titan Slim bring-up helpers (NOT installed by this package)

The files in this directory are for the **no-installer bring-up image**
(`rootfs-boot`), not for a release install. `PKGBUILD`'s `package()` does
not install them, and the package deliberately has no `install` script
(so `tools/build-rootfs` computes `KERNEL_PACKAGE=0`; the rootfs uses the
`KERNEL_OUT` module tarball, 7.3.9-titanslim+, instead of linux-omamobile).

## Verified state (2026-12-21)

- `rootfs-boot.img` in `sdc33` + `omamobile-root` (label) in `sdc41`:
  systemd 262, SSH root-by-key, SDDM; user `titan` (uid 1000, groups
  wheel/audio/input/video), hostname `titanslim`.
- SDDM autologin (`User=titan`, `Session=omarchy.desktop`) starts
  Hyprland + omamobile-shell (quickshell); the session desktop file is
  `/usr/local/share/wayland-sessions/omarchy.desktop` (also shipped at
  `/usr/share/omarchy/default/wayland-sessions/omarchy.desktop`).
  `hyprland-uwsm.desktop` and `hyprland.desktop` exist too, but the
  working bring-up tested `omarchy.desktop`.
- ufw is active; IPv4/IPv6 before chains exist and SSH is allowed on
  `usb0` only. Kernel 1030+ has the xtables matches ufw requires.

## Power-key handling (logind)

Copy `10-omamobile-power-key.conf` to
`/etc/systemd/logind.conf.d/` as
`10-omamobile-power-key.conf`. A short power press then reaches the
compositor as `XF86PowerOff`; a long press is the MT6358 PMIC hardware
reset. The image may already ship
`10-ignore-power-button.conf` (`HandlePowerKey=ignore`); both merge, and
the initramfs writes the same drop-in before switch_root anyway.

## SDDM autologin (bring-up only)

`autologin.conf` is the working example:

```
[Autologin]
User=titan
Session=omarchy.desktop
Relogin=false
```

Copy it to `/etc/sddm.conf.d/autologin.conf` and restart SDDM. On a
release install this file must come from `omamobile-firstboot` with the
owner's user and session; do not add it to the package.

## Grow the rootfs to the userdata partition

The rootfs image is 10.75 GiB but `sdc41` is about 232.8 GiB
(249,938,542,592 bytes). e2fsprogs is in the rootfs (`/usr/bin/resize2fs`,
`/usr/bin/e2fsck`, `/usr/bin/dumpe2fs`, e2fsprogs 1.47.4). On the booted
system (rootfs mounted read-write):

```sh
resize2fs -P /dev/sdc41        # estimate; 2,396,729 blocks minimum
resize2fs /dev/sdc41           # online grow; current 2,752,512 4K blocks
df -h /                        # now reports the whole userdata partition
dumpe2fs -h /dev/sdc41 | grep -E 'Block count|Block size'
```

No initramfs change is needed: our custom `initramfs/rootfs/init` has no
busybox `resize2fs`, while Omamobile's regular Alpine initramfs already
packs `e2fsprogs-extra` and resizes on first boot. For this bring-up
image the manual command above is the supported path.

## firstboot conflict

The release installer writes `/etc/omamobile/firstboot.conf` and lets
`omamobile-firstboot` create the user, SDDM autologin and the ufw setup.
The files here are only for a hand-built bring-up image without an
installer; keeping them out of `package()` avoids conflicting with that
first-boot provisioning.
