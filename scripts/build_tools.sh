#!/usr/bin/env bash
#
# Build or fetch host binaries required by UN1CA-b0q-OneUI9 into out/tools/bin
#

set -euo pipefail

# shellcheck disable=SC1091
source "${SRC_DIR}/scripts/utils/common_utils.sh"
REQUIRE_ENV

TOOLS_SRC="${OUT_DIR}/tools/src"
mkdir -p "${TOOLS_DIR}" "${TOOLS_SRC}"

LOG_STEP "Checking / fetching host tools into ${TOOLS_DIR}..."

# 1. Apktool (v2.11.1+ for Android 17 / API 37 DEX/resources)
APKTOOL_VER="${APKTOOL_VER:-2.11.1}"
if [[ ! -x "${TOOLS_DIR}/apktool" ]]; then
    LOG_INFO "Fetching apktool ${APKTOOL_VER}..."
    curl -fsSL "https://github.com/iBotPeaches/Apktool/releases/download/v${APKTOOL_VER}/apktool_${APKTOOL_VER}.jar" \
        -o "${TOOLS_DIR}/apktool.jar"
    cat > "${TOOLS_DIR}/apktool" <<'EOF'
#!/usr/bin/env bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec java -Xmx3g -jar "${DIR}/apktool.jar" "$@"
EOF
    chmod +x "${TOOLS_DIR}/apktool"
    LOG_OK "Installed apktool ${APKTOOL_VER}"
fi

# 2. img2sdat (Python sparse image -> block transfer list for TWRP)
if [[ ! -x "${TOOLS_DIR}/img2sdat" ]]; then
    LOG_INFO "Cloning img2sdat..."
    rm -rf "${TOOLS_SRC}/img2sdat"
    git clone --depth=1 https://github.com/xpirt/img2sdat.git "${TOOLS_SRC}/img2sdat"
    sed -i 's/^import imp$/import importlib as imp/' "${TOOLS_SRC}/img2sdat/common.py"
    cat > "${TOOLS_DIR}/img2sdat" <<EOF
#!/usr/bin/env bash
exec python3 "${TOOLS_SRC}/img2sdat/img2sdat.py" "\$@"
EOF
    chmod +x "${TOOLS_DIR}/img2sdat"
    LOG_OK "Installed img2sdat"
fi

# 3. android-tools (lpunpack / lpdump / lpmake / simg2img / img2simg)
if ! command -v lpunpack >/dev/null 2>&1; then
    LOG_INFO "Building android-tools (lptools: lpunpack, lpdump, lpmake)..."
    local_at_dir="${TOOLS_SRC}/android-tools"
    patch_flag="ON"
    if [[ ! -d "${local_at_dir}/.git" ]]; then
        rm -rf "${local_at_dir}"
        git clone --depth=1 --recurse-submodules https://github.com/nmeum/android-tools.git "${local_at_dir}"
    else
        # Check if vendor patches were already applied in a previous run
        if git -C "${local_at_dir}/vendor/adb" log -n 1 --pretty=%s 2>/dev/null | grep -qi "libbase\|fmt::format\|mDNS"; then
            patch_flag="OFF"
        fi
    fi
    rm -rf "${local_at_dir}/build"
    GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-UN1CA Builder}" \
    GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-builder@unica.local}" \
    GIT_COMMITTER_NAME="${GIT_COMMITTER_NAME:-UN1CA Builder}" \
    GIT_COMMITTER_EMAIL="${GIT_COMMITTER_EMAIL:-builder@unica.local}" \
    cmake -S "${local_at_dir}" -B "${local_at_dir}/build" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DANDROID_TOOLS_USE_BUNDLED_FMT=ON \
        -DANDROID_TOOLS_PATCH_VENDOR="${patch_flag}"
    ninja -C "${local_at_dir}/build" lpunpack lpdump lpmake simg2img img2simg
    for bin in lpunpack lpdump lpmake simg2img img2simg; do
        find "${local_at_dir}/build" -type f -name "${bin}" -exec cp -f {} "${TOOLS_DIR}/" \;
    done
    rm -rf "${local_at_dir}"
    LOG_OK "Built lptools into ${TOOLS_DIR}"
fi

# 3b. samloader-rs (topjohnwu/samloader-rs — fast parallel FUS downloader, no IMEI required)
SAMLOADER_RS_VER="${SAMLOADER_RS_VER:-3.0.0}"
if [[ ! -x "${TOOLS_DIR}/samloader-rs" ]]; then
    arch_suffix="x86_64"
    [[ "$(uname -m)" == "aarch64" ]] && arch_suffix="aarch64"
    LOG_INFO "Fetching samloader-rs v${SAMLOADER_RS_VER} (linux-${arch_suffix})..."
    dl_tmp="${TMP_DIR}/samloader_rs_dl"
    rm -rf "${dl_tmp}"
    mkdir -p "${dl_tmp}"
    curl -fsSL "https://github.com/topjohnwu/samloader-rs/releases/download/${SAMLOADER_RS_VER}/samloader-v${SAMLOADER_RS_VER}-linux-${arch_suffix}.zip" \
        -o "${dl_tmp}/samloader.zip"
    unzip -o "${dl_tmp}/samloader.zip" -d "${dl_tmp}" >/dev/null
    mv -f "${dl_tmp}/samloader" "${TOOLS_DIR}/samloader-rs"
    chmod +x "${TOOLS_DIR}/samloader-rs"
    rm -rf "${dl_tmp}"
    LOG_OK "Installed samloader-rs v${SAMLOADER_RS_VER}"
