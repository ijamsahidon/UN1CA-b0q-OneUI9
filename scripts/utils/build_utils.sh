#!/usr/bin/env bash
#
# Partition imaging (EROFS / EXT4), dynamic partition list generation,
# and signed TWRP ZIP packaging utilities.
#

# Auto-detect exact super partition size from extracted target super.img via lpdump when available
DETECT_SUPER_SIZES() {
    local target_super="$1"
    if command -v lpdump >/dev/null 2>&1 && [[ -f "${target_super}" ]]; then
        local detected_super detected_group
        detected_super="$(lpdump "${target_super}" 2>/dev/null | awk '/Size:/ {print $2; exit}')"
        detected_group="$(lpdump "${target_super}" 2>/dev/null | awk -v grp="${TARGET_SUPER_GROUP_NAME}" '
            $0 ~ "Name: " grp {found=1}
            found && /Maximum size:/ {print $3; exit}
        ')"
        if [[ -n "${detected_super}" && "${detected_super}" =~ ^[0-9]+$ ]]; then
            TARGET_SUPER_PARTITION_SIZE="${detected_super}"
            export TARGET_SUPER_PARTITION_SIZE
            LOG_INFO "Auto-detected TARGET_SUPER_PARTITION_SIZE=${TARGET_SUPER_PARTITION_SIZE}"
        fi
        if [[ -n "${detected_group}" && "${detected_group}" =~ ^[0-9]+$ ]]; then
            TARGET_SUPER_GROUP_SIZE="${detected_group}"
            export TARGET_SUPER_GROUP_SIZE
            LOG_INFO "Auto-detected TARGET_SUPER_GROUP_SIZE=${TARGET_SUPER_GROUP_SIZE}"
        fi
    fi
}

