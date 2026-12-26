#!/usr/bin/env bash
#
# Android 17 (One UI 9.0, API 37) <-> Galaxy S22 Ultra (b0q, Vendor API 31 / One UI 8 Base)
# Treble / VINTF / VNDK / SEPolicy Compatibility Bridge
#
# Preserves Android 17's native SELinux 31.0 mapping & system_ext VINTF manifest while
# injecting VNDK v31 APEX + <vendor-ndk> declaration, target device compatibility matrix,
# and upstream UN1CA SELinux symbol/property-context deduplication.
#

LOG_INFO "Applying Android 17 (One UI 9) -> b0q vendor compatibility bridge..."

SYS_ROOT="$(_RESOLVE_PART_ROOT "system")"
SYSEXT_ROOT="$(_RESOLVE_PART_ROOT "system_ext")"
VENDOR_ROOT="$(_RESOLVE_PART_ROOT "vendor")"

# 1. Preserve target VNDK 31 APEX & device VINTF compatibility matrices
ADD_TO_WORK_DIR "${TARGET_TAG}" "system_ext" "apex/com.android.vndk.v31.apex" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/vintf/compatibility_matrix.device.xml" 0 0 0644 "u:object_r:system_file:s0"
if [[ ! -f "${SYS_ROOT}/etc/vintf/compatibility_matrix.6.xml" ]]; then
    ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/vintf/compatibility_matrix.6.xml" 0 0 0644 "u:object_r:system_file:s0"
fi

# 2. Inject <vendor-ndk><version>31</version></vendor-ndk> into SOURCE system_ext/etc/vintf/manifest.xml
#    (Never overwrite SOURCE's Android 17 manifest.xml with TARGET's older version!)
SYSEXT_MANIFEST="${SYSEXT_ROOT}/etc/vintf/manifest.xml"
if [[ -f "${SYSEXT_MANIFEST}" ]] && ! grep -q "<version>${TARGET_VNDK_VERSION:-31}</version>" "${SYSEXT_MANIFEST}"; then
    LOG_INFO "Injecting <vendor-ndk> v${TARGET_VNDK_VERSION:-31} into system_ext/etc/vintf/manifest.xml"
    python3 - "${SYSEXT_MANIFEST}" "${TARGET_VNDK_VERSION:-31}" <<'PYEOF'
import sys
path, ver = sys.argv[1], sys.argv[2]
text = open(path, "r", encoding="utf-8").read()
block = f"    <vendor-ndk>\n        <version>{ver}</version>\n    </vendor-ndk>\n</manifest>"
if "</manifest>" in text:
    text = text.replace("</manifest>", block, 1)
open(path, "w", encoding="utf-8").write(text)
PYEOF
fi

# 3. Keep SOURCE's native Android 17 SELinux mapping/31.0.cil! Only copy from TARGET if absent.
CIL_VER="31.0"
if [[ -f "${VENDOR_ROOT}/etc/selinux/plat_sepolicy_vers.txt" ]]; then
    CIL_VER="$(head -n 1 "${VENDOR_ROOT}/etc/selinux/plat_sepolicy_vers.txt" | tr -d '[:space:]')"
fi
if [[ ! -f "${SYS_ROOT}/etc/selinux/mapping/${CIL_VER}.cil" ]]; then
    ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/selinux/mapping/${CIL_VER}.cil" 0 0 0644 "u:object_r:sepolicy_file:s0"
fi

# 4. Upstream UN1CA SELinux symbol & duplicate property-context cleanup
SELINUX_UNSUPPORTED_TYPES=(
    heatmap_default heatmap_default_exec
    attiqi_app attiqi_app_data_file ker_app kpp_app kpp_data_file
    hal_dsms_default hal_dsms_default_exec proc_compaction_proactiveness sbauth sbauth_exec
    audiomirroring audiomirroring_exec audiomirroring_service
    fabriccrypto fabriccrypto_exec fabriccrypto_data_file
    hal_dsms_service uwb_regulation_skip_prop
)
SELINUX_DUP_PROPS=(
    init.svc.vendor.wvkprov_server_hal
)

