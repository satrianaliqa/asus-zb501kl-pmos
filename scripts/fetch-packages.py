#!/usr/bin/env python3
"""Fetch postmarketOS msm8226 kernel, Alpine edge armv7 minirootfs, and APKs."""
import argparse
import gzip
import io
import re
import tarfile
import urllib.request
from pathlib import Path

PMOS_REPO = "https://mirror.postmarketos.org/postmarketos/master/armv7"
ALPINE_RELEASES = "https://dl-cdn.alpinelinux.org/alpine/edge/releases/armv7"
ALPINE_MAIN = "https://dl-cdn.alpinelinux.org/alpine/edge/main/armv7"
ALPINE_COMMUNITY = "https://dl-cdn.alpinelinux.org/alpine/edge/community/armv7"

ROOT_PACKAGES = [
    "busybox-extras",
    "dropbear",
    "dnsmasq",
    "dnsmasq-common",
    "iw",
    "wpa_supplicant",
    "wireless-regdb",
    "dhcpcd",
    "e2fsprogs",
    "kmod",
]

SKIP_DEPS = {"musl", "busybox", "alpine-baselayout", "alpine-keys", "so:libc.musl-armv7.so.1", "/bin/sh"}


def download(url: str, dest: Path) -> Path:
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    print(f"Downloading {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "zb501kl-pmos-builder/1.0"})
    with urllib.request.urlopen(req, timeout=60) as resp, open(tmp, "wb") as f:
        while True:
            chunk = resp.read(65536)
            if not chunk:
                break
            f.write(chunk)
    tmp.replace(dest)
    return dest


def parse_apkindex(index_path: Path, base_url: str) -> tuple[dict, dict]:
    raw = index_path.read_bytes()
    # Signed APKINDEX.tar.gz has concatenated gzip streams (signature + index).
    second_gz = raw.find(b"\x1f\x8b\x08", 2)
    payload = gzip.decompress(raw[second_gz:]) if second_gz != -1 else gzip.decompress(raw)
    with tarfile.open(fileobj=io.BytesIO(payload)) as tf:
        text = tf.extractfile("APKINDEX").read().decode("utf-8", errors="replace")

    pkgs = {}
    provides = {}
    for block in text.split("\n\n"):
        entry = {}
        for line in block.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                entry[k] = v
        name = entry.get("P")
        ver = entry.get("V")
        if not name or not ver:
            continue
        entry["_base_url"] = base_url
        pkgs[name] = entry
        provides[name] = name
        for tok in entry.get("p", "").split():
            pname = tok.split("=", 1)[0]
            provides.setdefault(pname, name)
    return pkgs, provides


def fetch_minirootfs(cache_dir: Path) -> Path:
    yaml_path = download(f"{ALPINE_RELEASES}/latest-releases.yaml", cache_dir / "latest-releases.yaml")
    text = yaml_path.read_text(encoding="utf-8", errors="replace")
    m = re.search(r"file:\s*(alpine-minirootfs-[^\s]+-armv7\.tar\.gz)", text)
    if not m:
        raise RuntimeError("Could not find alpine-minirootfs armv7 in latest-releases.yaml")
    fname = m.group(1)
    return download(f"{ALPINE_RELEASES}/{fname}", cache_dir / fname)


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--cache-dir", default="build/cache")
    p.add_argument("--skip-rootfs-apks", action="store_true")
    p.add_argument("--refresh-index", action="store_true")
    args = p.parse_args()

    cache = Path(args.cache_dir)
    apks_dir = cache / "apks"
    idx_dir = cache / "index"
    apks_dir.mkdir(parents=True, exist_ok=True)
    idx_dir.mkdir(parents=True, exist_ok=True)

    def get_index(url: str, name: str) -> Path:
        path = idx_dir / name
        if args.refresh_index and path.exists():
            path.unlink()
        return download(url, path)

    minirootfs = fetch_minirootfs(cache)
    print(f"MINIROOTFS={minirootfs}")

    pmos_pkgs, _ = parse_apkindex(get_index(f"{PMOS_REPO}/APKINDEX.tar.gz", "pmos.APKINDEX.tar.gz"), PMOS_REPO)
    kpkg = pmos_pkgs.get("linux-postmarketos-qcom-msm8226")
    if not kpkg:
        raise RuntimeError("linux-postmarketos-qcom-msm8226 not found in postmarketOS APKINDEX")
    kfile = f"{kpkg['P']}-{kpkg['V']}.apk"
    kernel_apk = download(f"{PMOS_REPO}/{kfile}", cache / kfile)
    print(f"KERNEL_APK={kernel_apk}")

    main_pkgs, main_prov = parse_apkindex(get_index(f"{ALPINE_MAIN}/APKINDEX.tar.gz", "main.APKINDEX.tar.gz"), ALPINE_MAIN)
    comm_pkgs, comm_prov = parse_apkindex(get_index(f"{ALPINE_COMMUNITY}/APKINDEX.tar.gz", "community.APKINDEX.tar.gz"), ALPINE_COMMUNITY)

    all_pkgs = {**comm_pkgs, **main_pkgs}
    all_prov = {**comm_prov, **main_prov}

    if args.skip_rootfs_apks:
        selected = ["dropbear", "dnsmasq", "dnsmasq-common"]
    else:
        selected = list(ROOT_PACKAGES)

    resolved = {}
    queue = list(selected)
    while queue:
        token = queue.pop(0)
        if not token or token in SKIP_DEPS or token.startswith("!"):
            continue
        clean = re.split(r"[<>=~]", token, maxsplit=1)[0]
        if clean in SKIP_DEPS:
            continue
        pkg_name = all_prov.get(clean)
        if not pkg_name:
            if clean.startswith("so:") or clean in ROOT_PACKAGES:
                print(f"WARN: unresolved dependency token: {token}")
            continue
        if pkg_name in resolved:
            continue
        entry = all_pkgs[pkg_name]
        resolved[pkg_name] = entry
        for dep in entry.get("D", "").split():
            if dep not in SKIP_DEPS and not dep.startswith("!"):
                queue.append(dep)

    manifest = []
    for name in sorted(resolved):
        entry = resolved[name]
        fname = f"{entry['P']}-{entry['V']}.apk"
        apk_path = download(f"{entry['_base_url']}/{fname}", apks_dir / fname)
        manifest.append(str(apk_path))

    (cache / "apks-manifest.txt").write_text("\n".join(manifest) + "\n", encoding="utf-8")
    (cache / "minirootfs-path.txt").write_text(str(minirootfs) + "\n", encoding="utf-8")
    (cache / "kernel-apk-path.txt").write_text(str(kernel_apk) + "\n", encoding="utf-8")
    print(f"Fetched {len(manifest)} Alpine APKs cleanly.")


if __name__ == "__main__":
    main()
