# Flashing Guide — UN1CA One UI 9.0 (Galaxy S26 Ultra Port) for Galaxy S22 Ultra (`b0q`)

> **WARNING / DISCLAIMER:** Unlocking your bootloader permanently trips the Samsung Knox eFuse (`0x1`) and voids warranty. Always back up your internal storage, photos, and EFS partition before proceeding. Flash at your own risk.

---

## 1. Supported Models & Critical 2026 Bootloader Warning

### Supported Hardware (`b0q` — Snapdragon 8 Gen 1 / SM8450)
| Model | Region | Unlockable Bootloader? |
| :--- | :--- | :--- |
| **`SM-S908E`** | Global / Malaysia (`XME`) / Singapore (`XSP`) / India (`INS`) / UAE (`XSG`) | Yes (see warning below) |
| **`SM-S9080`** | Hong Kong (`TGY`) / Taiwan (`BRI`) / China (`CHC`) | Yes |
| **`SM-S908N`** | South Korea (`KOO` / `SKC` / `KTC` / `LUC`) | Yes |
| `SM-S908B` | Europe (Exynos 2200, `b0s`) | **NOT supported** by `b0q` builds |
| `SM-S908U` / `U1` / `W` | North America Snapdragon | **NOT supported** (locked bootloader) |

### CRITICAL: 2026 One UI 8 Bit D / Bit E Bootloader Lock Warning
Starting with Samsung's 2026 One UI 8 security updates (**Bit D / SW REV 13** and **Bit E / SW REV 14**, e.g. `S908EXXSDGZB6` / `S908EXXSEGZK5`):
- If your phone's bootloader was **already unlocked before updating**, it remains unlocked and can flash TWRP and this ROM normally.
- If your phone is **still locked** and already updated to **Bit D or Bit E**, Samsung disabled the **OEM Unlocking** toggle in Developer Options, and hardware Anti-Rollback (ARB) fuses block downgrading back to Bit C (`One UI 7` / early `One UI 8`).
- Check **Settings → Developer options → OEM unlocking** before attempting any flash. If it is missing and your bootloader is locked on Bit D/E, you cannot flash custom ROMs on that motherboard.

---

## 2. Prerequisites

1. **Unlocked Bootloader** on `SM-S908E`, `SM-S9080`, or `SM-S908N`.
2. **Stock One UI 8.0 Baseband/Vendor recommended** (`S908EXXSEGZK5` or matching Android 16 bootloader/modem bit) so RIL, 5G, VoLTE, and TrustZone match the ROM's `b0q` vendor base.
3. **Custom Recovery**: Official **TWRP** for `b0q` (with dynamic partition & EROFS support) + disabled `vbmeta.tar`.
4. **PC Tools**:
   - Windows: Odin v3.14.4 + Samsung USB Drivers
   - Linux/macOS: `adb` + `heimdall` / `odin4`
5. **USB-OTG flash drive** (or `adb sideload`) holding the built `UN1CA_5.0.0-*_b0q.zip`.

---

## 3. Installing TWRP (First-Time Setup)

1. Power off the S22 Ultra completely.
2. Hold **Volume Up + Volume Down** and plug in the USB cable connected to your PC to enter **Download Mode**, then press **Volume Up** once to confirm.
3. Open **Odin**:
   - Under **Options**, **uncheck `Auto Reboot`**.
   - Load `twrp-b0q-*.tar` in the **AP** slot.
   - Load `vbmeta_disabled.tar` in the **USERDATA** (or bundled inside AP) slot.
4. Click **Start** and wait for `PASS!`.
5. Immediately force-reboot straight into TWRP (do **not** let stock OS overwrite recovery):
   - Hold **Volume Down + Power** for ~7 seconds until the screen turns black.
   - The instant it goes black, switch to holding **Volume Up + Power** (keep USB cable plugged in) until the TWRP splash appears.

---

