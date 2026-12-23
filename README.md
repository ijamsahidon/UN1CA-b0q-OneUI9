# UN1CA-b0q-OneUI9 — Galaxy S26 Ultra One UI 9.0 (Android 17) Port for Galaxy S22 Ultra (`b0q`)

A modular, UN1CA-architecture custom ROM build system that ports **Samsung One UI 9.0 (Android 17)** from the **Galaxy S26 Ultra (`SM-S948B`)** to the **Snapdragon 8 Gen 1 Galaxy S22 Ultra (`b0q`: `SM-S908E`, `SM-S9080`, `SM-S908N`)**.

---

## Highlights & Included Modules

| Category | Details |
| :--- | :--- |
| **Source OS Base** | Galaxy S26 Ultra (`SM-S948B`, EUX OXM) — **One UI 9.0 / Android 17 (API 37)** (`S948BXXS7BZL3`) |
| **Target Hardware** | Galaxy S22 Ultra Snapdragon (`b0q` / SM8450) — `SM-S908E`, `SM-S9080`, `SM-S908N` (`S908EXXSEGZK5` vendor base) |
| **Galaxy AI Suite** | Full One UI 9 Galaxy AI flags (`AI_VERSION=20263`, `LLM=0.81`, Now Brief, Now Bar, Now Nudge, Notification Highlights, Audio Eraser, Drawing/Writing/Photo Assist, My FanCam) with **SM8450 cloud-fallback safety** |
| **DeKnox & KnoxPatch** | VaultKeeper, PROCA, WSM, KnoxGuard & TIMA disabled; Samsung Health, Smart View & Secure Folder compatibility |
| **Play Integrity** | Clean `release-keys` sanitization, `/system/etc/unica/pif.json` profile, boot prop hooks & TrickyStore readiness |
| **Hardware Preservation** | Stock `b0q` 108MP+10x Camera HALs, 1440×3088 1–120Hz LTPO MDNIE display, Qualcomm 3D Sonic Gen 2 ultrasonic FOD, BLE S Pen Air Actions (USP 40), SM8450 QTI RIL/IMS & Adreno 730 |
| **Multi-CSC & UX** | Native Call Recording, Real-Time Network Speed, 5GHz Hotspot, Shutter Sound toggle (`XME`/`XSP`/`INS`/`TGY`/`EUX`), Live Blur, High-End Animations, Vulkan renderer, Bluetooth pairing fix, EROFS compression |

---

## Repository Layout

```text
UN1CA-b0q-OneUI9/
├── buildenv.sh                         # Source to initialize env & `unica` CLI
├── scripts/
│   ├── install_deps.sh                 # Ubuntu/Debian dependency installer
│   ├── build_tools.sh                  # Builds lptools, erofs-utils, apktool, img2sdat, signing keys
│   ├── download_fw.sh                  # FUS (samloader) download or offline Odin verification
│   ├── extract_fw.sh                   # Odin AP/CSC & super.img dynamic partition extractor
│   ├── make_rom.sh                     # 7-stage ROM build, patch, EROFS repack & ZIP packager
│   ├── cleanup.sh                      # Workspace/cache cleanup helper
│   └── utils/                          # common_utils, module_utils, build_utils, smali_utils
├── unica/
│   ├── config.sh                       # Global ROM & S26 Ultra One UI 9 source firmware config
│   ├── patches/                        # galaxy_ai, knoxpatch, play_integrity, oneui9_compat, debloat, csc, miscs
│   └── mods/                           # s26u_media (wallpapers, ringtones, live effects)
├── platform/sm8450/
│   ├── config.sh                       # Snapdragon 8 Gen 1 (taro/sm8450) platform specs
│   └── patches/qti_hal_compat/         # QTI RIL/IMS, Adreno 730 GPU & standby power fixes
├── target/b0q/
│   ├── config.sh                       # S22 Ultra Snapdragon hardware & super partition config
│   ├── sff.sh                          # b0q floating_feature.xml overrides
│   ├── debloat.sh                      # Strips SM8850 NPU weights & S26U hardware conflicts
│   ├── installer/                      # TWRP dynamic partition flasher & model assertion
│   └── patches/                        # camera, display_spen, fingerprint, kernel_vendor
├── .github/workflows/build-rom.yml     # ShellCheck CI + GitHub Actions ROM builder
└── docs/
    ├── FLASHING_GUIDE.md               # TWRP/Odin guide + 2026 Bit D/E Bootloader warning
    └── PORTING_ARCHITECTURE.md         # Deep-dive into partition merging & bring-up debugging
```

---

## Quick Start (Ubuntu 24.04 / WSL2)

> **Requirements:** Linux (Ubuntu 24.04 recommended), **~80 GB free disk space**, **16 GB RAM**, and OpenJDK 17.

### 1. Initialize the Build Environment
```bash
cd UN1CA-b0q-OneUI9
source buildenv.sh b0q
```

### 2. Install Dependencies & Build Host Tools
```bash
unica install_deps
unica build_tools
```

### 3. Provide Firmware (Choose Option A or Option B)

**Option A — Offline Odin Packages (Recommended, no IMEI needed):**
Download official Odin firmware (via Frija / SamFw / SamMobile) and extract `AP_*.tar.md5` + `CSC_*.tar.md5` into:
- Source (S26 Ultra One UI 9): `out/odin/SM-S948B_EUX/`
- Target (S22 Ultra One UI 8): `out/odin/SM-S908E_XME/` *(or `SM-S9080_TGY` / `SM-S908N_KOO` — update `TARGET_FIRMWARE` in `local.env`)*

**Option B — Automatic Download via Samsung FUS (`samloader`):**
Create `local.env` in the repo root (git-ignored):
```bash
SOURCE_FIRMWARE="SM-S948B/EUX/<VALID_S948B_IMEI>"
TARGET_FIRMWARE="SM-S908E/XME/<YOUR_S908E_IMEI>"
```
Then re-run `source buildenv.sh b0q`.

### 4. Build the Flashable ROM ZIP
```bash
unica make_rom
```
The compiled TWRP-flashable ZIP and `.sha256` checksum will be generated in `out/UN1CA_5.0.0-*_b0q.zip`.

---

## Building in GitHub Actions (Cloud CI)

1. Push this repository to GitHub.
2. Add optional secrets `SOURCE_S948B_IMEI` and `TARGET_S908E_IMEI` in **Settings → Secrets and variables → Actions**.
3. Open **Actions → Build UN1CA One UI 9 ROM (b0q) → Run workflow**, choose your model/CSC (`SM-S908E/XME`, `SM-S9080/TGY`, or `SM-S908N/KOO`), and optionally enable **Publish draft GitHub Release**.

---

## Flashing & Documentation

- Read [`docs/FLASHING_GUIDE.md`](docs/FLASHING_GUIDE.md) before flashing (includes the **critical 2026 Bit D/E OEM Unlock warning**).
- Read [`docs/PORTING_ARCHITECTURE.md`](docs/PORTING_ARCHITECTURE.md) for partition mapping, super-size tuning, and `adb logcat` bring-up tips.

---

## Credits & License

- Inspired by the open-source [UN1CA](https://github.com/salvogiangri/UN1CA) build system architecture by `@salvogiangri` and community One UI 9 porters.
- Licensed under **GPL-3.0-or-later**. Samsung firmware binaries remain property of Samsung Electronics Co., Ltd.
