# 02 — Build Kernel, DTB, Rootfs, Boot Image & Smart TWRP ZIP

> [!IMPORTANT]
> **Pembaruan `v1.1`–`v1.2-prod`:** Build sekarang mengompilasi **kernel Linux `6.16.12` penuh dari source** (submodule `kernel/linux` = `msm8226-mainline/linux` `v6.16.12-msm8226-u2`) dengan patch [`0001`–`0012`](../kernel/patches/README.md) dan fragment [`kernel/configs/zb501kl.fragment`](../kernel/configs/zb501kl.fragment) melalui [`scripts/build-all.sh`](../scripts/build-all.sh) (otomatis di GitHub Actions). Catatan prebuilt `.apk` di bawah disimpan sebagai referensi historis/alternatif `--kernel-apk`.

```bash
# Build production penuh dari source (output di out/ termasuk zb501kl-pmos-prod.zip)
./scripts/build-all.sh --profile prod

# Build dev/debug (menyertakan a007-debug-dump & verbose boot logs)
./scripts/build-all.sh --profile dev

# Build 100% offline dengan kernel lokal + cache APK lokal
./scripts/build-kernel.sh kernel/linux build/local-kernel
./scripts/build-all.sh --profile prod --offline --kernel-dir build/local-kernel
```

Lihat daftar lengkap skrip di [scripts/README.md](../scripts/README.md) dan detail kemasan ZIP di [twrp/README.md](../twrp/README.md).

---

Seluruh artefak build lama berada di workspace `./`. Port awal menggunakan paket kernel prebuilt resmi postmarketOS `linux-postmarketos-qcom-msm8226` **6.16.12-r4**.

## 1. Struktur Workspace

```text
./
├── apks/                  # Paket Alpine 3.25 armv7
├── bug-report/            # Laporan diagnosis pemakaian lapangan
├── dts/                   # DTS mainline (plus backup .v1.bak), header dt-bindings, referensi, DTB stock
├── emmc_rootfs_stage/     # Rootfs stage + sinkronisasi skrip terbaru (init, a007-status, wifi-connect, a007.conf, fw)
├── firmware/
│   ├── signed_wcnss/      # 9 file firmware WCNSS bertanda tangan dari /system/etc/firmware/
│   └── adreno/            # a300_pfp.fw & a300_pm4.fw dari linux-firmware.git
├── initramfs_emmc/        # Initramfs tipis switch_root + rescue shell RAM otomatis
├── kernel/extracted/      # Hasil ekstraksi linux-postmarketos-qcom-msm8226-6.16.12-r4.apk
├── logs/                  # Log dmesg, pstore, iomem selama iterasi test1 → test8
├── out/                   # Artefak final: .dtb, zImage-dtb, initramfs, boot.img (+ .v1.bak.img), rootfs.tar.gz
├── pmos_device/           # Metadata postmarketOS (deviceinfo, kernel-cmdline.conf, modules-initfs)
└── rootfs/                # alpine-minirootfs-3.25.0-armv7.tar.gz
```

## 2. Kompilasi Device Tree (`qcom-msm8928-asus-zb501kl.dtb`)

```bash
cpp -nostdinc -I dts/include -I dts/ref -undef -x assembler-with-cpp \
  dts/qcom-msm8928-asus-zb501kl.dts > /tmp/zb501kl.dts.pp
dtc -I dts -O dtb -o out/qcom-msm8928-asus-zb501kl.dtb /tmp/zb501kl.dts.pp
cat kernel/extracted/boot/vmlinuz out/qcom-msm8928-asus-zb501kl.dtb > out/zImage-dtb-zb501kl
```

Hasil terverifikasi:
- `out/qcom-msm8928-asus-zb501kl.dtb` (`32,454` byte, SHA-256 `0ed9f979ee16a57fb671773658fa50a8d54da7fb900ba293ac88bd38a991186d`)
- `out/initramfs-zb501kl-emmc.cpio.gz` (`5,137,781` byte, SHA-256 `f20679830498fda38f5a6f2ba50a733085c80ba71fde2251b984a12014f4ff6c`)
- `out/boot-zb501kl-emmc.img` (`11,413,504` byte, SHA-256 `1d53ab644124f85e63d9f62e9b52233165ef4d886e596fc4903f6a20d827af4c`)
- Cadangan v1 sebelumnya: `out/boot-zb501kl-emmc.v1.bak.img` (`11,411,456` byte, SHA-256 `e21edec05cce23c6cf9fd7a91e97f1083999afc9eed436497aca7b1833e2bf68`)

