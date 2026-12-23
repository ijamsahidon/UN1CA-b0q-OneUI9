#!/usr/bin/env bash
#
# Target-specific debloat for Galaxy S22 Ultra (b0q)
# Removes Galaxy S26 Ultra hardware-specific binaries, incompatible SM8850 NPU models,
# and redundant blobs so the repacked One UI 9 OS fits comfortably inside b0q's
# 11.74 GB super partition (qti_dynamic_partitions).
#

LOG_INFO "Running b0q target hardware cleanup..."

# Remove S26 Ultra-only on-device NPU weight packages built for qc_sm8850 / qc_sm8750
# (These cannot run on SM8450 Hexagon v69 DSP and consume ~1.5-2.5 GB of super space)
S26U_INCOMPATIBLE_SYSTEM_PATHS=(
    "etc/ai/models/qc_sm8850"
    "etc/ai/models/qc_sm8750"
    "priv-app/SamsungOfflineLanguageModel_SM8850"
    "priv-app/SamsungLanguageCore_SM8850"
    "priv-app/AiCoreModelData"
    "app/SatelliteService"
    "priv-app/SatelliteGateway"
    "etc/permissions/privapp-permissions-com.samsung.android.satellite.xml"
)

for rel in "${S26U_INCOMPATIBLE_SYSTEM_PATHS[@]}"; do
    DELETE_FROM_WORK_DIR "system" "${rel}"
done

# Remove S26 Ultra 200MP / SM8850 ISP & camera tuning configs that conflict with b0q vendor HAL
S26U_CAMERA_CONFLICTS=(
    "etc/cameradata/camera-feature-pa3q.xml"
    "etc/cameradata/portrait_data_pa3q"
    "lib64/libsecnativefeature_pa3q.so"
)

for rel in "${S26U_CAMERA_CONFLICTS[@]}"; do
    DELETE_FROM_WORK_DIR "system" "${rel}"
done

# Remove S26 Ultra-specific system_ext QTI/display blobs that clash with SM8450 vendor
S26U_SYSTEM_EXT_CONFLICTS=(
    "etc/vintf/manifest/manifest_pa3q.xml"
    "etc/permissions/com.qualcomm.qti.wifi7.xml"
)

for rel in "${S26U_SYSTEM_EXT_CONFLICTS[@]}"; do
    DELETE_FROM_WORK_DIR "system_ext" "${rel}"
done

LOG_OK "Completed b0q target cleanup."
