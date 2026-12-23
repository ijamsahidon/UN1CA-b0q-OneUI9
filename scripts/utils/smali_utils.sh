#!/usr/bin/env bash
#
# APK / JAR smali decompile, patch, and recompile helpers (apktool / baksmali / smali)
#

SMALI_WORK_DIR="${TMP_DIR}/apktool"

# Install Samsung One UI 9 framework-res.apk so apktool resolves Sem/Samsung resources
INSTALL_FRAMEWORKS() {
    local sys_root
    sys_root="$(_RESOLVE_PART_ROOT "system")"
    local fw_res="${sys_root}/framework/framework-res.apk"

    [[ -f "${fw_res}" ]] || { LOG_WARN "framework-res.apk not found; skipping apktool framework install"; return 0; }
    if command -v apktool >/dev/null 2>&1; then
        mkdir -p "${SMALI_WORK_DIR}/frameworks"
        apktool if -p "${SMALI_WORK_DIR}/frameworks" "${fw_res}" >/dev/null
        LOG_OK "Installed One UI 9 framework-res.apk into apktool cache"
    fi
}

# Decompile an APK or JAR relative to WORK_DIR partition
# Usage: DECODE_APK <partition> <rel_path>
DECODE_APK() {
    local part="$1"
    local rel_path="${2#/}"
    local root
    root="$(_RESOLVE_PART_ROOT "${part}")"
    local target="${root}/${rel_path}"
    local out_sub="${SMALI_WORK_DIR}/${part}/${rel_path}"

    [[ -f "${target}" ]] || { LOG_WARN "DECODE_APK: ${target} not found"; return 1; }
    REQUIRE_CMD apktool

    rm -rf "${out_sub}"
    mkdir -p "$(dirname "${out_sub}")"
    apktool d -f -b -p "${SMALI_WORK_DIR}/frameworks" -o "${out_sub}" "${target}" >/dev/null
    LOG_INFO "Decoded ${part}/${rel_path}"
}

# Recompile a decoded APK or JAR and zipalign back into WORK_DIR
# Usage: RECOMPILE_APK <partition> <rel_path>
RECOMPILE_APK() {
    local part="$1"
    local rel_path="${2#/}"
    local root
    root="$(_RESOLVE_PART_ROOT "${part}")"
    local target="${root}/${rel_path}"
    local out_sub="${SMALI_WORK_DIR}/${part}/${rel_path}"
    local built_tmp
    built_tmp="${out_sub}/dist/$(basename "${rel_path}")"

    [[ -d "${out_sub}" ]] || ABORT "RECOMPILE_APK: decoded directory ${out_sub} not found"
    REQUIRE_CMD apktool

    apktool b -c -p "${SMALI_WORK_DIR}/frameworks" "${out_sub}" >/dev/null
    if command -v zipalign >/dev/null 2>&1; then
        zipalign -f 4 "${built_tmp}" "${target}"
    else
        cp -f "${built_tmp}" "${target}"
    fi
    # Remove stale oat/arm64 odex so ART recompiles patched bytecode cleanly on first boot
    rm -rf "$(dirname "${target}")/oat"
    LOG_OK "Recompiled ${part}/${rel_path}"
}

# Apply a unified .patch file inside a decoded APK/JAR tree with fuzzy safety
# Usage: APPLY_SMALI_PATCH <partition> <rel_path> <patch_file>
APPLY_SMALI_PATCH() {
    local part="$1"
    local rel_path="${2#/}"
    local patch_file="$3"
    local out_sub="${SMALI_WORK_DIR}/${part}/${rel_path}"

    [[ -d "${out_sub}" ]] || ABORT "APPLY_SMALI_PATCH: ${out_sub} not decoded yet"
    [[ -f "${patch_file}" ]] || ABORT "APPLY_SMALI_PATCH: missing patch ${patch_file}"

    if patch --dry-run -p1 -d "${out_sub}" < "${patch_file}" >/dev/null 2>&1; then
        patch -p1 -d "${out_sub}" < "${patch_file}" >/dev/null
        LOG_OK "Applied $(basename "${patch_file}") to ${part}/${rel_path}"
    else
        LOG_WARN "Patch $(basename "${patch_file}") did not apply cleanly to ${part}/${rel_path} (check One UI 9 build revision)"
        return 1
    fi
}
