# 04 — Penggunaan SSH, Wi-Fi, Tailscale, Utilitas, dan Tuning Daya

## 1. Akses SSH

### Via USB RNDIS (Paling Stabil & Cepat)
Colokkan perangkat ke PC/laptop. Dalam ~15–20 detik perangkat muncul sebagai `1d6b:0104` dan memberi IP `172.16.42.2/24` ke PC via `dnsmasq`:

```bash
ssh root@172.16.42.1
# Password default: pmos (disarankan pakai SSH key & ganti password)
```

> [!TIP]
> `dropbear` tidak menyertakan `sftp-server`. Gunakan `scp -O` atau pipe `tar` / `cat` via SSH (ingat jalankan `chown 0:0` setelah ekstraksi `tar`):
> ```bash
> cat file_lokal | ssh root@172.16.42.1 'cat > /root/file_tujuan'
> ```

### Via Serial Console USB ACM (Cadangan)
```bash
screen /dev/ttyACM0 115200
```

## 2. Konfigurasi Persisten

### `/etc/a007.conf`
```sh
USB_CHARGE_LIMIT_UA=2500000  # 2500000 = maksimum hardware SMBB (500000 = aman untuk port USB PC/laptop)
                             # 1000000-1500000 = charger dinding 1A-1.5A
WIFI_AUTO_CONNECT=1          # 1 = auto-connect Wi-Fi saat boot dari /etc/wifi.conf
WIFI_POWER_SAVE=off          # "off" mencegah error wcn36xx hal_enter_bmps (err=1) & drop TX rate
IDLE_LED_BRIGHTNESS=32       # Kecerahan LED hijau saat idle (0-255)
HOSTNAME=asus-zb501kl
```

### `/etc/wifi.conf`
Ganti placeholder dengan jaringan Anda sendiri (jangan commit kredensial asli ke repo publik):
```sh
SSID="<SSID>"
PSK="<PASSWORD>"
COUNTRY="ID"
```

## 3. Utilitas Bawaan

- **`a007-status`** — Menampilkan ringkasan hostname, kernel, uptime, rootfs & RAM, CPU frequency/governor, suhu (`cpu0`, `cpu1`, `die`), daya (`status`, `limit`, `vmax`, `vph`, `vbat_raw`, `usbin`, `iadc`), Wi-Fi + `PS=off`, Bluetooth/GPU, eMMC/SD, dan `GenPD`.
- **`wifi-connect <SSID> <PASSWORD>`** — Menyambung cepat ke jaringan Wi-Fi baru dengan `power_save off` otomatis dari `/etc/a007.conf`.

## 4. Tailscale (`nf_tables`), `kmod`, dan `apk`

- Paket `kmod` + `depmod -a 6.16.12` wajib terpasang agar `modules.alias` terbentuk untuk modul terkompresi `.ko.zst`.
- `/sbin/init` otomatis memuat `nf_tables`, `nft_compat`, `nft_ct`, `nft_nat`, `nft_masq`, `nft_reject_ipv4/6`, dan `nft_fib_ipv4/6` sehingga Tailscale berjalan dalam mode `nft-forced` dengan **`"Health": []`** (tanpa error `protocol not supported`).
- `ntpd` multi-peer menyinkronkan jam otomatis setelah Wi-Fi terhubung agar `apk update` (HTTPS) berjalan lancar.

## 5. Pengisian Daya 24/7 (Bypass / Float Cap)

- Dengan `qcom,auto-recharge-threshold-voltage = <3500000>` di DTS, batas `voltage_max = 3700000` (3.70 V) pada `smbb-bif` mengunci `status = Discharging` tanpa badai IRQ (`0` IRQ/10s), ideal untuk pemakaian server 24/7 yang selalu tercolok.
- Default codebase adalah `USB_CHARGE_LIMIT_UA=2500000` (maksimum hardware `smbb-usbin`); turunkan ke `500000` di `/etc/a007.conf` jika ingin membatasi arus pada port USB PC/laptop.
- Untuk melihat tegangan input & bus real-time, periksa `in_voltage0_input` (`usb_in`), `in_voltage7_input` (`vph_pwr`), `in_voltage6_raw` (`vbat_sns`), dan `iio:device1/in_current0_raw` (`IADC`).

## 6. Reboot / Poweroff Bersih & Mitigasi Keausan eMMC

- `/sbin/init` kini menangani sinyal BusyBox dengan benar: `SIGTERM`/`SIGINT` (`reboot`) → shutdown daemon + `swapoff -a` + `mount -o remount,ro /` + `reboot -f`; `SIGUSR2`/`PWR` (`poweroff`) → `poweroff -f`; `SIGUSR1` (`halt`) → `halt -f`.
- Rootfs `ext4` dimount dengan `noatime,commit=60` (di `initramfs_emmc/init`, `/etc/fstab`, dan `/sbin/init`), dan log Tailscale diarahkan ke RAM `tmpfs` (`/run/tailscaled.log`, symlink dari `/var/log/tailscaled.log`) untuk mengurangi penulisan eMMC 24/7.

## 7. Hook Startup Kustom (`/etc/local.d/*.start`)

Semua skrip executable (`chmod +x`) berakhiran `.start` di `/etc/local.d/` dijalankan otomatis di background saat akhir boot dan dilog ke `/run/boot.log`.

## 8. Catatan Tailscale IPv6 (`nf_tables`) & Multimedia

- **Tailscale (`Health: []`):** Di Alpine edge (`ip6tables-nft` v1.8.13), `ip6tables` dapat menolak target `MARK` rev 0 tanpa `ip6_tables` meski `xt_mark.ko` sudah aktif. Jalankan `tailscaled` dengan mode native **`nftables`** di `/etc/local.d/tailscale.start`:
  ```sh
  TS_DEBUG_FIREWALL_MODE=nftables nohup /usr/sbin/tailscaled \
      --state=/var/lib/tailscale/tailscaled.state \
      --socket=/run/tailscale/tailscaled.sock \
      >/run/tailscaled.log 2>&1 &
  ```
- **GPU, Venus, Kamera & Audio:** Lihat panduan perintah lengkap di [06_multimedia_gpu_audio_dan_kamera.md](06_multimedia_gpu_audio_dan_kamera.md).
