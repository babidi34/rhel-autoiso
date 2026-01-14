#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  scripts/build_iso.sh --base /path/base.iso --out /path/out.iso --ks ks/ks.cfg --profile profiles/default
  scripts/build_iso.sh --base iso/AlmaLinux-10.iso --out /path/out.iso --ks ks/ks.cfg --profile profiles/default

Options:
  --base     Official ISO (Alma/Rocky/RHEL/CentOS Stream)
  --out      Output path for the generated ISO
  --ks       Kickstart file
  --profile  Folder containing user-data and meta-data
  --iso-url  URL of the official ISO (if --base not found locally)
  --sha256   Expected sha256 hash of the ISO (optional)
USAGE
}

BASE=""
OUT=""
KS=""
PROFILE=""
ISO_URL_ARG=""
ISO_SHA256_ARG=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2;;
    --out) OUT="$2"; shift 2;;
    --ks) KS="$2"; shift 2;;
    --profile) PROFILE="$2"; shift 2;;
    --iso-url) ISO_URL_ARG="$2"; shift 2;;
    --sha256) ISO_SHA256_ARG="$2"; shift 2;;
    -h|--help) usage; exit 0;;
    *) echo "Unknown option: $1"; usage; exit 1;;
  esac
done

if [ -z "$BASE" ] || [ -z "$OUT" ] || [ -z "$KS" ] || [ -z "$PROFILE" ]; then
  usage
  exit 1
fi

if ! command -v mkksiso >/dev/null 2>&1; then
  echo "mkksiso not found. Install the lorax package." >&2
  exit 1
fi

if [ ! -f "$KS" ]; then
  echo "Kickstart not found: $KS" >&2
  exit 1
fi

if [ ! -f "$PROFILE/user-data" ] || [ ! -f "$PROFILE/meta-data" ]; then
  echo "Incomplete profile (user-data or meta-data missing): $PROFILE" >&2
  exit 1
fi

ISO_URL=${ISO_URL_ARG:-${ISO_URL:-""}}
ISO_SHA256=${ISO_SHA256_ARG:-${ISO_SHA256:-""}}

if [ ! -f "$BASE" ]; then
  ISO_DIR=$(dirname "$BASE")
  if [ -z "$ISO_URL" ]; then
    echo "ISO not found: $BASE" >&2
    echo "Set ISO_URL to download the official ISO." >&2
    exit 1
  fi
  mkdir -p "$ISO_DIR"
  echo "ISO not found. Downloading from: $ISO_URL"
  if command -v curl >/dev/null 2>&1; then
    curl -L -o "$BASE" "$ISO_URL"
  else
    wget -O "$BASE" "$ISO_URL"
  fi
fi

if [ -n "$ISO_SHA256" ]; then
  if ! command -v sha256sum >/dev/null 2>&1; then
    echo "sha256sum not found. Install coreutils." >&2
    exit 1
  fi
  echo "$ISO_SHA256  $BASE" | sha256sum -c -
fi

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/cidata"
cp -a "$PROFILE/user-data" "$TMP_DIR/cidata/user-data"
cp -a "$PROFILE/meta-data" "$TMP_DIR/cidata/meta-data"

# mkksiso adds ks.cfg and NoCloud seed files into the ISO
mkksiso \
  --ks "$KS" \
  --add "$TMP_DIR/cidata" \
  --cmdline "inst.ks=cdrom:/ks.cfg inst.text" \
  "$BASE" "$OUT"

echo "ISO generated: $OUT"
