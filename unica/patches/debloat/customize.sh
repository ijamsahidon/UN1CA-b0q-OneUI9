#!/usr/bin/env bash
#
# Smart Debloat Module
# Keeps Samsung core UX, Galaxy AI, S Pen, Good Lock compatibility, Camera, and Gallery intact
# while removing preinstalled third-party stubs & carrier bloat so combined dynamic partitions
# stay well under b0q's 11.74 GB TARGET_SUPER_GROUP_SIZE.
#

LOG_INFO "Running smart debloat..."

SYSTEM_DEBLOAT=(
    "app/FBAppManager_NS"
    "priv-app/FBInstaller_NS"
    "priv-app/FBServices"
    "app/OneDrive_Samsung_v3"
    "priv-app/OneDrive_Samsung_v3"
    "app/LinkedIn_SamsungStub"
    "app/Spotify_Stub"
    "app/Netflix_stub"
    "app/Netflix_activationCommon"
    "priv-app/SamsungGlobalGoals"
    "app/SamsungFree"
    "priv-app/SamsungFree"
    "priv-app/Upday"
    "app/SamsungKidsInstaller"
    "priv-app/SamsungKidsInstaller"
    "app/AREmoji"
    "priv-app/AREmoji"
    "app/AREmojiEditor"
    "priv-app/AREmojiEditor"
    "app/AvatarEmojiSticker"
    "priv-app/AvatarEmojiSticker"
    "app/LiveDrawing"
    "app/DECO_PIC"
    "priv-app/DECO_PIC"
    "app/SamsungTTSVoice_ar_AE_m00_ICLM"
    "app/SamsungTTSVoice_de_DE_f00"
    "app/SamsungTTSVoice_es_ES_f00"
    "app/SamsungTTSVoice_es_MX_f00_ICLM"
    "app/SamsungTTSVoice_es_US_f00"
    "app/SamsungTTSVoice_fr_FR_f00"
    "app/SamsungTTSVoice_hi_IN_f00_ICLM"
    "app/SamsungTTSVoice_id_ID_f00_ICLM"
    "app/SamsungTTSVoice_it_IT_f00"
    "app/SamsungTTSVoice_pl_PL_f00_ICLM"
    "app/SamsungTTSVoice_pt_BR_f00"
    "app/SamsungTTSVoice_ru_RU_f00"
    "app/SamsungTTSVoice_ru_RU_f00_ICLM"
    "app/SamsungTTSVoice_th_TH_f00_ICLM"
    "app/SamsungTTSVoice_vi_VN_f00_ICLM"
    "priv-app/Tips"
    "app/KidsHome_Installer"
    "app/PartnerBookmarksProvider"
    "app/ChromeCustomizations"
)

PRODUCT_DEBLOAT=(
    "app/YouTubeMusicPreload"
    "app/Meet"
    "app/DuoStub"
    "priv-app/Velvet_Stub"
    "app/MapsStub"
)

PRISM_DEBLOAT=(
    "preload"
)

for rel in "${SYSTEM_DEBLOAT[@]}"; do
    DELETE_FROM_WORK_DIR "system" "${rel}"
done

for rel in "${PRODUCT_DEBLOAT[@]}"; do
    DELETE_FROM_WORK_DIR "product" "${rel}"
done

for rel in "${PRISM_DEBLOAT[@]}"; do
    DELETE_FROM_WORK_DIR "prism" "${rel}"
done

LOG_OK "Smart debloat complete."