# Build an EROFS or EXT4 partition image from WORK_DIR/<partition>
# Usage: BUILD_PARTITION_IMAGE <partition> <output_img>
BUILD_PARTITION_IMAGE() {
    local part="$1"
    local out_img="$2"
    local fs_type="${TARGET_OS_FILE_SYSTEM:-erofs}"
    local src_dir="${WORK_DIR}/${part}"
    local fs_cfg="${WORK_DIR}/configs/fs_config-${part}"
    local fc_cfg="${WORK_DIR}/configs/file_contexts-${part}"

    [[ -d "${src_dir}" ]] || ABORT "Partition directory ${src_dir} does not exist"

    local mount_point="/${part}"
    [[ "${part}" == "system" ]] && mount_point="/"

    LOG_STEP "Building ${part}.img (${fs_type})..."
    rm -f "${out_img}"

    if [[ "${fs_type}" == "erofs" ]]; then
        # Build merged SELinux file_contexts from extracted partition contexts + UN1CA overrides
        local merged_fc="${WORK_DIR}/configs/merged_file_contexts-${part}"
        : > "${merged_fc}"
        for cand_fc in \
            "${fc_cfg}" \
            "${WORK_DIR}/system/system/etc/selinux/plat_file_contexts" \
            "${WORK_DIR}/system_ext/etc/selinux/system_ext_file_contexts" \
            "${WORK_DIR}/product/etc/selinux/product_file_contexts" \
            "${WORK_DIR}/vendor/etc/selinux/vendor_file_contexts" \
            "${WORK_DIR}/odm/etc/selinux/odm_file_contexts" \
            "${WORK_DIR}/vendor_dlkm/etc/selinux/vendor_dlkm_file_contexts"; do
            [[ -f "${cand_fc}" ]] && cat "${cand_fc}" >> "${merged_fc}"
        done

        # Apply exact file/dir permission modes from fs_config-<part> on disk before mkfs.erofs
        # (Ubuntu mkfs.erofs 1.7.1 lacks --fs-config-file, and imgkit_scuti unpack writes 0644)
        if [[ -s "${fs_cfg}" ]]; then
            python3 - "${part}" "${src_dir}" "${fs_cfg}" <<'PYEOF'
import os, sys

part, src_dir, fs_cfg = sys.argv[1], sys.argv[2], sys.argv[3]
applied = 0
with open(fs_cfg, "r", encoding="utf-8", errors="replace") as fh:
    for line in fh:
        parts = line.strip().split()
        if len(parts) < 4:
            continue
        rel, mode_str = parts[0], parts[3]
        if rel in ("/", "", f"{part}", f"{part}/"):
            continue
        # Strip leading "/" or "<part>/" prefix
        rel_clean = rel.lstrip("/")
        if rel_clean.startswith(part + "/"):
            rel_clean = rel_clean[len(part) + 1:]
        full = os.path.join(src_dir, rel_clean)
        if not os.path.lexists(full) or os.path.islink(full):
            continue
        try:
            mode = int(mode_str, 8) & 0o7777
            # Ensure owner read/write (and dir exec) for host packing while preserving +x bits
            if os.path.isdir(full):
                mode |= 0o700
            else:
                mode |= 0o600
            os.chmod(full, mode)
            applied += 1
        except (ValueError, OSError):
            pass
print(f"Applied fs_config modes to {applied} entries in {part}")
PYEOF
        fi

        if command -v mkfs.erofs >/dev/null 2>&1; then
            local erofs_args=(
                "-z" "${EROFS_COMPRESSION:-lz4hc,9}"
                "-T" "1230768000"
                "--mount-point=${mount_point}"
            )
            if mkfs.erofs --help 2>&1 | grep -q -- "--fs-config-file"; then
                [[ -f "${fs_cfg}" ]] && erofs_args+=("--fs-config-file=${fs_cfg}")
            else
                erofs_args+=("--all-root")
            fi
            [[ -s "${merged_fc}" ]] && erofs_args+=("--file-contexts=${merged_fc}")
            mkfs.erofs "${erofs_args[@]}" "${out_img}" "${src_dir}"
        elif command -v imgkit_scuti >/dev/null 2>&1; then
            local scuti_args=(
                "pack" "--type" "erofs"
                "-s" "${src_dir}"
                "-o" "${out_img}"
                "-m" "${mount_point}"
                "--compress" "lz4"
                "--timestamp" "1230768000"
            )
            [[ -s "${fs_cfg}" ]] && scuti_args+=("--fs-config" "${fs_cfg}")
            [[ -s "${merged_fc}" ]] && scuti_args+=("--file-contexts" "${merged_fc}")
            imgkit_scuti "${scuti_args[@]}"
        else
            ABORT "Neither mkfs.erofs nor imgkit_scuti found."
        fi
    elif [[ "${fs_type}" == "ext4" ]]; then
        REQUIRE_CMD make_ext4fs
        local dir_bytes img_bytes
        dir_bytes="$(du -sb "${src_dir}" | awk '{print $1}')"
        # Add 10% headroom + 32 MiB minimum for ext4 metadata
        img_bytes=$(( dir_bytes + (dir_bytes / 10) + 33554432 ))
        img_bytes=$(( (img_bytes + 4095) / 4096 * 4096 ))
        local ext4_args=(
            "-l" "${img_bytes}"
            "-a" "${mount_point}"
            "-L" "${part}"
        )
        [[ -f "${fs_cfg}" ]] && ext4_args+=("-C" "${fs_cfg}")
        [[ -f "${fc_cfg}" ]] && ext4_args+=("-S" "${fc_cfg}")
        make_ext4fs "${ext4_args[@]}" "${out_img}" "${src_dir}"
    else
        ABORT "Unsupported filesystem '${fs_type}'. Use 'erofs' or 'ext4'."
    fi

    local size_bytes
    size_bytes="$(stat -c%s "${out_img}")"
    LOG_OK "Built ${out_img} ($(( size_bytes / 1048576 )) MiB)"
}

