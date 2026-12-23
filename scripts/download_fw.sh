#!/usr/bin/env bash
#
# Download or verify local Samsung Odin firmware archives for SOURCE (SM-S948B)
# and TARGET (SM-S908E / SM-S9080 / SM-S908N).
#
# Supports two modes:
#   1. Automatic download via samloader (requires IMEI or serial in firmware spec)
#   2. Offline / manual drop-in: place extracted AP_*.tar.md5, BL_*.tar.md5,
#      CP_*.tar.md5, CSC_*.tar.md5 into out/odin/<MODEL>_<CSC>/ and run again.
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
REQUIRE_ENV
# shellcheck disable=SC1091
source "${OUT_DIR}/config.sh"

_DOWNLOAD_OR_VERIFY() {
    local role="$1"
    local spec="$2"
    local expected_pda="${3:-}"

    local model csc imei
    PARSE_FW_SPEC "${spec}" model csc imei
    local tag="${model}_${csc}"
    local dest="${ODIN_DIR}/${tag}"
    mkdir -p "${dest}"

    # Check if Odin tarballs already exist locally
    if compgen -G "${dest}/AP_*.tar*" >/dev/null 2>&1; then
        touch "${dest}/.downloaded"
        LOG_OK "[${role}] Verified local Odin package in ${dest}"
        return 0
    fi

    if [[ -f "${dest}/.downloaded" ]]; then
        LOG_WARN "[${role}] Marker ${dest}/.downloaded exists but no AP_*.tar* found; removing stale marker."
        rm -f "${dest}/.downloaded"
    fi

    if ! command -v samloader >/dev/null 2>&1; then
        ABORT "[${role}] samloader is not installed and no local Odin files found in ${dest}.
  Download official firmware for ${model} (${csc}) via Frija / SamFw / SamMobile,
  extract AP_*.tar.md5 and CSC_*.tar.md5 into:
    ${dest}/
  and re-run 'unica make_rom'."
    fi

    if [[ -z "${imei}" ]]; then
        ABORT "[${role}] No IMEI/Serial configured for ${model}/${csc} in firmware spec '${spec}'.
  Either:
    1) Provide a valid TAC/IMEI in local.env (e.g. SOURCE_FIRMWARE=\"SM-S948B/EUX/<IMEI>\"), OR
    2) Manually extract Odin .tar.md5 files into ${dest}/."
    fi

    LOG_STEP "[${role}] Querying Samsung FUS for ${model} (${csc})..."
    local latest_ver
    latest_ver="$(samloader -m "${model}" -r "${csc}" -i "${imei}" checkupdate)"
    LOG_INFO "[${role}] Latest FUS version: ${latest_ver}"
    if [[ -n "${expected_pda}" && "${latest_ver}" != *"${expected_pda}"* ]]; then
        LOG_WARN "[${role}] FUS returned ${latest_ver}, expected PDA ${expected_pda}. Proceeding with latest FUS build."
    fi

    local enc_dir="${TMP_DIR}/fus_${tag}"
    mkdir -p "${enc_dir}"
    LOG_STEP "[${role}] Downloading encrypted firmware (${latest_ver})..."
    samloader -m "${model}" -r "${csc}" -i "${imei}" download -v "${latest_ver}" -O "${enc_dir}"

    local enc_file
    enc_file="$(find "${enc_dir}" -maxdepth 1 -type f -name '*.enc4' | head -n 1)"
    [[ -n "${enc_file}" ]] || ABORT "[${role}] Failed to locate downloaded .enc4 file in ${enc_dir}"

    local zip_file="${enc_dir}/${tag}.zip"
    LOG_STEP "[${role}] Decrypting firmware..."
    samloader -m "${model}" -r "${csc}" -i "${imei}" decrypt -v "${latest_ver}" -V 4 -i "${enc_file}" -o "${zip_file}"
    rm -f "${enc_file}"

    LOG_STEP "[${role}] Extracting Odin tarballs into ${dest}..."
    unzip -o "${zip_file}" -d "${dest}" >/dev/null
    rm -rf "${enc_dir}"
    touch "${dest}/.downloaded"
    LOG_OK "[${role}] Ready in ${dest}"
}

_DOWNLOAD_OR_VERIFY "SOURCE" "${SOURCE_FIRMWARE}" "${SOURCE_EXPECTED_PDA:-}"
_DOWNLOAD_OR_VERIFY "TARGET" "${TARGET_FIRMWARE}" "${TARGET_EXPECTED_PDA:-}"
