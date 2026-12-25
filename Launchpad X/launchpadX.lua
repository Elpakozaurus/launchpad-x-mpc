-----------------------------------------------------------------------------------------------
-- launchpadX.lua
-- Novation Launchpad X controller script for MPC 3.11 (standalone and desktop).
--
-- The Launchpad X runs in its DAW mode (as with Ableton Live):
--   Session  - 8x8 clip launch on the MPC Clip Matrix, right column = scene launch.
--              Press Session again for the Mixer overlay (right column becomes
--              Volume / Pan / Send A / Send B / Stop / Mute / Solo / Arm).
--   Note     - the Launchpad's own scale/keyboard layout, played into the current MPC track.
--              On a Drum track it automatically becomes a 64-pad drum rack (MPC pads A01-D16).
--   Custom   - the Launchpad's own Custom modes, passed straight to MPC as MIDI.
--   Faders   - DAW Fader layout for track Volume / Pan / Sends, or MPC Q-Links.
--   Capture MIDI is used as SHIFT (see README for the full button map).
--   SHIFT + Custom toggles the performance mode: light waves over the drum pads.
-----------------------------------------------------------------------------------------------

----------------------------------------- CONSTANTS -------------------------------------------

local deviceName = "launchpadX";   -- Must match the file name; also the listener id.
local dawPortIndex = 0;            -- Port ordering must match ordering in .ini file
local midiPortIndex = 1;

local gridSize = 8;

-- MIDI channels (zero-based) used by the Launchpad X DAW interface.
local chStatic = 0;      -- ch 1: static colour / session pad + button events
local chFlash = 1;       -- ch 2: flashing colour
local chPulse = 2;       -- ch 3: pulsing colour
local chFader = 4;       -- ch 5: DAW fader movements / positions
local chDrum = 8;        -- ch 9: DAW Drum Rack notes / static colour

-- Session layout buttons (CC on channel 1, DAW interface).
local upCC, downCC, leftCC, rightCC = 91, 92, 93, 94;
local sessionCC, noteCC, customCC, captureCC = 95, 96, 97, 98;
local logoCC = 99;
local function sceneCC(row) return 89 - row * 10; end  -- right column, top (row 0) to bottom

-- DAW fader CCs (channel 5) for the eight faders, left to right.
local faderBaseCC = 21;

-- Simple Drum Rack: notes 36-99, four 4x4 quadrants (bottom-left = 36).
local drumFirstNote = 36;
local drumPadCount = 64;

-- Launchpad layouts (Layout select SysEx).
local layoutSession = 0x00;
local layoutNote = 0x01;
local layoutCustom = 0x04;
local layoutFaders = 0x0D;

-- Clip states as reported by clipProperties[c][r].State.
local stateStopped = 2;
local statePlaying = 4;
local stateRecording = 7;
local stateOverdubbing = 10;

-- Palette indices.
local colOff, colDimWhite, colWhite = 0, 1, 3;
local colRed, colDimRed = 5, 7;
local colOrange = 9;
local colYellow, colDimYellow = 13, 15;
local colGreen, colDimGreen = 21, 23;
local colCyan = 37;
local colBlue = 45;

-- Mixer overlay functions on the right column (top to bottom).
local mixerFunctions = {
    { name = "volume", bright = 21, dim = 22 },
    { name = "pan",    bright = 9,  dim = 10 },
    { name = "sendA",  bright = 37, dim = 38 },
    { name = "sendB",  bright = 45, dim = 46 },
    { name = "stop",   bright = 5,  dim = 6 },
    { name = "mute",   bright = 13, dim = 14 },
    { name = "solo",   bright = 41, dim = 42 },
    { name = "arm",    bright = 57, dim = 58 },
};

local sysexHeader = string.char(0x00, 0x20, 0x29, 0x02, 0x0C);

-- MPC colours are matched to the Launchpad palette by hue: {upper hue limit, palette index}.
-- RGB distance picked purple shades for some blue MPC colours.
local hueSteps = {
    { 10, 5 }, { 25, 9 }, { 45, 96 }, { 70, 13 }, { 105, 17 }, { 135, 21 }, { 150, 29 },
    { 175, 33 }, { 212, 37 }, { 232, 41 }, { 262, 45 }, { 285, 49 }, { 320, 53 }, { 345, 57 },
    { 361, 5 },
};

------------------------------------- SHARED VARIABLES ----------------------------------------

local layout = layoutSession;
local mixerOverlay = false;
local trackFunction = nil;         -- "stop" | "mute" | "solo" | "arm" | nil
local faderKind = nil;             -- "volume" | "pan" | "send1".."send4" | "qlink" | nil
local sendASlot, sendBSlot = 1, 2;
local qlinkBank = 0;
local shiftHeld = false;
local drumOverride = nil;          -- nil = follow track type, true = drum rack, false = notes
local drumActive = false;
local sessionNotesMapped = false;
local faderMappingKind = nil;
local pendingRefreshes = 0;
local apertureDirty = false;       -- the matrix window moved; rebind on the next timer tick
local captureTapStart = nil;       -- set while Capture MIDI is held and nothing else was used
local captureTapMs = 600;
local armMulti = false;            -- false: arming a track from the Launchpad disarms the others
local pendingSelect = nil;         -- "left" | "right": select the newly revealed track

-- Performance mode (light waves). Off by default.
local perfMode = false;
local waves = {};                  -- { x, y, start, colour }
local waveHeld = {};               -- [offset] = virtual pad the script is holding down
local waveBase = {};               -- [offset] = resting palette colour
local waveBaseTime = 0;
local waveTicks, waveTickStart, waveHits = 0, 0, 0;
local waveCost = { draw = 0, base = 0 };
local idleTickMs, waveTickMs = 100, 30;
local waveStepMs = 55;             -- time for a wave to travel one pad (drum tracks)
local noteStepMs = 85;             -- same for notes mode: a bit slower
local waveBaseMs = 3000;           -- how often resting pad colours are re-read
local maxWaves = 14;

-- Performance Session: scene buttons launch scenes, the bottom pad row becomes track buttons.
local sess = {
    playing = {}, shimmerMs = 90,     -- playing clips change colour together; time per hue
    functions = { "stop", "mute", "solo", "arm" },
    names = { stop = "Clip stop", mute = "Mute", solo = "Solo", arm = "Rec arm" },
    fn = "stop",               -- what the bottom pad row and the bottom right scene button do
    waves = {},                -- { kind = "ring" | "column", x, y, start, ... }
    dirty = false, now = 0,
    stepMs = 70,               -- ring speed: time per pad
    columnMs = 55,             -- column wave speed: time per row
    maxWaves = 10,
    ticks = 0, cost = 0,
};
local rnd;                         -- defined with the other wave helpers
local sessionOverlayColour;        -- defined with the other wave helpers

local ledCache = {};               -- [key] = behaviour * 128 + colour
local drumLedCache = {};
local faderSent = {};              -- last CC value sent to / received from each fader
local nearestCache = {};
local boundTracks = {};            -- [col] = track object currently listened to
local boundQLinks = {};            -- [col] = qlink object currently listened to

----------------------------------------- FUNCTIONS -------------------------------------------

------------------------------------ GENERAL UTILITIES ----------------------------------------

local function log(message)
    print("[Launchpad X] " .. tostring(message));
end

local function sysex(...)
    launchpadX.midiOut.SendMIDISysex(sysexHeader .. string.char(...), dawPortIndex);
end

local function feedback(primary, secondary)
    pcall(mpc.ui.ShowTUIFeedback, primary, secondary or "");
end

