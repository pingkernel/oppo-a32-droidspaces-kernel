#!/usr/bin/env bash
# Build the DroidSpaces-enabled OPPO A32 (PDVM00 / SM4250 / bengal) kernel.
#
# Tested base: BuildVoid/oppo_a32_kernel (full official kernel + vendor +
# device sources and Snapdragon LLVM 10.0.7 / GCC 4.9 toolchain).
# Put this repo's scripts/, configs/, patches/ at the root of that package,
# or point KSRC/CLANG_BIN/GCC49_BIN at the corresponding directories.
#
# IMPORTANT:
#   * Build out-of-tree (O=...).  In-tree builds miss Kbuild's -I$(src) and
#     fail on real camera/touchscreen sources that include local headers.
#   * Do NOT run BuildVoid's build_kernel.sh unchanged: its automatic
#     ensure_vermagic_patch pins module vermagic to "4.19.152-perf" while the
#     C29 vendor modules expect "4.19.152-perf+".  Patch 0005 restores
#     UTS_RELEASE and this script checks it.
set -euo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_ROOT="${PKG_ROOT:-$(cd "$SELF_DIR/.." && pwd)}"
KSRC="${KSRC:-$PKG_ROOT/kernel/android_kernel_modules_and_devicetree_oppo_sm4250/source/android/kernel/msm-4.19}"
OUT="${OUT:-$PKG_ROOT/build}"
CLANG_BIN="${CLANG_BIN:-$PKG_ROOT/toolchain/Snapdragon-LLVM-ARM-Compiler-10.0.7-for-Android-NDK/bin}"
GCC49_BIN="${GCC49_BIN:-$PKG_ROOT/toolchain/aarch64-linux-android-4.9/bin}"
GCC_PREFIX="${GCC_PREFIX:-aarch64-linux-android-}"
CONFIG="${CONFIG:-$PKG_ROOT/configs/droidspaces.config}"
SUPPORT_LIBS="${SUPPORT_LIBS:-}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
HOSTCFLAGS="${HOSTCFLAGS:--DOPENSSL_ENGINE_STUBS}"
APPLY_PATCHES=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [--apply-patches] [--out DIR] [--help]

Environment overrides:
  KSRC          kernel source dir (default: BuildVoid package kernel tree)
  OUT           out-of-tree build dir (default: <pkg>/build)
  CLANG_BIN     clang 10.0.7 bin dir
  GCC49_BIN     GCC 4.9 aarch64 binutils bin dir
  CONFIG        kernel config (default: <pkg>/configs/droidspaces.config)
  SUPPORT_LIBS  extra LD_LIBRARY_PATH for the Snapdragon clang binary
  JOBS          parallel jobs (default: online CPUs)

--apply-patches  Apply patches/*.patch to the source before building.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --apply-patches) APPLY_PATCHES=1 ;;
    --out) OUT="$2"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

[ -d "$KSRC" ] || { echo "ERROR: kernel source not found: $KSRC" >&2; exit 1; }
[ -f "$CONFIG" ] || { echo "ERROR: config not found: $CONFIG" >&2; exit 1; }
[ -x "$CLANG_BIN/clang" ] || { echo "ERROR: clang not found: $CLANG_BIN/clang" >&2; exit 1; }
[ -x "$GCC49_BIN/${GCC_PREFIX}as" ] || {
  echo "ERROR: aarch64 binutils not found: $GCC49_BIN/${GCC_PREFIX}as" >&2; exit 1; }

if [ "$APPLY_PATCHES" = 1 ]; then
  for p in "$PKG_ROOT"/patches/*.patch; do
    [ -f "$p" ] || continue
    echo "== applying $(basename "$p")"
    patch -p1 -d "$KSRC" < "$p"
  done
fi

# The source must carry our five changes.  Fail early instead of producing a
# kernel whose module CRCs or vermagic will not match the C29 vendor modules.
check() { # file, message, grep-args...
  local file="$1" msg="$2"; shift 2
  grep -q "$@" "$KSRC/$file" || {
    echo "ERROR: $msg" >&2
    echo "       missing marker in $file; apply patches/ first (or use --apply-patches)" >&2
    exit 1
  }
}
deny() {
  local file="$1" msg="$2"; shift 2
  if grep -q "$@" "$KSRC/$file"; then
    echo "ERROR: $msg" >&2
    exit 1
  fi
}
check include/linux/sched.h "KABI SYSVIPC patch not applied" "KABI: appended after thread_struct"
check include/linux/sched/user.h "KABI POSIX_MQUEUE patch not applied" "KABI: appended so all stock fields"
check net/netfilter/xt_qtaguid.c "DroidSpaces xt_qtaguid patch not applied" "struct rtnl_link_stats64 \*stats;"
check kernel/cgroup/cgroup.c "DroidSpaces cgroup-prefix patch not applied" 'snprintf(name, CGROUP_FILE_NAME_MAX, "%s.%s", cft->ss->name, cft->name);'
check include/linux/vermagic.h "vermagic patch not applied (expected UTS_RELEASE)" 'UTS_RELEASE " "'
deny include/linux/vermagic.h "vermagic.h is still pinned to 4.19.152-perf; apply patch 0005" '"4.19.152-perf" " "'
deny net/netfilter/xt_qtaguid.c "xt_qtaguid patch not applied" "dev_get_stats(iface_entry->net_dev"

export PATH="$CLANG_BIN:$PATH"
if [ -n "$SUPPORT_LIBS" ]; then
  export LD_LIBRARY_PATH="$SUPPORT_LIBS${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
cp -f "$CONFIG" "$OUT/.config"

MAKE=(make -C "$KSRC" O="$OUT" ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu-
       CROSS_COMPILE="$GCC49_BIN/$GCC_PREFIX" TARGET_PRODUCT=bengal
       HOSTCFLAGS="$HOSTCFLAGS")

echo "== olddefconfig"
"${MAKE[@]}" olddefconfig

echo "== building Image.gz (jobs=$JOBS)"
"${MAKE[@]}" -j"$JOBS" Image.gz

IMG="$OUT/arch/arm64/boot/Image.gz"
[ -s "$IMG" ] || { echo "ERROR: build produced no $IMG" >&2; exit 1; }
echo
echo "OK: $IMG"
echo "version: $(gzip -dc "$IMG" | strings | grep -m1 'Linux version')"
echo "vermagic: $(gzip -dc "$IMG" | strings | grep -m1 'SMP preempt mod_unload modversions aarch64')"
sha256sum "$IMG"
