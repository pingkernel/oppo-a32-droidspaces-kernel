#!/usr/bin/env bash
# Replace only the kernel section of a stock/Magisk-patched boot image.
# Keeps the base ramdisk, dtb and cmdline.  Requires magiskboot.
#
# Example:
#   scripts/pack-boot.sh --base boot-magisk-stock.img \
#       --image Image.gz --out boot-ds.img
#
# If your magiskboot is an ARM binary (extracted from the phone/AnyKernel3),
# run it through qemu-arm:
#   --magiskboot "qemu-arm /path/to/magiskboot"
set -euo pipefail

BASE=""
IMAGE=""
OUT=""
EXTRA_CMDLINE=""
MAGISKBOOT="${MAGISKBOOT:-magiskboot}"
WORKDIR=""

usage() {
  cat <<EOF
Usage: $(basename "$0") --base BOOT.IMG --image Image.gz --out OUT.IMG [options]
  --base BOOT.IMG        stock or Magisk-patched boot image (ramdisk+dtb source)
  --image Image.gz       kernel to insert
  --out OUT.IMG          output boot image
  --extra-cmdline TEXT   append TEXT to the boot image cmdline (e.g. "oops=panic")
  --magiskboot CMD       command to run magiskboot (default: magiskboot)
  --workdir DIR          scratch dir (default: alongside OUT)
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift ;;
    --image) IMAGE="$2"; shift ;;
    --out) OUT="$2"; shift ;;
    --extra-cmdline) EXTRA_CMDLINE="$2"; shift ;;
    --magiskboot) MAGISKBOOT="$2"; shift ;;
    --workdir) WORKDIR="$2"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

[ -n "$BASE" ] && [ -n "$IMAGE" ] && [ -n "$OUT" ] || { usage >&2; exit 2; }
[ -f "$BASE" ] || { echo "missing base boot image: $BASE" >&2; exit 1; }
[ -s "$IMAGE" ] || { echo "missing kernel image: $IMAGE" >&2; exit 1; }
BASE="$(cd "$(dirname "$BASE")" && pwd)/$(basename "$BASE")"
IMAGE="$(cd "$(dirname "$IMAGE")" && pwd)/$(basename "$IMAGE")"
read -r -a MB <<< "$MAGISKBOOT"
command -v "${MB[0]}" >/dev/null 2>&1 || { echo "magiskboot runner not found: ${MB[0]}" >&2; exit 1; }

MADE_WORKDIR=0
if [ -z "$WORKDIR" ]; then
  WORKDIR="$(dirname "$OUT")/.pack-work-$$"
  MADE_WORKDIR=1
fi
mkdir -p "$WORKDIR"
mkdir -p "$(dirname "$OUT")"
OUT_ABS="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
cd "$WORKDIR"

cp "$BASE" boot-base.img
"${MB[@]}" unpack boot-base.img > unpack.log 2>&1
cp kernel stock-kernel.raw
cp ramdisk.cpio stock-ramdisk.cpio
cp dtb stock-dtb
gzip -dc "$IMAGE" > kernel.raw

ver="$(strings kernel.raw | grep -m1 'Linux version' || true)"
echo "kernel: $ver"
case "$ver" in
  *4.19.152-perf+*) ;;
  *) echo "ERROR: kernel release is not 4.19.152-perf+" >&2; exit 1 ;;
esac
case "$ver" in
  *'clang version 10.0.7 for Android NDK'*) ;;
  *) echo "ERROR: kernel was not built with clang 10.0.7 for Android NDK" >&2; exit 1 ;;
esac
strings kernel.raw | grep -q '4.19.152-perf+ SMP preempt mod_unload modversions aarch64' || {
  echo "ERROR: expected module vermagic string not found" >&2; exit 1; }

cp kernel.raw kernel
"${MB[@]}" repack boot-base.img out.img > repack.log 2>&1

if [ -n "$EXTRA_CMDLINE" ]; then
  python3 - "$EXTRA_CMDLINE" <<'PY'
import struct, sys
extra = sys.argv[1].strip().encode()
d = bytearray(open('out.img', 'rb').read())
assert struct.unpack_from('<I', d, 40)[0] == 2, 'need boot image header v2'
field = d[64:64+512]
old = bytes(field).split(b'\0')[0]
new = old + (b' ' + extra if extra else b'')
assert len(new) < 512, 'cmdline too long'
d[64:64+512] = new + b'\0' * (512 - len(new))
open('out.img', 'wb').write(d)
print('cmdline:', new.decode())
PY
else
  echo "cmdline: $(python3 -c 'import sys;d=open("out.img","rb").read();print(d[64:64+512].split(b"\0")[0].decode())')"
fi

# verify that only the kernel changed
mkdir -p verify
cp out.img verify/boot.img
( cd verify && "${MB[@]}" unpack boot.img >/dev/null 2>&1 )
cmp -s verify/ramdisk.cpio stock-ramdisk.cpio || { echo "ERROR: ramdisk changed" >&2; exit 1; }
cmp -s verify/dtb stock-dtb || { echo "ERROR: dtb changed" >&2; exit 1; }
cmp -s verify/kernel stock-kernel.raw && { echo "ERROR: kernel is still stock" >&2; exit 1; }

base_size=$(stat -c%s boot-base.img)
out_size=$(stat -c%s out.img)
echo "size: base=$base_size out=$out_size"
if [ "$out_size" -gt "$base_size" ]; then
  echo "ERROR: output boot image is larger than the base image" >&2; exit 1
fi
cp -f out.img "$OUT_ABS"
echo "wrote $OUT_ABS"
sha256sum "$OUT_ABS"
if [ "$MADE_WORKDIR" = 1 ]; then
  cd /
  rm -rf "$WORKDIR"
fi
