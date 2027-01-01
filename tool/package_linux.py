"""Package a Flutter Linux x64 release bundle using nFPM v2."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--bundle", type=Path, default=root / "build/linux/x64/release/bundle")
parser.add_argument("--nfpm", default="nfpm")
args = parser.parse_args()
bundle = args.bundle.resolve()
app_version = re.search(r"^version: ([^+\s]+)", (root / "pubspec.yaml").read_text(encoding="utf8"), re.M)[1]
version, _, preview = app_version.partition("-")
# The original 3.1.0 preview shipped as 3.1.0-1 on all three platforms.
release = {"3.1.0-beta.2": "2", "3.1.0": "3"}.get(app_version, "1")
if preview and release == "1":
    raise ValueError(f"Assign a Linux package release number for {app_version}")
out = root / "releases/linux-x64"
out.mkdir(parents=True, exist_ok=True)
for name in ["localbridge", "lib/libapp.so", "lib/libflutter_linux_gtk.so"]:
    with (bundle / name).open("rb") as f:
        header = f.read(20)
        if header[:5] != bytes.fromhex("7f454c4602") or header[18:] != b">\0":
            raise ValueError(f"{name} is not an x86-64 ELF file")

contents = []
def add(src, dst, mode=0o644):
    if not src.is_file():
        raise FileNotFoundError(src)
    contents.append({"src": src.resolve().as_posix(), "dst": dst, "file_info": {"mode": mode}})

for f in sorted(bundle.rglob("*")):
    if f.is_file():
        path = f.relative_to(bundle).as_posix()
        add(f, "/opt/localbridge/" + path, 0o755 if path == "localbridge" else 0o644)
contents.append({"type": "symlink", "src": "/opt/localbridge/localbridge", "dst": "/usr/bin/localbridge"})
add(root / "linux/dev.unqale.localbridge.desktop", "/usr/share/applications/dev.unqale.localbridge.desktop")
add(root / "assets/brand/logo.png", "/usr/share/pixmaps/dev.unqale.localbridge.png")
add(root / "LICENSE", "/usr/share/licenses/localbridge/LICENSE")
config = dict(name="localbridge", arch="amd64", platform="linux", version=version,
              release=release, maintainer="LocalBridge contributors", license="MIT",
              description="Direct file sharing and chat over a local network", contents=contents)
common = ["xdg-utils", "zenity"]
formats = {
    "deb": (f"localbridge_{version}-{release}_amd64.deb",
            ["libgtk-3-0 | libgtk-3-0t64", "libepoxy0", "libgles2", "libstdc++6", "libc6 (>= 2.34)"]),
    "rpm": (f"localbridge-{version}-{release}.x86_64.rpm",
            ["gtk3", "libepoxy", "libglvnd", "libstdc++", "glibc >= 2.34"]),
    "archlinux": (f"localbridge-{version}-{release}-x86_64.pkg.tar.zst",
                  ["gtk3", "libepoxy", "libglvnd", "gcc-libs", "glibc>=2.34"]),
}
checksums = []
with tempfile.TemporaryDirectory() as temp:
    spec = Path(temp) / "nfpm.yaml"
    for fmt, (name, deps) in formats.items():
        config["depends"] = deps + common
        spec.write_text(json.dumps(config), encoding="utf8")
        target = out / name
        subprocess.run([args.nfpm, "package", "-f", str(spec), "-p", fmt, "-t", str(target)], check=True)
        checksums.append(hashlib.sha256(target.read_bytes()).hexdigest() + "  " + name)
(out / "SHA256SUMS").write_bytes(("\n".join(checksums) + "\n").encode())
