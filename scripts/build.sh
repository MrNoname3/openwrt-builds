#!/usr/bin/env bash
# Local build: the same build as the CI, driven by the same ci/<device>.env.
# Images go to firmware/built/16m-<version>/, plus the FULLFLASH image when a
# router backup exists under firmware/router-backup/.
#
# Knobs (environment variables):
#   DEVICE=<name>          device pin to use; required when several ci/*.env exist
#   TAG=vX.Y.Z             override the pinned OpenWrt tag (skips the
#                          OPENWRT_COMMIT check, which belongs to the pin)
#   JOBS=N                 parallel build jobs (lower it if the build OOMs)
#   OPENWRT_SRC_ROOT=dir   where source trees live
#                          (default ~/.local/share/openwrt-wr941nd)
#   DRY_RUN=1              print the resolved plan and exit, changing nothing
set -euo pipefail
shopt -s nullglob
# shellcheck source=_common.sh
source "$(dirname "${BASH_SOURCE[0]}")/_common.sh"

# --- 1. Select the device pin -------------------------------------------------
envs=("${PROJECT_DIR}"/ci/*.env)
[[ ${#envs[@]} -gt 0 ]] || { echo "[!] No device pin found under ci/." >&2; exit 1; }
if [[ -n "${DEVICE:-}" ]]; then
    ENV_FILE="${PROJECT_DIR}/ci/${DEVICE}.env"
    [[ -f "${ENV_FILE}" ]] || { echo "[!] ci/${DEVICE}.env not found." >&2; exit 1; }
elif [[ ${#envs[@]} -eq 1 ]]; then
    ENV_FILE="${envs[0]}"
else
    echo "[!] Several device pins exist; pick one with DEVICE=<name>:" >&2
    for f in "${envs[@]}"; do echo "      DEVICE=$(basename "${f}" .env) $0" >&2; done
    exit 2
fi

# --- 2. Load the pins ----------------------------------------------------------
OPENWRT_TAG=""; OPENWRT_COMMIT=""; SEED_FILE=""; DEVICE_NAME=""
# shellcheck source=/dev/null
source "${ENV_FILE}"
OPENWRT_TAG="${TAG:-${OPENWRT_TAG}}"
if [[ -z "${OPENWRT_TAG}" ]] || [[ -z "${OPENWRT_COMMIT}" ]] || [[ -z "${SEED_FILE}" ]]; then
    echo "[!] ${ENV_FILE} must set OPENWRT_TAG, OPENWRT_COMMIT and SEED_FILE." >&2; exit 1
fi

series="${OPENWRT_TAG#v}"; series="${series%.*}" # v25.12.5 -> 25.12
SRC_ROOT="${OPENWRT_SRC_ROOT:-${HOME}/.local/share/openwrt-wr941nd}"
TREE="${SRC_ROOT}/openwrt-${series}"

echo "[i] Device pin : ci/$(basename "${ENV_FILE}") (${DEVICE_NAME})"
echo "[i] OpenWrt tag: ${OPENWRT_TAG}"
echo "[i] Seed       : ${SEED_FILE}"
echo "[i] Source tree: ${TREE}"
[[ -n "${DRY_RUN:-}" ]] && { echo "[i] DRY_RUN set -- stopping before any change."; exit 0; }

# --- 3. Ensure the source tree sits at the pinned tag ---------------------------
if [[ ! -d "${TREE}/.git" ]]; then
    # Blobless, not shallow: getver.sh counts commits to derive the image's revision.
    echo "[*] Cloning OpenWrt ${OPENWRT_TAG} (blobless) ..."
    mkdir -p "${SRC_ROOT}"
    git clone --filter=blob:none --branch "${OPENWRT_TAG}" \
        https://github.com/openwrt/openwrt.git "${TREE}"
else
    git -C "${TREE}" rev-parse -q --verify "refs/tags/${OPENWRT_TAG}" >/dev/null 2>&1 \
        || git -C "${TREE}" fetch --tags --quiet origin
    # Drop the injected device block; _inner-build.sh re-adds it fresh.
    git -C "${TREE}" checkout -q -- target/linux/ath79/image/tiny-tp-link.mk 2>/dev/null || true
    if [[ -n "$(git -C "${TREE}" status --porcelain --untracked-files=no)" ]]; then
        echo "[!] ${TREE} has local modifications; refusing to switch tags over them:" >&2
        git -C "${TREE}" status --porcelain --untracked-files=no >&2
        exit 1
    fi
    git -C "${TREE}" checkout -q "${OPENWRT_TAG}"
fi
echo "[i] Tree now at: $(git -C "${TREE}" describe --tags --always)"
if [[ -z "${TAG:-}" ]]; then
    head="$(git -C "${TREE}" rev-parse HEAD)"
    if [[ "${head}" != "${OPENWRT_COMMIT}" ]]; then
        echo "[!] ${OPENWRT_TAG} resolves to ${head}, but the pin says ${OPENWRT_COMMIT}." >&2
        echo "    The upstream tag moved, or the clone is not what it should be: stopping." >&2
        exit 1
    fi
    echo "[i] Commit matches the pin: ${head}"
fi

# --- 4. Build in the container ------------------------------------------------
# Names the inputs a tree's artifacts depend on beyond what make tracks; on a
# change _inner-build.sh starts from a clean tree, as the CI's fresh clone does.
build_key="$(git -C "${TREE}" rev-parse HEAD) $(cat "${PROJECT_DIR}/Containerfile" \
    "${PROJECT_DIR}/config/${SEED_FILE}" | sha256sum | cut -d' ' -f1)"
ensure_image
echo "[*] Building firmware in container ..."
podman_run run --rm \
    --userns=keep-id \
    -v "${TREE}:/work:Z" \
    -v "${PROJECT_DIR}/config:/opt/config:ro,Z" \
    -v "${PROJECT_DIR}/scripts:/opt/scripts:ro,Z" \
    -e "JOBS=${JOBS:-}" \
    -e "SEED_FILE=${SEED_FILE}" \
    -e "BUILD_KEY=${build_key}" \
    -w /work \
    "${IMAGE}" \
    bash /opt/scripts/_inner-build.sh

# --- 5. Collect the images -------------------------------------------------------
# The inner build clears this device's old images first, so exactly one of each
# must exist; anything else means the build did not produce what it should.
OUT="${TREE}/bin/targets/ath79/tiny"
factories=("${OUT}"/*tl-wr941-v4-16m*factory.bin)
sysupgrades=("${OUT}"/*tl-wr941-v4-16m*sysupgrade.bin)
if [[ ${#factories[@]} -ne 1 ]] || [[ ${#sysupgrades[@]} -ne 1 ]]; then
    echo "[!] Expected one factory and one sysupgrade image in ${OUT}, found:" >&2
    printf '      %s\n' "${factories[@]}" "${sysupgrades[@]}" >&2
    exit 1
fi
factory="${factories[0]}"; sysupgrade="${sysupgrades[0]}"

# Rebuilding a version replaces its whole output, so no stale image or checksum
# from an earlier build of it is left next to the new ones.
dest="${PROJECT_DIR}/firmware/built/16m-${OPENWRT_TAG#v}"
mkdir -p "${dest}"
rm -f "${dest}"/*.bin "${dest}"/SHA256SUMS
for img in "${factory}" "${sysupgrade}"; do
    echo "[i] Firmware image: $(basename "${img}") ($(stat -c%s "${img}") bytes)"
    cp -f "${img}" "${dest}/"
done

# --- 6. FULLFLASH (u-boot + firmware + art), only when a router backup exists ----
# The dumps are device-unique and not in git. The newest backup's timestamped
# folder sorts last.
backups=("${PROJECT_DIR}"/firmware/router-backup/*/)
bkdir=""; arts=()
if [[ ${#backups[@]} -gt 0 ]]; then
    bkdir="${backups[-1]%/}"
    arts=("${bkdir}"/mtd*art*.bin)
fi
if [[ -n "${bkdir}" ]] && [[ -f "${bkdir}/mtd0_u-boot.bin" ]] && [[ ${#arts[@]} -gt 0 ]]; then
    uboot="${bkdir}/mtd0_u-boot.bin"
    art="${arts[0]}"
    echo "[i] Using backup: ${bkdir}"
    full="${dest}/full16-wr941nd-v4.bin"
    echo "[*] Assembling ${full} (16 MB, 0xFF-filled like erased flash) ..."
    head -c $((16 << 20)) /dev/zero | tr '\000' '\377' > "${full}"
    dd if="${uboot}"   of="${full}" bs=64k seek=0             oflag=seek_bytes conv=notrunc status=none
    dd if="${factory}" of="${full}" bs=64k seek=$((0x020000)) oflag=seek_bytes conv=notrunc status=none
    dd if="${art}"     of="${full}" bs=64k seek=$((0xFF0000)) oflag=seek_bytes conv=notrunc status=none
else
    full=""
    echo "[i] No router backup under firmware/router-backup/ -> skipping the"
    echo "    FULLFLASH image (only needed for flashrom chip writes; run"
    echo "    scripts/router-backup.sh on the machine that reaches the router)."
fi

( cd "${dest}" && sha256sum ./*.bin > SHA256SUMS )

echo
echo "[✓] Build output in ${dest}:"
ls -lh "${dest}"
if [[ -n "${full}" ]]; then
    echo
    echo "To write the new chip (only when you decide):"
    echo "  flashrom -p ch341a_spi -c <chip> -w \"${full}\""
    echo "(verify u-boot @0x0, firmware @0x20000, art @0xFF0000 first)."
fi
