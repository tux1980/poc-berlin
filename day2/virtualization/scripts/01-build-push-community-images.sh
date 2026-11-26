#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="/var/poc-berlin/day2/virtualization/images"
REGISTRY="storm4.ocp.berlin.test:5000/openshift/release"

declare -A IMAGES=(
  ["ubuntu-22.04"]="https://cloud-images.ubuntu.com/releases/22.04/release/ubuntu-22.04-server-cloudimg-amd64.img"
  ["debian-12"]="https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-amd64.qcow2"
  ["opensuse-15.6"]="https://download.opensuse.org/distribution/leap/15.6/appliances/openSUSE-Leap-15.6-Minimal-VM.x86_64-Cloud.qcow2"
  ["freebsd-15.1"]="https://download.freebsd.org/releases/VM-IMAGES/15.1-RELEASE/amd64/Latest/FreeBSD-15.1-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz"
)

mkdir -p "$BASE_DIR"

for OS in "${!IMAGES[@]}"; do
  URL="${IMAGES[$OS]}"
  OS_DIR="$BASE_DIR/$OS"
  mkdir -p "$OS_DIR"
  cd "$OS_DIR"

  RAW_FILE="$(basename "$URL")"

  echo "=================================================="
  echo ">>> [1/3] Download: $OS ($RAW_FILE)"
  echo "=================================================="
  if [ ! -f "$RAW_FILE" ] && [ ! -f "disk.qcow2" ]; then
    curl -fL -o "$RAW_FILE" "$URL"
  else
    echo "Datei existiert bereits lokal, Download übersprungen."
  fi

  # Entpacken, falls komprimiert (.xz)
  if [[ "$RAW_FILE" == *.xz ]]; then
    echo ">>> Entpacke XZ-Archiv..."
    unxz -f -k "$RAW_FILE"
    RAW_FILE="${RAW_FILE%.xz}"
  fi

  # Standardisiere Dateiname für Containerdisk
  if [ ! -f "disk.qcow2" ]; then
    cp "$RAW_FILE" "disk.qcow2"
  fi

  echo "=================================================="
  echo ">>> [2/3] Baue Containerdisk: $OS"
  echo "=================================================="
  cat << 'DOCKERFILE' > Containerfile
FROM scratch
ADD --chown=107:107 disk.qcow2 /disk/disk.qcow2
DOCKERFILE

  podman build -t "${REGISTRY}/${OS}-guest:latest" -f Containerfile .

  echo "=================================================="
  echo ">>> [3/3] Push in lokale Registry: $OS"
  echo "=================================================="
  podman push --tls-verify=false "${REGISTRY}/${OS}-guest:latest"

  echo ">>> Fertig: ${REGISTRY}/${OS}-guest:latest"
  echo ""
done

echo "Alle Community-Images erfolgreich gebaut und gepusht."
