#!/usr/bin/env bash
set -euo pipefail

# Validate Kickstart and cloud-init files before build
# Usage: scripts/validate.sh --ks ks/ks.cfg --profile profiles/default

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

ERRORS=0
WARNINGS=0

log_ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; ((WARNINGS++)) || true; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; ((ERRORS++)) || true; }

usage() {
  cat <<'USAGE'
Usage:
  scripts/validate.sh --ks ks/ks.cfg --profile profiles/default
  scripts/validate.sh --ks ks/ks.cfg                           # Validate only kickstart
  scripts/validate.sh --profile profiles/default               # Validate only profile

Options:
  --ks       Kickstart file to validate
  --profile  cloud-init profile folder to validate
  --strict   Fail on warnings
USAGE
}

KS=""
PROFILE=""
STRICT=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --ks) KS="$2"; shift 2;;
    --profile) PROFILE="$2"; shift 2;;
    --strict) STRICT=1; shift;;
    -h|--help) usage; exit 0;;
    *) echo "Unknown option: $1"; usage; exit 1;;
  esac
done

if [ -z "$KS" ] && [ -z "$PROFILE" ]; then
  usage
  exit 1
fi

# =============================================================================
# Kickstart validation
# =============================================================================
validate_kickstart() {
  local ks_file="$1"
  echo "=== Kickstart validation: $ks_file ==="

  if [ ! -f "$ks_file" ]; then
    log_error "File not found: $ks_file"
    return
  fi

  # Check basic syntax with ksvalidator if available
  if command -v ksvalidator >/dev/null 2>&1; then
    if ksvalidator "$ks_file" 2>/dev/null; then
      log_ok "Kickstart syntax valid (ksvalidator)"
    else
      log_error "Invalid Kickstart syntax"
    fi
  else
    log_warn "ksvalidator not available (pykickstart package). Syntax validation skipped."
  fi

  # Check required directives
  local required_directives=("lang" "keyboard" "timezone" "rootpw" "clearpart" "part")
  for directive in "${required_directives[@]}"; do
    if grep -qE "^${directive}[[:space:]]" "$ks_file"; then
      log_ok "Directive present: $directive"
    else
      log_error "Missing directive: $directive"
    fi
  done

  # Check installation source
  if grep -qE "^(cdrom|url|nfs|harddrive|liveimg)" "$ks_file"; then
    log_ok "Installation source defined"
  else
    log_error "No installation source (cdrom, url, nfs, harddrive, liveimg)"
  fi

  # Check %packages section
  if grep -q "^%packages" "$ks_file"; then
    log_ok "Section %packages present"
    if grep -q "cloud-init" "$ks_file"; then
      log_ok "cloud-init included in packages"
    else
      log_warn "cloud-init not included (required if using cloud-init profiles)"
    fi
  else
    log_error "Section %packages missing"
  fi

  # Check root password
  if grep -qE "^rootpw[[:space:]]+--lock" "$ks_file"; then
    log_ok "Root locked (security best practice)"
  elif grep -qE "^rootpw[[:space:]]+--plaintext" "$ks_file"; then
    log_error "Root password in plaintext (use --iscrypted or --lock)"
  elif grep -qE "^rootpw[[:space:]]" "$ks_file"; then
    log_ok "Root password defined"
  fi

  # Check SELinux
  if grep -qE "^selinux[[:space:]]+--enforcing" "$ks_file"; then
    log_ok "SELinux in enforcing mode"
  elif grep -qE "^selinux[[:space:]]+--permissive" "$ks_file"; then
    log_warn "SELinux in permissive mode (recommended: enforcing)"
  elif grep -qE "^selinux[[:space:]]+--disabled" "$ks_file"; then
    log_warn "SELinux disabled (not recommended)"
  fi

  # Check firewall
  if grep -qE "^firewall[[:space:]]+--enabled" "$ks_file"; then
    log_ok "Firewall enabled"
  elif grep -qE "^firewall[[:space:]]+--disabled" "$ks_file"; then
    log_warn "Firewall disabled (not recommended in production)"
  fi

  # Check LVM partitioning
  if grep -qE "^(volgroup|logvol)" "$ks_file"; then
    log_ok "LVM partitioning detected"
  else
    log_warn "No LVM (recommended for flexibility)"
  fi

  # Check /boot/efi for UEFI
  if grep -qE "^part.*/boot/efi" "$ks_file"; then
    log_ok "EFI partition present (UEFI support)"
  else
    log_warn "No EFI partition (UEFI boot not supported)"
  fi

  echo ""
}

