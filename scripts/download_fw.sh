#!/usr/bin/env bash
#
# Download or verify local Samsung Odin firmware archives for SOURCE (SM-S948B)
# and TARGET (SM-S908E / SM-S9080 / SM-S908N).
#
# Supports three modes (checked in order):
#   1. Offline / manual drop-in: AP_*.tar* already present in out/odin/<MODEL>_<CSC>/
#   2. samloader-rs (topjohnwu/samloader-rs v3.x) — parallel FUS download with on-the-fly
#      decryption and selective component extraction (no IMEI required!)
#   3. Legacy Python samloader fallback (requires IMEI in firmware spec)
#
# Optional arg: SOURCE | TARGET | ALL (default: ALL)
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
REQUIRE_ENV
# shellcheck disable=SC1091
source "${OUT_DIR}/config.sh"

ONLY_ROLE="${1:-ALL}"

_DOWNLOAD_OR_VERIFY() {
    local role="$1"
    local spec="$2"
    local expected_pda="${3:-}"
    local pinned_ver="${4:-}"

    local model csc imei
    PARSE_FW_SPEC "${spec}" model csc imei
    local tag="${model}_${csc}"
    local dest="${ODIN_DIR}/${tag}"
    local fw_out="${FW_DIR}/${tag}"

    # If already extracted in out/fw/<TAG>, skip re-downloading Odin tarballs
    if [[ -f "${fw_out}/.extracted" ]]; then
        LOG_OK "[${role}] Firmware already extracted in ${fw_out}; skipping download."
        return 0
    fi

    mkdir -p "${dest}"

    # 1. Check if Odin tarballs already exist locally
    if compgen -G "${dest}/AP_*.tar*" >/dev/null 2>&1; then
        touch "${dest}/.downloaded"
        LOG_OK "[${role}] Verified local Odin package in ${dest}"
        return 0
    fi

    if [[ -f "${dest}/.downloaded" ]]; then
        LOG_WARN "[${role}] Marker ${dest}/.downloaded exists but no AP_*.tar* found; removing stale marker."
        rm -f "${dest}/.downloaded"
    fi

    # 2. Preferred: samloader-rs (parallel FUS download, selective components, no IMEI needed)
    if command -v samloader-rs >/dev/null 2>&1; then
        local select_parts="ap,csc"
        [[ "${role}" == "SOURCE" ]] && select_parts="ap"

        local target_ver="${pinned_ver}"
        if [[ -z "${target_ver}" ]]; then
            LOG_STEP "[${role}] Querying Samsung FUS via samloader-rs for ${model} (${csc})..."
            target_ver="$(samloader-rs check-update -m "${model}" -r "${csc}" | head -n 1 | tr -d '\r')"
            [[ -n "${target_ver}" ]] || ABORT "[${role}] samloader-rs check-update returned empty version for ${model}/${csc}"
            LOG_INFO "[${role}] Latest FUS version: ${target_ver}"
        else
            LOG_INFO "[${role}] Using pinned FUS version: ${target_ver}"
        fi

        if [[ -n "${expected_pda}" && "${target_ver}" != *"${expected_pda}"* ]]; then
            LOG_WARN "[${role}] FUS version ${target_ver} differs from expected PDA ${expected_pda}; continuing."
        fi

        LOG_STEP "[${role}] Downloading & decrypting (${select_parts}) to ${dest}..."
        samloader-rs download \
            -m "${model}" \
            -r "${csc}" \
            -v "${target_ver}" \
            -j "${SAMLOADER_THREADS:-8}" \
            -s "${select_parts}" \
            -d "${dest}"

        # Flatten nested subfolder if samloader-rs placed tarballs inside a subdirectory
        if ! compgen -G "${dest}/AP_*.tar*" >/dev/null 2>&1; then
            find "${dest}" -mindepth 2 -type f -name '*.tar*' -exec mv -f {} "${dest}/" \;
        fi

        compgen -G "${dest}/AP_*.tar*" >/dev/null 2>&1 \
            || ABORT "[${role}] Download finished but AP_*.tar* not found in ${dest}"

        touch "${dest}/.downloaded"
        LOG_OK "[${role}] Downloaded & verified in ${dest}"
        return 0
    fi

    # 3. Fallback: legacy Python samloader (requires IMEI)
    if ! command -v samloader >/dev/null 2>&1; then
        ABORT "[${role}] Neither samloader-rs nor samloader is installed, and no local Odin files exist in ${dest}.
  Run 'unica build_tools' to install samloader-rs, OR extract Odin .tar.md5 files into ${dest}/."
    fi

    if [[ -z "${imei}" ]]; then
        ABORT "[${role}] Legacy samloader requires an IMEI for ${model}/${csc}. Run 'unica build_tools' to install samloader-rs (no IMEI needed)."
    fi

    LOG_STEP "[${role}] Querying Samsung FUS via legacy samloader for ${model} (${csc})..."
    local latest_ver="${pinned_ver}"
    if [[ -z "${latest_ver}" ]]; then
        latest_ver="$(samloader -m "${model}" -r "${csc}" -i "${imei}" checkupdate)"
    fi
    LOG_INFO "[${role}] FUS version: ${latest_ver}"

    local enc_dir="${TMP_DIR}/fus_${tag}"
    mkdir -p "${enc_dir}"
    samloader -m "${model}" -r "${csc}" -i "${imei}" download -v "${latest_ver}" -O "${enc_dir}"

    local enc_file
    enc_file="$(find "${enc_dir}" -maxdepth 1 -type f -name '*.enc4' | head -n 1)"
    [[ -n "${enc_file}" ]] || ABORT "[${role}] Failed to locate downloaded .enc4 file in ${enc_dir}"

    local zip_file="${enc_dir}/${tag}.zip"
    samloader -m "${model}" -r "${csc}" -i "${imei}" decrypt -v "${latest_ver}" -V 4 -i "${enc_file}" -o "${zip_file}"
    rm -f "${enc_file}"
    unzip -o "${zip_file}" -d "${dest}" >/dev/null
    rm -rf "${enc_dir}"
    touch "${dest}/.downloaded"
    LOG_OK "[${role}] Ready in ${dest}"
}

case "${ONLY_ROLE}" in
    SOURCE)
        _DOWNLOAD_OR_VERIFY "SOURCE" "${SOURCE_FIRMWARE}" "${SOURCE_EXPECTED_PDA:-}" "${SOURCE_FIRMWARE_VERSION:-}"
        ;;
    TARGET)
        _DOWNLOAD_OR_VERIFY "TARGET" "${TARGET_FIRMWARE}" "${TARGET_EXPECTED_PDA:-}" "${TARGET_FIRMWARE_VERSION:-}"
        ;;
    ALL)
        _DOWNLOAD_OR_VERIFY "SOURCE" "${SOURCE_FIRMWARE}" "${SOURCE_EXPECTED_PDA:-}" "${SOURCE_FIRMWARE_VERSION:-}"
        _DOWNLOAD_OR_VERIFY "TARGET" "${TARGET_FIRMWARE}" "${TARGET_EXPECTED_PDA:-}" "${TARGET_FIRMWARE_VERSION:-}"
        ;;
    *)
        ABORT "Invalid role '${ONLY_ROLE}'. Use SOURCE, TARGET, or ALL."
        ;;
esac
