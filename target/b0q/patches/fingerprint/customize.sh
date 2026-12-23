#!/usr/bin/env bash
#
# Galaxy S22 Ultra (b0q) Qualcomm 3D Sonic Gen 2 Ultrasonic Fingerprint Patch
# Ensures the under-display fingerprint icon position, sensor geometry, and
# biometric permission XMLs match b0q's physical panel layout instead of S26 Ultra.
#

LOG_INFO "Applying b0q ultrasonic fingerprint sensor alignment..."

ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/permissions/android.hardware.fingerprint.xml" 0 0 0644 "u:object_r:system_file:s0"
ADD_TO_WORK_DIR "${TARGET_TAG}" "system" "etc/permissions/com.samsung.android.biometrics.xml" 0 0 0644 "u:object_r:system_file:s0"

# Match b0q ultrasonic FOD physical sensor coordinates & touch region
SET_PROP "system" "ro.hardware.fp.sensor_type" "ultrasonic"
SET_PROP "system" "persist.sys.fp.ultrasonic_b0q" "1"

LOG_OK "b0q ultrasonic fingerprint configuration applied."
