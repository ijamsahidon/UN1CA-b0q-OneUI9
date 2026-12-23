# Porting Architecture — Galaxy S26 Ultra (One UI 9.0 / Android 17) → Galaxy S22 Ultra (`b0q` / SM8450)

This document explains how `UN1CA-b0q-OneUI9` constructs a native Samsung One UI 9.0 (Android 17, API 37) ROM for the Snapdragon Galaxy S22 Ultra (`b0q`) using official Galaxy S26 Ultra (`SM-S948B`) donor firmware.

---

## 1. Hybrid Partition Architecture

Samsung's Project Treble separation lets us pair **Galaxy S26 Ultra's OS partitions** with **Galaxy S22 Ultra's hardware/HAL partitions**:

| Partition | Source | Purpose |
| :--- | :--- | :--- |
| **`system`** | **Galaxy S26 Ultra (`SM-S948B`, One UI 9.0 / API 37)** | Android 17 framework, One UI 9 SystemUI, Galaxy AI services, apps |
| **`product`** | **Galaxy S26 Ultra (`SM-S948B`, One UI 9.0 / API 37)** | Google Mobile Services, One UI 9 product overlays & media |
| **`system_ext`** | **Galaxy S26 Ultra** + **`b0q` QTI/VNDK31 bridges** | Android 17 system_ext + SM8450 `qti-telephony-common`, `ims-ext-common`, `com.android.vndk.v31.apex` |
| **`vendor`** | **Galaxy S22 Ultra (`SM-S908E`, One UI 8.0 / API 36)** | SM8450 Adreno 730 GPU, Camera HAL, 3D Sonic Gen 2 FOD, Wacom S Pen, RIL/Modem HALs |
| **`odm`** | **Galaxy S22 Ultra (`SM-S908E`)** | Device-specific SKUs, NFC/UWB configs, antenna tuning |
| **`vendor_dlkm`** | **Galaxy S22 Ultra (`SM-S908E`)** | Loadable Linux 5.10 kernel modules (Wi-Fi 6E, audio, touchscreen, camera) |
| **`optics` / `prism`** | **Galaxy S22 Ultra (`SM-S908E` OXM Multi-CSC)** | Carrier/region configs (`XME`, `XSP`, `INS`, `TGY`, `KOO`, `EUX`) + CSC mods |
| **`boot` / `vendor_boot` / `dtbo`** | **Galaxy S22 Ultra (`SM-S908E`)** | Stock Linux 5.10 GKI kernel + SM8450 device tree |

---

## 2. Managing the Super Partition Budget (19 GB → 11.74 GB)

The Galaxy S26 Ultra firmware package is ~19 GB compressed (containing large on-device SM8850 LLM/NPU weights, Satellite services, and 200MP ISP models), while the Galaxy S22 Ultra (`b0q`) has a fixed **`qti_dynamic_partitions` group limit of `11,739,856,896` bytes (~10.93 GiB)**.

Our pipeline keeps the combined EROFS images well inside budget via three mechanisms:
1. **`target/b0q/debloat.sh`**: Strips ~1.5–2.5 GB of unusable `qc_sm8850`/`qc_sm8750` offline NPU weights, satellite packages, and `pa3q` 200MP camera configs.
2. **`unica/patches/debloat/customize.sh`**: Removes carrier/Microsoft/Meta preload stubs and redundant TTS voices.
3. **`mkfs.erofs -z lz4hc,9`**: High-compression read-only EROFS images with `lpdump` auto-verification in `GENERATE_DYNAMIC_PARTITIONS_OP_LIST` before packaging.

---

## 3. Hardware & Framework Compatibility Bridges

### Android 17 (API 37) ↔ Vendor API 36 / First API 31 (`unica/patches/oneui9_compat`)
- Injects `com.android.vndk.v31.apex`, `31.0.cil`, and `36.0.cil` SELinux mappings from `b0q` stock firmware.
- Strips `vendor/etc/selinux/precompiled_sepolicy` so `init` compiles a fresh unified Android 17 + `b0q` SELinux policy on first boot.
- Preserves `ro.product.first_api_level=31` and `ro.vndk.version=31`.

### Galaxy AI on SM8450 (`unica/patches/galaxy_ai`)
- Sets `SEC_FLOATING_FEATURE_COMMON_CONFIG_AI_VERSION=20263` (enables S26 Ultra `20261` features + Fold8/One UI 9 `20263` Now Nudge & Notification Highlights) and `SEC_FLOATING_FEATURE_GENAI_CONFIG_LLM_VERSION=0.81`.
- Because SM8450's Hexagon v69 DSP cannot load SM8850/SM8750 binary LLM weights, `SEC_FLOATING_FEATURE_GENAI_SUPPORT_OFFLINE_LANGUAGEMODEL` is set to `FALSE` and `persist.sys.samsung.ai.prefer_cloud=1` routes GenAI requests cleanly to Samsung Cloud Services (SCS).

### DeKnox, KnoxPatch & Play Integrity (`unica/patches/knoxpatch`, `play_integrity`)
- Disables `vaultkeeperd`, `proca`, `wsm`, `KnoxGuard`, and `TIMA` to prevent bootloops and broken Samsung apps on tripped Knox (`0x1`).
- Enforces `user/release-keys` build tags and installs `/system/etc/unica/pif.json` + `/system/etc/init/unica_pif.rc`.

---

## 4. Developer Bring-Up & Debugging Workflow

When testing a newly compiled build on physical `b0q` hardware:
1. Run with `UNICA_BREAKPOINT=1 unica make_rom` to pause right before EROFS repacking and inspect `out/work_dir/`.
2. Capture early boot logs from recovery or bootloop:
   ```bash
   adb logcat -b all > b0q_oneui9_logcat.txt
   adb shell dmesg > b0q_oneui9_dmesg.txt
   ```
3. Key bring-up checks:
   - **Boot / SELinux**: grep for `avc: denied` or `VINTF` / `servicemanager` fatal errors.
   - **RIL / IMS**: grep for `qti-telephony`, `RILJ`, `ImsService` (verify `qti-telephony-common.jar` matches target vendor).
   - **Camera**: grep for `CamX`, `CHIUSECASE`, `SamsungCamera` (verify `camera-feature.xml` and `libSwIsp_*`).
   - **Fingerprint**: grep for `QseeCom`, `BiometricService`, `FingerprintService`.
   - **S Pen**: grep for `AirCommand`, `BleSpenManager`, `Wacom`.
4. To add smali framework patches (e.g., for specific One UI 9 build revisions), place unified `.patch` diffs in `unica/patches/knoxpatch/smali_patches/` named `services_<name>.patch` or `framework_<name>.patch`; `customize.sh` will automatically decode, patch, and recompile them via `apktool`.
