#!/usr/bin/env bash
#
# Extract Samsung Odin AP / CSC tarballs, decompress LZ4 images,
# unpack super.img via lpunpack, and extract EROFS/EXT4 filesystems into out/fw/<TAG>/
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/build_utils.sh"
REQUIRE_ENV
# shellcheck disable=SC1091
source "${OUT_DIR}/config.sh"
REQUIRE_CMD tar lz4 simg2img lpunpack

_EXTRACT_IMAGE_FS() {
    local part="$1"
    local raw_img="$2"
    local out_root="$3"
    local cfg_dir="${out_root}/configs"
    mkdir -p "${out_root}/${part}" "${cfg_dir}"

    local magic
    magic="$(file -b "${raw_img}" 2>/dev/null || true)"
    LOG_INFO "Extracting ${part}.img (${magic})..."

    if command -v extract.erofs >/dev/null 2>&1 && [[ "${magic}" == *"EROFS"* || "${magic}" == *"data"* ]]; then
        if extract.erofs -x -f -i "${raw_img}" -o "${out_root}" >/dev/null 2>&1; then
            # extract.erofs produces config/fs_config and config/file_contexts when supported
            if [[ -f "${out_root}/config/${part}_fs_config" ]]; then
                cp -f "${out_root}/config/${part}_fs_config" "${cfg_dir}/fs_config-${part}"
            fi
            if [[ -f "${out_root}/config/${part}_file_contexts" ]]; then
                cp -f "${out_root}/config/${part}_file_contexts" "${cfg_dir}/file_contexts-${part}"
            fi
            return 0
        fi
    elif command -v fsck.erofs >/dev/null 2>&1 && [[ "${magic}" == *"EROFS"* || "${magic}" == *"data"* ]]; then
        if fsck.erofs --extract="${out_root}/${part}" --overwrite --preserve-perms --no-preserve-owner "${raw_img}" >/dev/null 2>&1; then
            return 0
        fi
    fi

    # Fallback: mount loop image (ext4 / erofs kernel support)
    local mnt="${TMP_DIR}/mnt_${part}"
    mkdir -p "${mnt}"
    sudo mount -o ro,loop "${raw_img}" "${mnt}"
    sudo cp -a "${mnt}/." "${out_root}/${part}/"
    sudo chown -R "$(id -u):$(id -g)" "${out_root}/${part}"
    sudo umount "${mnt}"
    rmdir "${mnt}"
}

