#!/usr/bin/env bash
#
# DeKnox & KnoxPatch System Module
#
# Removes blocking Knox/VaultKeeper/PROCA/WSM daemons that trigger bootloops or
# broken Samsung apps when Knox Warranty Bit is tripped (0x1), and configures
# system-level KnoxPatch properties for Secure Folder, Samsung Health,
# Samsung Flow, Smart View, and Auto Blocker compatibility.
#

if [[ "${TARGET_ENABLE_KNOXPATCH:-true}" != "true" ]]; then
    LOG_WARN "KnoxPatch disabled via TARGET_ENABLE_KNOXPATCH=false"
    return 0
fi

LOG_INFO "Applying DeKnox & KnoxPatch system modifications..."

# 1. Remove KnoxGuard, VaultKeeper, KLMS, and security bloat APKs/daemons
KNOX_DELETE_PATHS=(
    "app/KnoxGuard"
    "priv-app/KnoxGuard"
    "priv-app/KLMSAgent"
    "priv-app/KnoxAnalyticsAgent"
    "priv-app/KnoxCore"
    "priv-app/KnoxPushManager"
    "priv-app/knoxanalyticsagent"
    "priv-app/knoxvpnproxyhandler"
    "priv-app/KmxService"
    "app/UniversalMDMClient"
    "app/MDMApp"
    "app/SecurityLogAgent"
    "priv-app/SecurityLogAgent"
    "priv-app/Fmm"
    "etc/init/vaultkeeperd.rc"
    "etc/init/cass.rc"
    "bin/vaultkeeperd"
)

for rel in "${KNOX_DELETE_PATHS[@]}"; do
    DELETE_FROM_WORK_DIR "system" "${rel}"
done

# 2. Disable TIMA, VaultKeeper, PROCA, WSM, and ASKS checks in system properties
SET_PROP "system" "ro.config.tima" "0"
SET_PROP "system" "ro.config.iccc_version" "iccc_disabled"
SET_PROP "system" "ro.config.dmverity" "false"
SET_PROP "system" "ro.config.kap_default_on" "false"
SET_PROP "system" "ro.config.kap" "false"
SET_PROP "system" "ro.security.vaultkeeper.feature" "0"
SET_PROP "system" "ro.security.vaultkeeper.native" "0"
SET_PROP "system" "ro.security.keystore.keytype" "sakm"
SET_PROP "system" "security.ASKS.policy_version" "000000"
SET_PROP "system" "ro.knox.enhance.zygote.aslr" "0"
SET_PROP "system" "persist.sys.knox.knoxpatch" "1"

# 3. Disable Knox attestation checks in vendor init / floating features
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_KNOX_SUPPORT_MDM" "FALSE"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_COMMON_SUPPORT_KNOX_DESKTOP" "TRUE"

# 4. Patch libproca / wsm if present in vendor/etc/init
VENDOR_ROOT="$(_RESOLVE_PART_ROOT "vendor")"
for rc in "${VENDOR_ROOT}/etc/init/"*vaultkeeper*.rc "${VENDOR_ROOT}/etc/init/"*proca*.rc "${VENDOR_ROOT}/etc/init/"*wsm*.rc; do
    if [[ -f "${rc}" ]]; then
        LOG_INFO "Disabling vendor security service: $(basename "${rc}")"
        sed -i 's/^service /#disabled_by_unica service /g' "${rc}"
    fi
done

# 5. Apply optional smali KnoxPatch diffs to framework.jar / services.jar when present
if [[ -d "${MODPATH}/smali_patches" ]]; then
    for jar_rel in "framework/framework.jar" "framework/services.jar" "framework/knoxsdk.jar"; do
        jar_base="$(basename "${jar_rel}" .jar)"
        if compgen -G "${MODPATH}/smali_patches/${jar_base}_*.patch" >/dev/null 2>&1; then
            if DECODE_APK "system" "${jar_rel}"; then
                for p in "${MODPATH}/smali_patches/${jar_base}_"*.patch; do
                    APPLY_SMALI_PATCH "system" "${jar_rel}" "${p}" || true
                done
                RECOMPILE_APK "system" "${jar_rel}"
            fi
        fi
    done
fi

LOG_OK "DeKnox & KnoxPatch modifications complete."
