#!/usr/bin/env bash
#
# Galaxy S26 Ultra One UI 9 Media Preservation Mod
# Keeps S26 Ultra audio assets, wallpapers, and lockscreen live effects intact
# while configuring S22 Ultra WQHD+ wallpaper scaling metadata.
#

LOG_INFO "Preserving Galaxy S26 Ultra One UI 9 media assets..."

SET_PROP "system" "ro.config.ringtone" "Over_the_Horizon.ogg"
SET_PROP "system" "ro.config.notification_sound" "Spaceline.ogg"
SET_PROP "system" "ro.config.alarm_alert" "Homecoming.ogg"
SET_FLOATING_FEATURE_CONFIG "SEC_FLOATING_FEATURE_LOCKSCREEN_CONFIG_LIVE_WALLPAPER" "TRUE"

LOG_OK "Galaxy S26 Ultra media pack configured."
