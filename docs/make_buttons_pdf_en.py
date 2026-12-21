import html, pathlib

C = 62; G = 7; PITCH = C + G; M = 22
SIZE = M * 2 + 9 * PITCH - G
TOP = ["▲", "▼", "◀", "▶", "Session", "Note", "Custom", "Capture|MIDI"]
RIGHT = ["Volume", "Pan", "Send A", "Send B", "Stop|Clip", "Mute", "Solo", "Record|Arm"]

def txt(x, y, s, size, fill, weight=700):
    lines = str(s).split("|")
    y0 = y - (len(lines) - 1) * size * 0.55
    return "".join(f'<text x="{x}" y="{y0 + i * size * 1.1}" font-size="{size}" fill="{fill}" font-weight="{weight}" '
                   f'text-anchor="middle" dominant-baseline="central">{html.escape(l)}</text>' for i, l in enumerate(lines))

def button(col, row, fill, label="", color="#fff", size=13, stroke="#4a4d55", sw=1.5, rx=7):
    x, y = M + col * PITCH, M + row * PITCH
    return (f'<rect x="{x}" y="{y}" width="{C}" height="{C}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>'
            + txt(x + C / 2, y + C / 2, label, size, color))

def device(top=None, right=None, pad=None, extra=""):
    """top: {index: (fill,label)}; right: {index: (fill,label)}; pad: f(col,row)->(fill,label,color)."""
    top, right = top or {}, right or {}
    s = [f'<svg viewBox="0 0 {SIZE} {SIZE}" xmlns="http://www.w3.org/2000/svg">',
         f'<rect width="{SIZE}" height="{SIZE}" rx="26" fill="#17181c"/>']
    for i, name in enumerate(TOP):
        fill, label = top.get(i, ("#2b2d33", name))
        s.append(button(i, 0, fill, label, size=22 if label in "▲▼◀▶" else 13))
    s.append(txt(M + 8 * PITCH + C / 2, M + C / 2, "✦", 30, "#9a9da6"))
    for i, name in enumerate(RIGHT):
        fill, label = right.get(i, ("#2b2d33", name))
        s.append(button(8, i + 1, fill, label))
    for row in range(8):
        for col in range(8):
            fill, label, color = pad(col, row) if pad else ("#3a3d45", "", "#fff")
            s.append(button(col, row + 1, fill, label, color, 14, rx=5))
    s.append(extra + "</svg>")
    return "".join(s)

def table(rows, head=("Button", "What it does")):
    h = "".join(f"<th>{c}</th>" for c in head)
    b = "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows)
    return f"<table><tr>{h}</tr>{b}</table>"

def chip(color, text=""):
    return f'<span class="chip" style="background:{color}"></span>{text}'

pages = []
def page(title, lead, picture, side):
    pages.append(f'<section><h1>{title}</h1><p class="lead">{lead}</p>'
                 f'<div class="cols"><div class="pic">{picture}</div><div class="side">{side}</div></div>'
                 f'<footer>Launchpad X for Akai MPC 3.11+ · page {len(pages) + 1} of 8</footer></section>')

# 1. Session
demo = {(0,0):"#1e88e5",(1,0):"#8e24aa",(2,0):"#00bfa5",(0,1):"#1e88e5",(1,1):"#2ecc40",(2,1):"#00bfa5",
        (0,2):"#1e88e5",(3,2):"#f4511e",(1,3):"#8e24aa",(4,0):"#e53935",(5,1):"#fdd835"}
page("Session: launching clips", "The main screen. The 8×8 square mirrors the MPC Clip Matrix: a column is a track, a row is a scene. Clip colours come from the MPC.",
     device(top={4:("#2e7d32","Session")}, right={i:(["#1e88e5","#2ecc40","#00bfa5","#f4511e","#3a3d45","#3a3d45","#3a3d45","#3a3d45"][i],"▷") for i in range(8)},
            pad=lambda c,r:(demo.get((c,r),"#3a3d45"), "REC" if (c,r)==(4,0) else ("▶" if (c,r)==(1,1) else ""), "#fff")),
     table([["Pad", "Launch, stop or record a clip"],
            ["Right column ▷", "Launch a scene (the whole row)"],
            ["▲ ▼", "Move the window by 1 scene"],
            ["◀ ▶", "Move the window by 1 track; the track that comes into view is selected, and the mixer scrolls with it"],
            ["Session", "Turn Mixer on or off (page 3)"],
            ["Note", "Notes or drum pads (page 5)"],
            ["Custom", "The Launchpad's own Custom modes"],
            ["Capture MIDI<br>short press", "Audio track: Record, other tracks: Overdub. Press again to stop recording"],
            ["Capture MIDI<br>hold", "<b>SHIFT</b> (page 2)"]])
     + "<h2>Lighting</h2>" + table([[chip("#1e88e5","clip colour"), "A clip is in the slot"],
            [chip("#2ecc40","green pulse"), "The clip is playing"], ["flashing", "Waiting to start or stop"],
            [chip("#e53935","red"), "Recording"],
            ["Scene button", "scene colour: dim: has clips, bright: playing, flashing: waiting, off: empty"]], ("Colour", "Meaning")))

