#!/usr/bin/env python3
"""Fetch Alpine edge armv7 minirootfs and userspace APKs (kernel is built from source)."""
import argparse
import gzip
import hashlib
import io
import re
import tarfile
import urllib.request
import zlib
from pathlib import Path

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
    "alsa-utils",
]

INITRAMFS_PACKAGES = ["dropbear", "dnsmasq", "dnsmasq-common"]

SKIP_DEPS = {
    "musl",
    "busybox",
    "alpine-baselayout",
    "alpine-keys",
    "so:libc.musl-armv7.so.1",
    "/bin/sh",
}


def verify_sha256(path: Path, expected: str) -> None:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    actual = h.hexdigest()
    if actual.lower() != expected.lower():
        raise RuntimeError(f"SHA-256 mismatch for {path}: {actual} != {expected}")


def verify_gzip_stream(path: Path) -> None:
    """Ensure every concatenated gzip member in the APK/tarball decompresses cleanly."""
    raw = path.read_bytes()
    if not raw:
        raise RuntimeError(f"Empty archive: {path}")
    rem = raw
    members = 0
    while rem:
        d = zlib.decompressobj(16 + zlib.MAX_WBITS)
        d.decompress(rem)
        if not d.eof:
            raise RuntimeError(f"Truncated gzip stream in {path}")
        rem = d.unused_data
        members += 1
    if members == 0:
        raise RuntimeError(f"No gzip members found in {path}")


