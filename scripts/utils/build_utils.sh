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

# Generate dynamic_partitions_op_list and verify combined size fits inside TARGET_SUPER_GROUP_SIZE
# Usage: GENERATE_DYNAMIC_PARTITIONS_OP_LIST <img_dir> <op_list_out> <partitions...>
GENERATE_DYNAMIC_PARTITIONS_OP_LIST() {
    local img_dir="$1"
    local op_list="$2"
    shift 2
    local parts=("$@")

    local total_bytes=0
    local part size_bytes

    {
        echo "# Generated by UN1CA-b0q-OneUI9 for ${TARGET_CODENAME}"
        echo "remove_all_groups"
        echo "add_group ${TARGET_SUPER_GROUP_NAME} ${TARGET_SUPER_GROUP_SIZE}"
        for part in "${parts[@]}"; do
            local img="${img_dir}/${part}.img"
            [[ -f "${img}" ]] || continue
            size_bytes="$(stat -c%s "${img}")"
            # Align up to 4096 bytes
            size_bytes=$(( (size_bytes + 4095) / 4096 * 4096 ))
            total_bytes=$(( total_bytes + size_bytes ))
            echo "add ${part} ${TARGET_SUPER_GROUP_NAME}"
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
