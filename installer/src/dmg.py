#!/usr/bin/env python3
"""Wraps the Mac installer into an app inside a DMG. Run build.py first.

Set SIGN_ID to a "Developer ID Application: ..." identity to sign with it; default is ad-hoc.
"""
import os, pathlib, plistlib, shutil, subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
STAGE = ROOT / "build" / "dmg"
shutil.rmtree(STAGE, ignore_errors=True)
app = STAGE / "Launchpad X Installer.app"
macos, resources = app / "Contents" / "MacOS", app / "Contents" / "Resources"
macos.mkdir(parents=True)
resources.mkdir()

script = resources / "install.command"
shutil.copy(ROOT / "dist" / "LaunchpadX-MPC-Install.command", script)
script.chmod(0o755)

# The app only opens the script in Terminal, where the questions are asked.
launcher = macos / "launcher"
launcher.write_text('#!/bin/bash\nexec /usr/bin/open -a Terminal "$(dirname "$0")/../Resources/install.command"\n')
launcher.chmod(0o755)
with open(app / "Contents" / "Info.plist", "wb") as f:
    plistlib.dump({"CFBundleName": "Launchpad X Installer", "CFBundleIdentifier": "local.launchpadx.mpc-installer",
                   "CFBundleExecutable": "launcher", "CFBundlePackageType": "APPL",
                   "CFBundleShortVersionString": "2.0", "CFBundleVersion": "1"}, f)

(STAGE / "Как запустить.txt").write_text("""Launchpad X для Akai MPC (прошивка 3.11 и новее)

1. На MPC включите Developer Mode. MPC и компьютер должны быть в одной сети.
2. Откройте "Launchpad X Installer".
3. Если macOS не разрешает запуск: Системные настройки > Конфиденциальность и безопасность >
   "Всё равно открыть", затем откройте приложение ещё раз.
4. Введите IP-адрес MPC и следуйте подсказкам.
5. На MPC включите Preferences > Enhancements > Unverified Controller Scripts.
""", "utf-8")

identity = os.environ.get("SIGN_ID", "-")
dmg = ROOT / "dist" / "LaunchpadX-MPC-Installer.dmg"
subprocess.run(["codesign", "--force", "--sign", identity, str(app)], check=True)
subprocess.run(["codesign", "--verify", "--strict", str(app)], check=True)
subprocess.run(["hdiutil", "create", "-volname", "Launchpad X MPC", "-srcfolder", str(STAGE),
                "-ov", "-format", "UDZO", "-quiet", str(dmg)], check=True)
subprocess.run(["hdiutil", "verify", "-quiet", str(dmg)], check=True)
print(dmg.name, dmg.stat().st_size, "signed:", "ad-hoc" if identity == "-" else identity)
