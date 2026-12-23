#!/usr/bin/env bash
#
# Galaxy S22 Ultra (b0q) Vendor fstab & dm-verity/AVB Patch
# Safely strips avb/avb_keys/verify flags from vendor/etc/fstab.* so repacked
# EROFS system/product/system_ext partitions mount cleanly on an unlocked bootloader.
# Optional: set DISABLE_FBE=1 in local.env if booting decrypted with TWRP.
#

LOG_INFO "Patching b0q vendor fstab entries (AVB / dm-verity)..."

VENDOR_ROOT="$(_RESOLVE_PART_ROOT "vendor")"
FSTAB_COUNT=0

for fstab in "${VENDOR_ROOT}/etc/fstab."* "${VENDOR_ROOT}/etc/fstab"; do
    [[ -f "${fstab}" ]] || continue
    LOG_INFO "Patching $(basename "${fstab}")..."

    # Remove AVB & verity mount flags that block modified system/product partitions
    sed -i \
        -e 's/,avb=vbmeta_system//g' \
        -e 's/,avb=vbmeta//g' \
        -e 's/,avb_keys=[^,[:space:]]*//g' \
        -e 's/,avb//g' \
        -e 's/,verify//g' \
        -e 's/,support_scfs//g' \
        "${fstab}"

    # Optional decryption support for TWRP internal storage access
    if [[ "${DISABLE_FBE:-0}" == "1" ]]; then
        LOG_WARN "DISABLE_FBE=1: converting fileencryption -> encryptable in $(basename "${fstab}")"
        sed -i 's/fileencryption=[^,[:space:]]*/encryptable=footer/g' "${fstab}"
    fi

    FSTAB_COUNT=$(( FSTAB_COUNT + 1 ))
done

# Ensure vendor overlay & product identification properties stay aligned with b0q
SET_PROP "vendor" "ro.vendor.unica.target" "b0q"

LOG_OK "Patched ${FSTAB_COUNT} vendor fstab file(s)."
