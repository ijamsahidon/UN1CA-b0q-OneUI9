#!/usr/bin/env bash
#
# Android 17 (One UI 9.0, API 37) <-> Galaxy S22 Ultra (b0q, Vendor API 36 / First API 31)
# Treble / VINTF / VNDK / SEPolicy Compatibility Bridge
#
# Without these compatibility adjustments, Android 17's init/servicemanager will
# fail VINTF matrix verification or abort on missing legacy VNDK 31 APEX libraries
# when paired with SM8450's vendor partition.
#

LOG_INFO "Applying Android 17 (One UI 9) -> b0q vendor compatibility bridge..."

# 1. Preserve target VNDK 31 APEX & legacy Treble compatibility libraries
ADD_TO_WORK_DIR "${TARGET_TAG}" "system_ext" "apex/com.android.vndk.v31.apex" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/vintf/compatibility_matrix.device.xml" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system_ext" "etc/vintf/manifest.xml" 0 0 0644 "u:object_r:system_file:s0"

# 2. Preserve target SELinux mapping files matching vendor_sepolicy (API 36 -> API 37 bridge)
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/selinux/mapping/31.0.cil" 0 0 0644 "u:object_r:sepolicy_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/selinux/mapping/36.0.cil" 0 0 0644 "u:object_r:sepolicy_file:s0"

# 3. Align first API level & Treble VNDK properties with S22 Ultra vendor
SET_PROP "system" "ro.product.first_api_level" "${TARGET_PRODUCT_FIRST_API_LEVEL:-31}"
SET_PROP "system" "ro.vndk.version" "${TARGET_VNDK_VERSION:-31}"
SET_PROP "system" "ro.treble.enabled" "true"
SET_PROP "system" "ro.build.version.oneui" "${SOURCE_ONEUI_VERSION:-90000}"

# 4. Prevent Android 17 apexd / gsid persistence regressions on older 5.10 GKI kernels
SET_PROP "system" "ro.apex.updatable" "true"
SET_PROP "system" "persist.sys.fuse.passthrough.enable" "true"
SET_PROP "system" "ro.Incremental.enable" "yes"

# 5. Prevent pre-compiled vendor_sepolicy mismatch crash by removing stale precompiled_sepolicy
VENDOR_ROOT="$(_RESOLVE_PART_ROOT "vendor")"
if [[ -f "${VENDOR_ROOT}/etc/selinux/precompiled_sepolicy" ]]; then
    LOG_INFO "Removing vendor precompiled_sepolicy so init compiles merged Android 17 + b0q policy at boot"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.product_sepolicy_and_mapping.sha256"
    DELETE_FROM_WORK_DIR "vendor" "etc/selinux/precompiled_sepolicy.system_ext_sepolicy_and_mapping.sha256"
fi

LOG_OK "One UI 9 (Android 17) compatibility bridge applied."
