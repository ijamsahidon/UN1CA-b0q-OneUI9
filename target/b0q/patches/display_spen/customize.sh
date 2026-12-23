#!/usr/bin/env bash
#
# Galaxy S22 Ultra (b0q) Display & S Pen Patch
# 1. Restores b0q panel calibration, MDNIE XMLs, and display-config profiles (1440x3088 LTPO).
# 2. Ensures Wacom S Pen digitizer & BLE Air Actions (USP 40) work cleanly on One UI 9.
#

LOG_INFO "Restoring b0q WQHD+ LTPO display calibration & BLE S Pen support..."

# Restore b0q display/MDNIE calibration configs
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/displayconfig" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/mdnie" 0 0 0644 "u:object_r:system_file:s0"

# Restore b0q BLE S Pen Air Command & remote service overlays if missing from S26U
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/permissions/com.sec.feature.spen_usp_level40.xml" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "priv-app/AirCommand" 0 0 0644 "u:object_r:system_file:s0"

# Display density & WQHD+ default scaling
SET_PROP "system" "ro.sf.lcd_density" "480"
SET_PROP "system" "persist.sys.sf.color_saturation" "1.0"

LOG_OK "b0q display & S Pen support configured."
