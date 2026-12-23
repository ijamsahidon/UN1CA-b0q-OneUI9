#!/usr/bin/env bash
#
# Multi-CSC OXM Feature Enhancements (XME Malaysia, XSP, INS, TGY, KOO, EUX, etc.)
# Applies clean XML overrides to any decoded cscfeature.xml files under optics/configs/carriers.
#

if [[ "${TARGET_ENABLE_MULTI_CSC_MODS:-true}" != "true" ]]; then
    LOG_WARN "Multi-CSC mods disabled via TARGET_ENABLE_MULTI_CSC_MODS=false"
    return 0
fi

OPTICS_ROOT="$(_RESOLVE_PART_ROOT "optics")"
if [[ ! -d "${OPTICS_ROOT}/configs/carriers" ]]; then
    LOG_WARN "optics/configs/carriers not present; skipping CSC XML patching."
    return 0
fi

LOG_INFO "Applying Multi-CSC enhancements across decoded cscfeature.xml files..."

PATCHED_COUNT=0
while IFS= read -r -d '' csc_xml; do
    # Only patch plain-text XML (skip Samsung OMC-encrypted binary XMLs unless decoded)
    if head -c 5 "${csc_xml}" 2>/dev/null | grep -q '<?xml'; then
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_VoiceCall_ConfigRecording" "RecordingAllowed"
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_Setting_SupportRealTimeNetworkSpeed" "TRUE"
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_Camera_ShutterSoundMenu" "TRUE"
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_Wifi_Support5GHzHotspot" "TRUE"
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_Common_SupportLTEPreferredMode" "TRUE"
        SET_CSC_FEATURE "${csc_xml}" "CscFeature_SystemUI_ConfigOverrideDataIcon" "--delete"
        PATCHED_COUNT=$(( PATCHED_COUNT + 1 ))
    fi
done < <(find "${OPTICS_ROOT}/configs/carriers" -type f -name "cscfeature.xml" -print0)

LOG_OK "Enhanced ${PATCHED_COUNT} decoded cscfeature.xml file(s)."