# Generate AOSP two-pass dynamic_partitions_op_list and verify combined size fits inside TARGET_SUPER_GROUP_SIZE
# Usage: GENERATE_DYNAMIC_PARTITIONS_OP_LIST <img_dir> <op_list_out> <partitions...>
GENERATE_DYNAMIC_PARTITIONS_OP_LIST() {
    local img_dir="$1"
    local op_list="$2"
    shift 2
    local parts=("$@")

    local total_bytes=0
    local part size_bytes

    {
        echo "# Remove all existing dynamic partitions and groups before applying full OTA"
        echo "remove_all_groups"
        echo "# Add group ${TARGET_SUPER_GROUP_NAME} with maximum size ${TARGET_SUPER_GROUP_SIZE}"
        echo "add_group ${TARGET_SUPER_GROUP_NAME} ${TARGET_SUPER_GROUP_SIZE}"
        # Pass 1: add all logical partitions first (size 0)
        for part in "${parts[@]}"; do
            local img="${img_dir}/${part}.img"
            [[ -f "${img}" ]] || continue
            echo "# Add partition ${part} to group ${TARGET_SUPER_GROUP_NAME}"
            echo "add ${part} ${TARGET_SUPER_GROUP_NAME}"
        done
        # Pass 2: resize all logical partitions to their 4096-byte aligned sizes
        for part in "${parts[@]}"; do
            local img="${img_dir}/${part}.img"
            [[ -f "${img}" ]] || continue
            size_bytes="$(stat -c%s "${img}")"
            size_bytes=$(( (size_bytes + 4095) / 4096 * 4096 ))
            total_bytes=$(( total_bytes + size_bytes ))
            echo "# Grow partition ${part} from 0 to ${size_bytes}"
            echo "resize ${part} ${size_bytes}"
        done
    } > "${op_list}"

    LOG_INFO "Combined dynamic partitions size : ${total_bytes} bytes ($(( total_bytes / 1048576 )) MiB)"
    LOG_INFO "Target super group limit         : ${TARGET_SUPER_GROUP_SIZE} bytes ($(( TARGET_SUPER_GROUP_SIZE / 1048576 )) MiB)"

    if (( total_bytes > TARGET_SUPER_GROUP_SIZE )); then
        local over_mb=$(( (total_bytes - TARGET_SUPER_GROUP_SIZE) / 1048576 + 1 ))
        ABORT "OS size (${total_bytes}) exceeds TARGET_SUPER_GROUP_SIZE (${TARGET_SUPER_GROUP_SIZE}) by ~${over_mb} MiB! Add more apps to unica/patches/debloat/customize.sh or target/b0q/debloat.sh."
    fi

    local free_mb=$(( (TARGET_SUPER_GROUP_SIZE - total_bytes) / 1048576 ))
    LOG_OK "Dynamic partition budget OK (${free_mb} MiB headroom remaining)."
}

# Build unsparse_super_empty.img for AOSP update_dynamic_partitions()
# Usage: BUILD_SUPER_EMPTY <output_img> <partitions...>
BUILD_SUPER_EMPTY() {
    local out_img="$1"
    shift
    local parts=("$@")

    REQUIRE_CMD lpmake
    local lp_args=(
        --metadata-size 65536
        --super-name super
        --metadata-slots 2
        --device "super:${TARGET_SUPER_PARTITION_SIZE}"
        --group "${TARGET_SUPER_GROUP_NAME}:${TARGET_SUPER_GROUP_SIZE}"
    )
    local part
    for part in "${parts[@]}"; do
        lp_args+=(--partition "${part}:readonly:0:${TARGET_SUPER_GROUP_NAME}")
    done
    lp_args+=(--output "${out_img}")

    lpmake "${lp_args[@]}"
    LOG_OK "Built ${out_img} (super=${TARGET_SUPER_PARTITION_SIZE}, group=${TARGET_SUPER_GROUP_SIZE})"
}

