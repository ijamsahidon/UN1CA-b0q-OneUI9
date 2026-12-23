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
    "app/AREmojiEditor"
    "app/AvatarEmojiSticker"
    "app/LiveDrawing"
    "app/DECO_PIC"
    "app/SamsungTTSVoice_de_DE_f00"
    "app/SamsungTTSVoice_es_ES_f00"
    "app/SamsungTTSVoice_fr_FR_f00"
    "app/SamsungTTSVoice_it_IT_f00"
    "app/SamsungTTSVoice_ru_RU_f00"
    "app/SamsungTTSVoice_pt_BR_f00"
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
