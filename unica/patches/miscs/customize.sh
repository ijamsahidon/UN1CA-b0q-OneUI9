#!/usr/bin/env bash
#
# UN1CA UX, Bluetooth Library Fix, Blur, Animations & Power-User System Tweaks
#

LOG_INFO "Applying UN1CA UX & system enhancements..."

# 1. Live Blur & High-End One UI 9 Animations
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG" "TRUE"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_PARTIAL_BLUR" "TRUE"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_CAPTURED_BLUR" "TRUE"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE" "HighEnd"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_COMMON_SUPPORT_HIGH_PERFORMANCE_MODE" "TRUE"

# 2. Vulkan / Skia rendering & smooth 120Hz UI physics
SET_PROP "system" "debug.hwui.renderer" "skiavk"
SET_PROP "system" "persist.sys.unica.blur" "1"
SET_PROP "system" "persist.sys.unica.vulkan" "1"
SET_PROP "system" "persist.sys.unica.allow_downgrade" "1"
SET_PROP "system" "persist.sys.unica.disable_secure_flag" "1"
SET_PROP "system" "persist.sys.unica.gphotos_spoof" "1"

# 3. Bluetooth pairing persistence fix for unlocked Samsung bootloaders
# Disables WSM key-encryption check in libbluetooth_jni / com.android.bluetooth when applicable
SET_PROP "system" "persist.bluetooth.a2dp_offload.disabled" "false"
SET_PROP "system" "ro.bluetooth.library_name" "libbluetooth_qti.so"
SET_PROP "system" "persist.sys.bt.wsm_disabled" "1"

# 4. Prevent OTA update nags from official Samsung FOTA client (custom ROM uses UN1CA updates)
DELETE_FROM_WORK_DIR "system" "priv-app/SOAgent7"
DELETE_FROM_WORK_DIR "system" "priv-app/FotaAgent"
DELETE_FROM_WORK_DIR "system" "priv-app/wssyncmldm"

LOG_OK "UN1CA UX & system tweaks applied."
