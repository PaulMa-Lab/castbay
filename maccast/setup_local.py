"""Prepare a per-installation identity. Never copy the private key into Android."""
import ipaddress
import json
import os
from pathlib import Path
import subprocess
import sys

NETWORKS = [ipaddress.ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")]


def addresses(mac, tv):
    for address in (mac, tv):
        if not any(ipaddress.IPv4Address(address) in net for net in NETWORKS):
            raise ValueError("Use private LAN IPv4 addresses only")
    if mac == tv:
        raise ValueError("Mac and TV must have different addresses")
    return mac, tv


def certificate(root):
    key, crt = root / "server.key", root / "server.crt"
    if not key.exists() and not crt.exists():
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-newkey", "rsa:3072",
                        "-nodes", "-sha256", "-days", "365", "-subj", "/CN=MacCast",
                        "-keyout", key, "-out", crt], check=True, stderr=subprocess.DEVNULL)
    if not (key.is_file() and crt.is_file()):
        raise RuntimeError("Incomplete identity. Restore the local key and certificate.")
    subprocess.run(["/usr/bin/openssl", "x509", "-in", crt, "-outform", "DER",
                    "-out", root / "host.der"], check=True)


if __name__ == "__main__":
    os.umask(0o077)
    if len(sys.argv) != 3:
        sys.exit("Usage: python3 setup_local.py MAC_IPV4 TV_IPV4")
    hosts = addresses(*sys.argv[1:])
    root = Path.home() / "Library" / "Application Support" / "MacCast"
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    if root.is_symlink() or root.stat().st_mode & 0o077:
        sys.exit("Expected a private directory accessible only by this user")
    certificate(root)
    assets = Path(__file__).resolve().parents[1] / "app/src/main/assets/maccast"
    assets.mkdir(parents=True, exist_ok=True)
    (assets / "host.der").write_bytes((root / "host.der").read_bytes())
    (assets / "host.txt").write_text(hosts[0])
    if (root / "hosts.json").exists() and json.loads((root / "hosts.json").read_text()) != list(hosts):
        for name in ("pending", "paired"):
            (root / name).unlink(missing_ok=True)
    (root / "hosts.json").write_text(json.dumps(hosts))