SYSEXT_MAP_CIL="${SYSEXT_ROOT}/etc/selinux/mapping/${CIL_VER}.cil"
PLAT_PUB_CIL="${VENDOR_ROOT}/etc/selinux/plat_pub_versioned.cil"
if [[ -f "${SYSEXT_MAP_CIL}" && -f "${PLAT_PUB_CIL}" ]]; then
    for entry in "${SELINUX_UNSUPPORTED_TYPES[@]}"; do
        if grep -q -F "(${entry})" "${SYSEXT_MAP_CIL}" || grep -q -F "${entry}_${CIL_VER//./_}" "${SYSEXT_MAP_CIL}"; then
            if ! grep -q -F "(type ${entry})" "${PLAT_PUB_CIL}"; then
                LOG_INFO "Removing unsupported SELinux type '${entry}' from system_ext mapping ${CIL_VER}.cil"
                sed -i "/(${entry})/d" "${SYSEXT_MAP_CIL}"
                sed -i "/${entry}_${CIL_VER//./_}/d" "${SYSEXT_MAP_CIL}"
                if [[ -f "${SYSEXT_ROOT}/etc/selinux/system_ext_sepolicy.cil" ]]; then
                    sed -i "/genfscon.*${entry}/d" "${SYSEXT_ROOT}/etc/selinux/system_ext_sepolicy.cil"
                fi
                if [[ -f "${SYS_ROOT}/etc/selinux/plat_sepolicy.cil" ]]; then
                    sed -i "/genfscon.*${entry}/d" "${SYS_ROOT}/etc/selinux/plat_sepolicy.cil"
                fi
            fi
        fi
    done
fi

if [[ -f "${SYSEXT_ROOT}/etc/selinux/system_ext_property_contexts" && -f "${VENDOR_ROOT}/etc/selinux/vendor_property_contexts" ]]; then
    for prop in "${SELINUX_DUP_PROPS[@]}"; do
        if grep -q "^${prop}" "${SYSEXT_ROOT}/etc/selinux/system_ext_property_contexts" && \
           grep -q "^${prop}" "${VENDOR_ROOT}/etc/selinux/vendor_property_contexts"; then
            LOG_INFO "Commenting duplicate SELinux property_context '${prop}' in vendor_property_contexts"
            sed -i "s/^${prop}/#SEC_DUPLICATE: ${prop}/g" "${VENDOR_ROOT}/etc/selinux/vendor_property_contexts"
        fi
    done
fi

# 4b. Strip Linux 6.12+ netlink_xperm policycap & nlmsg extended permissions unsupported by b0q's 5.10 kernel
LOG_INFO "Patching Android 17 SELinux CIL policies for b0q Linux 5.10 kernel (removing netlink_xperm/nlmsg xperms)..."
for cil_file in \
    "${SYS_ROOT}/etc/selinux/plat_sepolicy.cil" \
    "${SYSEXT_ROOT}/etc/selinux/system_ext_sepolicy.cil" \
    "${WORK_DIR}/product/etc/selinux/product_sepolicy.cil"; do
    if [[ -f "${cil_file}" ]]; then
        sed -i -E \
            -e '/^\(policycap[[:space:]]+netlink_xperm\)/d' \
            -e '/^\((allowx|neverallowx|auditallowx|dontauditx)[[:space:]].*\(nlmsg[[:space:]]/d' \
            "${cil_file}"
    fi
done

# 5. Align first API level & Treble VNDK properties with S22 Ultra vendor
SET_PROP "system" "ro.product.first_api_level" "${TARGET_PRODUCT_FIRST_API_LEVEL:-31}"
SET_PROP "system" "ro.vndk.version" "${TARGET_VNDK_VERSION:-31}"
SET_PROP "system" "ro.treble.enabled" "true"
SET_PROP "system" "ro.build.version.oneui" "${SOURCE_ONEUI_VERSION:-90000}"