## 4. Flashing UN1CA One UI 9 (`b0q`)

### Clean Install (Required coming from Stock One UI 8 or another ROM)
1. In TWRP, make a backup of **EFS** and **Sec EFS** to a USB-OTG drive (keep it safe on your PC).
2. Go to **Wipe → Format Data**, type `yes`, and confirm.
3. Go to **Reboot → Recovery** so `/data` mounts cleanly.
4. Copy `UN1CA_5.0.0-*_b0q.zip` to the phone (via USB-OTG, MTP, or `adb push`).
5. Tap **Install**, select `UN1CA_5.0.0-*_b0q.zip`, and **Swipe to confirm Flash**.
   - The installer verifies `b0q` (`SM-S908E`/`0`/`N`), resizes `qti_dynamic_partitions`, and writes `system`, `system_ext`, `product`, `vendor`, `odm`, `vendor_dlkm`, `optics`, and `prism`.
6. Once flashing completes, go to **Wipe → Format Data** again (type `yes`) if you did not disable FBE (`DISABLE_FBE=0`).
7. Tap **Reboot → System**.
   - **First boot takes 4–8 minutes** while Android 17 ART compiles One UI 9 services and merges the `b0q` SELinux policy.

### Dirty Flash (Updating from an earlier UN1CA One UI 9 build)
1. Boot into TWRP.
2. Tap **Install** and flash the newer `UN1CA_5.0.0-*_b0q.zip`.
3. Wipe **Dalvik / ART Cache** and **Cache** only.
4. Reboot to System.

---

## 5. Post-Boot Setup (Galaxy AI, KnoxPatch & Play Integrity)

- **Galaxy AI (`AI_VERSION=20263`)**: Sign into your Samsung Account during Setup Wizard. Cloud-backed features (Writing Assist, Photo Assist, Generative Edit, Sketch to Image, Live Translate, Now Brief, Notification Priority) work out of the box. Under **Settings → Galaxy AI**, keep **"Process data only on device"** turned **OFF** so SM8850-only NPU tasks automatically route through Samsung Cloud on Snapdragon 8 Gen 1.
- **KnoxPatch**: Samsung Health, Smart View, and Galaxy Wearable work without extra patches. For Secure Folder, confirm KnoxPatch hook is active under UN1CA Settings.
- **Play Integrity & Banking Apps**:
  - The ROM ships with `/system/etc/unica/pif.json` and release-keys prop sanitization for **BASIC** / **DEVICE** integrity.
  - For **STRONG** integrity (strict banking apps / Google Wallet), install **KernelSU-Next** or **Magisk (Zygisk)** + **TrickyStore** with a valid hardware keybox.

---

## 6. Troubleshooting & Bootloop Recovery

| Symptom | Cause & Fix |
| :--- | :--- |
| **Stuck on Samsung logo >10 min** | Connect USB and run `adb logcat > boot.log`. Usually caused by a VINTF/SELinux mismatch or missing `Format Data`. Verify you wiped Data after flashing and check `oneui9_compat` logs. |
| **Build fails: `OS size is bigger than target group size`** | S26 Ultra firmware (~19 GB) exceeded `b0q`'s 11.74 GB super group. Add more non-essential apps to `unica/patches/debloat/customize.sh` or `target/b0q/debloat.sh` and ensure `TARGET_OS_FILE_SYSTEM="erofs"`. |
| **Camera crashes on 10x / 108MP** | Ensure `target/b0q/patches/camera` ran with your stock `SM-S908E` firmware extracted in `out/fw/`. |
| **Bluetooth pairings lost after reboot** | Confirm `unica/patches/miscs` ran and `persist.sys.bt.wsm_disabled=1` is active (or flash BluetoothLibraryPatcher). |
| **Need to return to Stock** | Boot Download Mode and flash official `SM-S908E` `BL` + `AP` + `CP` + `CSC` via Odin. |
