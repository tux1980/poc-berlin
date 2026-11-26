#!/usr/bin/env bash
# ==============================================================================
# Script: 01-build-push-containerdisks.sh
# Purpose: Package RHEL KVM QCOW2 images into KubeVirt containerdisks and push
#          them to the local air-gapped registry.
# Author: Red Hat POC Berlin
# ==============================================================================
set -euo pipefail

# Configuration
REGISTRY="storm4.ocp.berlin.test:5000"
REPO="openshift/release"
BASE_DIR="/var/poc-berlin/day2/virtualization"
IMAGES_DIR="${BASE_DIR}/images/rhel"
WORK_DIR="${BASE_DIR}/containerdisks"

# Matrix definition: OS_KEY:IMAGE_TAG:SOURCE_FILENAME
ENTRIES=(
  "rhel8:rhel8-guest:rhel-8.10-x86_64-kvm.qcow2"
  "rhel9:rhel9-guest:rhel-9.8-x86_64-kvm.qcow2"
  "rhel10:rhel10-guest:rhel-10.2-x86_64-kvm.qcow2"
)

echo ">>> Checking source images in ${IMAGES_DIR}..."
for entry in "${ENTRIES[@]}"; do
  IFS=":" read -r _ tag img_file <<< "${entry}"
  if [[ ! -f "${IMAGES_DIR}/${img_file}" ]]; then
    echo "ERROR: Source image file ${IMAGES_DIR}/${img_file} not found!" >&2
    exit 1
  fi
done

echo ">>> All source images verified. Starting build process..."
mkdir -p "${WORK_DIR}"

for entry in "${ENTRIES[@]}"; do
  IFS=":" read -r os_key tag img_file <<< "${entry}"
  build_dir="${WORK_DIR}/${os_key}"
  target_image="${REGISTRY}/${REPO}/${tag}:latest"

  echo "------------------------------------------------------------"
  echo ">>> Processing: ${os_key} -> ${target_image}"
  echo "------------------------------------------------------------"

  mkdir -p "${build_dir}"

  # Generate Scratch Dockerfile for KubeVirt containerdisk standard
  cat <<DOCKERFILE > "${build_dir}/Dockerfile"
FROM scratch
ADD --chown=107:107 ${img_file} /disk/disk.qcow2
DOCKERFILE

  # Copy image to build context
  cp -f "${IMAGES_DIR}/${img_file}" "${build_dir}/${img_file}"

  echo ">>> Building image with podman..."
  podman build -t "${target_image}" "${build_dir}"

  echo ">>> Pushing image to local registry..."
  podman push "${target_image}" --tls-verify=false

  # Cleanup temporary build context to avoid filling up bastion disk
  echo ">>> Cleaning temporary build context: ${build_dir}"
  rm -rf "${build_dir}"
done

echo "============================================================"
echo ">>> Containerdisk build & push completed successfully."
echo "============================================================"
