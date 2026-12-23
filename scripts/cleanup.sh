#!/usr/bin/env bash
#
# Clean build artifacts for UN1CA-b0q-OneUI9
# Usage: unica cleanup [work|fw|odin|tools|all]   (default: work)
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
REQUIRE_ENV

MODE="${1:-work}"
case "${MODE}" in
    work)
        rm -rf "${WORK_DIR}" "${TMP_DIR}"
        LOG_OK "Cleaned work_dir and tmp."
        ;;
    fw)
        rm -rf "${FW_DIR}" "${WORK_DIR}" "${TMP_DIR}"
        LOG_OK "Cleaned extracted firmware cache and work_dir."
        ;;
    odin)
        rm -rf "${ODIN_DIR}"
        LOG_OK "Cleaned downloaded Odin tarballs."
        ;;
    tools)
        rm -rf "${OUT_DIR}/tools"
        LOG_OK "Cleaned host build tools."
        ;;
    all)
        rm -rf "${OUT_DIR}"
        LOG_OK "Cleaned entire out/ directory."
        ;;
    *)
        ABORT "Unknown cleanup mode '${MODE}'. Valid modes: work, fw, odin, tools, all"
        ;;
esac
