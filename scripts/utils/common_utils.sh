#!/usr/bin/env bash
#
# Common logging, error handling, and helper utilities for UN1CA-b0q-OneUI9
#

LOG_INFO() {
    printf '\033[1;34m[INFO]\033[0m %s\n' "$*"
}

LOG_STEP() {
    printf '\033[1;36m==>\033[0m \033[1m%s\033[0m\n' "$*"
}

LOG_OK() {
    printf '\033[1;32m[OK]\033[0m %s\n' "$*"
}

LOG_WARN() {
    printf '\033[1;33m[WARN]\033[0m %s\n' "$*" >&2
}

LOG_ERR() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
}

ABORT() {
    LOG_ERR "$*"
    exit 1
}

REQUIRE_CMD() {
    local missing=()
    for cmd in "$@"; do
        if ! command -v "${cmd}" >/dev/null 2>&1; then
            missing+=("${cmd}")
        fi
    done
    if [[ "${#missing[@]}" -gt 0 ]]; then
        ABORT "Missing required commands: ${missing[*]}. Run 'unica install_deps' and 'unica build_tools'."
    fi
}

REQUIRE_ENV() {
    if [[ -z "${SRC_DIR:-}" || -z "${OUT_DIR:-}" || -z "${TARGET_CODENAME:-}" ]]; then
        ABORT "Build environment not initialized. Run: source buildenv.sh b0q"
    fi
}

# Parse MODEL/CSC[/IMEI] firmware spec into variables
# Usage: PARSE_FW_SPEC "SM-S948B/EUX/350000000000000" model_var csc_var imei_var
PARSE_FW_SPEC() {
    local spec="$1"
    local _m_var="$2"
    local _c_var="$3"
    local _i_var="$4"

    local _p_m="" _p_c="" _p_i=""
    IFS='/' read -r _p_m _p_c _p_i <<< "${spec}"
    [[ -n "${_p_m}" && -n "${_p_c}" ]] || ABORT "Invalid firmware spec '${spec}'. Expected MODEL/CSC or MODEL/CSC/IMEI."
    printf -v "${_m_var}" '%s' "${_p_m}"
    printf -v "${_c_var}" '%s' "${_p_c}"
    printf -v "${_i_var}" '%s' "${_p_i:-}"
}

FW_TAG() {
    local spec="$1"
    # shellcheck disable=SC2034
    local m c _unused
    PARSE_FW_SPEC "${spec}" m c _unused
    echo "${m}_${c}"
}

CALC_SHA256() {
    local file="$1"
    sha256sum "${file}" | awk '{print $1}'
}
