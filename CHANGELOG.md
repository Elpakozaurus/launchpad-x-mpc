# Changelog

## 2.1.2 (2026-12-25)
- Akai Force: notes in Performance mode are now in the right order. Its Pad Grid numbers the pads as one 8x8 grid;
  the script recognises this from the root pad colours. Confirmed on a Force. Test: `tools/pad_grid_test.py`.
- Installers install to `Force Documents` on a Force.

## 2.1.1 (2026-12-22)
- Installers: the firmware check (3.11 or newer, including 4.x) is more robust; test in `tools/test_version_check.sh`. The profile itself is unchanged.

## 2.1 (2026-12-21)
- Performance Session: rainbow waves on clip and scene launch, bottom pad row as track buttons
  (Stop / Mute / Solo / Arm), playing clips cycle through the rainbow.
- Scene buttons show the scene colour; SHIFT transport buttons each have their own colour.

## 2.0 (2026-12-21)
- Performance mode (SHIFT + Custom): light waves; continuous scale grid on melodic tracks.
- Mac and Windows installers.

## 1.0 (2026-12-13)
- Clip matrix, mixer, notes and drum rack with 4 banks, SHIFT, Q-Link faders.