def download(url: str, dest: Path, expected_sha256: str | None = None, check_gzip: bool = False) -> Path:
    if dest.exists() and dest.stat().st_size > 0:
        if expected_sha256:
            try:
                verify_sha256(dest, expected_sha256)
                return dest
            except RuntimeError:
                dest.unlink()
        elif check_gzip:
            try:
                verify_gzip_stream(dest)
                return dest
            except RuntimeError:
                dest.unlink()
        else:
            return dest

    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    print(f"Downloading {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "zb501kl-pmos-builder/2.1"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp, open(tmp, "wb") as f:
            cl = resp.headers.get("Content-Length")
            expected_len = int(cl) if cl and cl.isdigit() else None
            total = 0
            while True:
                chunk = resp.read(65536)
                if not chunk:
                    break
                f.write(chunk)
                total += len(chunk)
        if expected_len is not None and total != expected_len:
            raise RuntimeError(f"Short download for {url}: got {total} B, expected {expected_len} B")
        if expected_sha256:
            verify_sha256(tmp, expected_sha256)
        if check_gzip:
            verify_gzip_stream(tmp)
        tmp.replace(dest)
    except Exception:
        if tmp.exists():
            tmp.unlink()
        raise
    return dest


def extract_apkindex_payload(raw: bytes) -> bytes:
    """Split concatenated gzip members cleanly (signature stream + data stream)."""
    members = []
    rem = raw
    while rem:
        d = zlib.decompressobj(16 + zlib.MAX_WBITS)
        data = d.decompress(rem)
        if not d.eof:
            raise RuntimeError("Truncated gzip stream in APKINDEX.tar.gz")
        members.append(data)
        rem = d.unused_data
    if not members:
        raise RuntimeError("Empty APKINDEX.tar.gz")
    # Signed APKINDEX stores signature tar first and actual index tar in the last member
    for payload in reversed(members):
        try:
            with tarfile.open(fileobj=io.BytesIO(payload)) as tf:
                if "APKINDEX" in tf.getnames():
                    return tf.extractfile("APKINDEX").read()
        except tarfile.TarError:
            continue
    raise RuntimeError("APKINDEX member not found inside APKINDEX.tar.gz")


def parse_apkindex(index_path: Path, base_url: str) -> tuple[dict, dict]:
    text = extract_apkindex_payload(index_path.read_bytes()).decode("utf-8", errors="replace")
    pkgs: dict[str, dict] = {}
    provides: dict[str, tuple[int, str]] = {}

    def add_prov(pname: str, pkg_name: str, prio: int) -> None:
        cur = provides.get(pname)
        if cur is None or prio > cur[0] or (prio == cur[0] and pkg_name < cur[1]):
            provides[pname] = (prio, pkg_name)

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
        prio = int(entry.get("k", "0")) if entry.get("k", "0").isdigit() else 0
        pkgs[name] = entry
        add_prov(name, name, prio + 1_000_000)
        for tok in entry.get("p", "").split():
            pname = tok.split("=", 1)[0]
            add_prov(pname, name, prio)

    return pkgs, provides


def resolve_closure(roots: list[str], all_pkgs: dict, all_prov: dict) -> dict:
    resolved = {}
    queue = list(roots)
    while queue:
        token = queue.pop(0)
        if not token or token in SKIP_DEPS or token.startswith("!"):
            continue
        clean = re.split(r"[<>=~]", token, maxsplit=1)[0]
        if clean in SKIP_DEPS:
            continue
        prov = all_prov.get(clean)
        if not prov:
            raise RuntimeError(f"Unresolved required Alpine dependency token: {token}")
        pkg_name = prov[1]
        if pkg_name in resolved:
            continue
        entry = all_pkgs[pkg_name]
        resolved[pkg_name] = entry
        for dep in entry.get("D", "").split():
            if dep not in SKIP_DEPS and not dep.startswith("!"):
                queue.append(dep)
    return resolved


def fetch_minirootfs(cache_dir: Path, refresh: bool) -> Path:
    yaml_path = cache_dir / "latest-releases.yaml"
    if refresh and yaml_path.exists():
        yaml_path.unlink()
    yaml_path = download(f"{ALPINE_RELEASES}/latest-releases.yaml", yaml_path)
    text = yaml_path.read_text(encoding="utf-8", errors="replace")
    m = re.search(
        r"file:\s*(alpine-minirootfs-[^\s]+-armv7\.tar\.gz).*?sha256:\s*([0-9a-fA-F]{64})",
        text,
        flags=re.S,
    )
    if not m:
        raise RuntimeError("Could not find alpine-minirootfs armv7 + sha256 in latest-releases.yaml")
    fname, sha256 = m.group(1), m.group(2)
    return download(f"{ALPINE_RELEASES}/{fname}", cache_dir / fname, expected_sha256=sha256)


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
        return download(url, path, check_gzip=True)

    minirootfs = fetch_minirootfs(cache, args.refresh_index)
    print(f"MINIROOTFS={minirootfs}")

    main_pkgs, main_prov = parse_apkindex(get_index(f"{ALPINE_MAIN}/APKINDEX.tar.gz", "main.APKINDEX.tar.gz"), ALPINE_MAIN)
    comm_pkgs, comm_prov = parse_apkindex(get_index(f"{ALPINE_COMMUNITY}/APKINDEX.tar.gz", "community.APKINDEX.tar.gz"), ALPINE_COMMUNITY)

    all_pkgs = {**comm_pkgs, **main_pkgs}
    all_prov = {**comm_prov, **main_prov}

    initramfs_resolved = resolve_closure(INITRAMFS_PACKAGES, all_pkgs, all_prov)
    rootfs_resolved = initramfs_resolved if args.skip_rootfs_apks else resolve_closure(ROOT_PACKAGES, all_pkgs, all_prov)

    all_needed = {**initramfs_resolved, **rootfs_resolved}
    downloaded: dict[str, Path] = {}
    for name in sorted(all_needed):
        entry = all_needed[name]
        fname = f"{entry['P']}-{entry['V']}.apk"
        apk_path = download(f"{entry['_base_url']}/{fname}", apks_dir / fname, check_gzip=True)
        downloaded[name] = apk_path

    # Prune stale unreferenced .apk files so offline/glob scans never mix versions
    keep_files = {p.name for p in downloaded.values()}
    for old_apk in apks_dir.glob("*.apk"):
        if old_apk.name not in keep_files:
            old_apk.unlink()

    initramfs_manifest = [str(downloaded[n]) for n in sorted(initramfs_resolved)]
    rootfs_manifest = [str(downloaded[n]) for n in sorted(rootfs_resolved)]

    (cache / "initramfs-apks-manifest.txt").write_text("\n".join(initramfs_manifest) + "\n", encoding="utf-8")
    (cache / "apks-manifest.txt").write_text("\n".join(rootfs_manifest) + "\n", encoding="utf-8")
    (cache / "minirootfs-path.txt").write_text(str(minirootfs) + "\n", encoding="utf-8")
    print(f"Fetched {len(downloaded)} Alpine APKs ({len(initramfs_manifest)} initramfs, {len(rootfs_manifest)} rootfs).")


if __name__ == "__main__":
    main()