## 3. Firmware WCNSS Bertanda Tangan (Wajib)

Ekstrak dari `/system/etc/firmware/` Android 6 (bukan dari `/firmware/image/` yang unsigned) dan letakkan di `/lib/firmware/qcom/msm8926/zb501kl/` pada rootfs:

| File | Ukuran (byte) | SHA-256 |
|---|---|---|
| `wcnss.b00` | `372` | `2d914618e507ce0c8a435cc5eccac571c202894c590ea56e7274103cba710b96` |
| `wcnss.b01` | `6760` | `100474b19cdf89f378f926b0a7d8dd89f7e7e835e2b9f45fcc4cdf9046846068` |
| `wcnss.b02` | `12756` | `c53d5c1cf96fb40f3462acc59ddcb25dc57f2d8dd81d8ff050d4cce9b2777a62` |
| `wcnss.b04` | `45056` | `15baae15a9cf5e43a237e354497fa607df065c0b6aea31902f4cac8fa03c2ace` |
| `wcnss.b06` | `2785768` | `51bbf6bab05bea716aa6518d37c8f57618e84682646ee964588d01491ad20db8` |
| `wcnss.b07` | `56` | `d4817aa5497628e7c77e6b606107042bbba3130888c5f47a375e6179be789fbb` |
| `wcnss.b08` | `786432` | `599c1bb5ffd4b87229a81958f33f1060821cd01cd7aa7ccafa0d862f4522f3f6` |
| `wcnss.b09` | `41512` | `2bc1a22d700958c905857eccc418d05c7d3bd7dbc11413178519b11782ce0f08` |
| `wcnss.mdt` | `7132` | `47cd8c7398d95f500656b7c6e6bcc585e575d28166f029ab0f48cdc485429d1b` |

Firmware Adreno A300 (`a300_pfp.fw` 1156 B, `a300_pm4.fw` 9220 B) juga tersimpan di `firmware/adreno/` dan `/lib/firmware/qcom/` untuk eksperimen GPU di masa depan.

## 4. Rootfs Alpine 3.25 (`emmc_rootfs_stage/` + Tambahan Live)

- Base: `alpine-minirootfs-3.25.0-armv7.tar.gz` + 450 modul `.ko.zst` (+ salinan `.ko` inti untuk boot cepat).
- Paket penting: `dropbear`, `dnsmasq`, `iw`, `wpa_supplicant`, `wireless-regdb`, `dhcpcd`, `e2fsprogs`, `busybox-extras`, **`kmod`** (wajib agar `depmod -a 6.16.12` membangun `modules.alias` untuk modul `.ko.zst` seperti `nf_tables`).
- User sistem: `dhcpcd` (`adduser -S -D -H -s /sbin/nologin dhcpcd`, dengan direktori `/home/dhcpcd` milik `0:0` mode `755` agar privilege separation berjalan bersih tanpa warning chroot).
- Skrip kustom: `/sbin/init` (memuat modul `nf_tables`/`nft_*` via `modprobe` dan menyetel `WIFI_POWER_SAVE=off`), `/usr/local/bin/a007-status`, `/usr/local/bin/wifi-connect`.

> [!IMPORTANT]
> Saat mendorong file lewat `tar -C / -xf -` dari PC ke perangkat, selalu jalankan `chown 0:0` pada file yang ditransfer karena `dropbear` tidak memiliki `sftp-server` dan arsip `tar` mempertahankan UID pengguna host.

## 5. Pembuatan `boot-zb501kl-emmc.img`

```bash
/usr/bin/mkbootimg \
  --kernel out/zImage-dtb-zb501kl \
  --ramdisk out/initramfs-zb501kl-emmc.cpio.gz \
  --cmdline "console=ttyMSM0,115200 pstore.compress=deflate loglevel=7" \
  --base 0x00000000 \
  --kernel_offset 0x00008000 \
  --ramdisk_offset 0x02000000 \
  --second_offset 0x00f00000 \
  --tags_offset 0x00000100 \
  --pagesize 2048 \
  --output out/boot-zb501kl-emmc.img
```

> [!NOTE]
> Parameter `ramoops.mem_address`/`ramoops.mem_size` dihapus dari `cmdline` agar tidak bentrok dengan node DT `ramoops@1ff00000` (menghilangkan `error -22`). `ramdisk_offset` tetap digeser ke `0x02000000` agar tidak tertimpa kernel 6.16.12 hasil dekompresi.