# =============================================================================
# cloud-init validation
# =============================================================================
validate_cloudinit() {
  local profile_dir="$1"
  echo "=== cloud-init validation: $profile_dir ==="

  # Check required files
  if [ ! -f "$profile_dir/user-data" ]; then
    log_error "Missing file: $profile_dir/user-data"
    return
  else
    log_ok "user-data present"
  fi

  if [ ! -f "$profile_dir/meta-data" ]; then
    log_error "Missing file: $profile_dir/meta-data"
    return
  else
    log_ok "meta-data present"
  fi

  local userdata="$profile_dir/user-data"
  local metadata="$profile_dir/meta-data"

  # Check cloud-config header
  if head -1 "$userdata" | grep -q "^#cloud-config"; then
    log_ok "Header #cloud-config present"
  else
    log_error "Header #cloud-config missing in first line of user-data"
  fi

  # Validate YAML syntax if python available
  if command -v python3 >/dev/null 2>&1; then
    if python3 -c "import yaml; yaml.safe_load(open('$userdata'))" 2>/dev/null; then
      log_ok "YAML syntax valid (user-data)"
    else
      log_error "Invalid YAML syntax (user-data)"
    fi
    if python3 -c "import yaml; yaml.safe_load(open('$metadata'))" 2>/dev/null; then
      log_ok "YAML syntax valid (meta-data)"
    else
      log_error "Invalid YAML syntax (meta-data)"
    fi
  else
    log_warn "python3 not available. YAML validation skipped."
  fi

  # Check instance-id in meta-data
  if grep -q "instance-id:" "$metadata"; then
    log_ok "instance-id defined in meta-data"
  else
    log_error "instance-id missing in meta-data"
  fi

  # Check user definitions
  if grep -qE "^users:" "$userdata"; then
    log_ok "Section users defined"

    # Check SSH keys
    if grep -q "ssh_authorized_keys:" "$userdata" || grep -q "ssh-authorized-keys:" "$userdata"; then
      if grep -qE "PLACEHOLDER|CHANGEME|AAAA_" "$userdata"; then
        log_warn "Placeholder SSH key detected (replace with a real key)"
      else
        log_ok "SSH keys defined"
      fi
    else
      log_warn "No SSH keys defined (remote access impossible without password)"
    fi
  else
    log_warn "No users defined (only root will be available)"
  fi

  # Check hostname
  if grep -qE "^hostname:" "$userdata" || grep -q "local-hostname:" "$metadata"; then
    log_ok "Hostname defined"
  else
    log_warn "Hostname not defined"
  fi

  # Detect dangerous commands in runcmd
  if grep -q "runcmd:" "$userdata"; then
    if grep -qE "rm[[:space:]]+-rf[[:space:]]+/" "$userdata"; then
      log_error "Dangerous command detected: rm -rf /"
    fi
    if grep -qE "chmod[[:space:]]+777" "$userdata"; then
      log_warn "777 permissions detected (not recommended)"
    fi
    if grep -qE "curl.*\|.*sh" "$userdata" || grep -qE "wget.*\|.*sh" "$userdata"; then
      log_warn "Remote script execution detected (verify the source)"
    fi
  fi

  echo ""
}

# =============================================================================
# Execution
# =============================================================================
echo "================================================"
echo "  rhel-autoiso configuration validation"
echo "================================================"
echo ""

if [ -n "$KS" ]; then
  validate_kickstart "$KS"
fi

if [ -n "$PROFILE" ]; then
  validate_cloudinit "$PROFILE"
fi

# Summary
echo "================================================"
echo "  Summary"
echo "================================================"
if [ "$ERRORS" -eq 0 ] && [ "$WARNINGS" -eq 0 ]; then
  echo -e "${GREEN}Validation successful with no errors or warnings.${NC}"
  exit 0
elif [ "$ERRORS" -eq 0 ]; then
  echo -e "${YELLOW}Validation completed: $WARNINGS warning(s), 0 error(s).${NC}"
  if [ "$STRICT" -eq 1 ]; then
    exit 1
  fi
  exit 0
else
  echo -e "${RED}Validation failed: $ERRORS error(s), $WARNINGS warning(s).${NC}"
  exit 1
fi
