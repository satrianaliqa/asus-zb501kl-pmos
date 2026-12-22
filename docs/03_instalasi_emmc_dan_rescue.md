# 03 — Instalasi Permanen ke eMMC, Mode Rescue, dan Rollback

## 1. Tata Letak Partisi Penting (`mmcblk0`, Samsung `AJNB4R`, 14.6 GiB)

| Partisi | Label (`PARTNAME`) | Status di Setup Ini |
|---|---|---|
| `mmcblk0p13` | `factory` | **Utuh** (dibaca read-only sesaat saat boot untuk mengambil `wifi.nv` MAC pabrik) |
| `mmcblk0p22` | `persist` | **Utuh** |
| `mmcblk0p34` | `boot` | Di-flash `boot-zb501kl-emmc.img` (Linux 6.16.12 + switch-root/rescue initramfs, SHA-256 `1d53ab644124f85e63d9f62e9b52233165ef4d886e596fc4903f6a20d827af4c`) |
| `mmcblk0p35` | `recovery` | **Utuh — TWRP 3.3.1-0** |
| `mmcblk0p39` | `system` | Swap eMMC fallback (prioritas `10`, ~3.75 GB, cadangan di bawah `zram0` prioritas `100`) |
| `mmcblk0p40` | `userdata` | Rootfs `ext4` (`LABEL=pmos_root`, UUID `93501aa8-ddd3-4c29-abc7-e94125b0c8ac`, 9.8 GiB) |

> [!WARNING]
> **Jangan pernah** menimpa `aboot`, `modem`, `modemst1`, `modemst2`, `factory`, `persist`, `recovery`, atau partisi `asuskey*`. Selalu periksa `grep PARTNAME= /sys/block/mmcblk0/mmcblk0p*/uevent` sebelum menjalankan `dd`.

## 2. Langkah Pembaruan Boot Image (Non-Destruktif)

```sh
# 1. Verifikasi mmcblk0p34 adalah partisi boot
grep PARTNAME= /sys/block/mmcblk0/mmcblk0p34/uevent /sys/block/mmcblk0/mmcblk0p35/uevent

# 2. Flash dan verifikasi read-back SHA-256 bit-exact
dd if=/tmp/boot_emmc.img of=/dev/mmcblk0p34 bs=4096 conv=fsync && sync
SZ=$(wc -c < /tmp/boot_emmc.img)
head -c "$SZ" /dev/mmcblk0p34 | sha256sum
# Harus cocok: 1d53ab644124f85e63d9f62e9b52233165ef4d886e596fc4903f6a20d827af4c
```

Alternatif flash langsung via fastboot dari PC:
```bash
fastboot flash boot out/boot-zb501kl-emmc.img
fastboot reboot
```

Jika ingin mundur ke boot image v1 sebelumnya (tanpa menyentuh rootfs `userdata`):
```bash
fastboot flash boot out/boot-zb501kl-emmc.v1.bak.img
fastboot reboot
```

## 3. Mode Rescue Otomatis & Jalur Darurat

1. **RAM Rescue Shell (otomatis):** Jika `/dev/mmcblk0p40` tidak ditemukan atau `/sbin/init` hilang/rusak, `initramfs_emmc` menyalakan LED merah, lalu membuka USB RNDIS (`172.16.42.1` + DHCP `dnsmasq` + SSH `dropbear`) serta serial `/dev/ttyACM0`.
2. **Fastboot (`Power + Volume Up`):** Untuk `fastboot boot` atau `fastboot flash boot`.
3. **TWRP 3.3.1-0 (`Power + Volume Down`):** Tetap utuh di `mmcblk0p35` (`recovery`).
4. **EDL 9008 (Test Point):** Untuk restore penuh bit-per-bit dari `<backup-dir>/checkpoint_1_edl/`.
