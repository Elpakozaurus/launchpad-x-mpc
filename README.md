# Launchpad X for Akai MPC

A controller script that lets a **Novation Launchpad X** drive a standalone **Akai MPC** or **Akai Force** (MPC 3.11 or newer): clip
launching, mixer, faders and Q-Links, notes and 64-pad drum rack, and a **Performance** mode with light waves.

Unofficial project. Not affiliated with or endorsed by Akai Professional, inMusic or Novation; product names belong to
their owners. Tested on an MPC Live III with MPC OS 3.11.0.14 (beta); notes in Performance mode
also on an Akai Force with 3.11.0.12. Use at your own risk and back up your project.

## Download

| File | What it is |
|---|---|
| [Mac installer (DMG)](release/LaunchpadX-MPC-Installer-v2.dmg) | installs over SSH; never tested on a clean Mac, ad-hoc signed |
| [Windows installer (EXE)](release/LaunchpadX-MPC-Setup-v2.exe) | installs over SSH; never tested on a real Windows PC |
| [Manual installation](<release/Installation Guide v2 (English).txt>) | copy two files to the MPC yourself |
| [Buttons guide (PDF)](<release/Launchpad X MPC - Buttons v2 (English).pdf>) | 8 pages with diagrams |

Developer Mode (SSH) and **Preferences → Enhancements → Unverified Controller Scripts** are required.

## По-русски

Скрипт, который подключает **Novation Launchpad X** к автономному **Akai MPC** (прошивка 3.11 и новее): клипы, микшер,
фейдеры и Q-Link, ноты и 64 драм-пэда, режим **Performance** со световыми волнами. Неофициальный проект.

Файлы: [инструкция по установке](<release/Инструкция по установке v2.txt>), [кнопки (PDF)](<release/Launchpad X MPC - кнопки v2.pdf>),
[установщик Mac](release/LaunchpadX-MPC-Installer-v2.dmg), [установщик Windows](release/LaunchpadX-MPC-Setup-v2.exe).

## Repository layout

- `Launchpad X/`: the profile (`launchpadX.ini`, `launchpadX.lua`); goes to `MPC Documents/Devices/Launchpad X/`
  (`Force Documents/Devices/Launchpad X/` on Force).
- `installer/src/`: installer build, `python3 -I installer/src/build.py && python3 -I installer/src/dmg.py` (macOS, `makensis`).
- `docs/`: installation guides and PDF generators.
- `tools/smoke_test.py`: offline check with a mocked MPC API (`pip install lupa`).

## License

[MIT](LICENSE)
