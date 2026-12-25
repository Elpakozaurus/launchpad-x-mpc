#!/usr/bin/env python3
"""Checks the notes-mode mapping of launchpadX.lua against the two known Pad Grid layouts.

Needs lupa. Colours are those read on MPC Live III (banks overlap by 2) and on Force (8x8).
"""
import pathlib
from lupa import LuaRuntime

src = (pathlib.Path(__file__).resolve().parent.parent / "Launchpad X" / "launchpadX.lua").read_text("utf-8")


def cut(start, end):
    a = src.index(start)
    return src[a:src.index(end, a)]


code = "local releaseHeldPads\n" + "\n".join([
    cut("local noteMode = false;", "local seenPadColours"),
    cut("local function parseColour", "-- index 0..63"),
    cut("local function detectPadGrid", "local function probePadColours"),
])
# Root pads as logged on Force on 2026-12-25.
FORCE = {0, 7, 11, 22, 26, 37, 41, 52, 56, 63}
# Live III: bank n starts at degree 14 * n.
LIVE = {i for i in range(64) if ((i // 16) * 14 + i % 16) % 7 == 0}

fails = []
for name, roots, want, pad_of_degree in (
        ("Force", FORCE, (4, 7), lambda d: (min(7, d // 4)) * 8 + d - 4 * min(7, d // 4)),
        ("Live III", LIVE, None, lambda d: (d // 14) * 16 + d % 14)):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("mpc = { controlSurface = { pads = { virtual = {} } } }")
    v = lua.eval("mpc.controlSurface.pads.virtual")
    for i in range(64):
        v[i] = lua.eval("{ Colour = { value = %d } }" % (-65536 if i in roots else -256))
    detect, offset_pad, set_grid = lua.execute(code + """
        noteMode = true
        return detectPadGrid, padForOffset, function(step)
            gridStep = step; noteMaxDegree = step and (7 + 7 * step) or 55 end""")
    got = detect()
    if (tuple(got) if isinstance(got, tuple) else got) != want:
        fails.append("%s: detected %r" % (name, got))
    set_grid(want and want[0])
    for offset in range(64):
        x = offset % 4 + offset // 32 * 4
        y = offset % 16 // 4 + offset // 16 % 2 * 4
        if offset_pad(offset) != pad_of_degree(x + 3 * y):
            fails.append("%s: offset %d -> pad %s" % (name, offset, offset_pad(offset)))
            break
print("pad grid: " + ("OK" if not fails else "FAILED " + "; ".join(fails)))
raise SystemExit(1 if fails else 0)
