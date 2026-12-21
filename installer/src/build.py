#!/usr/bin/env python3
"""Builds the Mac (.command) and Windows (.exe) installers from ../../Launchpad X."""
import hashlib, pathlib, shutil, subprocess, zipfile

SRC = pathlib.Path(__file__).resolve().parent
ROOT = SRC.parent
PROFILE = ROOT.parent / "Launchpad X"
BUILD, DIST = ROOT / "build", ROOT / "dist"
BUILD.mkdir(exist_ok=True)
DIST.mkdir(exist_ok=True)

blocks = []
for name in ("launchpadX.ini", "launchpadX.lua"):
    data = (PROFILE / name).read_bytes().replace(b"\r\n", b"\n")
    if not data.endswith(b"\n"):
        data += b"\n"
    text = data.decode("utf-8")
    assert "LPX_EOF" not in text
    digest = hashlib.md5(data).hexdigest()
    blocks.append(
        f"cat > \"$DEST/{name}\" <<'LPX_EOF'\n{text}LPX_EOF\n"
        f"[ \"$(md5sum < \"$DEST/{name}\" | cut -c1-32)\" = {digest} ] || fail \"файл {name} записан с ошибкой\" 6\n")
payload = (SRC / "remote.sh").read_text("utf-8").replace("#@FILES@", "".join(blocks))
(BUILD / "payload.sh").write_bytes(payload.encode("utf-8"))

# macOS: one double-clickable file with the payload appended after the marker.
mac = DIST / "LaunchpadX-MPC-Install.command"
mac.write_bytes((SRC / "mac.sh").read_bytes() + payload.encode("utf-8"))
mac.chmod(0o755)
with zipfile.ZipFile(DIST / "LaunchpadX-MPC-Install-mac.zip", "w", zipfile.ZIP_DEFLATED) as z:
    info = zipfile.ZipInfo(mac.name, (2026, 12, 13, 0, 0, 0))
    info.external_attr = 0o100755 << 16
    info.compress_type = zipfile.ZIP_DEFLATED
    z.writestr(info, mac.read_bytes())

# Windows: NSIS wraps a batch file and the payload into a single .exe.
cmd = (SRC / "windows.cmd").read_text("utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
(BUILD / "install.cmd").write_bytes(cmd.encode("utf-8"))
shutil.copy(SRC / "windows.nsi", BUILD / "windows.nsi")
subprocess.run(["makensis", "-V2", "-INPUTCHARSET", "UTF8", "windows.nsi"], cwd=BUILD, check=True)
shutil.move(BUILD / "LaunchpadX-MPC-Setup.exe", DIST / "LaunchpadX-MPC-Setup.exe")
for f in sorted(DIST.iterdir()):
    print(f.name, f.stat().st_size)