# Patch first_stage_ramdisk/fstab.* inside vendor_boot.img to match TARGET_OS_FILE_SYSTEM
# Preserves all other CPIO entries (permissions, uid/gid, symlinks, device nodes) byte-for-byte.
# Usage: PATCH_VENDOR_BOOT_FSTAB <in_vendor_boot> <out_vendor_boot> [fs_type]
PATCH_VENDOR_BOOT_FSTAB() {
    local in_img="$1"
    local out_img="$2"
    local fs_type="${3:-${TARGET_OS_FILE_SYSTEM:-erofs}}"

    REQUIRE_CMD unpack_bootimg mkbootimg avbtool lz4 python3
    [[ -f "${in_img}" ]] || ABORT "Input vendor_boot image not found: ${in_img}"

    local vb_tmp="${TMP_DIR}/vendor_boot_patch"
    rm -rf "${vb_tmp}"
    mkdir -p "${vb_tmp}/out"

    LOG_STEP "Patching vendor_boot.img first-stage fstab for ${fs_type}..."
    local mkboot_args_str
    mkboot_args_str="$(unpack_bootimg --boot_img "${in_img}" --out "${vb_tmp}/out" --format mkbootimg)"

    local ramdisk
    for ramdisk in "${vb_tmp}/out/"*ramdisk*; do
        [[ -f "${ramdisk}" ]] || continue
        local magic
        magic="$(od -An -tx1 -N4 "${ramdisk}" | tr -d ' \n')"
        local comp=""
        if [[ "${magic}" == 1f8b* ]]; then
            comp="gz"
            gzip -dc "${ramdisk}" > "${vb_tmp}/ramdisk.cpio"
        elif [[ "${magic}" == "02214c18" ]]; then
            comp="lz4"
            lz4 -dc "${ramdisk}" > "${vb_tmp}/ramdisk.cpio"
        else
            LOG_WARN "Skipping unrecognized ramdisk format (${magic}) for $(basename "${ramdisk}")"
            continue
        fi

        python3 - "${vb_tmp}/ramdisk.cpio" "${vb_tmp}/ramdisk.patched.cpio" "${fs_type}" <<'PYEOF'
import re, sys

in_path, out_path, fs_type = sys.argv[1], sys.argv[2], sys.argv[3]
LOGICAL_PARTS = {"system", "system_ext", "product", "vendor", "odm", "vendor_dlkm", "odm_dlkm", "system_dlkm"}

def patch_fstab(text: str) -> str:
    out_lines = []
    seen_logical = set()
    for line in text.splitlines():
        m = re.match(r'^(\S+)(\s+)/([a-z_]+)(\s+)(\S+)(\s+)(\S+)(\s+)(.*)$', line)
        if m and m.group(3) in LOGICAL_PARTS:
            src, s1, part, s2, _oldfs, s3, _oldopts, s4, flags = m.groups()
            # Cleanly strip avb/avb_keys/verify flags while preserving logical,wait,first_stage_mount
            flag_list = [f for f in flags.split(",") if f and not (f == "avb" or f.startswith("avb=") or f.startswith("avb_keys=") or f == "verify")]
            new_line = f"{src}\t/{part}\t{fs_type}\tro\t{','.join(flag_list)}"
            if part in seen_logical:
                continue
            seen_logical.add(part)
            out_lines.append(new_line)
        else:
            out_lines.append(line)
    return "\n".join(out_lines) + "\n"

data = open(in_path, "rb").read()
pos = 0
out = bytearray()
patched_files = []

while pos < len(data):
    if data[pos:pos+6] != b"070701":
        # Preserve any trailing padding after TRAILER!!!
        out.extend(data[pos:])
        break
    hdr = data[pos:pos+110]
    filesize = int(hdr[54:62], 16)
    namesize = int(hdr[94:102], 16)
    name_start = pos + 110
    name_bytes = data[name_start:name_start + namesize]
    name = name_bytes.rstrip(b"\x00").decode("utf-8", "replace")
    data_start = (name_start + namesize + 3) & ~3
    file_data = data[data_start:data_start + filesize]
    next_pos = (data_start + filesize + 3) & ~3

    base = name.rsplit("/", 1)[-1]
    if base.startswith("fstab.") and "ramplus" not in base and not base.endswith("emmc"):
        new_bytes = patch_fstab(file_data.decode("utf-8", "replace")).encode("utf-8")
        patched_files.append(name)
        new_hdr = hdr[:54] + f"{len(new_bytes):08X}".encode("ascii") + hdr[62:]
        out.extend(new_hdr)
        out.extend(name_bytes)
        while len(out) % 4 != 0:
            out.append(0)
        out.extend(new_bytes)
        while len(out) % 4 != 0:
            out.append(0)
    else:
        out.extend(data[pos:next_pos])

    pos = next_pos
    if name == "TRAILER!!!":
        out.extend(data[pos:])
        break

open(out_path, "wb").write(out)
print("Patched CPIO fstab entries:", ", ".join(patched_files) if patched_files else "(none)")
PYEOF

        if [[ "${comp}" == "gz" ]]; then
            gzip -c "${vb_tmp}/ramdisk.patched.cpio" > "${ramdisk}"
        else
            lz4 -l -12 --favor-decSpeed "${vb_tmp}/ramdisk.patched.cpio" "${ramdisk}" -f >/dev/null 2>&1
        fi
        rm -f "${vb_tmp}/ramdisk.cpio" "${vb_tmp}/ramdisk.patched.cpio"
    done

    local vb_repacked="${vb_tmp}/vendor_boot.new.img"
    eval "mkbootimg ${mkboot_args_str} --vendor_boot \"${vb_repacked}\""

    local avb_key="${OUT_DIR}/tools/keys/avb_testkey_rsa4096.pem"
    if [[ ! -f "${avb_key}" ]]; then
        mkdir -p "$(dirname "${avb_key}")"
        openssl genrsa -out "${avb_key}" 4096 2>/dev/null
    fi
    local part_size
    part_size="$(stat -c%s "${in_img}")"
    avbtool add_hash_footer \
        --image "${vb_repacked}" \
        --partition_size "${part_size}" \
        --partition_name vendor_boot \
        --hash_algorithm sha256 \
        --algorithm SHA256_RSA4096 \
        --key "${avb_key}"

    mv -f "${vb_repacked}" "${out_img}"
    rm -rf "${vb_tmp}"
    LOG_OK "Repacked & AVB-signed ${out_img} (${part_size} bytes)"
}