fi

# 3c. imgkit_scuti (userspace compressed RO F2FS / EROFS / EXT4 unpacker & packer with fs_config/file_contexts)
IMGKIT_VER="${IMGKIT_VER:-1.2.7}"
if [[ ! -x "${TOOLS_DIR}/imgkit_scuti" ]]; then
    scuti_arch="x64"
    [[ "$(uname -m)" == "aarch64" ]] && scuti_arch="arm64"
    LOG_INFO "Fetching imgkit_scuti v${IMGKIT_VER} (linux-${scuti_arch})..."
    curl -fsSL "https://github.com/Kindness-Kismet/ImgKit-Scuti/releases/download/v${IMGKIT_VER}/imgkit_scuti-linux-${scuti_arch}" \
        -o "${TOOLS_DIR}/imgkit_scuti"
    chmod +x "${TOOLS_DIR}/imgkit_scuti"
    LOG_OK "Installed imgkit_scuti v${IMGKIT_VER}"
fi

# 3d. Official ARM64 AOSP deprecated-ota updater binary (from salvogiangri/UN1CA)
if [[ ! -x "${TOOLS_DIR}/updater" ]]; then
    LOG_INFO "Fetching ARM64 AOSP updater binary..."
    curl -fsSL "https://raw.githubusercontent.com/salvogiangri/UN1CA/sixteen/prebuilts/bootable/deprecated-ota/updater" \
        -o "${TOOLS_DIR}/updater"
    chmod +x "${TOOLS_DIR}/updater"
    LOG_OK "Installed ARM64 AOSP updater"
fi

# 3e. AOSP bootimg & AVB tools (pure Python 3: unpack_bootimg, mkbootimg, avbtool)
if [[ ! -x "${TOOLS_DIR}/unpack_bootimg" || ! -x "${TOOLS_DIR}/mkbootimg" || ! -x "${TOOLS_DIR}/avbtool" ]]; then
    LOG_INFO "Fetching unpack_bootimg, mkbootimg, and avbtool..."
    mkdir -p "${TOOLS_DIR}/gki"
    curl -fsSL "https://raw.githubusercontent.com/LineageOS/android_system_tools_mkbootimg/lineage-22.2/unpack_bootimg.py" \
        -o "${TOOLS_DIR}/unpack_bootimg"
    curl -fsSL "https://raw.githubusercontent.com/LineageOS/android_system_tools_mkbootimg/lineage-22.2/mkbootimg.py" \
        -o "${TOOLS_DIR}/mkbootimg"
    curl -fsSL "https://raw.githubusercontent.com/LineageOS/android_system_tools_mkbootimg/lineage-22.2/gki/generate_gki_certificate.py" \
        -o "${TOOLS_DIR}/gki/generate_gki_certificate.py"
    curl -fsSL "https://raw.githubusercontent.com/LineageOS/android_external_avb/lineage-22.2/avbtool.py" \
        -o "${TOOLS_DIR}/avbtool"
    chmod +x "${TOOLS_DIR}/unpack_bootimg" "${TOOLS_DIR}/mkbootimg" "${TOOLS_DIR}/avbtool"
    LOG_OK "Installed unpack_bootimg, mkbootimg, and avbtool"
fi

# 4. erofs-utils (mkfs.erofs / fsck.erofs / extract.erofs)
if ! command -v mkfs.erofs >/dev/null 2>&1; then
    ABORT "mkfs.erofs not found. Run 'unica install_deps' to install erofs-utils."
fi
if ! command -v extract.erofs >/dev/null 2>&1 && ! command -v fsck.erofs >/dev/null 2>&1; then
    LOG_WARN "Neither extract.erofs nor fsck.erofs found; extract_fw.sh will use loop mount fallback."
else
    LOG_OK "Verified erofs-utils ($(command -v mkfs.erofs))"
fi

# 5. Generate local test signing keys for ROM ZIP & AVB hash footer signing
KEY_DIR="${OUT_DIR}/tools/keys"
mkdir -p "${KEY_DIR}"
if [[ ! -f "${KEY_DIR}/testkey.pk8" ]]; then
    LOG_INFO "Generating local signing certificate in ${KEY_DIR}..."
    openssl genrsa -out "${KEY_DIR}/testkey.pem" 2048 2>/dev/null
    openssl req -new -x509 -key "${KEY_DIR}/testkey.pem" -out "${KEY_DIR}/testkey.x509.pem" \
        -days 10000 -subj "/CN=UN1CA-b0q-OneUI9/O=Community/C=MY" 2>/dev/null
    openssl pkcs8 -topk8 -outform DER -in "${KEY_DIR}/testkey.pem" \
        -out "${KEY_DIR}/testkey.pk8" -nocrypt 2>/dev/null
    LOG_OK "Generated signing keys"
fi
if [[ ! -f "${KEY_DIR}/avb_testkey_rsa4096.pem" ]]; then
    LOG_INFO "Generating AVB RSA-4096 signing key in ${KEY_DIR}..."
    openssl genrsa -out "${KEY_DIR}/avb_testkey_rsa4096.pem" 4096 2>/dev/null
    LOG_OK "Generated AVB RSA-4096 key"
fi

LOG_OK "All required host tools are ready in ${TOOLS_DIR}."
