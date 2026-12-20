#!/bin/bash
# SPDX-License-Identifier: MIT
#
# Device entry point for the Titan Slim's boot image, called by
# `bin/omamobile images` when BOOT_METHOD=android-v2-dttable
# (work/drafts/device-titanslim/installer-plan.md §2):
#
#   device/titanslim/pack-boot.sh -k Image [-r initramfs.cpio.lz4] \
#                                 -d <board.dtb> -o outdir
#
# It does two things: it hands the packer the command line from device.conf
# (the descriptor, not the script, says what LK is told), and it checks the
# image it got back against the descriptor's geometry, so the two cannot drift.
#
# The packer itself is tools/pack-mtk-v2 (PACK_MTK_V2 overrides the path); it
# owns the header v2/dttable layout and its own verifier, and this wrapper adds
# the descriptor's values and the cross-check.

set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
conf="$here/device.conf"
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
usage() { sed -n '8,9p' "$0" | sed 's/^# //'; exit "${1:-0}"; }

KERNEL= RAMDISK= DTB= OUT=out
while [ $# -gt 0 ]; do
    case "$1" in
    -k|--kernel)  KERNEL=${2:?}; shift ;;
    -r|--ramdisk) RAMDISK=${2:?}; shift ;;
    -d|--dtb)     DTB=${2:?}; shift ;;
    -o|--out)     OUT=${2:?}; shift ;;
    -h|--help)    usage 0 ;;
    *) die "unknown option $1" ;;
    esac
    shift
done
[ -n "$KERNEL" ] && [ -n "$DTB" ] || usage 1
[ -f "$conf" ] || die "no device.conf beside $0"

# device.conf is data, not shell (docs/RELEASES.md §3): read one value with sed
# rather than sourcing it.
val() { sed -nE "s/^$1=\"?([^\"\$\\\`]*)\"?\$/\1/p" "$conf" | tail -1; }
CMDLINE=$(val CMDLINE) BASE=$(val BASE) KERNEL_OFFSET=$(val KERNEL_OFFSET)
RAMDISK_OFFSET=$(val RAMDISK_OFFSET) TAGS_OFFSET=$(val TAGS_OFFSET)
DTB_OFFSET=$(val DTB_OFFSET) PAGESIZE=$(val PAGESIZE)
[ -n "$CMDLINE" ] && [ -n "$BASE" ] && [ -n "$PAGESIZE" ] ||
    die "$conf: CMDLINE, BASE, KERNEL_OFFSET, RAMDISK_OFFSET, TAGS_OFFSET, DTB_OFFSET and PAGESIZE are required"

ROOT=$(cd -- "$here/../.." && pwd)
packer=${PACK_MTK_V2:-$ROOT/tools/pack-mtk-v2}
[ -f "$packer" ] ||
    die "no packer at $packer (tools/pack-mtk-v2 is missing), or set PACK_MTK_V2"

args=(-k "$KERNEL" -d "$DTB" -o "$OUT" --cmdline "$CMDLINE")
[ -z "$RAMDISK" ] || args+=(-r "$RAMDISK")
"$packer" "${args[@]}"

# The image against the descriptor: header v2 geometry, page size, command line
# and a dttable in the dtb section. The packer has checked its own layout; this
# is the check that the descriptor and the packer still agree.
python3 - "$OUT/boot.img" "$BASE" "$KERNEL_OFFSET" "$RAMDISK_OFFSET" \
    "$TAGS_OFFSET" "$DTB_OFFSET" "$PAGESIZE" "$CMDLINE" <<'PY'
import struct, sys
img = open(sys.argv[1], "rb").read()
base, koff, roff, toff, doff, page, cmdline = sys.argv[2:9]
base, koff, roff, toff, doff, page = (int(x, 0) for x in (base, koff, roff, toff, doff, page))
h = struct.unpack_from("<8s10I16s512s32s1024sIQIIQ", img, 0)
magic, ks, ka, rs, ra, ss, sa, tags, pg, hv, _osv, _n, cmd, _id, _e, _rds, _rdo, hsz, dsz, dsa = h
bad = [
    (magic == b"ANDROID!", f"magic {magic!r}"),
    (hv == 2, f"header_version {hv}"),
    (hsz == 1660, f"header_size {hsz}"),
    (pg == page, f"page_size {pg}, device.conf says {page}"),
    (ka == base + koff, f"kernel_addr {ka:#x}, device.conf says {base + koff:#x}"),
    (ra == (base + roff if rs else 0), f"ramdisk_addr {ra:#x}, device.conf says {base + roff:#x}"),
    (tags == base + toff, f"tags_addr {tags:#x}, device.conf says {base + toff:#x}"),
    (dsa == base + doff, f"dtb_addr {dsa:#x}, device.conf says {base + doff:#x}"),
    (sa == 0, f"second_addr {sa:#x}"),
    (cmd.rstrip(b"\0").decode() == cmdline, "cmdline differs from device.conf"),
]
dt_off = pg + -(-ks // pg) * pg + -(-rs // pg) * pg
bad.append((img[dt_off:dt_off + 4] == b"\xd7\xb7\xab\x1e",
            "the dtb section is not a dttable"))
for ok, msg in bad:
    if not ok:
        print(f"FAIL {msg}")
sys.exit(1 if [ok for ok, _ in bad if not ok] else 0)
PY
echo "ok: boot.img matches device.conf ($BASE + offsets, page $PAGESIZE, cmdline from device.conf)"
