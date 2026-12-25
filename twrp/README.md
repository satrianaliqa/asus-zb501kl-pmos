# Smart TWRP Flashable ZIP (`twrp/`)

[`update-binary`](update-binary) adalah installer pintar yang dikemas ke dalam `zb501kl-pmos-prod.zip` / `zb501kl-pmos-dev.zip` oleh [`scripts/build-twrp-zip.sh`](../scripts/build-twrp-zip.sh). Tujuannya agar pengguna dapat beralih dari Android 6 maupun memperbarui instalasi Linux yang sudah ada secara aman melalui **TWRP 3.3.1-0** tanpa `fastboot`.

## Cara Kerja Installer (`update-binary`)

1. **Deteksi kondisi partisi `userdata` (`/dev/mmcblk0p40`):**
   - **Fresh Install (Android / kosong):** Memformat `ext4` dengan flag aman **`-O ^metadata_csum_seed,^orphan_file`** agar tetap terbaca oleh kernel `3.10` milik TWRP 3.3.1-0 sekaligus kernel mainline `6.16.12`, lalu mengekstrak rootfs penuh.
   - **In-Place Update (Linux sudah terpasang):** Mempertahankan data & konfigurasi pengguna (`/etc/wifi.conf`, `/var/lib/tailscale/`, `/lib/firmware/`, SSH keys, dll.).
2. **Mitigasi `STAGE_UPDATE` (TWRP Kernel 3.10 vs `ext4` Modern):**
   - Jika rootfs yang sudah terpasang memiliki fitur `ext4` modern (`metadata_csum_seed`) yang tidak bisa di-mount oleh kernel `3.10` TWRP, `update-binary` otomatis memindahkan payload ke **`/cache/pmos-update/`** (`STAGE_UPDATE`).
   - Saat boot berikutnya, `initramfs` Linux `6.16.12` menerapkan update tersebut secara atomik **sebelum `switch_root`**, lalu menghapus staging `/cache/pmos-update/`.
3. **Flashing `boot` (`/dev/mmcblk0p34`):**
   - Menulis `boot-zb501kl-*.img` ke partisi `boot` dengan `sync`, `sleep 3`, lalu reboot kembali ke `system`.
   - **Partisi `recovery` (TWRP), `aboot`, `modem*`, `factory`, `persist`, dan `asuskey*` tidak pernah disentuh.**

## Flashing Unattended via SSH

Jika perangkat sudah menjalankan port Linux ini dan terhubung lewat USB RNDIS (`172.16.42.1`) atau Wi-Fi:

```bash
./scripts/flash-smart-zip-over-ssh.sh root@172.16.42.1 zb501kl-pmos-prod.zip
```

Skrip akan:
1. Mengecek ruang bebas di `/mnt/cache/` dan mengunggah ZIP.
2. Memverifikasi **SHA-256** lokal vs remote.
3. Menulis OpenRecoveryScript (`/cache/recovery/openrecoveryscript`) dan BCB `boot-recovery` ke `misc` (`/dev/mmcblk0p19`).
4. Reboot ke TWRP → flash → `sync` → `sleep 3` → reboot otomatis kembali ke Linux.

Setelah boot, periksa hasil lengkap installer di **`/cache/pmos-flash.log`**.

## Dead-Man's Switch (`BOOT_GUARD`)

Aktif otomatis di profile `dev` (`DEBUG_MODE=1`) atau opsional di `prod` dengan menambahkan `BOOT_GUARD=1` di `/etc/a007.conf`:

- Saat boot, sistem memasang BCB `boot-recovery` di partisi `misc` (`/dev/mmcblk0p19`).
- Jika boot sehat dan berjalan hingga **25 detik**, `/sbin/init` membersihkan BCB tersebut (`BOOT_GUARD disarmed`).
- Jika kernel panic / hang / reboot paksa sebelum 25 detik, perangkat otomatis jatuh kembali ke **TWRP Recovery** sehingga aman untuk pemulihan tanpa perlu tombol/fastboot.