# 6. Prevent Android 17 apexd / gsid regressions on 5.10 GKI kernels
SET_PROP "system" "ro.apex.updatable" "true"
SET_PROP "system" "persist.sys.fuse.passthrough.enable" "true"
SET_PROP "system" "ro.Incremental.enable" "yes"

# 7. Remove stale precompiled_sepolicy so init compiles the merged Android 17 + b0q policy at boot
if [[ -f "${VENDOR_ROOT}/etc/selinux/precompiled_sepolicy" ]]; then
    LOG_INFO "Removing vendor precompiled_sepolicy so init compiles merged Android 17 + b0q policy at boot"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256"
fi

# 8. Verify merged SELinux policy compiles cleanly with secilc (same flags as Android init)
if command -v secilc >/dev/null 2>&1; then
    LOG_INFO "Verifying merged SELinux policy with secilc..."
    _CIL_ARGS=(
        "${SYS_ROOT}/etc/selinux/plat_sepolicy.cil"
        "${SYS_ROOT}/etc/selinux/mapping/${CIL_VER}.cil"
    )
    [[ -f "${SYS_ROOT}/etc/selinux/mapping/${CIL_VER}.compat.cil" ]] && _CIL_ARGS+=("${SYS_ROOT}/etc/selinux/mapping/${CIL_VER}.compat.cil")
    [[ -f "${SYSEXT_ROOT}/etc/selinux/system_ext_sepolicy.cil" ]] && _CIL_ARGS+=("${SYSEXT_ROOT}/etc/selinux/system_ext_sepolicy.cil")
    [[ -f "${SYSEXT_ROOT}/etc/selinux/mapping/${CIL_VER}.cil" ]] && _CIL_ARGS+=("${SYSEXT_ROOT}/etc/selinux/mapping/${CIL_VER}.cil")
    [[ -f "${SYSEXT_ROOT}/etc/selinux/mapping/${CIL_VER}.compat.cil" ]] && _CIL_ARGS+=("${SYSEXT_ROOT}/etc/selinux/mapping/${CIL_VER}.compat.cil")
    [[ -f "${WORK_DIR}/product/etc/selinux/product_sepolicy.cil" ]] && _CIL_ARGS+=("${WORK_DIR}/product/etc/selinux/product_sepolicy.cil")
    [[ -f "${WORK_DIR}/product/etc/selinux/mapping/${CIL_VER}.cil" ]] && _CIL_ARGS+=("${WORK_DIR}/product/etc/selinux/mapping/${CIL_VER}.cil")
    [[ -f "${VENDOR_ROOT}/etc/selinux/plat_pub_versioned.cil" ]] && _CIL_ARGS+=("${VENDOR_ROOT}/etc/selinux/plat_pub_versioned.cil")
    [[ -f "${VENDOR_ROOT}/etc/selinux/vendor_sepolicy.cil" ]] && _CIL_ARGS+=("${VENDOR_ROOT}/etc/selinux/vendor_sepolicy.cil")
    [[ -f "${WORK_DIR}/odm/etc/selinux/odm_sepolicy.cil" ]] && _CIL_ARGS+=("${WORK_DIR}/odm/etc/selinux/odm_sepolicy.cil")
    if secilc -m -M true -G -N -c 30 -o "${TMP_DIR}/sepolicy.verify" -f /dev/null "${_CIL_ARGS[@]}"; then
        LOG_OK "secilc compiled merged SELinux policy cleanly ($(stat -c%s "${TMP_DIR}/sepolicy.verify") bytes)!"
        rm -f "${TMP_DIR}/sepolicy.verify"
    else
        rm -f "${TMP_DIR}/sepolicy.verify"
        ABORT "secilc failed to compile merged SELinux policy — device would bootloop!"
    fi
fi

LOG_OK "One UI 9 (Android 17) compatibility bridge applied."
