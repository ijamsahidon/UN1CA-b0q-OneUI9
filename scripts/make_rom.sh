#!/usr/bin/env bash
#
# Master UN1CA-b0q-OneUI9 ROM Build Pipeline
#
# Pipeline Stages:
#   1. Download / verify SOURCE (Galaxy S26 Ultra One UI 9) & TARGET (Galaxy S22 Ultra One UI 8) firmware
#   2. Extract Odin tarballs & dynamic super.img partitions
#   3. Assemble WORK_DIR:
#        - system, product, system_ext from SOURCE (SM-S948B One UI 9 / Android 17)
#        - vendor, odm, vendor_dlkm, boot/vendor_boot/dtbo from TARGET (SM-S908E b0q SM8450)
#        - optics & prism multi-CSC base
#   4. Apply floating_feature.xml & debloat configs
#   5. Execute patch modules in order: unica/patches -> unica/mods -> platform/sm8450/patches -> target/b0q/patches
#   6. Build EROFS/EXT4 images & verify dynamic partition budget against b0q super size
#   7. Package & sign TWRP-flashable ZIP + SHA-256 checksum
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/module_utils.sh"
# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/build_utils.sh"
# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/smali_utils.sh"

REQUIRE_ENV
# shellcheck disable=SC1091
source "${OUT_DIR}/config.sh"

START_TS="$(date +%s)"
SOURCE_TAG="$(FW_TAG "${SOURCE_FIRMWARE}")"
TARGET_TAG="$(FW_TAG "${TARGET_FIRMWARE}")"
export SOURCE_TAG TARGET_TAG

if [[ "${SKIP_PREPARE:-0}" != "1" ]]; then
LOG_STEP "Stage 1/7: Downloading & extracting SOURCE (${SOURCE_NAME})"
bash "${SRC_DIR}/scripts/download_fw.sh" SOURCE
bash "${SRC_DIR}/scripts/extract_fw.sh" SOURCE

LOG_STEP "Stage 2/7: Downloading & extracting TARGET (${TARGET_NAME})"
bash "${SRC_DIR}/scripts/download_fw.sh" TARGET
bash "${SRC_DIR}/scripts/extract_fw.sh" TARGET

LOG_STEP "Stage 3/7: Assembling hybrid One UI 9 / b0q work_dir"
rm -rf "${WORK_DIR}"
mkdir -p "${WORK_DIR}/configs"

# Copy OS partitions from Galaxy S26 Ultra (SOURCE)
for part in system product system_ext; do
    if [[ -d "${FW_DIR}/${SOURCE_TAG}/${part}" ]]; then
        LOG_INFO "Staging SOURCE ${part} (S26 Ultra One UI 9)..."
        cp -a "${FW_DIR}/${SOURCE_TAG}/${part}" "${WORK_DIR}/${part}"
        [[ -f "${FW_DIR}/${SOURCE_TAG}/configs/fs_config-${part}" ]] && \
            cp -f "${FW_DIR}/${SOURCE_TAG}/configs/fs_config-${part}" "${WORK_DIR}/configs/"
        [[ -f "${FW_DIR}/${SOURCE_TAG}/configs/file_contexts-${part}" ]] && \
            cp -f "${FW_DIR}/${SOURCE_TAG}/configs/file_contexts-${part}" "${WORK_DIR}/configs/"
    fi
done

# Copy Hardware/HAL partitions from Galaxy S22 Ultra Snapdragon (TARGET)
for part in vendor odm vendor_dlkm optics prism; do
    if [[ -d "${FW_DIR}/${TARGET_TAG}/${part}" ]]; then
        LOG_INFO "Staging TARGET ${part} (S22 Ultra b0q SM8450)..."
        cp -a "${FW_DIR}/${TARGET_TAG}/${part}" "${WORK_DIR}/${part}"
        [[ -f "${FW_DIR}/${TARGET_TAG}/configs/fs_config-${part}" ]] && \
            cp -f "${FW_DIR}/${TARGET_TAG}/configs/fs_config-${part}" "${WORK_DIR}/configs/"
        [[ -f "${FW_DIR}/${TARGET_TAG}/configs/file_contexts-${part}" ]] && \
            cp -f "${FW_DIR}/${TARGET_TAG}/configs/file_contexts-${part}" "${WORK_DIR}/configs/"
    fi
