#!/usr/bin/env bash
#
# Galaxy S22 Ultra (b0q) Vendor fstab & dm-verity/AVB Patch
# Safely strips avb/avb_keys/verify flags from vendor/etc/fstab.* so repacked
# EROFS system/product/system_ext partitions mount cleanly on an unlocked bootloader.
# Optional: set DISABLE_FBE=1 in local.env if booting decrypted with TWRP.
#

LOG_INFO "Patching b0q vendor fstab entries (filesystem=${TARGET_OS_FILE_SYSTEM:-erofs}, AVB / dm-verity)..."

VENDOR_ROOT="$(_RESOLVE_PART_ROOT "vendor")"
FSTAB_COUNT=0
FS_TYPE="${TARGET_OS_FILE_SYSTEM:-erofs}"

for fstab in "${VENDOR_ROOT}/etc/fstab."* "${VENDOR_ROOT}/etc/fstab"; do
    [[ -f "${fstab}" ]] || continue
    case "$(basename "${fstab}")" in
        *ramplus*|*emmc) continue ;;
    esac
    LOG_INFO "Patching $(basename "${fstab}")..."

    # Rewrite logical dynamic partitions to TARGET_OS_FILE_SYSTEM (erofs/ext4) and strip AVB/verity flags
    python3 - "${fstab}" "${FS_TYPE}" <<'PYEOF'
import re, sys

fstab_path, fs_type = sys.argv[1], sys.argv[2]
LOGICAL_PARTS = {"system", "system_ext", "product", "vendor", "odm", "vendor_dlkm", "odm_dlkm", "system_dlkm"}

lines = open(fstab_path, "r", encoding="utf-8", errors="replace").read().splitlines()
out = []
seen = set()
for line in lines:
    m = re.match(r'^(\S+)(\s+)/([a-z_]+)(\s+)(\S+)(\s+)(\S+)(\s+)(.*)$', line)
    if m and m.group(3) in LOGICAL_PARTS:
        src, _, part, _, _, _, _, _, flags = m.groups()
        flag_list = [f for f in flags.split(",") if f and not (f == "avb" or f.startswith("avb=") or f.startswith("avb_keys=") or f == "verify" or f == "support_scfs")]
        if part in seen:
            continue
        seen.add(part)
        out.append(f"{src}\t/{part}\t{fs_type}\tro\t{','.join(flag_list)}")
    else:
        # Also strip avb/verify flags on any other lines (e.g. /prism, /optics) safely
        line = re.sub(r'(^|[,\s])avb(=[^,\s]*)?,', r'\1', line)
        line = re.sub(r',avb(=[^,\s]*)?', '', line)
        line = re.sub(r',avb_keys=[^,\s]*', '', line)
        line = re.sub(r',verify\b|,support_scfs\b', '', line)
        out.append(line)

open(fstab_path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PYEOF

    # Optional decryption support for TWRP internal storage access
    if [[ "${DISABLE_FBE:-0}" == "1" ]]; then
        LOG_WARN "DISABLE_FBE=1: converting fileencryption -> encryptable in $(basename "${fstab}")"
        sed -i 's/fileencryption=[^,[:space:]]*/encryptable=footer/g' "${fstab}"
    fi

    FSTAB_COUNT=$(( FSTAB_COUNT + 1 ))
done

# Ensure vendor overlay & product identification properties stay aligned with b0q
SET_PROP "vendor" "ro.vendor.unica.target" "b0q"

# Galaxy S26 Ultra (SM-S948B) is strictly 64-bit only (arm64-v8a: no app_process32,
# no init.zygote64_32.rc, no 32-bit /system/bin/linker). Align b0q vendor/odm to zygote64.
LOG_INFO "Aligning b0q vendor/odm ABI & init services to 64-bit-only (zygote64)..."
SET_PROP "vendor" "ro.zygote" "zygote64"
SET_PROP "vendor" "ro.vendor.product.cpu.abilist" "arm64-v8a"
SET_PROP "vendor" "ro.vendor.product.cpu.abilist32" ""
SET_PROP "vendor" "ro.vendor.product.cpu.abilist64" "arm64-v8a"
if [[ -f "${WORK_DIR}/odm/etc/build.prop" ]]; then
    SET_PROP "odm" "ro.odm.product.cpu.abilist" "arm64-v8a"
    SET_PROP "odm" "ro.odm.product.cpu.abilist32" ""
    SET_PROP "odm" "ro.odm.product.cpu.abilist64" "arm64-v8a"
fi

# Prevent boringssl_self_test32_vendor (reboot_on_failure!) from bootlooping without 32-bit linker
BSSL_RC="${VENDOR_ROOT}/etc/init/boringssl_self_test.rc"
if [[ -f "${BSSL_RC}" ]]; then
    sed -i '/boringssl_self_test32_vendor/d' "${BSSL_RC}"
    LOG_INFO "Disabled 32-bit boringssl_self_test32_vendor in vendor/etc/init/boringssl_self_test.rc"
fi

# Remove 32-bit-only legacy HIDL vendor init services (audio already has 64-bit override _64.rc)
for rc32 in \
    "etc/init/android.hardware.media.omx@1.0-service.rc" \
    "etc/init/android.hardware.cas@1.2-service-lazy.rc"; do
    if [[ -f "${VENDOR_ROOT}/${rc32}" ]]; then
        DELETE_FROM_WORK_DIR "vendor" "${rc32}"
        LOG_INFO "Disabled 32-bit legacy vendor service: ${rc32}"
    fi
done

LOG_OK "Patched ${FSTAB_COUNT} vendor fstab file(s) and aligned b0q vendor for 64-bit-only One UI 9."
