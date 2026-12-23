#
# Platform Configuration: Qualcomm Snapdragon 8 Gen 1 (SM8450 / taro)
# Shared across Galaxy S22 Snapdragon series (r0q / g0q / b0q)
#

PLATFORM_NAME="Qualcomm Snapdragon 8 Gen 1"
PLATFORM_SOC="sm8450"
PLATFORM_BOARD="taro"
PLATFORM_ARCH="arm64"
PLATFORM_GPU="adreno730"
PLATFORM_KERNEL_VERSION="5.10"

# SM8450 Hardware / VNDK Compatibility
PLATFORM_VNDK_VERSION="31"
PLATFORM_VENDOR_API_LEVEL="36"
PLATFORM_SUPPORTS_64BIT_ONLY=false
PLATFORM_HAS_VENDOR_DLKM=true

# SM8450 Hexagon NPU cannot execute SM8850 (S26 Ultra) on-device LLM weights directly;
# Galaxy AI patch routes unsupported local LLM calls to Samsung Cloud fallback.
PLATFORM_SUPPORTS_S26_LOCAL_LLM=false
PLATFORM_HEXAGON_ARCH="v69"
