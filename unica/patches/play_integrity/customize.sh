#!/usr/bin/env bash
#
# Play Integrity Fix (PIF) & Key Attestation Spoofing Module
#
# 1. Aligns build properties with a clean release-keys environment (no test-keys/userdebug leaks).
# 2. Ships an updatable /system/etc/unica/pif.json profile used by UN1CA's framework hook
#    (and compatible with PlayIntegrityFix / TrickyStore).
# 3. Adds init.rc boot-completed helper hook to sanitize verified-boot & selinux exposure props
#    without triggering banking app tamper checks.
#

if [[ "${TARGET_ENABLE_PLAY_INTEGRITY_SPOOF:-true}" != "true" ]]; then
    LOG_WARN "Play Integrity spoofing disabled via TARGET_ENABLE_PLAY_INTEGRITY_SPOOF=false"
    return 0
fi

LOG_INFO "Configuring Play Integrity Fix & key attestation spoofing..."

# 1. Ensure clean release-keys / user build tags across all partitions
for part in system system_ext product; do
    if [[ -d "${WORK_DIR}/${part}" ]]; then
        SET_PROP "${part}" "ro.${part}.build.tags" "release-keys"
        SET_PROP "${part}" "ro.${part}.build.type" "user"
    fi
done

SET_PROP "system" "ro.build.tags" "release-keys"
SET_PROP "system" "ro.build.type" "user"
SET_PROP "system" "ro.debuggable" "0"
SET_PROP "system" "ro.secure" "1"
SET_PROP "system" "ro.adb.secure" "1"
SET_PROP "system" "ro.unica.pif.enabled" "1"
SET_PROP "system" "persist.sys.unica.trickystore" "1"

# 2. Write updatable PIF profile (/system/etc/unica/pif.json)
SYS_ROOT="$(_RESOLVE_PART_ROOT "system")"
mkdir -p "${SYS_ROOT}/etc/unica"
cat > "${SYS_ROOT}/etc/unica/pif.json" <<'EOF'
{
  "MANUFACTURER": "samsung",
  "MODEL": "SM-S908E",
  "BRAND": "samsung",
  "PRODUCT": "b0qxx",
  "DEVICE": "b0q",
  "RELEASE": "16",
  "ID": "BP2A.250605.031.A3",
  "INCREMENTAL": "S908EXXSCGZA2",
  "TYPE": "user",
  "TAGS": "release-keys",
  "FINGERPRINT": "samsung/b0qxxx/b0q:16/BP2A.250605.031.A3/S908EXXSCGZA2:user/release-keys",
  "SECURITY_PATCH": "2026-01-01",
  "DEVICE_INITIAL_SDK_INT": "31",
  "SPOOF_BUILD": true,
  "SPOOF_PROPS": true,
  "SPOOF_PROVIDER": true,
  "SPOOF_SIGNATURE": false
}
EOF
_REGISTER_FILE_METADATA "system" "etc/unica" 0 0 0755 "u:object_r:system_file:s0"
_REGISTER_FILE_METADATA "system" "etc/unica/pif.json" 0 0 0644 "u:object_r:system_file:s0"

# 3. Install boot property sanitizer rc (runs at late-fs / boot_completed)
mkdir -p "${SYS_ROOT}/etc/init"
cat > "${SYS_ROOT}/etc/init/unica_pif.rc" <<'EOF'
# UN1CA Play Integrity & Attestation Readiness Hook
on property:sys.boot_completed=1
    setprop ro.boot.verifiedbootstate green
    setprop ro.boot.flash.locked 1
    setprop ro.boot.vbmeta.device_state locked
    setprop ro.boot.warranty_bit 0
    setprop ro.warranty_bit 0
    setprop ro.vendor.boot.warranty_bit 0
EOF
_REGISTER_FILE_METADATA "system" "etc/init/unica_pif.rc" 0 0 0644 "u:object_r:system_file:s0"

LOG_OK "Play Integrity Fix & attestation profile installed."
