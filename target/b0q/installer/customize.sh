#!/sbin/sh
#
# Device verification assertions for TWRP recovery installation
# Ensures ROM is only flashed onto unlockable Snapdragon Galaxy S22 Ultra (b0q) variants.
#

DEVICE="$(getprop ro.product.device)"
MODEL="$(getprop ro.bootloader)"

case "${DEVICE}" in
    b0q|b0qxx|b0qzhx|b0qksx)
        ;;
    *)
        case "${MODEL}" in
            S908E*|S9080*|S908N*)
                ;;
            *)
                echo "ERROR: Incompatible device detected (device='${DEVICE}', bootloader='${MODEL}')."
                echo "This ROM supports Galaxy S22 Ultra Snapdragon (b0q: SM-S908E / SM-S9080 / SM-S908N) ONLY."
                exit 1
                ;;
        esac
        ;;
esac