# 2. SHIFT
shift = ["Play|Stop", "Record", "Over|dub", "Metro|nome", "Stop all|clips", "Undo", "Redo", "Arm|1 / Multi"]
cols = ["#2e7d32","#c62828","#ef6c00","#f9a825","#0288d1","#00897b","#1565c0","#6a1b9a"]
page("SHIFT: hold Capture MIDI", "While the button is held, the arrows light orange, Capture lights red and every transport button has its own colour. An active function is brighter; Record and Overdub pulse.",
     device(top={0:("#e65100","▲"),1:("#e65100","▼"),2:("#e65100","◀"),3:("#e65100","▶"),4:("#6a1b9a","Q-Link"),
                 5:("#00695c","Drum /|Note"),7:("#d32f2f","SHIFT")},
            right={i:(cols[i], shift[i]) for i in range(8)},
            pad=lambda c,r:("#3a3d45","select" if (c,r)==(3,3) else "", "#fff")),
     table([["SHIFT + right 1", "Play / Stop (from the start)"], ["SHIFT + right 2", "Record"], ["SHIFT + right 3", "Overdub"],
            ["SHIFT + right 4", "Metronome on/off"], ["SHIFT + right 5", "Stop all clips"],
            ["SHIFT + right 6", "Undo"], ["SHIFT + right 7", "Redo"],
            ["SHIFT + right 8", "Rec Arm: <b>Single</b> (default) or <b>Multi</b>"],
            ["SHIFT + ▲▼◀▶", "Move the window by 8 at once"], ["SHIFT + pad", "Select a clip without launching it"],
            ["SHIFT + Session", "Q-Link on the faders; press again for the next 8"],
            ["SHIFT + Note", "Auto → Drums → Notes → Auto"],
            ["SHIFT + track button", "Select a track (in Mixer mode)"],
            ["SHIFT on the faders", "Fine Q-Link adjustment"]], ("Combination", "What it does")))

# 3. Mixer
mc = ["#2e7d32","#ef6c00","#00838f","#283593","#c62828","#f9a825","#1565c0","#ad1457"]
mn = ["Volume","Pan","Send A","Send B","Stop|Clip","Mute","Solo","Record|Arm"]
page("Mixer: press Session again", "The right column becomes mixer functions. For Stop, Mute, Solo and Arm the bottom row of pads turns into buttons for eight tracks.",
     device(top={4:("#2e7d32","Session|Mixer")}, right={i:(mc[i], mn[i]) for i in range(8)},
            pad=lambda c,r:(("#f9a825", f"Track|{c+1}", "#111") if r == 7 else ("#3a3d45","","#fff"))),
     table([["Volume", "8 volume faders"], ["Pan", "8 pan faders"],
            ["Send A", "Send 1; press again for Send 3"], ["Send B", "Send 2; press again for Send 4"],
            ["Stop Clip", "Bottom row: stop the track's clips"], ["Mute", "Bottom row: mute the track"],
            ["Solo", "Bottom row: solo"], ["Record Arm", "Bottom row: arm the track for recording"]])
     + "<p>Pressing Stop / Mute / Solo / Arm again removes the track buttons. From fader mode, the same four buttons take you straight back to clips.</p>"
     + "<h2>Bottom row</h2>" + table([["Stop", "bright red: the track has an active clip"], ["Mute", "bright yellow: sounding, dim: muted"],
            ["Solo", "light blue: solo is on"], ["Arm", "bright red: armed"]], ("Mode", "Lighting")))

# 4. Faders
def faders():
    out, hs = [], [5,7,4,6,3,8,5,2]
    cs = ["#1e88e5","#8e24aa","#00bfa5","#f4511e","#e53935","#fdd835","#43a047","#ec407a"]
    def pad(c,r):
        return (cs[c] if 7 - r < hs[c] else "#26282e", str(c+1) if r == 7 else "", "#fff")
    return device(top={4:("#2e7d32","Session")}, right={i:(mc[i], mn[i]) for i in range(8)}, pad=pad)
page("Faders: volume, pan, sends and Q-Link", "Every column is a fader. Touch the height you want, or slide a finger along the column.",
     faders(),
     table([["Mixer → Volume / Pan", "Faders for the 8 tracks in the current window"], ["Mixer → Send A / B", "Sends 1–4"],
            ["SHIFT + Session", "Q-Link faders 1–8"], ["SHIFT + Session again", "Q-Link 9–16, then round again"],
            ["SHIFT + fader", "Fine Q-Link adjustment"], ["◀ ▶", "Move to the neighbouring tracks"],
            ["Session", "Back to clips"]], ("How", "What you get"))
     + "<p>The colour of the volume, pan and send faders matches the track colour.</p>")

