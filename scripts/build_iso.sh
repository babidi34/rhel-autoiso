#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  scripts/build_iso.sh --base /path/base.iso --out /path/out.iso --ks ks/ks.cfg --profile profiles/default
  scripts/build_iso.sh --base iso/AlmaLinux-10.iso --out /path/out.iso --ks ks/ks.cfg --profile profiles/default

Options:
  --base     ISO officiel (Alma/Rocky/RHEL/CentOS Stream)
  --out      Chemin de sortie pour l'ISO genere
  --ks       Fichier Kickstart
  --profile  Dossier contenant user-data et meta-data
  --iso-url  URL de l'ISO officiel (si --base absent localement)
  --sha256   Hash sha256 attendu de l'ISO (optionnel)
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
    *) echo "Option inconnue: $1"; usage; exit 1;;
  esac
done

if [ -z "$BASE" ] || [ -z "$OUT" ] || [ -z "$KS" ] || [ -z "$PROFILE" ]; then
  usage
  exit 1
fi

if ! command -v mkksiso >/dev/null 2>&1; then
  echo "mkksiso introuvable. Installer le paquet lorax." >&2
  exit 1
fi

if [ ! -f "$KS" ]; then
  echo "Kickstart introuvable: $KS" >&2
  exit 1
fi

if [ ! -f "$PROFILE/user-data" ] || [ ! -f "$PROFILE/meta-data" ]; then
  echo "Profil incomplet (user-data ou meta-data manquant): $PROFILE" >&2
  exit 1
fi

ISO_URL=${ISO_URL_ARG:-${ISO_URL:-""}}
ISO_SHA256=${ISO_SHA256_ARG:-${ISO_SHA256:-""}}

if [ ! -f "$BASE" ]; then
  ISO_DIR=$(dirname "$BASE")
  if [ -z "$ISO_URL" ]; then
    echo "ISO introuvable: $BASE" >&2
    echo "Definir ISO_URL pour telecharger l'ISO officiel." >&2
    exit 1
  fi
  mkdir -p "$ISO_DIR"
  echo "ISO introuvable. Telechargement depuis: $ISO_URL"
  if command -v curl >/dev/null 2>&1; then
    curl -L -o "$BASE" "$ISO_URL"
  else
    wget -O "$BASE" "$ISO_URL"
  fi
fi

if [ -n "$ISO_SHA256" ]; then
  if ! command -v sha256sum >/dev/null 2>&1; then
    echo "sha256sum introuvable. Installer coreutils." >&2
    exit 1
  fi
  echo "$ISO_SHA256  $BASE" | sha256sum -c -
fi

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/cidata"
cp -a "$PROFILE/user-data" "$TMP_DIR/cidata/user-data"
cp -a "$PROFILE/meta-data" "$TMP_DIR/cidata/meta-data"

# mkksiso ajoute ks.cfg et les fichiers du seed NoCloud dans l'ISO
mkksiso \
  --ks "$KS" \
  --add "$TMP_DIR/cidata" \
  --cmdline "inst.ks=cdrom:/ks.cfg inst.text" \
  "$BASE" "$OUT"

echo "ISO genere: $OUT"
