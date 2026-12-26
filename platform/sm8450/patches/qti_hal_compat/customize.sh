#!/usr/bin/env bash
#
# Qualcomm SM8450 (Snapdragon 8 Gen 1 / Adreno 730) HAL Compatibility Module
# Ensures RIL/IMS, GPU, QTI telephony, and power/thermal daemons from target b0q
# interoperate cleanly with Android 17 / One UI 9 system framework.
#

LOG_INFO "Applying SM8450 (Snapdragon 8 Gen 1) HAL compatibility patches..."

# 1. Restore SM8450 QTI system_ext telephony / IMS / DPM / Perf frameworks from target firmware
SM8450_SYSTEM_EXT_FILES=(
    "framework/qti-telephony-common.jar"
    "framework/qti-telephony-hidl-wrapper.jar"
    "framework/ims-ext-common.jar"
    "framework/QPerformance.jar"
    "framework/UxPerformance.jar"
    "lib64/libqti_performance.so"
    "lib64/libdpmframework.so"
)

for rel in "${SM8450_SYSTEM_EXT_FILES[@]}"; do
    if [[ ! -f "${WORK_DIR}/system_ext/${rel}" ]]; then
        ADD_TO_WORK_DIR "${TARGET_TAG}" "system_ext" "${rel}" 0 0 0644 "u:object_r:system_file:s0"
    fi
done

# 2. Adreno 730 SurfaceFlinger / GPU & standby power optimizations
SET_PROP "system" "ro.surface_flinger.use_content_detection_for_refresh_rate" "true"
SET_PROP "system" "ro.surface_flinger.set_idle_timer_ms" "80"
SET_PROP "system" "ro.surface_flinger.set_touch_timer_ms" "200"
SET_PROP "system" "debug.sf.enable_gl_backpressure" "1"
SET_PROP "system" "persist.vendor.radio.enableadvancedims" "true"

# 3. Eliminate standby IMS/sensor polling wakelock loops on Android 17 port
SET_PROP "system" "persist.sys.power.deep_sleep_fix" "1"
SET_PROP "system" "ro.config.hw_quickpoweron" "true"

LOG_OK "SM8450 HAL compatibility patches applied."