local function nearestColour(argb)
    local rgb = (argb or 0) & 0xFFFFFF;
    if rgb == 0 then return colOff; end
    local cached = nearestCache[rgb];
    if cached then return cached; end

    local r, g, b = (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF;
    local high, low = math.max(r, g, b), math.min(r, g, b);
    local index = colWhite;
    if (high - low) / high < 0.25 then
        index = high > 0xB0 and colWhite or 2;
    else
        local hue;
        if high == r then
            hue = ((g - b) / (high - low)) % 6;
        elseif high == g then
            hue = (b - r) / (high - low) + 2;
        else
            hue = (r - g) / (high - low) + 4;
        end
        hue = hue * 60;
        for _, step in ipairs(hueSteps) do
            if hue < step[1] then
                index = step[2];
                break;
            end
        end
    end
    nearestCache[rgb] = index;
    log(string.format("colour #%06X -> %d", rgb, index));
    return index;
end

local function aperture()
    return launchpadX.clipMatrixAperture;
end

local function gridNote(col, row)
    -- MPC aperture rows are top-down; Launchpad notes rise from the bottom-left (11..88).
    return (gridSize - row) * 10 + col + 1;
end

local function cellForNote(note)
    local col = (note % 10) - 1;
    local row = gridSize - (note // 10);
    if col < 0 or col >= gridSize or row < 0 or row >= gridSize then
        return nil, nil;
    end
    return col, row;
end

local function globalTrackIndex(col)
    local ok, index = pcall(aperture().ToGlobalColumn, col);
    if ok and type(index) == "number" then return index; end
    return col;
end

local function trackForColumn(col)
    local index = globalTrackIndex(col);
    local tracks = mpc.tracks.normalTracks;
    if index >= 0 and index < tracks.Count.value then
        return tracks[index];
    end
    return nil;
end

local function trackProperty(track, kind)
    if not track then return nil; end
    local name = nil;
    if kind == "volume" then
        name = "Volume";
    elseif kind == "pan" then
        name = "Pan";
    elseif kind == "mute" then
        name = "Mute";
    elseif kind == "solo" then
        name = "Solo";
    elseif kind == "arm" then
        name = "RecArm";
    elseif kind == "colour" then
        name = "Colour";
    elseif kind and string.sub(kind, 1, 4) == "send" then
        name = "Send" .. string.sub(kind, 5);
    end
    if not name then return nil; end
    local ok, property = pcall(function() return track[name]; end);
    if ok then return property; end
    return nil;
end

local function qlinkCount()
    local ok, count = pcall(mpc.controlSurface.qlinks.GetNumQLinks);
    if ok and type(count) == "number" then return count; end
    return 16;
end

local function qlinkForColumn(col)
    local index = qlinkBank * gridSize + col;
    if index >= qlinkCount() then return nil, index; end
    local ok, qlink = pcall(function() return mpc.controlSurface.qlinks[index]; end);
    if ok then return qlink, index; end
    return nil, index;
end

---------------------------------------- LED OUTPUT -------------------------------------------

-- behaviour: chStatic, chFlash or chPulse.
local function setLed(isCC, number, colour, behaviour)
    behaviour = behaviour or chStatic;
    local key = (isCC and 1000 or 0) + number;
    local value = behaviour * 128 + colour;
    if ledCache[key] == value then return; end
    ledCache[key] = value;

    local send = isCC and launchpadX.midiOut.SendMIDICC or launchpadX.midiOut.SendMIDINoteOn;
    if behaviour == chStatic then
        send(chStatic, number, colour, dawPortIndex);
    elseif behaviour == chPulse then
        send(chStatic, number, 0, dawPortIndex);
        send(chPulse, number, colour, dawPortIndex);
    else
        -- Flashing alternates between the static colour (off) and this colour.
        send(chStatic, number, 0, dawPortIndex);
        send(chFlash, number, colour, dawPortIndex);
    end
end

local function clipLed(col, row)
    local cell = aperture().clipProperties[col][row];
    local state = cell.State.value;
    if state < stateStopped then
        return colOff, chStatic;
    elseif state == 3 or state == 5 then                 -- will play / will stop
        return colGreen, chFlash;
    elseif state == statePlaying then
        return colGreen, chPulse;
    elseif state == 6 or state == 8 or state == 9 or state == 11 then
        return colRed, chFlash;                          -- recording transitions
    elseif state == stateRecording or state == stateOverdubbing then
        return colRed, chPulse;
    end
    if cell.Selected.value then
        return colWhite, chStatic;
    end
    return nearestColour(cell.Colour.value), chStatic;
end

local function perfSessionOn()
    return perfMode and layout == layoutSession;
end

local function isTrackButtonRow(row)
    if perfSessionOn() then return row == gridSize - 1; end
    return mixerOverlay and trackFunction ~= nil and row == gridSize - 1;
end

local function columnHasActiveClip(col)
    for row = 0, gridSize - 1 do
        if aperture().clipProperties[col][row].State.value > stateStopped then
            return true;
        end
    end
    return false;
end

local function updateTrackButton(col)
    local note = gridNote(col, gridSize - 1);
    local track = trackForColumn(col);
    if not track then
        setLed(false, note, colOff);
        return;
    end
    local fn = perfSessionOn() and sess.fn or trackFunction;
    if fn == "stop" then
        if perfSessionOn() then
            setLed(false, note, columnHasActiveClip(col) and colGreen or colDimGreen);
        else
            setLed(false, note, columnHasActiveClip(col) and colRed or colDimRed);
        end
    elseif fn == "mute" then
        setLed(false, note, track.Mute.value and colDimYellow or colYellow);
    elseif fn == "solo" then
        if perfSessionOn() then
            setLed(false, note, track.Solo.value and colBlue or 46);
        else
            setLed(false, note, track.Solo.value and colCyan or 39);
        end
    elseif fn == "arm" then
        setLed(false, note, track.RecArm.value and colRed or colDimRed);
    end
end

local function updatePad(col, row)
    if layout ~= layoutSession and layout ~= layoutFaders then return; end
    local note = gridNote(col, row);
    sess.playing[note] = nil;
    local over = perfSessionOn() and sessionOverlayColour(col, row);
    if over then
        setLed(false, gridNote(col, row), over);
        return;
    end
    if isTrackButtonRow(row) then
        updateTrackButton(col);
        return;
    end
    if perfSessionOn() and aperture().clipProperties[col][row].State.value == statePlaying then
        setLed(false, note, sess.shimmerColour());
        sess.playing[note] = true;
        return;
    end
    local colour, behaviour = clipLed(col, row);
    setLed(false, gridNote(col, row), colour, behaviour);
end

local function updateSceneButton(row)
    local cc = sceneCC(row);
    if shiftHeld and (layout == layoutSession or layout == layoutFaders) then
        -- SHIFT held: the right column is transport, each button in its own colour
        -- (play, record, overdub, metronome, stop all, undo, redo, rec arm mode).
        local seq = mpc.sequencer;
        local colour, behaviour = ({ 21, 5, 9, 13, 37, 33, 45, 49 })[row + 1], chStatic;
        if row == 0 then
            if not seq.Playing.value then colour = colour + 2; end
        elseif row == 1 then
            if seq.RecordState.value ~= 0 then behaviour = chPulse; else colour = colour + 2; end
        elseif row == 2 then
            if seq.OverdubState.value ~= 0 then behaviour = chPulse; else colour = colour + 2; end
        elseif row == 3 then
            if not seq.MetronomeEnabled.value then colour = colour + 2; end
        elseif row == 7 then
            if not armMulti then colour = colour + 2; end
        end
        setLed(true, cc, colour, behaviour);
        return;
    end
    if perfSessionOn() then
        local over = sessionOverlayColour(gridSize, row);
        if over then
            setLed(true, cc, over);
            return;
        end
        if row == gridSize - 1 then
            setLed(true, cc, ({ stop = colGreen, mute = colYellow, solo = colBlue, arm = colRed })[sess.fn]);
            return;
        end
    end
    if mixerOverlay and not perfSessionOn() then
        local fn = mixerFunctions[row + 1];
        local active = (fn.name == trackFunction)
            or (fn.name == "volume" and faderKind == "volume")
            or (fn.name == "pan" and faderKind == "pan")
            or (fn.name == "sendA" and faderKind == "send" .. sendASlot)
            or (fn.name == "sendB" and faderKind == "send" .. sendBSlot);
        setLed(true, cc, active and fn.bright or fn.dim);
        return;
    end

    local playing, pending, hasClip = false, false, false;
    for col = 0, gridSize - 1 do
        local state = aperture().clipProperties[col][row].State.value;
        if state == statePlaying or state == stateRecording or state == stateOverdubbing then
            playing = true;
        elseif state > stateStopped then
            pending = true;
        elseif state == stateStopped then
            hasClip = true;
        end
    end
    -- The scene button wears the scene's own colour (dim = has clips, bright = playing).
    local sceneColour;
    do
        local ok, value = pcall(function() return aperture().sceneProperties[row].Colour.value; end);
        if ok and type(value) == "number" then sceneColour = nearestColour(value); end
        if sceneColour and sceneColour % 4 ~= 1 then sceneColour = sceneColour - (sceneColour % 4) + 1; end
    end
    if sceneColour then
        if pending then
            setLed(true, cc, sceneColour, chFlash);
        elseif playing then
            setLed(true, cc, sceneColour);
        elseif hasClip then
            setLed(true, cc, sceneColour + 2);
        else
            setLed(true, cc, colOff);
        end
        return;
    end
    if pending then
        setLed(true, cc, colGreen, chFlash);
    elseif playing then
        setLed(true, cc, colGreen);
    elseif hasClip then
        setLed(true, cc, colDimWhite);
    else
        setLed(true, cc, colOff);
    end
end

local function updateTopButtons()
    local arrow = shiftHeld and colOrange or colDimWhite;
    setLed(true, upCC, arrow);
    setLed(true, downCC, arrow);
    setLed(true, leftCC, arrow);
    setLed(true, rightCC, arrow);
    setLed(true, captureCC, shiftHeld and colRed or colDimRed);

    local playing = mpc.sequencer.Playing.value;
    local recording = mpc.sequencer.RecordState.value ~= 0 or mpc.sequencer.OverdubState.value ~= 0;
    if perfMode then
        setLed(true, logoCC, 53);
    elseif recording then
        setLed(true, logoCC, colRed, chPulse);
    elseif playing then
        setLed(true, logoCC, colGreen, chPulse);
    else
        setLed(true, logoCC, colDimWhite);
    end
end

local function updateAllSceneButtons()
    for row = 0, gridSize - 1 do updateSceneButton(row); end
end

local function updateAllPads()
    for col = 0, gridSize - 1 do
        for row = 0, gridSize - 1 do
            updatePad(col, row);
        end
    end
    updateAllSceneButtons();
end

local function refreshSurface()
    ledCache = {};
    updateAllPads();
    updateTopButtons();
end

----------------------------------------- DRUM RACK -------------------------------------------

-- The Launchpad's drum notes run bottom-left, top-left, bottom-right, top-right (16 each).
-- Banks are wanted as A bottom-left, B bottom-right, C top-left, D top-right.
local quadrantBank = { 0, 2, 1, 3 };

-- Performance mode on a melodic track: the 8x8 grid is one continuous scale layout.
-- Virtual pad n of the MPC Pad Grid is scale degree n, so a pad is x + rowStep * y (+ octave).
-- rowStep 3 = every row starts a fourth higher (C D E F G A B C / F G A B C D E F ...).
local releaseHeldPads;           -- defined further down
local noteMode = false;
local noteRowStep = 3;
local noteOctave = 0;
local noteOctaveSize = 7;
-- The MPC's Pad Grid banks overlap: bank B starts at the scale degree where bank A's 15th pad is
-- (roots seen on pads 0, 7, 14, 16, 23), so a bank advances 14 degrees, not 16.
local noteBankSteps = 14;
local noteMaxDegree = 3 * noteBankSteps + 13;
-- Force numbers its Pad Grid differently: an 8x8 grid, virtual pad x + 8 * y is degree
-- x + gridStep * y. nil = the MPC bank layout above. Found from the root colours.
local gridStep = nil;

local function noteMaxOctave()
    return math.max(0, (noteMaxDegree - 7 - noteRowStep * 7) // noteOctaveSize);
end

local function padForOffset(offset)
    if noteMode then
        local x = (offset % 4) + (offset // 32) * 4;
        local y = ((offset % 16) // 4) + ((offset // 16) % 2) * 4;
        local degree = math.min(noteMaxDegree, noteOctave * noteOctaveSize + x + noteRowStep * y);
        if gridStep then
            local row = math.min(7, degree // gridStep);
            return row * 8 + math.min(7, degree - row * gridStep);
        end
        return (degree // noteBankSteps) * 16 + degree % noteBankSteps;
    end
    return quadrantBank[offset // 16 + 1] * 16 + offset % 16;
end

local seenPadColours = {};        -- last colour read per pad, for banks that are not on screen

local function parseColour(value)
    if type(value) == "number" then return value & 0xFFFFFF; end
    if type(value) == "string" then
        local hex = string.match(value, "(%x%x%x%x%x%x)%s*$");
        if hex then return tonumber(hex, 16); end
    end
    return nil;
end

local function readColour(fn)
    local ok, value = pcall(fn);
    if ok then return parseColour(value); end
    return nil;
end

-- index 0..63 = A01..D16. pads[n] is only the bank shown on the MPC; pads.virtual[n] is not.
local function padColourValue(index)
    local colour = readColour(function() return mpc.controlSurface.pads.virtual[index].Colour.value; end);
    if colour then return colour; end
    local ok, bank = pcall(function() return mpc.controlSurface.pads.CurrentBank.value; end);
    if ok and bank == index // 16 then
        colour = readColour(function() return mpc.controlSurface.pads[index % 16].Colour.value; end);
        if colour then seenPadColours[index] = colour; end
    end
    return seenPadColours[index];
end

-- Returns the row step and scale length of an 8x8 Pad Grid whose pads of the root colour match
-- it exactly, or nothing (MPC bank layout, or colours not available).
local function detectPadGrid()
    local colours = {};
    for index = 0, 63 do
        colours[index] = readColour(function() return mpc.controlSurface.pads.virtual[index].Colour.value; end);
        if not colours[index] then return nil; end
    end
    for length = 5, 12 do
        for step = 1, 7 do
            local match = true;
            for index = 0, 63 do
                local root = (index % 8 + step * (index // 8)) % length == 0;
                if root ~= (colours[index] == colours[0]) then
                    match = false;
                    break;
                end
            end
            if match then return step, length; end
        end
    end
    return nil;
end

local function probePadColours()
    for _, index in ipairs({ 0, 1, 16, 32, 48, 63 }) do
        local ok, value = pcall(function() return mpc.controlSurface.pads.virtual[index].Colour.value; end);
        log("probe virtual pad " .. index .. " colour = " .. (ok and tostring(value) or "-"));
    end
end

local function drumBaseVelocity(offset)
    local index = padForOffset(offset);
    local colour = padColourValue(index);
    return colour and nearestColour(colour) or ((index < 16) and colDimGreen or colOff);
end

-- Drum rack position of a note offset: x 0..7 left to right, y 0..7 bottom to top.
local function offsetPosition(offset)
    return (offset % 4) + (offset // 32) * 4, ((offset % 16) // 4) + ((offset // 16) % 2) * 4;
end

local function dimColour(colour)
    return (colour % 4 == 1) and (colour + 2) or colDimWhite;
end

-- Notes mode: rings run through the rainbow instead of taking the pad colour.
-- red, orange, yellow, lime, green, teal, sky, blue, purple, pink (full-brightness palette entries)
local rainbowColours = { 5, 9, 13, 17, 21, 33, 37, 45, 49, 53 };
local rainbowSteps = { 1, 3, 7 };    -- how far the colour jumps from ring to ring (coprime with 10)
local heldEmitMs = 220;               -- a held pad keeps sending a new wave this often (notes mode)
local waveEmit = {};                  -- [offset] = time of the last wave sent from a held pad

function rnd(low, high)
    if math and math.random then return math.random(low, high); end
    return low + math.floor(launchpadX.timer.Now()) % (high - low + 1);
end

local function addWave(offset, now)
    local x, y = offsetPosition(offset);
    local colour = waveBase[offset] or colOff;
    if colour == colOff or colour == colDimGreen then colour = colWhite; end
    if #waves >= maxWaves then table.remove(waves, 1); end
    local start, step;
    if noteMode then
        start = rnd(0, #rainbowColours - 1);
        step = rainbowSteps[rnd(1, #rainbowSteps)];
    end
    waves[#waves + 1] = { x = x, y = y, start = now, colour = colour, rainbow = start, step = step,
                          stepMs = noteMode and noteStepMs or waveStepMs };
    waveEmit[offset] = now;
end

-- Returns [offset] = colour for the pads a wave is crossing right now.
local function waveOverlay(now)
    local overlay, rank = {}, {};
    for i = #waves, 1, -1 do
        if (now - waves[i].start) / waves[i].stepMs > 12 then table.remove(waves, i); end
    end
    for _, wave in ipairs(waves) do
        local radius = (now - wave.start) / wave.stepMs;
        for offset = 0, drumPadCount - 1 do
            local x, y = offsetPosition(offset);
            local dist = math.sqrt((x - wave.x) ^ 2 + (y - wave.y) ^ 2);
            local behind = radius - dist;
            local ringColour = wave.colour;
            if wave.rainbow then
                ringColour = rainbowColours[(wave.rainbow + math.floor(dist + 0.5) * wave.step) % #rainbowColours + 1];
            end
            local colour, level = nil, 0;
            if radius < 0.8 and x == wave.x and y == wave.y then
                colour, level = colWhite, 3;
            elseif behind >= -0.5 and behind < 0.6 then
                colour, level = ringColour, 2;
            elseif behind >= 0.6 and behind < 1.6 then
                colour, level = dimColour(ringColour), 1;
            end
            if colour and level >= (rank[offset] or 0) then
                overlay[offset], rank[offset] = colour, level;
            end
        end
    end
    return overlay;
end

-- Performance Session waves -------------------------------------------------------------
-- A ring spreads from a launched clip or scene; a column wave runs up from a track button.
local function addSessionWave(wave)
    sess.now = launchpadX.timer.Now();
    wave.start = sess.now;
    if #sess.waves >= sess.maxWaves then table.remove(sess.waves, 1); end
    sess.waves[#sess.waves + 1] = wave;
    sess.dirty = true;
end

local function addSessionRing(x, y)
    addSessionWave({ kind = "ring", x = x, y = y, rainbow = rnd(0, #rainbowColours - 1),
                     step = rainbowSteps[rnd(1, #rainbowSteps)] });
end

local function addSessionColumn(col, colour)
    addSessionWave({ kind = "column", x = col, colour = colour });
end

-- Playing clips: all of them walk through the colour wheel together, using every
-- full-brightness hue of the palette. (RGB SysEx only lights Programmer and Custom
-- layouts, not the DAW Session layout, so the palette is the only way here.)
function sess.shimmerColour()
    local hue = math.floor(launchpadX.timer.Now() / sess.shimmerMs) % 14;
    return 5 + 4 * hue;
end

function sess.sendShimmer()
    if next(sess.playing) == nil then return; end
    local colour = sess.shimmerColour();
    for note in pairs(sess.playing) do setLed(false, note, colour); end   -- sends only on change
end

function sessionOverlayColour(col, row)
    if #sess.waves == 0 then return nil; end
    local best, bestLevel = nil, 0;
    for _, wave in ipairs(sess.waves) do
        local elapsed = sess.now - wave.start;
        local colour, level;
        if wave.kind == "ring" then
            local radius = elapsed / sess.stepMs;
            local dist = math.sqrt((col - wave.x) ^ 2 + (row - wave.y) ^ 2);
            local behind = radius - dist;
            local ring = rainbowColours[(wave.rainbow + math.floor(dist + 0.5) * wave.step) % #rainbowColours + 1];
            if behind >= -0.5 and behind < 0.6 then
                colour, level = ring, 2;
            elseif behind >= 0.6 and behind < 1.6 then
                colour, level = dimColour(ring), 1;
            end
        elseif col == wave.x then
            local behind = elapsed / sess.columnMs - (gridSize - 1 - row);
            if behind >= -0.5 and behind < 0.6 then
                colour, level = wave.colour, 2;
            elseif behind >= 0.6 and behind < 1.8 then
                colour, level = dimColour(wave.colour), 1;
            end
        end
        if colour and level >= bestLevel then best, bestLevel = colour, level; end
    end
    return best;
end

local function updateSessionWaves()
    if #sess.waves == 0 and not sess.dirty then return; end
    local started = launchpadX.timer.Now();
    sess.now = started;
    for i = #sess.waves, 1, -1 do
        local wave = sess.waves[i];
        local limit = (wave.kind == "ring") and (14 * sess.stepMs) or (11 * sess.columnMs);
        if sess.now - wave.start > limit then table.remove(sess.waves, i); end
    end
    for col = 0, gridSize - 1 do
        for row = 0, gridSize - 1 do updatePad(col, row); end
    end
    for row = 0, gridSize - 1 do updateSceneButton(row); end
    sess.dirty = #sess.waves > 0;
    sess.ticks = sess.ticks + 1;
    sess.cost = sess.cost + (launchpadX.timer.Now() - started);
    if not sess.dirty and sess.ticks > 0 then
        log(string.format("session wave: %d ticks, redraw %.1f ms each", sess.ticks, sess.cost / sess.ticks));
        sess.ticks, sess.cost = 0, 0;
    end
end

local function cyclePerfFunction()
    for i, name in ipairs(sess.functions) do
        if name == sess.fn then
            sess.fn = sess.functions[i % #sess.functions + 1];
            break;
        end
    end
    feedback("Launchpad X", "Bottom row: " .. sess.names[sess.fn]);
    updateAllPads();
end

local function updateWaves()
    if not perfMode or not drumActive or layout ~= layoutNote then
        waves = {};
        return;
    end
    local now = launchpadX.timer.Now();
    if next(waveBase) == nil or (now - waveBaseTime >= waveBaseMs and #waves == 0) then
        waveBaseTime = now;
        for offset = 0, drumPadCount - 1 do waveBase[offset] = drumBaseVelocity(offset); end
    end
    local afterBase = launchpadX.timer.Now();
    if noteMode then
        for offset in pairs(waveHeld) do
            if now - (waveEmit[offset] or 0) >= heldEmitMs then addWave(offset, now); end
        end
    end
    local overlay = waveOverlay(now);
    for offset = 0, drumPadCount - 1 do
        local velocity = overlay[offset] or waveBase[offset];
        if drumLedCache[offset] ~= velocity then
            drumLedCache[offset] = velocity;
            launchpadX.midiOut.SendMIDINoteOn(chDrum, drumFirstNote + offset, velocity, dawPortIndex);
        end
    end

    -- Every 30 ticks: real tick length and where the time goes.
    waveCost.base = waveCost.base + (afterBase - now);
    waveCost.draw = waveCost.draw + (launchpadX.timer.Now() - afterBase);
    if waveTicks == 0 then waveTickStart = now; end
    waveTicks = waveTicks + 1;
    if waveTicks > 30 then
        log(string.format("wave: tick %.0f ms (colours %.1f, draw %.1f)",
            (now - waveTickStart) / 30, waveCost.base / waveTicks, waveCost.draw / waveTicks));
        waveTicks, waveCost = 0, { draw = 0, base = 0 };
    end
end

local function updateDrumLeds()
    if not drumActive or layout ~= layoutNote then return; end
    if perfMode and #waves > 0 then return; end
    for offset = 0, drumPadCount - 1 do
        local velocity = drumBaseVelocity(offset);
        if drumLedCache[offset] ~= velocity then
            drumLedCache[offset] = velocity;
            launchpadX.midiOut.SendMIDINoteOn(chDrum, drumFirstNote + offset, velocity, dawPortIndex);
        end
    end
end

local function isDrumTrack()
    if perfMode then return true; end
    if drumOverride ~= nil then return drumOverride; end
    local ok, trackType = pcall(function() return mpc.tracks.currentTrack.Type.value; end);
    if not ok or type(trackType) ~= "string" then return false; end
    return string.find(string.lower(trackType), "drum", 1, true) ~= nil;
end

local function applyDrumMode()
    local okType, curType = pcall(function() return mpc.tracks.currentTrack.Type.value; end);
    local melodic = not (okType and type(curType) == "string"
        and string.find(string.lower(curType), "drum", 1, true) ~= nil);
    local wantNotes = perfMode and melodic;
    if wantNotes ~= noteMode then
        noteMode = wantNotes;
        releaseHeldPads();
        waveBase, drumLedCache, waves = {}, {}, {};
        log("pad layout = " .. (noteMode and "scale grid, row step " .. noteRowStep or "drum banks"));
    end
    if noteMode then
        local step, length = detectPadGrid();
        if step ~= gridStep or (length or 7) ~= noteOctaveSize then
            releaseHeldPads();
            gridStep, noteOctaveSize = step, length or 7;
            noteMaxDegree = step and (7 + 7 * step) or (3 * noteBankSteps + 13);
            noteOctave = math.max(0, math.min(noteMaxOctave(), noteOctave));
            waveBase, drumLedCache, waves = {}, {}, {};
            log("MPC pad grid = " .. (step and ("8x8, row step " .. step .. ", scale of " .. length) or "banks"));
        end
    end
    local wantDrum = isDrumTrack();
    if wantDrum ~= drumActive then
        drumActive = wantDrum;
        drumLedCache = {};
        -- 0 = Note mode, 1 = Simple Drum Rack (shown next time / now if Note layout is active).
        sysex(0x0F, drumActive and 1 or 0);
        local okType, trackType = pcall(function() return mpc.tracks.currentTrack.Type.value; end);
        log("note layout = " .. (drumActive and "drum rack" or "notes")
            .. " (track type " .. tostring(okType and trackType or "?") .. ")");
    end
    updateDrumLeds();
end

local function mapDrumPads(add)
    for offset = 0, drumPadCount - 1 do
        local note = drumFirstNote + offset;
        local index = padForOffset(offset);
        if add then
            -- Virtual pads address banks A-D directly (pad 0 = A01 ... pad 63 = D16).
            local ok = pcall(launchpadX.mappings.pads.AddNoteToVirtualPad, chDrum, note, index);
            if not ok and index < 16 then
                pcall(launchpadX.mappings.pads.AddNoteToMpcPad, chDrum, note, index);
            end
        else
            pcall(launchpadX.mappings.pads.RemoveNoteToVirtualPad, chDrum, note);
            pcall(launchpadX.mappings.pads.RemoveNoteToMpcPad, chDrum, note);
        end
    end
end

-- Custom mode pads on MIDI channel 10, notes 36-51, act as MPC pads 1-16 (current pad bank),
-- so they also drive whatever the MPC screen assigns to the pads (e.g. Pad Grid).
local chHardwarePads = 9;

local function mapHardwarePads(add)
    for index = 0, 15 do
        local note = drumFirstNote + index;
        if add then
            pcall(launchpadX.mappings.pads.AddNoteToMpcPad, chHardwarePads, note, index);
        else
            pcall(launchpadX.mappings.pads.RemoveNoteToMpcPad, chHardwarePads, note);
        end
    end
end

------------------------------------------- FADERS --------------------------------------------

local function faderValueFor(col)
    if faderKind == "qlink" then
        local qlink = qlinkForColumn(col);
        if not qlink then return nil; end
        local ok, position = pcall(function() return qlink.Position.value; end);
        if ok and type(position) == "number" then return math.floor(position + 0.5); end
        ok, position = pcall(qlink.GetPosition);
        if ok and type(position) == "number" then return math.floor(position + 0.5); end
        return nil;
    end
    local property = trackProperty(trackForColumn(col), faderKind);
    if not property then return nil; end
    local value = property.value;
    if type(value) ~= "number" then return nil; end
    return math.max(0, math.min(127, math.floor(value * 127 + 0.5)));
end

local function sendFaderPosition(col)
    if layout ~= layoutFaders or faderKind == nil then return; end
    local value = faderValueFor(col);
    if value == nil or faderSent[col] == value then return; end
    faderSent[col] = value;
    launchpadX.midiOut.SendMIDICC(chFader, faderBaseCC + col, value, dawPortIndex);
end

local function sendAllFaderPositions()
    for col = 0, gridSize - 1 do sendFaderPosition(col); end
end

local function clearFaderMappings()
    for col = 0, gridSize - 1 do
        local cc = faderBaseCC + col;
        pcall(launchpadX.mappings.script.RemoveCCToScript, chFader, cc);
        pcall(launchpadX.mappings.controlSurface.qlinks.RemoveAbsoluteCCToQLink, chFader, cc);
    end
    faderMappingKind = nil;
end

local function clearQLinkBindings()
    for col, qlink in pairs(boundQLinks) do
        pcall(function() qlink.Position:stopListening(deviceName); end);
    end
    boundQLinks = {};
end

local function configureFaders()
    clearFaderMappings();
    clearQLinkBindings();
    faderSent = {};
    if faderKind == nil then return; end

    local bipolar = faderKind == "pan";
    local data = string.char(0x01, 0x00, 0x00);   -- fader bank set-up, vertical
    for col = 0, gridSize - 1 do
        local cc = faderBaseCC + col;
        local colour = colOff;
        if faderKind == "qlink" then
            local qlink, index = qlinkForColumn(col);
            if qlink then
                colour = ({ colBlue, colCyan, 49, 53 })[(qlinkBank % 4) + 1];
                pcall(launchpadX.mappings.controlSurface.qlinks.AddAbsoluteCCToQLink, chFader, cc, index);
                local watchedCol = col;
                local ok = pcall(function()
                    qlink.Position:listen(function() sendFaderPosition(watchedCol); end, deviceName);
                end);
                if ok then boundQLinks[col] = qlink; end
            end
        else
            local track = trackForColumn(col);
            if track and trackProperty(track, faderKind) then
                colour = nearestColour(track.Colour.value);
                launchpadX.mappings.script.AddCCToScript(chFader, cc);
            end
        end
        data = data .. string.char(col, bipolar and 1 or 0, cc, colour);
    end
    faderMappingKind = faderKind;
    launchpadX.midiOut.SendMIDISysex(sysexHeader .. data, dawPortIndex);
end

local function faderLabel()
    if faderKind == "qlink" then
        local first = qlinkBank * gridSize + 1;
        return "Q-Links " .. first .. "-" .. math.min(first + gridSize - 1, qlinkCount());
    elseif faderKind == "volume" then
        return "Volume";
    elseif faderKind == "pan" then
        return "Pan";
    elseif faderKind then
        return "Send " .. string.sub(faderKind, 5);
    end
    return "";
end

local function enterFaders(kind)
    faderKind = kind;
    configureFaders();
    layout = layoutFaders;
    sysex(0x00, layoutFaders);
    sendAllFaderPositions();
    updateAllSceneButtons();
    feedback("Launchpad X Faders", faderLabel());
end

local function handleFaderMove(col, value)
    captureTapStart = nil;
    faderSent[col] = value;
    local property = trackProperty(trackForColumn(col), faderKind);
    if property then
        pcall(function() property.value = value / 127; end);
    end
end

----------------------------------------- BINDINGS --------------------------------------------

local trackListenKinds = { "mute", "solo", "arm", "colour", "volume", "pan", "send1", "send2", "send3", "send4" };

local function clearTrackBindings()
    for col, track in pairs(boundTracks) do
        for _, kind in ipairs(trackListenKinds) do
            local property = trackProperty(track, kind);
            if property then pcall(function() property:stopListening(deviceName); end); end
        end
    end
    boundTracks = {};
end

local function refreshTrackBindings()
    clearTrackBindings();
    for col = 0, gridSize - 1 do
        local track = trackForColumn(col);
        if track then
            boundTracks[col] = track;
            local watchedCol = col;
            for _, kind in ipairs(trackListenKinds) do
                local property = trackProperty(track, kind);
                if property then
                    local watchedKind = kind;
                    pcall(function()
                        property:listen(function()
                            if watchedKind == "mute" or watchedKind == "solo" or watchedKind == "arm" then
                                if isTrackButtonRow(gridSize - 1) then updateTrackButton(watchedCol); end
                            elseif watchedKind == "colour" then
                                if layout == layoutFaders and faderKind ~= "qlink" then configureFaders(); end
                            elseif watchedKind == faderKind then
                                sendFaderPosition(watchedCol);
                            end
                        end, deviceName);
                    end);
                end
            end
        end
    end
end

local function clearClipBindings()
    for col = 0, gridSize - 1 do
        for row = 0, gridSize - 1 do
            local cell = aperture().clipProperties[col][row];
            cell.Colour:stopListening(deviceName);
            cell.State:stopListening(deviceName);
            cell.Selected:stopListening(deviceName);
        end
    end
end

local function registerClipBindings()
    clearClipBindings();
    for col = 0, gridSize - 1 do
        for row = 0, gridSize - 1 do
            local watchedCol, watchedRow = col, row;
            local cell = aperture().clipProperties[col][row];
            cell.Colour:listen(function() updatePad(watchedCol, watchedRow); end, deviceName);
            cell.Selected:listen(function() updatePad(watchedCol, watchedRow); end, deviceName);
            cell.State:listen(function()
                updatePad(watchedCol, watchedRow);
                updateSceneButton(watchedRow);
                if trackFunction == "stop" and isTrackButtonRow(gridSize - 1) then
                    updateTrackButton(watchedCol);
                end
            end, deviceName);
        end
    end
end

local function mapSessionNotes(add)
    -- Session pads share MIDI channel 1 with the Launchpad's Note mode (on the MIDI port),
    -- so they are only claimed while the Session / Fader layouts are showing.
    if add == sessionNotesMapped then return; end
    sessionNotesMapped = add;
    for col = 0, gridSize - 1 do
        for row = 0, gridSize - 1 do
            local note = gridNote(col, row);
            if add then
                launchpadX.mappings.script.AddNoteToScript(chStatic, note);
            else
                launchpadX.mappings.script.RemoveNoteToScript(chStatic, note);
            end
        end
    end
end

local buttonCCs = { upCC, downCC, leftCC, rightCC, sessionCC, noteCC, customCC, captureCC };

local function mapButtons(add)
    local function apply(cc)
        if add then
            launchpadX.mappings.script.AddCCToScript(chStatic, cc);
        else
            launchpadX.mappings.script.RemoveCCToScript(chStatic, cc);
        end
    end
    for _, cc in ipairs(buttonCCs) do apply(cc); end
    for row = 0, gridSize - 1 do apply(sceneCC(row)); end
end

--------------------------------------- LAYOUT CHANGES ----------------------------------------

local function setLayout(newLayout)
    layout = newLayout;
    if newLayout ~= layoutSession then sess.waves, sess.dirty = {}, false; end
    if layout == layoutSession or layout == layoutFaders then
        mapSessionNotes(true);
    else
        mapSessionNotes(false);
    end
    if layout == layoutNote then
        drumLedCache = {};
        applyDrumMode();
    end
    if layout == layoutSession then
        faderKind = nil;
        refreshSurface();
    elseif layout == layoutFaders then
        sendAllFaderPositions();
        updateAllSceneButtons();
        updateTopButtons();
    end
end

local function requestLayoutReadback()
    sysex(0x00);
end

------------------------------------- CONTROL HANDLERS ----------------------------------------

local function moveAperture(cc)
    local amount = shiftHeld and gridSize or 1;
    local moveName = ({ [upCC] = "MoveUp", [downCC] = "MoveDown",
        [leftCC] = "MoveLeft", [rightCC] = "MoveRight" })[cc];
    if not moveName then return; end
    -- mpc.clipMatrixAperture is the MPC's on-screen window; ours is locked to it.
    local ok, err = pcall(function() mpc.clipMatrixAperture[moveName](amount); end);
    if not ok then
        log("screen move failed: " .. tostring(err));
        pcall(aperture()[moveName], amount);
    end
    if cc == leftCC then pendingSelect = "left"; end
    if cc == rightCC then pendingSelect = "right"; end
    apertureDirty = true;
end

local function onApertureMoved()
    refreshTrackBindings();
    if layout == layoutFaders then configureFaders(); sendAllFaderPositions(); end
    refreshSurface();

    -- The MPC mixer scrolls to the selected track, so select the one just revealed.
    if pendingSelect then
        local col = pendingSelect == "left" and 0 or gridSize - 1;
        local index = math.min(globalTrackIndex(col), mpc.tracks.normalTracks.Count.value - 1);
        local ok, err = pcall(mpc.clipMatrix.SelectTrack, index);
        if not ok then log("select track failed: " .. tostring(err)); end
        pendingSelect = nil;
    end

    local a = aperture();
    local okC, firstCol = pcall(a.ToGlobalColumn, 0);
    local okR, firstRow = pcall(a.ToGlobalRow, 0);
    if okC and okR and type(firstCol) == "number" and type(firstRow) == "number" then
        feedback("Launchpad X", "Tracks " .. (firstCol + 1) .. "-" .. (firstCol + gridSize)
            .. "  Scenes " .. (firstRow + 1) .. "-" .. (firstRow + gridSize));
    end
end

local function setTrackFunction(name)
    if trackFunction == name then
        trackFunction = nil;
    else
        trackFunction = name;
    end
    ledCache = {};
    updateAllPads();
end

local function handleMixerButton(row)
    local fn = mixerFunctions[row + 1].name;
    if fn == "volume" or fn == "pan" then
        enterFaders(fn);
    elseif fn == "sendA" then
        if faderKind == "send" .. sendASlot and layout == layoutFaders then
            sendASlot = (sendASlot == 1) and 3 or 1;
        end
        enterFaders("send" .. sendASlot);
    elseif fn == "sendB" then
        if faderKind == "send" .. sendBSlot and layout == layoutFaders then
            sendBSlot = (sendBSlot == 2) and 4 or 2;
        end
        enterFaders("send" .. sendBSlot);
    else
        if layout == layoutFaders then
            trackFunction = fn;
            sysex(0x00, layoutSession);
            setLayout(layoutSession);
        else
            setTrackFunction(fn);
        end
        feedback("Launchpad X", trackFunction and ("Track buttons: " .. trackFunction) or "Track buttons off");
    end
end

-- Overdub on MIDI-type tracks (keeps what is there), Record on Audio tracks; a second tap stops.
local function smartRecord()
    local sequencer = mpc.sequencer;
    if sequencer.RecordState.value ~= 0 or sequencer.OverdubState.value ~= 0 then
        local ok, err = pcall(sequencer.RecordOff);
        if not ok then log("record off failed: " .. tostring(err)); end
        return;
    end
    local ok, trackType = pcall(function() return mpc.tracks.currentTrack.Type.value; end);
    local isAudio = ok and type(trackType) == "string" and string.lower(trackType) == "audio";
    log("tap record: track type " .. tostring(trackType));
    if isAudio then
        sequencer.Record();
        feedback("Launchpad X", "Record (audio)");
    else
        sequencer.Overdub();
        feedback("Launchpad X", "Overdub");
    end
end

local function handleShiftSceneButton(row)
    if row == 0 then
        mpc.sequencer.TogglePlayStart();
    elseif row == 1 then
        mpc.sequencer.Record();
    elseif row == 2 then
        mpc.sequencer.Overdub();
    elseif row == 3 then
        mpc.sequencer.MetronomeEnabled.value = not mpc.sequencer.MetronomeEnabled.value;
        feedback("Metronome", mpc.sequencer.MetronomeEnabled.value and "On" or "Off");
    elseif row == 4 then
        pcall(mpc.clipMatrix.StopAllClips);
    elseif row == 5 then
        mpc.commandManager.Undo();
    elseif row == 6 then
        mpc.commandManager.Redo();
    elseif row == 7 then
        armMulti = not armMulti;
        feedback("Launchpad X Rec Arm", armMulti and "Multi" or "Single");
    end
end

local function handleTrackButton(col)
    local track = trackForColumn(col);
    if shiftHeld then
        pcall(aperture().SelectTrack, col);
        return;
    end
    local fn = perfSessionOn() and sess.fn or trackFunction;
    if fn == "stop" then
        pcall(aperture().StopClipsOnTrack, col);
    elseif track and fn == "mute" then
        track.Mute.value = not track.Mute.value;
    elseif track and fn == "solo" then
        track.Solo.value = not track.Solo.value;
    elseif track and fn == "arm" then
        local arm = not track.RecArm.value;
        if arm and not armMulti then
            local index = globalTrackIndex(col);
            local tracks = mpc.tracks.normalTracks;
            for i = 0, tracks.Count.value - 1 do
                if i ~= index and tracks[i].RecArm.value then
                    tracks[i].RecArm.value = false;
                end
            end
        end
        track.RecArm.value = arm;
        pcall(aperture().SelectTrack, col);
    end
    if perfSessionOn() then
        addSessionColumn(col, ({ stop = colGreen, mute = colYellow, solo = colBlue, arm = colRed })[sess.fn]);
    end
    updateTrackButton(col);
end

local function handleGridPad(note)
    local col, row = cellForNote(note);
    if col == nil then return; end
    captureTapStart = nil;
    if isTrackButtonRow(row) then
        handleTrackButton(col);
    elseif shiftHeld then
        pcall(aperture().SelectClip, col, row);
    else
        aperture().TriggerClip(col, row);
        if perfSessionOn() then addSessionRing(col, row); end
    end
end

local function handleSessionButton()
    local previous = layout;
    if shiftHeld then
        -- SHIFT + Session: Q-Link faders, repeated presses step through Q-Link banks.
        if faderKind == "qlink" and previous == layoutFaders then
            qlinkBank = qlinkBank + 1;
            if qlinkBank * gridSize >= qlinkCount() then qlinkBank = 0; end
        end
        enterFaders("qlink");
        return;
    end
    if previous == layoutSession and not perfMode then
        mixerOverlay = not mixerOverlay;
        if not mixerOverlay then trackFunction = nil; end
        feedback("Launchpad X", mixerOverlay and "Mixer" or "Session");
    end
    setLayout(layoutSession);
end

local function handleNoteButton()
    if shiftHeld then
        -- SHIFT + Note: auto -> drum rack -> notes -> auto.
        if drumOverride == nil then
            drumOverride = true;
        elseif drumOverride == true then
            drumOverride = false;
        else
            drumOverride = nil;
        end
        feedback("Launchpad X Note",
            drumOverride == nil and "Auto (follows track)" or (drumOverride and "Drum rack" or "Notes"));
    end
    setLayout(layoutNote);
    applyDrumMode();
end

function releaseHeldPads()
    for offset, pad in pairs(waveHeld) do
        pcall(function() mpc.controlSurface.pads.ReleaseVirtual(pad); end);
    end
    waveHeld = {};
end

local function routeDrumNotes(toScript)
    if toScript then mapDrumPads(false); end
    for offset = 0, drumPadCount - 1 do
        local note = drumFirstNote + offset;
        if toScript then
            launchpadX.mappings.script.AddNoteToScript(chDrum, note);
        else
            pcall(launchpadX.mappings.script.RemoveNoteToScript, chDrum, note);
        end
    end
    if not toScript then mapDrumPads(true); end
end

local function handleWaveNote(note, velocity)
    local offset = note - drumFirstNote;
    if offset < 0 or offset >= drumPadCount then return; end
    local pad = padForOffset(offset) + 1;      -- virtual pads are numbered 1..64
    if velocity > 0 then
        local started = launchpadX.timer.Now();
        local ok, err = pcall(function() mpc.controlSurface.pads.PressVirtual(pad, velocity / 127); end);
        if not ok then
            log("wave: PressVirtual failed, pads go straight to MPC again: " .. tostring(err));
            routeDrumNotes(false);
            return;
        end
        waveHeld[offset] = pad;
        addWave(offset, started);
        waveHits = waveHits + 1;
        if waveHits <= 3 then
            log("wave: pad " .. pad .. " played, velocity " .. velocity .. ", call "
                .. (launchpadX.timer.Now() - started) .. " ms");
        end
        updateWaves();
    elseif waveHeld[offset] then
        pcall(function() mpc.controlSurface.pads.ReleaseVirtual(waveHeld[offset]); end);
        waveHeld[offset] = nil;
        waveEmit[offset] = nil;
    end
end

local function setPerfMode(on)
    releaseHeldPads();
    pcall(function() math.randomseed(math.floor(launchpadX.timer.Now())); end);
    routeDrumNotes(on);
    perfMode = on;
    sess.waves, sess.dirty = {}, false;
    if on then mixerOverlay, trackFunction = false, nil; end
    waves, waveBase, waveBaseTime = {}, {}, 0;
    waveTicks, waveHits = 0, 0;
    waveCost = { draw = 0, base = 0 };
    launchpadX.timer.Start(on and waveTickMs or idleTickMs);
    updateTopButtons();             -- the logo turns pink while the mode is on
    feedback("Launchpad X", on and "Performance: light waves" or "Performance off");
    log("performance mode " .. (on and "on" or "off"));
    setLayout(layoutNote);
    sysex(0x00, layoutNote);        -- the Custom press switched the Launchpad away
    applyDrumMode();
    requestLayoutReadback();
end

local function handleButtonCC(cc, value)
    if cc == captureCC then
        shiftHeld = value > 0;
        if shiftHeld then
            captureTapStart = launchpadX.timer.Now();
        else
            if captureTapStart and launchpadX.timer.Now() - captureTapStart <= captureTapMs then
                smartRecord();
            end
            captureTapStart = nil;
        end
        launchpadX.mappings.controlSurface.qlinks.SetQLinkFineAdjust(shiftHeld);
        updateTopButtons();
        if layout == layoutSession or layout == layoutFaders then updateAllSceneButtons(); end
        return;
    end
    if value == 0 then return; end
    captureTapStart = nil;          -- Capture was used as SHIFT, not tapped

    if cc == upCC or cc == downCC or cc == leftCC or cc == rightCC then
        if layout == layoutSession or layout == layoutFaders then
            moveAperture(cc);
        elseif perfMode and noteMode and layout == layoutNote then
            -- up/down = octave, left/right = how far each row starts above the one below it
            if cc == upCC then noteOctave = noteOctave + 1;
            elseif cc == downCC then noteOctave = noteOctave - 1;
            elseif cc == rightCC then noteRowStep = noteRowStep + 1;
            else noteRowStep = noteRowStep - 1; end
            noteRowStep = math.max(1, math.min(7, noteRowStep));
            noteOctave = math.max(0, math.min(noteMaxOctave(), noteOctave));
            releaseHeldPads();
            waveBase, drumLedCache, waves = {}, {}, {};
            log("pad layout: octave " .. noteOctave .. ", row step " .. noteRowStep);
            feedback("Launchpad X", "Octave " .. noteOctave .. ", row step " .. noteRowStep);
        end
    elseif cc == sessionCC then
        handleSessionButton();
    elseif cc == noteCC then
        handleNoteButton();
    elseif cc == customCC and shiftHeld then
        setPerfMode(not perfMode);
    elseif cc == customCC then
        setLayout(layoutCustom);
        requestLayoutReadback();
    else
        for row = 0, gridSize - 1 do
            if cc == sceneCC(row) then
                if shiftHeld then
                    handleShiftSceneButton(row);
                    updateAllSceneButtons();
                elseif perfSessionOn() and row == gridSize - 1 then
                    cyclePerfFunction();
                elseif mixerOverlay then
                    handleMixerButton(row);
                else
                    pcall(aperture().TriggerRow, row);
                    if perfSessionOn() then addSessionRing(gridSize, row); end
                end
                return;
            end
        end
    end
end

----------------------------------------- SET-UP ----------------------------------------------

local function resetState()
    layout = layoutSession;
    mixerOverlay = false;
    trackFunction = nil;
    faderKind = nil;
    sendASlot, sendBSlot = 1, 2;
    qlinkBank = 0;
    shiftHeld = false;
    drumOverride = nil;
    drumActive = false;
    sessionNotesMapped = false;
    faderMappingKind = nil;
    pendingRefreshes = 0;
    apertureDirty, pendingSelect = false, nil;
    captureTapStart, armMulti = nil, false;
    perfMode, waves, waveHeld, waveBase = false, {}, {}, {};
    sess.waves, sess.dirty, sess.fn = {}, false, "stop";
    waveBaseTime, waveTicks, waveHits = 0, 0, 0;
    ledCache, drumLedCache, faderSent, nearestCache = {}, {}, {}, {};
    boundTracks, boundQLinks = {}, {};
end

local function onCurrentTrackChanged()
    if layout == layoutNote then
        applyDrumMode();
    end
end

local function onTrackCountChanged()
    refreshTrackBindings();
    if layout == layoutFaders then configureFaders(); sendAllFaderPositions(); end
    refreshSurface();
end

--------------------------- REQUIRED FUNCTIONS -------------------------
---------------------------- Called from C++ ---------------------------

function launchpadX.HandleMIDINoteOn(channel, note, velocity)
    if channel == chDrum and perfMode then
        handleWaveNote(note, velocity);
        return;
    end
    if velocity == 0 then return; end
    if channel == chStatic then
        handleGridPad(note);
    end
end

function launchpadX.HandleMIDINoteOff(channel, note, velocity)
    if channel == chDrum and perfMode then handleWaveNote(note, 0); end
end

function launchpadX.HandleMIDICC(channel, cc, value)
    if channel == chStatic then
        handleButtonCC(cc, value);
    elseif channel == chFader then
        local col = cc - faderBaseCC;
        if col >= 0 and col < gridSize and faderKind ~= nil and faderKind ~= "qlink" then
            handleFaderMove(col, value);
        end
    end
end

function launchpadX.HandleMIDISysex(sysexChars)
    -- Layout readback: 00 20 29 02 0C 00 <layout>
    if string.sub(sysexChars, 1, #sysexHeader) == sysexHeader then
        local command = string.byte(sysexChars, #sysexHeader + 1);
        local data = string.byte(sysexChars, #sysexHeader + 2);
        if command == 0x00 and data ~= nil then
            if data == layoutSession or data == layoutNote or data == layoutFaders then
                if data ~= layout then setLayout(data); end
            elseif data >= 0x04 and data <= 0x07 then
                if layout ~= layoutCustom then setLayout(layoutCustom); end
            end
        end
    end
end

function launchpadX.HandleTimer()
    if apertureDirty then
        apertureDirty = false;
        onApertureMoved();
    end
    if pendingRefreshes > 0 then
        pendingRefreshes = pendingRefreshes - 1;
        if layout == layoutSession then refreshSurface(); end
        if pendingRefreshes == 0 then
            requestLayoutReadback();
            probePadColours();
        end
    end
    if layout == layoutNote and drumActive and perfMode then
        updateWaves();
    elseif layout == layoutNote and drumActive then
        updateDrumLeds();
    elseif perfSessionOn() then
        updateSessionWaves();
        sess.sendShimmer();
    elseif layout == layoutFaders then
        if faderKind == "qlink" and next(boundQLinks) == nil then
            sendAllFaderPositions();   -- Position not listenable on this build: poll instead.
        end
        updateTopButtons();
    end
end

function launchpadX.OnLoad()
    resetState();
    log("OnLoad");

    launchpadX.mappings.script.SetHandleSysex(true);

    sysex(0x10, 0x01);              -- DAW mode on
    sysex(0x12, 0x01, 0x01, 0x01);  -- clear Session, Drum Rack and CC states
    sysex(0x0F, 0x00);              -- Note layout starts as notes
    sysex(0x00, layoutSession);     -- show Session

    local a = aperture();
    a.SetColumns(gridSize);
    a.SetRows(gridSize);
    a.SetFollowsTUI(true);
    a.SetFollowsTUIActiveMatrix(false);
    a.ActiveMatrix.value = "Normal";
    a.SetLabel("Launchpad X");
    pcall(a.Show);

    mapButtons(true);
    mapSessionNotes(true);
    mapDrumPads(true);
    mapHardwarePads(true);
    registerClipBindings();
    refreshTrackBindings();

    local function transportChanged()
        updateTopButtons();
        if shiftHeld and (layout == layoutSession or layout == layoutFaders) then updateAllSceneButtons(); end
    end
    mpc.sequencer.Playing:listen(transportChanged, deviceName);
    mpc.sequencer.RecordState:listen(transportChanged, deviceName);
    mpc.sequencer.OverdubState:listen(transportChanged, deviceName);
    mpc.tracks.currentTrack.Type:listen(function() onCurrentTrackChanged(); end, deviceName);
    mpc.tracks.currentTrack.Index:listen(function() onCurrentTrackChanged(); end, deviceName);
    mpc.tracks.normalTracks.Count:listen(function() onTrackCountChanged(); end, deviceName);

    pcall(function() a.OriginX:listen(function() apertureDirty = true; end, deviceName); end);
    pcall(function() a.OriginY:listen(function() apertureDirty = true; end, deviceName); end);

    refreshSurface();

    -- Aperture properties arrive asynchronously after load: refresh a few times.
    pendingRefreshes = 5;
    launchpadX.timer.Start(idleTickMs);
    log("ready (DAW mode, Session layout)");
end

function launchpadX.OnUnload()
    launchpadX.timer.Stop();

    clearClipBindings();
    clearTrackBindings();
    clearQLinkBindings();
    clearFaderMappings();
    releaseHeldPads();
    if perfMode then routeDrumNotes(false); end
    mapDrumPads(false);
    mapHardwarePads(false);
    mapSessionNotes(false);
    mapButtons(false);
    pcall(launchpadX.mappings.controlSurface.qlinks.SetQLinkFineAdjust, false);

    mpc.sequencer.Playing:stopListening(deviceName);
    mpc.sequencer.RecordState:stopListening(deviceName);
    mpc.sequencer.OverdubState:stopListening(deviceName);
    mpc.tracks.currentTrack.Type:stopListening(deviceName);
    mpc.tracks.currentTrack.Index:stopListening(deviceName);
    mpc.tracks.normalTracks.Count:stopListening(deviceName);

    pcall(function() aperture().OriginX:stopListening(deviceName); end);
    pcall(function() aperture().OriginY:stopListening(deviceName); end);
    pcall(aperture().Hide);

    sysex(0x12, 0x01, 0x01, 0x01);  -- clear DAW state
    sysex(0x10, 0x00);              -- back to Standalone mode
    sysex(0x00, layoutNote);

    launchpadX.mappings.script.SetHandleSysex(false);
    log("OnUnload");
end
