#!/usr/bin/env bash
#
# Authentic UN1CA module helper functions for safe work_dir mutations,
# fs_config / file_contexts synchronization, prop edits, floating_feature.xml
# patching, and binary hex patching.
#

# Resolve logical partition path inside WORK_DIR
_RESOLVE_PART_ROOT() {
    local part="$1"
    case "${part}" in
        system)
            if [[ -d "${WORK_DIR}/system/system" ]]; then
                echo "${WORK_DIR}/system/system"
            else
                echo "${WORK_DIR}/system"
            fi
            ;;
        system_ext|product|vendor|odm|vendor_dlkm|optics|prism)
            echo "${WORK_DIR}/${part}"
            ;;
        *)
            ABORT "Unsupported partition '${part}'"
            ;;
    esac
}

# Ensure fs_config and file_contexts entries exist for a newly added path
_REGISTER_FILE_METADATA() {
    local part="$1"
    local rel_path="$2"
    local uid="${3:-0}"
    local gid="${4:-0}"
    local mode="${5:-0644}"
    local selinux_ctx="${6:-u:object_r:system_file:s0}"

    local cfg_dir="${WORK_DIR}/configs"
    mkdir -p "${cfg_dir}"
    local fs_cfg="${cfg_dir}/fs_config-${part}"
    local fc_cfg="${cfg_dir}/file_contexts-${part}"
    touch "${fs_cfg}" "${fc_cfg}"

    local clean_rel="${rel_path#/}"
    local fs_entry="${part}/${clean_rel}"
    local fc_regex="/${part}/${clean_rel//./\\.}"

    if ! grep -Fqx "${fs_entry} ${uid} ${gid} ${mode}" "${fs_cfg}" 2>/dev/null; then
        # Remove stale entry if present, then append
        sed -i "\|^${fs_entry} |d" "${fs_cfg}" 2>/dev/null || true
        echo "${fs_entry} ${uid} ${gid} ${mode}" >> "${fs_cfg}"
    fi

    if ! grep -Fq "${fc_regex} " "${fc_cfg}" 2>/dev/null; then
        echo "${fc_regex} ${selinux_ctx}" >> "${fc_cfg}"
    fi
}

# Safely remove a file/directory from WORK_DIR and scrub fs_config/file_contexts entries
# Usage: DELETE_FROM_WORK_DIR <partition> <relative_path>
DELETE_FROM_WORK_DIR() {
    local part="$1"
    local rel_path="${2#/}"
    local root
    root="$(_RESOLVE_PART_ROOT "${part}")"
    local target="${root}/${rel_path}"

    if [[ -e "${target}" || -L "${target}" ]]; then
        rm -rf "${target}"
        LOG_INFO "Removed ${part}/${rel_path}"
    fi

    local cfg_dir="${WORK_DIR}/configs"
    local fs_cfg="${cfg_dir}/fs_config-${part}"
    local fc_cfg="${cfg_dir}/file_contexts-${part}"
    local escaped_rel="${rel_path//./\\.}"

    if [[ -f "${fs_cfg}" ]]; then
        sed -i "\|^${part}/${rel_path}\(/\| \)|d" "${fs_cfg}" 2>/dev/null || true
    fi
    if [[ -f "${fc_cfg}" ]]; then
        sed -i "\|^/${part}/${escaped_rel}\(/\| \)|d" "${fc_cfg}" 2>/dev/null || true
    fi
}

# Copy a file or directory from firmware cache (FW_DIR/<fw_tag>) or a module's local path into WORK_DIR
# Usage: ADD_TO_WORK_DIR <fw_tag_or_local_root> <partition> <relative_path> [uid] [gid] [mode] [selinux_ctx]
ADD_TO_WORK_DIR() {
    local source_ref="$1"
    local part="$2"
    local rel_path="${3#/}"
    local uid="${4:-0}"
    local gid="${5:-0}"
    local mode="${6:-0644}"
    local selinux_ctx="${7:-u:object_r:system_file:s0}"

    local src_base=""
    if [[ -d "${FW_DIR}/${source_ref}" ]]; then
        if [[ "${part}" == "system" && -d "${FW_DIR}/${source_ref}/system/system" ]]; then
            src_base="${FW_DIR}/${source_ref}/system/system"
        else
            src_base="${FW_DIR}/${source_ref}/${part}"
        fi
    elif [[ -d "${source_ref}" ]]; then
        src_base="${source_ref}"
    else
        LOG_WARN "ADD_TO_WORK_DIR: source '${source_ref}' not found, skipping ${part}/${rel_path}"
        return 0
    fi

    local src_path="${src_base}/${rel_path}"
    if [[ ! -e "${src_path}" && ! -L "${src_path}" ]]; then
        LOG_WARN "ADD_TO_WORK_DIR: missing ${src_path}, skipping"
        return 0
    fi

    local dst_root
    dst_root="$(_RESOLVE_PART_ROOT "${part}")"
    local dst_path="${dst_root}/${rel_path}"
    mkdir -p "$(dirname "${dst_path}")"
    cp -a "${src_path}" "${dst_path}"

    # Register permissions & SELinux context for file or recursively for directory
    if [[ -d "${dst_path}" && ! -L "${dst_path}" ]]; then
        _REGISTER_FILE_METADATA "${part}" "${rel_path}" "${uid}" "${gid}" "0755" "${selinux_ctx}"
        while IFS= read -r -d '' entry; do
            local sub_rel="${entry#"${dst_root}/"}"
            if [[ -d "${entry}" ]]; then
                _REGISTER_FILE_METADATA "${part}" "${sub_rel}" "${uid}" "${gid}" "0755" "${selinux_ctx}"
            elif [[ -x "${entry}" ]]; then
                _REGISTER_FILE_METADATA "${part}" "${sub_rel}" "${uid}" "${gid}" "0755" "${selinux_ctx}"
            else
                _REGISTER_FILE_METADATA "${part}" "${sub_rel}" "${uid}" "${gid}" "${mode}" "${selinux_ctx}"
            fi
        done < <(find "${dst_path}" -mindepth 1 -print0)
    else
        _REGISTER_FILE_METADATA "${part}" "${rel_path}" "${uid}" "${gid}" "${mode}" "${selinux_ctx}"
    fi

    LOG_INFO "Added ${part}/${rel_path} from ${source_ref}"
}

