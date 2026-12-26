#!/usr/bin/env bash
#
# Install Ubuntu/Debian host build dependencies for UN1CA-b0q-OneUI9
#

set -euo pipefail

echo "==> Updating apt package index..."
sudo apt-get update -y

echo "==> Installing compilers, compression libraries, Android tools, and OpenJDK 17..."
sudo apt-get install -y \
    build-essential \
    cmake \
    clang \
    pkg-config \
    ninja-build \
    git \
    curl \
    wget \
    unzip \
    zip \
    p7zip-full \
    python3 \
    python3-pip \
    python3-venv \
    openjdk-17-jdk \
    openjdk-17-jre \
    liblz4-dev \
    libbrotli-dev \
    zlib1g-dev \
    libusb-1.0-0-dev \
    libssl-dev \
    libprotobuf-dev \
    protobuf-compiler \
    libfmt-dev \
    libgtest-dev \
    libpcre2-dev \
    libselinux1-dev \
    libzstd-dev \
    liblzma-dev \
    libfuse3-dev \
    lz4 \
    brotli \
    e2fsprogs \
    erofs-utils \
    android-sdk-libsparse-utils \
    zipalign \
    attr \
    webp \
    libxml2-utils \
    xxd \
    patch \
    cpio \
    secilc \
    shellcheck

echo "==> Installing Python firmware helper (samloader)..."
python3 -m pip install --user --break-system-packages git+https://github.com/martinetd/samloader.git 2>/dev/null \
    || echo "[WARN] Could not install samloader via pip; you can drop Odin .tar.md5 files directly into out/odin/<MODEL>_<CSC>/"

echo "[OK] Dependencies installed successfully."
