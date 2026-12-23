#!/usr/bin/env bash
#
# Galaxy S22 Ultra (b0q) Camera Compatibility Patch
# Restores b0q camera tuning XMLs, portrait/bokeh data, and sensor calibration
# from stock S22 Ultra firmware so 108MP, 0.6x UW, 3x, 10x periscope, Space Zoom,
# and 40MP front camera function properly inside One UI 9 SamsungCamera.
#

LOG_INFO "Applying b0q camera tuning & HAL compatibility..."

# 1. Replace S26 Ultra camera-feature XML & sensor data with b0q stock configs
DELETE_FROM_WORK_DIR "system" "cameradata/camera-feature.xml"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "cameradata/camera-feature.xml" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "cameradata/portrait_data" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "cameradata/singletake" 0 0 0644 "u:object_r:system_file:s0"

# 2. Restore b0q system-side camera post-processing/ISP bridge libraries
B0Q_CAM_LIBS=(
    "lib64/libhumantracking_util.camera.samsung.so"
    "lib64/libMultiFrameProcessing30.camera.samsung.so"
    "lib64/libMultiFrameProcessing30.snapwrapper.camera.samsung.so"
    "lib64/libSwIsp_core.camera.samsung.so"
    "lib64/libSwIsp_wrapper_v1.camera.samsung.so"
)

for lib in "${B0Q_CAM_LIBS[@]}"; do
    ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "${lib}" 0 0 0644 "u:object_r:system_lib_file:s0"
done

# 3. Enable Pro Video / Expert RAW / Superfine JPEG capabilities on b0q
SET_PROP "system" "persist.vendor.camera.expose.aux" "1"
SET_PROP "system" "ro.camera.enable_oneui9_ui" "1"

LOG_OK "b0q camera compatibility applied."