# Set or delete a property inside build.prop of a partition
# Usage: SET_PROP <partition> <prop_key> <prop_value_or_--delete>
SET_PROP() {
    local part="$1"
    local key="$2"
    local val="$3"

    local root
    root="$(_RESOLVE_PART_ROOT "${part}")"
    local prop_file="${root}/build.prop"
    if [[ "${part}" == "product" || "${part}" == "system_ext" || "${part}" == "odm" ]]; then
        [[ -f "${root}/etc/build.prop" ]] && prop_file="${root}/etc/build.prop"
    fi

    mkdir -p "$(dirname "${prop_file}")"
    touch "${prop_file}"

    if [[ "${val}" == "--delete" ]]; then
        sed -i "/^${key}=.*/d" "${prop_file}"
        LOG_INFO "Deleted prop ${key} from ${part}"
        return 0
    fi

    if grep -q "^${key}=" "${prop_file}"; then
        sed -i "s|^${key}=.*|${key}=${val}|" "${prop_file}"
    else
        echo "${key}=${val}" >> "${prop_file}"
    fi
}

# Set or remove a key in Samsung's /system/etc/floating_feature.xml
# Usage: SET_FLOATING_FEATURE_CONFIG <KEY> <VALUE_OR_--delete>
SET_FLOATING_FEATURE_CONFIG() {
    local key="$1"
    local val="$2"
    local sys_root
    sys_root="$(_RESOLVE_PART_ROOT "system")"
    local xml_file="${sys_root}/etc/floating_feature.xml"

    mkdir -p "$(dirname "${xml_file}")"
    if [[ ! -f "${xml_file}" ]]; then
        cat > "${xml_file}" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<SecFloatingFeatureSet>
</SecFloatingFeatureSet>
EOF
    fi

    python3 - "${xml_file}" "${key}" "${val}" <<'PYEOF'
import sys
import xml.etree.ElementTree as ET

xml_path, key, val = sys.argv[1], sys.argv[2], sys.argv[3]
tree = ET.parse(xml_path)
root = tree.getroot()
existing = root.find(key)

if val == "--delete":
    if existing is not None:
        root.remove(existing)
else:
    if existing is not None:
        existing.text = val
    else:
        elem = ET.SubElement(root, key)
        elem.text = val

ET.indent(tree, space="    ")
tree.write(xml_path, encoding="UTF-8", xml_declaration=True)
PYEOF
}

# Set a value inside decoded Samsung cscfeature.xml files across OMC configs
# Usage: SET_CSC_FEATURE <cscfeature_xml_path> <KEY> <VALUE>
SET_CSC_FEATURE() {
    local xml_file="$1"
    local key="$2"
    local val="$3"

    [[ -f "${xml_file}" ]] || return 0
    python3 - "${xml_file}" "${key}" "${val}" <<'PYEOF'
import sys
import xml.etree.ElementTree as ET

xml_path, key, val = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    tree = ET.parse(xml_path)
except ET.ParseError:
    sys.exit(0)

root = tree.getroot()
feature_sets = root.findall(".//FeatureSet")
if not feature_sets:
    sys.exit(0)

for fset in feature_sets:
    existing = fset.find(key)
    if val == "--delete":
        if existing is not None:
            fset.remove(existing)
    else:
        if existing is not None:
            existing.text = val
        else:
            elem = ET.SubElement(fset, key)
            elem.text = val

ET.indent(tree, space="  ")
tree.write(xml_path, encoding="UTF-8", xml_declaration=True)
PYEOF
}

# Binary hex pattern replacement (used by BluetoothLibraryPatcher, libhwui, etc.)
# Usage: HEX_PATCH <file_path> <old_hex> <new_hex>
HEX_PATCH() {
    local file="$1"
    local old_hex="$2"
    local new_hex="$3"

    [[ -f "${file}" ]] || { LOG_WARN "HEX_PATCH: ${file} not found"; return 0; }
    python3 - "${file}" "${old_hex}" "${new_hex}" <<'PYEOF'
import sys

path, old_h, new_h = sys.argv[1], sys.argv[2].replace(" ", ""), sys.argv[3].replace(" ", "")
old_b = bytes.fromhex(old_h)
new_b = bytes.fromhex(new_h)
if len(old_b) != len(new_b):
    sys.exit("HEX_PATCH error: old and new hex lengths must match")

with open(path, "rb") as f:
    data = f.read()

count = data.count(old_b)
if count == 0:
    print(f"[WARN] HEX_PATCH: pattern not found in {path} (already patched or firmware changed)")
    sys.exit(0)

patched = data.replace(old_b, new_b, 1)
with open(path, "wb") as f:
    f.write(patched)
print(f"[OK] HEX_PATCH: patched {path} ({count} match(es) found, replaced first)")
PYEOF
}