# 5. Note / Drum
banks = {"A":("#1565c0",0,4),"B":("#00838f",4,4),"C":("#6a1b9a",0,0),"D":("#ad1457",4,0)}
def drum(c,r):
    name = ("C" if c < 4 else "D") if r < 4 else ("A" if c < 4 else "B")
    color, c0, r0 = banks[name]
    n = (3 - (r - r0)) * 4 + (c - c0) + 1
    return (color, f"{name}{n:02d}", "#fff")
page("Note: notes and drum pads", "On a Drum track the Launchpad switches itself to 64 pads: all four MPC banks at once, with the pad colours from the MPC.",
     device(top={5:("#00695c","Note")}, pad=drum),
     table([[chip("#1565c0","Bank A"), "bottom-left quadrant"], [chip("#00838f","Bank B"), "bottom-right"],
            [chip("#6a1b9a","Bank C"), "top-left"], [chip("#ad1457","Bank D"), "top-right"]], ("Bank","Where"))
     + "<p>The colours in the diagram are only there to tell the banks apart. On the device the pads light in the colours from the MPC.</p>"
     + "<h2>Other tracks</h2><p>The <b>Note</b> button turns on the Launchpad's own keyboard: scales and octaves (▲ ▼). Notes go to the current MPC track.</p>"
     + "<h2>Switch by hand</h2><p><b>SHIFT + Note</b>: Auto (by track type) → Drums → Notes → Auto.</p>"
     + "<h2>If you hear no notes</h2><p>MPC → Preferences → MIDI: for the input <i>Launchpad X LPX MIDI In</i> turn on Track. The track's MIDI input must be All or Launchpad X.</p>")

# 6. Cheat sheet + custom
left = table([["Capture short press","Record / Overdub / stop recording"],["SHIFT + 1…3","Play · Record · Overdub"],
    ["SHIFT + 4…5","Metronome · Stop all clips"],["SHIFT + 6…7","Undo · Redo"],["SHIFT + 8","Rec Arm Single / Multi"],
    ["SHIFT + arrows","Move by 8"],["SHIFT + pad","Select a clip"],["SHIFT + track button","Select a track"],
    ["SHIFT + Session","Q-Link"],["SHIFT + Note","Auto / Drums / Notes"],["Session ×2","Mixer"],
    ["Send A / B again","Send 1↔3 / 2↔4"]], ("Shortcut","Action"))
right = ("<h2>Your own Custom mode (Novation Components)</h2><p>Optional. To make the Custom pads play the MPC pads, assign them:</p>"
    + table([["10","36–51","Pads 1–16 of the current bank (works with Pad Grid)"],["9","36–51","Bank A"],["9","52–67","Bank C"],
             ["9","68–83","Bank B"],["9","84–99","Bank D"]], ("Channel","Notes","Goes to"))
    + "<h2>Before you start</h2><p>On the MPC: Preferences → Enhancements → <b>Unverified Controller Scripts</b>. Firmware 3.11 or newer.</p>"
    + "<h2>Tested</h2><p>MPC Live III, firmware 3.11.0.14 (beta). The diagrams are simplified drawings, not photographs of the device.</p>")
page("Cheat sheet", "All the essentials on one page.", "", "")
pages[-1] = pages[-1].replace('<div class="pic"></div><div class="side"></div>', f'<div class="half">{left}</div><div class="half">{right}</div>')


# 7. Performance (v2)
names = ["C","D","E","F","G","A","B"]
def scale(c, r):
    deg = c + 3 * (7 - r)
    n = names[deg % 7]
    return ("#c2185b" if deg % 7 == 0 else "#37474f", n, "#fff")
page("Performance: light waves (version 2)", "SHIFT (Capture MIDI) + Custom turns the mode on and the logo turns pink. The same gesture turns it off. After the scripts restart, the mode is off. For Session in this mode see page 8.",
     device(top={0:("#e65100","▲"),1:("#e65100","▼"),2:("#e65100","◀"),3:("#e65100","▶"),6:("#c2185b","Custom"),7:("#d32f2f","SHIFT")}, pad=scale),
     "<h2>Drum tracks</h2><p>Every hit sends a coloured wave out from the pad you pressed. The colours are the MPC pad colours. Firmware 3.11 or newer is required.</p>"
     + "<h2>Melodic tracks (Plugin, Keygroup)</h2><p>The MPC Pad Grid plays the notes: scale and key are set on the MPC itself. The script lays the pads out as an 8×8 grid (C major in the diagram):</p>"
     + table([["Bottom row", "C D E F G A B C"], ["Each next row", "a fourth higher (starts on the 4th)"],
              ["▲ ▼", "octave up / down"], ["◀ ▶", "row step: 3 = fourth (default), 4 = fifth, and so on"],
              ["Root note", "lit in the MPC colour (pink in the diagram)"],
              ["Waves", "rainbow, random colours; rings spread from every press"],
              ["Pad held", "keeps sending new waves; release it and they fade out"]], ("What", "How"))
     + "<p>A pop-up on the MPC confirms an octave or step change. Octave and step reset when the scripts restart.</p>")

