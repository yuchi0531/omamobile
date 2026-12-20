<!-- SPDX-License-Identifier: MIT -->
# Unihertz Titan Slim (`titanslim`) — bring-up notes (draft)

Status: **draft, nothing has run on the phone.** This file is written to
`work/drafts/device-titanslim/` for integration into `device/titanslim/` and
`packages/omamobile-device-titanslim/`. Every claim below is either a fact read
out of an upstream source (cited) or marked unconfirmed.

Hardware (from the analyses in `work/analysis/`, not from a mainline tree):

- Unihertz Titan Slim: MediaTek MT6771 (4x Cortex-A73 + 4x Cortex-A53, Mali-G72
  MP3), PMIC MT6358, stock Android 11 (the pocket deviceinfo's `os_version 11`).
  RAM size and storage capacity are not verified here; storage hangs off the
  SoC's MSDC controllers (the stock FDT has `msdc@11230000`/`msdc@11240000`).
- Display: 768 x 1280 portrait, RGB888, 4 DSI lanes, R63308 (ZMK42) panel with
  the panel's driver in the vendor kernel only (`panel-r63308.md`).
- Keyboard: AW9523B I2C controller, 8x8 scan done by the vendor driver
  (`aw9523-key.md`). This is a QWERTY slab phone, so the keyboard is the
  primary input.
- The stock device tree is `mediatek,mt6771`; its `pwrap@1000d000` holds
  `mt6358-pmic` (`mediatek,mt6358-pmic`) with `mt6358regulator`,
  `mt635x-auxadc`, `mt6358_rtc` and `mt6358_misc` children, and no keys node
  (decoded from `upstream/unihertz-titanslim-pocket/TitanSlim-mt6771.dtb`).
  The power key's node has to be written into our board DTS.

## Boot chain

- **One set of boot partitions.** No `boot_a`/`boot_b`, no `_a`/`_b` anywhere;
  the phone is single-slot (CONTRIBUTING.md:67-83, "Phones without A/B slots").
  `boot` is 32 MiB (`deviceinfo-TitanSlim:25`,
  `deviceinfo_bootimg_partition_size=33554432`).
- **Image format:** Android boot image header v2, page 2048, kernel `Image.gz`,
  the device tree wrapped in a MediaTek `dttable` (AOSP `dt_table_header`,
  magic `0xd7b7ab1e`, one entry) in the header's dtb field. Empty
  `recovery_dtbo`. Load addresses: kernel `0x40080000`, ramdisk `0x55000000`,
  tags and dtb `0x54000000` (`deviceinfo-TitanSlim:14-20`; the pocket port
  flashes exactly this).
- **Which device tree:** the stock `TitanSlim-mt6771.dtb` is the vendor FDT
  (`/model = "mt6771"`) in a dttable. Our mainline board DTS does not exist yet;
  the dttable the packer builds carries whatever board DTB `omamobile kernel`
  produced (`device.conf`'s `DTB`).
- **fastboot:** stock's LK provides it, and the pocket port's instructions are
  `fastboot flash boot out/boot.img` and `fastboot reboot recovery` with TWRP
  installed (`upstream/unihertz-titanslim-pocket/README.md`, Install section).
  Whether this phone's fastboot has `flash`, `getvar partition-size:boot` and
  `reboot bootloader` like a Qualcomm one is **unconfirmed**; check in the
  bootloader before the first flash.
- **Command line:** LK takes `bootopt` from the boot image's cmdline
  (`deviceinfo-TitanSlim:11`). The stock FDT's `/chosen bootargs` has no
  bootopt, which is how we know LK, not the FDT, passes it.

## What exists, what does not

| Piece | State |
|---|---|
| Boot image geometry, dttable format, packer | Done and verified off-device: `work/drafts/pack-boot.sh` + `work/analysis/boot-image.md` (header v2, dttable byte-identical to stock's `TitanSlim-mt6771.dtb` except page padding) |
| `device.conf` | **Accepted by `bin/omamobile` and by the installer path**: `images`, `flash` and `push` (header v2 + dttable, bare `boot`), and `tools/install-phone`/`tools/make-bundle`/`tools/bundle-manifest` with manifest format 3 (`INSTALL_SLOT=single`). The guided installer and the on-phone updater still refuse it (Phase C) |
| Board DTS, display, touch, keyboard, USB, storage on mainline | **Not done.** `mt6771.dtsi` exists in `build/linux`, but there is no board file and no panel/touch/keyboard driver |
| `packages/omamobile-device-titanslim` | **Not written.** Nothing in the rootfs is board-tuned yet |
| Kernel fragment | `kernel.config` here; it reproduces today's `build/linux/.config` MTK lines (merge check in `installer-plan.md` §8) |
| AVB footer | Not wired; stock's rollback index and security patch unread (`installer-plan.md` §7) |
| `INSTALL_SLOT=single` | Set. Manifest format 3 is implemented (`tools/install-phone`, `tools/make-bundle`, `tools/bundle-manifest`, `tests/install-phone-single`); the guided installer still refuses the install (Phase C) |

## Before the first flash (single slot: there is no stock fallback)

1. **Install TWRP** (the pocket port's instruction is to have a custom recovery
   first) and boot it once. Everything below is read-only.
2. **Dump `boot` and keep it off GitHub:**
   `adb shell 'dd if=/dev/block/by-name/boot of=/tmp/stock-boot.img'` (MTK also
   exposes `/dev/block/platform/bootdevice/by-name/boot`; check which exists),
   `adb pull /tmp/stock-boot.img`, then `sha256sum` it. This file is the way
   back and must be readable from the laptop that will flash.
3. **Back up every other partition but `userdata`** as CONTRIBUTING.md:67-83
   requires (radio/NV partitions first: MT6771's `nvram`, `nvdata`, `persist`,
   `protect1`/`protect2`; the exact GPT names are **unconfirmed** and must be
   read with `ls -l /dev/block/by-name` on the phone). Until
   `tools/nv-backup` knows this phone's `NV_PARTS`, do it by hand and store it
   outside the repository.
4. Record `fastboot getvar all` (bootloader version, `partition-size:boot`,
   `unlocked`) and keep the output with the backup.

## Way back (stock boot + a wiped userdata)

1. Boot the bootloader (buttons: **unconfirmed** for this phone; the MTK/Unihertz
   usual is power off, then hold Volume Down + Power, or `adb reboot bootloader`
   from TWRP).
2. `fastboot flash boot stock-boot.img` — **unsuffixed `boot`**, never `boot_a`
   or `boot_b` (this LK ignores slot names or errors).
3. Format `userdata` (TWRP: Wipe, or `make_ext4fs`/`mke2fs` on
   `/dev/block/by-name/userdata`) so the stock Android that comes back starts
   with a clean data partition. Our root is ext4 with the `omamobile-root`
   label and the initramfs' growth step; stock needs it erased, not repaired.
4. If any other partition was written, restore it from the backup of step 3. Do
   not relock the bootloader with a non-stock boot image (CONTRIBUTING.md:60).
5. Boot stock Android once and confirm it starts before flashing Omamobile
   again. If the phone does not come back from step 1, the buttons plus a full
   stock firmware restore (SP Flash Tool / Unihertz's firmware package) are the
   last resort; that is a **single-slot** phone, so nothing else is left.

## Open questions that must be answered before a supported install

1. **cmdline after LK.** `console=tty0` and `console=ttyMT3,921600n1` in
   `device.conf`'s `CMDLINE` are ours, not stock's (stock's only has bootopt and
   Android props). Read `/proc/cmdline` on the first boot; if ttyMT3 is not the
   mainline port name, drop it and use `console=tty0` alone.
2. **`Image.gz` accepted.** Stock's own boot image carried a gzipped kernel
   (`upstream/unihertz-titanslim-pocket/build.sh:123`), so this is likely, but
   our 39 MB mainline `Image` only fits 32 MiB compressed. If LK refuses gzip,
   the kernel must shrink or the boot image must move to another partition
   (none known).
3. **AVB.** Whether LK verifies `boot` against `vbmeta` and refuses an image
   with no footer (upstream Halium always added one). Read stock's `vbmeta`
   descriptors on the phone before deciding.
4. **`bootopt`.** Keep the stock string (`64S3,32N2,64N2`) for the first boot;
   change it only after reading the stock LK's strings on the phone.
5. **Fastboot capabilities** (see above) and whether `reboot bootloader` /
   `reboot recovery` exist; the installer's way back assumes the buttons.

## Order of work (Stage 3)

1. Patches that make the descriptor loadable and the installer slotless
   (`installer-plan.md` §2-§6). Nothing is flashed until these exist.
2. Board DTS + `kernel.config` build; boot it with `fastboot boot` if this LK
   supports it (unconfirmed) before anything is written.
3. First `boot` write by hand (TWRP or `docker`-free `fastboot flash boot`),
   with the stock image one `fastboot flash boot` away.
4. Display, touch, keyboard (`panel-r63308.md`, `aw9523-key.md` drafts), then
   USB networking, then the device package.