_EXTRACT_ONE_FW() {
    local role="$1"
    local spec="$2"
    shift 2
    local want_parts=("$@")

    local tag
    tag="$(FW_TAG "${spec}")"
    local odin_path="${ODIN_DIR}/${tag}"
    local fw_out="${FW_DIR}/${tag}"

    if [[ -f "${fw_out}/.extracted" ]]; then
        LOG_OK "[${role}] Already extracted in ${fw_out}"
        return 0
    fi

    local ap_tar csc_tar
    ap_tar="$(find "${odin_path}" -maxdepth 1 -type f -name 'AP_*.tar*' | head -n 1)"
    csc_tar="$(find "${odin_path}" -maxdepth 1 -type f \( -name 'CSC_*.tar*' -o -name 'HOME_CSC_*.tar*' \) | head -n 1)"
    [[ -n "${ap_tar}" ]] || ABORT "[${role}] AP tarball not found in ${odin_path}"

    local stage="${TMP_DIR}/extract_${tag}"
    rm -rf "${stage}" "${fw_out}"
    mkdir -p "${stage}" "${fw_out}/configs" "${fw_out}/images"

    LOG_STEP "[${role}] Extracting super.img and boot images from $(basename "${ap_tar}")..."
    tar -xf "${ap_tar}" -C "${stage}"

    # Preserve stock boot/vendor_boot/dtbo/vbmeta images for TARGET device
    if [[ "${role}" == "TARGET" ]]; then
        for img_lz4 in boot.img.lz4 vendor_boot.img.lz4 dtbo.img.lz4 init_boot.img.lz4 vbmeta.img.lz4; do
            if [[ -f "${stage}/${img_lz4}" ]]; then
                lz4 -d -f --rm "${stage}/${img_lz4}" "${fw_out}/images/${img_lz4%.lz4}" >/dev/null
            fi
        done
    fi

    # Decompress and unsparse super.img
    local super_raw="${stage}/super.raw.img"
    if [[ -f "${stage}/super.img.lz4" ]]; then
        lz4 -d -f --rm "${stage}/super.img.lz4" "${stage}/super.img" >/dev/null
    fi
    [[ -f "${stage}/super.img" ]] || ABORT "[${role}] super.img missing after AP extraction"

    if file -b "${stage}/super.img" | grep -qi "sparse"; then
        simg2img "${stage}/super.img" "${super_raw}"
        rm -f "${stage}/super.img"
    else
        mv "${stage}/super.img" "${super_raw}"
    fi

    if [[ "${role}" == "TARGET" ]]; then
        DETECT_SUPER_SIZES "${super_raw}"
    fi

    LOG_STEP "[${role}] Unpacking dynamic partitions from super.img..."
    local lp_out="${stage}/lp"
    mkdir -p "${lp_out}"
    lpunpack "${super_raw}" "${lp_out}"
    rm -f "${super_raw}"

    for part in "${want_parts[@]}"; do
        local p_img="${lp_out}/${part}.img"
        [[ -f "${p_img}" ]] || p_img="${lp_out}/${part}_a.img"
        if [[ -f "${p_img}" ]]; then
            _EXTRACT_IMAGE_FS "${part}" "${p_img}" "${fw_out}"
            rm -f "${p_img}"
        else
            LOG_WARN "[${role}] Partition '${part}' not present in super.img"
        fi
    done

    # Extract optics & prism from CSC tarball when present
    if [[ -n "${csc_tar}" ]]; then
        LOG_STEP "[${role}] Extracting optics/prism from $(basename "${csc_tar}")..."
        local csc_stage="${stage}/csc"
        mkdir -p "${csc_stage}"
        tar -xf "${csc_tar}" -C "${csc_stage}"
        for cpart in optics prism; do
            if [[ -f "${csc_stage}/${cpart}.img.lz4" ]]; then
                lz4 -d -f --rm "${csc_stage}/${cpart}.img.lz4" "${csc_stage}/${cpart}.img" >/dev/null
            fi
            if [[ -f "${csc_stage}/${cpart}.img" ]]; then
                if file -b "${csc_stage}/${cpart}.img" | grep -qi "sparse"; then
                    simg2img "${csc_stage}/${cpart}.img" "${csc_stage}/${cpart}.raw.img"
                    mv "${csc_stage}/${cpart}.raw.img" "${csc_stage}/${cpart}.img"
                fi
                _EXTRACT_IMAGE_FS "${cpart}" "${csc_stage}/${cpart}.img" "${fw_out}"
            fi
        done
    fi

    rm -rf "${stage}"
    if [[ "${CLEAN_ODIN_AFTER_EXTRACT:-0}" == "1" ]]; then
        LOG_INFO "[${role}] Cleaning raw Odin tarballs in ${odin_path} to free disk space..."
        rm -rf "${odin_path}"
    fi
    touch "${fw_out}/.extracted"
    LOG_OK "[${role}] Extraction complete -> ${fw_out}"
}

ONLY_ROLE="${1:-ALL}"
case "${ONLY_ROLE}" in
    SOURCE)
        _EXTRACT_ONE_FW "SOURCE" "${SOURCE_FIRMWARE}" system system_ext product
        ;;
    TARGET)
        _EXTRACT_ONE_FW "TARGET" "${TARGET_FIRMWARE}" system system_ext product vendor odm vendor_dlkm
        ;;
    ALL)
        _EXTRACT_ONE_FW "SOURCE" "${SOURCE_FIRMWARE}" system system_ext product
        _EXTRACT_ONE_FW "TARGET" "${TARGET_FIRMWARE}" system system_ext product vendor odm vendor_dlkm
        ;;
    *)
        ABORT "Invalid role '${ONLY_ROLE}'. Use SOURCE, TARGET, or ALL."
        ;;
esac