# 8. Performance Session
sc = ["#1e88e5","#8e24aa","#00bfa5","#f4511e","#fdd835","#43a047","#ec407a"]
clips = {(0,0):"#1e88e5",(1,0):"#8e24aa",(2,0):"#00bfa5",(0,1):"#1e88e5",(1,1):"#e040fb",(2,1):"#e040fb",(0,2):"#1e88e5",(3,2):"#f4511e",(4,3):"#fdd835",(1,4):"#8e24aa"}
def perf(c, r):
    if r == 7:
        return ("#2e7d32" if c < 3 else "#1b4d20", f"Stop|{c+1}", "#fff")
    return (clips.get((c,r), "#3a3d45"), "▶" if (c,r) in ((1,1),(2,1)) else "", "#fff")
page("Performance Session: clip show mode", "Turn Performance on (SHIFT + Custom) and press Session. With Performance off, the normal Session and Mixer work as before.",
     device(top={4:("#c2185b","Session")}, right={i:((sc[i], "▷") if i < 7 else ("#2e7d32", "Stop|▸")) for i in range(8)}, pad=perf),
     table([["Pad", "Launch a clip: a rainbow ring spreads from the pad"],
            ["Right 1–7", "Launch a scene: a rainbow wave from the button. The button shows the scene colour"],
            ["Bottom pad row", "Buttons for eight tracks; a press sends a wave up the column"],
            ["Bottom right button", "Switches the bottom row: <b>Stop → Mute → Solo → Arm</b>"],
            ["▲ ▼ ◀ ▶", "Same as normal Session (with SHIFT: by 8)"],
            ["SHIFT + Session", "Q-Link on the faders"]])
     + "<h2>Bottom row and wave colour</h2>" + table([[chip("#2e7d32","Stop"), "green; bright: the track has an active clip"],
            [chip("#f9a825","Mute"), "yellow; dim: the track is muted"], [chip("#1565c0","Solo"), "blue; bright: solo is on"],
            [chip("#c62828","Arm"), "red; bright: the track is armed"]], ("Function", "Lighting"))
     + "<p><b>Playing clips</b> all cycle quickly through the rainbow together. Waiting clips flash green, recording is red.</p>"
     + "<p>In this mode scene 8 and clip row 8 are not visible: the switch and the track buttons take their place. Pressing Session again does not open Mixer.</p>")

css = """@page{size:A4 landscape;margin:0}*{margin:0;padding:0;box-sizing:border-box}
body{font-family:-apple-system,Helvetica,Arial,sans-serif;color:#17181c;-webkit-print-color-adjust:exact;print-color-adjust:exact}
section{width:297mm;height:209.5mm;padding:10mm 11mm;position:relative;overflow:hidden;break-after:page}section:last-child{break-after:auto}
h1{font-size:21pt}h2{font-size:11.5pt;margin:3.5mm 0 1.5mm}.lead{font-size:10.5pt;color:#555;margin:1.5mm 0 4mm}
.cols{display:flex;gap:8mm;align-items:flex-start}.pic{width:160mm;flex:none}.pic svg{width:100%;height:auto;display:block}
.side{flex:1}.half{flex:1}p{font-size:9.5pt;line-height:1.35;margin:2mm 0}
table{width:100%;border-collapse:collapse;font-size:9.3pt;line-height:1.25}th{text-align:left;border-bottom:1.5px solid #17181c;padding:1mm 1.5mm}
td{border-bottom:1px solid #ddd;padding:1.15mm 1.5mm;vertical-align:top}td:first-child{font-weight:600;white-space:nowrap}
.half table{font-size:10.5pt}.half td{padding:1.8mm 1.5mm}.half td:last-child{white-space:normal}
.chip{display:inline-block;width:3mm;height:3mm;border-radius:1mm;margin-right:1.5mm}
footer{position:absolute;bottom:4mm;right:11mm;font-size:8pt;color:#999}"""
pathlib.Path("guide_en.html").write_text(f'<!doctype html><html lang="en"><meta charset="utf-8"><title>Launchpad X for MPC: buttons</title><style>{css}</style><body>{"".join(pages)}</body></html>', "utf-8")
