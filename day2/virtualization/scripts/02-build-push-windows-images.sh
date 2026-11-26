#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="/var/poc-berlin/day2/virtualization/images"
TARGET_REGISTRY="storm4.ocp.berlin.test:5000/openshift/release"
UPSTREAM_REPO="quay.io/openshift-cnv/containerdisks"

# Quay credentials for openshift-cnv repository
QUAY_USER="wmarx"
QUAY_PASS="Orbit123!"

# Map internal OS directory name to upstream Quay container tag
declare -A WIN_IMAGES=(
  ["win2k25"]="windows2k25-cnv2-no-oobe"
  ["win2k22"]="windows2k22-cnv2-no-oobe"
  ["win2k19"]="windows2k19-cnv2-no-oobe"
  ["win10"]="windows10-cnv2-no-oobe"
  ["win11"]="windows11-cnv2-no-oobe"
)

mkdir -p "$BASE_DIR"

# 1. Authenticate to upstream Quay registry once
echo "=================================================="
echo ">>> Logging into upstream registry: quay.io"
echo "=================================================="
podman login quay.io --username "$QUAY_USER" --password "$QUAY_PASS"

for OS in "${!WIN_IMAGES[@]}"; do
  UPSTREAM_TAG="${WIN_IMAGES[$OS]}"
  UPSTREAM_IMAGE="${UPSTREAM_REPO}:${UPSTREAM_TAG}"
  LOCAL_IMAGE="${TARGET_REGISTRY}/${OS}-guest:latest"
  OS_DIR="$BASE_DIR/$OS"
  mkdir -p "$OS_DIR"

  echo "=================================================="
  echo ">>> [1/3] Pull upstream containerdisk: $UPSTREAM_IMAGE"
  echo "=================================================="
  podman pull "$UPSTREAM_IMAGE"

  echo "=================================================="
  echo ">>> [2/3] Cache disk image locally to $OS_DIR"
  echo "=================================================="
  if [ ! -f "$OS_DIR/disk.qcow2" ]; then
    # Mount container image directly to avoid "no command or entrypoint" error
    MNT=$(podman image mount "$UPSTREAM_IMAGE")
    if [ -f "$MNT/disk/disk.qcow2" ]; then
      cp "$MNT/disk/disk.qcow2" "$OS_DIR/disk.qcow2"
    elif [ -f "$MNT/disk" ]; then
      cp "$MNT/disk" "$OS_DIR/disk.qcow2"
    else
      find "$MNT" -maxdepth 3 -type f -exec cp {} "$OS_DIR/disk.qcow2" \;
    fi
    podman image unmount "$UPSTREAM_IMAGE" >/dev/null || true

    cat << 'DOCKERFILE' > "$OS_DIR/Containerfile"
FROM scratch
ADD --chown=107:107 disk.qcow2 /disk/disk.qcow2
DOCKERFILE
    echo "Extracted and cached disk.qcow2 in $OS_DIR"
  else
    echo "disk.qcow2 already cached locally, skipping extraction."
  fi

  echo "=================================================="
  echo ">>> [3/3] Tag and Push to local registry: $LOCAL_IMAGE"
  echo "=================================================="
  podman tag "$UPSTREAM_IMAGE" "$LOCAL_IMAGE"
  podman push --tls-verify=false "$LOCAL_IMAGE"

  echo ">>> Ready: $LOCAL_IMAGE"
  echo ""
done

echo "All Windows images authenticated, downloaded, cached, and pushed to $TARGET_REGISTRY."