done

INSTALL_FRAMEWORKS

LOG_STEP "Stage 4/7: Applying target floating_feature & debloat lists"
if [[ -f "${SRC_DIR}/target/${TARGET_CODENAME}/sff.sh" ]]; then
    # shellcheck disable=SC1090
    source "${SRC_DIR}/target/${TARGET_CODENAME}/sff.sh"
fi
if [[ -f "${SRC_DIR}/target/${TARGET_CODENAME}/debloat.sh" ]]; then
    # shellcheck disable=SC1090
    source "${SRC_DIR}/target/${TARGET_CODENAME}/debloat.sh"
fi

_RUN_MODULE_DIR() {
    local base_dir="$1"
    [[ -d "${base_dir}" ]] || return 0
    for mod in "${base_dir}"/*; do
        [[ -d "${mod}" && -f "${mod}/customize.sh" ]] || continue
        local mod_name
        mod_name="$(basename "${mod}")"
        if [[ -f "${mod}/module.prop" ]]; then
            local enabled
            enabled="$(awk -F= '/^enabled=/{print $2}' "${mod}/module.prop" | tr -d '\r')"
            if [[ "${enabled}" == "0" || "${enabled}" == "false" ]]; then
                LOG_WARN "Skipping disabled module: ${mod_name}"
                continue
            fi
        fi
        LOG_STEP "Applying module: ${base_dir#"${SRC_DIR}/"}/${mod_name}"
        MODPATH="${mod}"
        export MODPATH
        # shellcheck disable=SC1090
        source "${mod}/customize.sh"
    done
}

LOG_STEP "Stage 5/7: Running UN1CA, Platform (${TARGET_PLATFORM}), and Target (${TARGET_CODENAME}) patches"
_RUN_MODULE_DIR "${SRC_DIR}/unica/patches"
_RUN_MODULE_DIR "${SRC_DIR}/unica/mods"
_RUN_MODULE_DIR "${SRC_DIR}/platform/${TARGET_PLATFORM}/patches"
_RUN_MODULE_DIR "${SRC_DIR}/target/${TARGET_CODENAME}/patches"

# Stamp ROM build identification properties
BUILD_DATE="$(date +%Y%m%d)"
GIT_REV="$(git -C "${SRC_DIR}" rev-parse --short=8 HEAD 2>/dev/null || echo "localdev")"
SET_PROP "system" "ro.unica.version" "${ROM_VERSION}-${GIT_REV}"
SET_PROP "system" "ro.unica.codename" "${ROM_CODENAME}"
SET_PROP "system" "ro.unica.target" "${TARGET_CODENAME}"
SET_PROP "system" "ro.unica.base" "SM-S948B-OneUI9"
else
    LOG_WARN "SKIP_PREPARE=1: reusing existing patched ${WORK_DIR}"
    BUILD_DATE="$(date +%Y%m%d)"
    GIT_REV="$(git -C "${SRC_DIR}" rev-parse --short=8 HEAD 2>/dev/null || echo "localdev")"
fi

if [[ "${LOW_DISK_MODE:-0}" == "1" ]]; then
    LOG_INFO "LOW_DISK_MODE=1: removing extracted SOURCE firmware cache to free disk space..."
    rm -rf "${FW_DIR:?}/${SOURCE_TAG:?}"
fi

# Optional developer breakpoint before repacking
if [[ "${UNICA_BREAKPOINT:-0}" == "1" ]]; then
    LOG_WARN "Breakpoint active: inspect ${WORK_DIR}, then press ENTER to continue repacking..."
    read -r
fi

LOG_STEP "Stage 6/7: Building ${TARGET_OS_FILE_SYSTEM} partition images"
IMG_OUT="${TMP_DIR}/images"
ZIP_STAGE="${TMP_DIR}/zip_stage"
rm -rf "${IMG_OUT}" "${ZIP_STAGE}"
mkdir -p "${IMG_OUT}" "${ZIP_STAGE}"

DYNAMIC_PARTS=(system system_ext product vendor odm vendor_dlkm)
BUILT_PARTS=()
for part in "${DYNAMIC_PARTS[@]}"; do
    if [[ -d "${WORK_DIR}/${part}" ]]; then
        BUILD_PARTITION_IMAGE "${part}" "${IMG_OUT}/${part}.img"
        BUILT_PARTS+=("${part}")
    fi
done

GENERATE_DYNAMIC_PARTITIONS_OP_LIST "${IMG_OUT}" "${ZIP_STAGE}/dynamic_partitions_op_list" "${BUILT_PARTS[@]}"
BUILD_SUPER_EMPTY "${ZIP_STAGE}/unsparse_super_empty.img" "${BUILT_PARTS[@]}"

# Copy/patch kernel images (NEVER flash stock vbmeta.img, and keep stock ext4 optics/prism intact on b0q)
if [[ -d "${FW_DIR}/${TARGET_TAG}/images" ]]; then
    if [[ -f "${FW_DIR}/${TARGET_TAG}/images/dtbo.img" ]]; then
        cp -f "${FW_DIR}/${TARGET_TAG}/images/dtbo.img" "${ZIP_STAGE}/dtbo.img"
    fi
    if [[ -f "${FW_DIR}/${TARGET_TAG}/images/boot.img" ]]; then
        PATCH_BOOT_PROCA \
            "${FW_DIR}/${TARGET_TAG}/images/boot.img" \
            "${ZIP_STAGE}/boot.img"
    fi
    if [[ -f "${FW_DIR}/${TARGET_TAG}/images/vendor_boot.img" ]]; then
        PATCH_VENDOR_BOOT_FSTAB \
            "${FW_DIR}/${TARGET_TAG}/images/vendor_boot.img" \
            "${ZIP_STAGE}/vendor_boot.img" \
            "${TARGET_OS_FILE_SYSTEM:-erofs}"
    fi
fi

if [[ "${LOW_DISK_MODE:-0}" == "1" ]]; then
    LOG_INFO "LOW_DISK_MODE=1: removing work_dir and target firmware cache before Brotli compression..."
    rm -rf "${WORK_DIR}" "${FW_DIR:?}/${TARGET_TAG:?}"
fi

for part in "${BUILT_PARTS[@]}"; do
    COMPRESS_TO_NEW_DAT_BR "${part}" "${IMG_OUT}/${part}.img" "${ZIP_STAGE}"
    rm -f "${IMG_OUT}/${part}.img"
done

LOG_STEP "Stage 7/7: Packaging TWRP flashable ZIP"
cp -a "${SRC_DIR}/target/${TARGET_CODENAME}/installer/." "${ZIP_STAGE}/"
if [[ ! -x "${TOOLS_DIR}/updater" ]]; then
    ABORT "ARM64 AOSP updater binary not found at ${TOOLS_DIR}/updater. Run 'unica build_tools' first."
fi
cp -f "${TOOLS_DIR}/updater" "${ZIP_STAGE}/META-INF/com/google/android/update-binary"
chmod +x "${ZIP_STAGE}/META-INF/com/google/android/update-binary"

ZIP_NAME="${ROM_NAME}_${ROM_VERSION}-${GIT_REV}_${BUILD_DATE}_${TARGET_CODENAME}.zip"
UNSIGNED_ZIP="${TMP_DIR}/${ZIP_NAME}"
FINAL_ZIP="${OUT_DIR}/${ZIP_NAME}"

(
    cd "${ZIP_STAGE}"
    zip -r -0 "${UNSIGNED_ZIP}" . >/dev/null
)

rm -rf "${ZIP_STAGE}" "${IMG_OUT}"
mv -f "${UNSIGNED_ZIP}" "${FINAL_ZIP}"
CALC_SHA256 "${FINAL_ZIP}" > "${FINAL_ZIP}.sha256"

END_TS="$(date +%s)"
ELAPSED=$(( END_TS - START_TS ))
LOG_OK "ROM build complete in $(( ELAPSED / 60 ))m $(( ELAPSED % 60 ))s!"
LOG_OK "Output ZIP : ${FINAL_ZIP}"
LOG_OK "SHA-256    : $(cat "${FINAL_ZIP}.sha256")"