# Patch Samsung PROCA checks out of boot.img kernel (matching salvogiangri/UN1CA proca patch)
# Usage: PATCH_BOOT_PROCA <in_boot_img> <out_boot_img>
PATCH_BOOT_PROCA() {
    local in_img="$1"
    local out_img="$2"

    REQUIRE_CMD unpack_bootimg mkbootimg avbtool python3
    [[ -f "${in_img}" ]] || ABORT "Input boot image not found: ${in_img}"

    local boot_tmp="${TMP_DIR}/boot_proca_patch"
    rm -rf "${boot_tmp}"
    mkdir -p "${boot_tmp}/out"

    LOG_STEP "Patching Samsung PROCA in boot.img..."
    local mkboot_args_str
    mkboot_args_str="$(unpack_bootimg --boot_img "${in_img}" --out "${boot_tmp}/out" --format mkbootimg)"
    [[ -f "${boot_tmp}/out/kernel" ]] || ABORT "Failed to extract kernel from ${in_img}"

    local gz_comp=0
    local magic
    magic="$(od -An -tx1 -N2 "${boot_tmp}/out/kernel" | tr -d ' \n')"
    if [[ "${magic}" == "1f8b" ]]; then
        gz_comp=1
        gzip -dc "${boot_tmp}/out/kernel" > "${boot_tmp}/kernel.raw"
    else
        cp -f "${boot_tmp}/out/kernel" "${boot_tmp}/kernel.raw"
    fi

    local patched_count
    patched_count="$(python3 - "${boot_tmp}/kernel.raw" <<'PYEOF'
import sys

p = sys.argv[1]
data = bytearray(open(p, "rb").read())
changed = 0

# Patch PROCA_CONFIG_ADDR at ARM64 Image header offset 40 -> 0xefecefec
if len(data) >= 44 and data[40:44] not in (b"\x00\x00\x00\x00", b"\xef\xec\xef\xec"):
    data[40:44] = b"\xef\xec\xef\xec"
    changed += 1

# Patch "proca_config\0" -> "fuck_u_sammy\0" (same 13-byte length)
needle = b"proca_config\x00"
repl = b"fuck_u_sammy\x00"
start = 0
while True:
    idx = data.find(needle, start)
    if idx == -1:
        break
    data[idx:idx+len(needle)] = repl
    changed += 1
    start = idx + len(needle)

open(p, "wb").write(data)
print(changed)
PYEOF
)"

    if [[ "${patched_count}" == "0" ]]; then
        LOG_INFO "boot.img kernel already PROCA-free; copying unchanged."
        cp -f "${in_img}" "${out_img}"
        rm -rf "${boot_tmp}"
        return 0
    fi

    LOG_INFO "Applied ${patched_count} PROCA kernel patch(es)."
    if [[ "${gz_comp}" == "1" ]]; then
        gzip -n -f -9 -c "${boot_tmp}/kernel.raw" > "${boot_tmp}/out/kernel"
    else
        mv -f "${boot_tmp}/kernel.raw" "${boot_tmp}/out/kernel"
    fi

    local boot_repacked="${boot_tmp}/boot.new.img"
    eval "mkbootimg ${mkboot_args_str} -o \"${boot_repacked}\""
    printf 'SEANDROIDENFORCE' >> "${boot_repacked}"

    local avb_key="${OUT_DIR}/tools/keys/avb_testkey_rsa4096.pem"
    if [[ ! -f "${avb_key}" ]]; then
        mkdir -p "$(dirname "${avb_key}")"
        openssl genrsa -out "${avb_key}" 4096 2>/dev/null
    fi
    local part_size
    part_size="$(stat -c%s "${in_img}")"
    avbtool add_hash_footer \
        --image "${boot_repacked}" \
        --partition_size "${part_size}" \
        --partition_name boot \
        --hash_algorithm sha256 \
        --algorithm SHA256_RSA4096 \
        --key "${avb_key}"

    mv -f "${boot_repacked}" "${out_img}"
    rm -rf "${boot_tmp}"
    LOG_OK "Repacked & AVB-signed PROCA-patched ${out_img} (${part_size} bytes)"
}

# Convert raw partition image to sparse transfer list + brotli (.new.dat.br) for TWRP flashing
COMPRESS_TO_NEW_DAT_BR() {
    local part="$1"
    local raw_img="$2"
    local out_dir="$3"

    REQUIRE_CMD img2simg brotli
    local sparse_img="${TMP_DIR}/${part}.sparse.img"
    img2simg "${raw_img}" "${sparse_img}" 4096

    if command -v img2sdat >/dev/null 2>&1; then
        img2sdat -o "${out_dir}" -v 4 -p "${part}" "${sparse_img}"
        brotli -q "${BROTLI_LEVEL:-6}" --rm "${out_dir}/${part}.new.dat"
    else
        LOG_WARN "img2sdat not found; packaging raw sparse image ${part}.img directly"
        mv "${sparse_img}" "${out_dir}/${part}.img"
    fi
    rm -f "${sparse_img}"
}
