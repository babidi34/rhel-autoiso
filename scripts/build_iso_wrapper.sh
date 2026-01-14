#!/usr/bin/env bash
set -euo pipefail

# Wrapper that detects the OS and uses Docker if necessary
# Usage is identical to build_iso.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

# Check if mkksiso is available natively
if command -v mkksiso >/dev/null 2>&1; then
    echo "mkksiso available, running natively..."
    exec "$SCRIPT_DIR/build_iso.sh" "$@"
fi

# Otherwise, use Docker or Podman
CONTAINER_CMD=""
if command -v podman >/dev/null 2>&1; then
    CONTAINER_CMD="podman"
elif command -v docker >/dev/null 2>&1; then
    CONTAINER_CMD="docker"
else
    echo "Error: mkksiso not available and no container runtime (docker/podman) found." >&2
    echo "" >&2
    echo "Solutions:" >&2
    echo "  1. On Fedora/RHEL/AlmaLinux/Rocky: dnf install lorax" >&2
    echo "  2. On Debian/Ubuntu: install docker or podman" >&2
    echo "     apt install docker.io   # or podman" >&2
    exit 1
fi

IMAGE_NAME="rhel-autoiso-builder"

# Build the image if it doesn't exist
if ! $CONTAINER_CMD image exists "$IMAGE_NAME" 2>/dev/null; then
    echo "Building Docker/Podman image..."
    $CONTAINER_CMD build -t "$IMAGE_NAME" "$PROJECT_DIR"
fi

# Convert relative paths to absolute for mounting
declare -a ARGS=()
declare -a MOUNTS=()

while [ "$#" -gt 0 ]; do
    case "$1" in
        --base|--out|--ks|--profile)
            ARGS+=("$1")
            shift
            if [ "$#" -gt 0 ]; then
                # Convert to absolute path
                ABS_PATH="$(cd "$(dirname "$1")" 2>/dev/null && pwd)/$(basename "$1")" 2>/dev/null || ABS_PATH="$1"
                ARGS+=("/workspace/$(basename "$1")")

                # Add parent directory to mounts
                PARENT_DIR="$(dirname "$ABS_PATH")"
                if [ -d "$PARENT_DIR" ]; then
                    MOUNTS+=("-v" "$PARENT_DIR:/workspace/$(basename "$PARENT_DIR"):z")
                elif [ -f "$ABS_PATH" ]; then
                    MOUNTS+=("-v" "$ABS_PATH:/workspace/$(basename "$1"):z")
                fi
                shift
            fi
            ;;
        *)
            ARGS+=("$1")
            shift
            ;;
    esac
done

# Mount the complete project
MOUNTS+=("-v" "$PROJECT_DIR:/workspace:z")

echo "Running via $CONTAINER_CMD..."
$CONTAINER_CMD run --rm --privileged \
    "${MOUNTS[@]}" \
    "$IMAGE_NAME" \
    "${ARGS[@]}"
