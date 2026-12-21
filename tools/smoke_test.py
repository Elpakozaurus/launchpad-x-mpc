#!/usr/bin/env python3
"""Offline check of launchpadX.lua with a mocked MPC API: compile, button walk-through, playing clips.

Needs lupa (pip install lupa). Catches syntax and nil errors only, not real device behaviour.
"""
import pathlib
from lupa import LuaRuntime
lua = LuaRuntime(unpack_returned_tuples=True)
src = (pathlib.Path(__file__).resolve().parent.parent / "Launchpad X" / "launchpadX.lua").read_text("utf-8")
lua.execute(r'''
sent = {}
logs = {}
clock = 0
local proxyMT
local function proxy(path)
  return setmetatable({__path = path}, proxyMT)
end
proxyMT = {
  __index = function(t, k)
    if k == "value" then if PLAY and (rawget(t,"__path") or ""):match("State$") then return 4 end return 2 end
    if k == "Count" then return proxy("count") end
    return proxy((rawget(t,"__path") or "") .. "." .. tostring(k))
  end,
  __call = function(t, ...) return proxy("call") end,
  __lt = function(a,b) return false end, __le = function(a,b) return true end,
  __newindex = function() end,
}
mpc = proxy("mpc")
launchpadX = { mappings = proxy("map"), timer = { Now = function() return clock end, Start = function() end },
  midiOut = { SendMIDINoteOn = function(ch,n,v,p) sent[#sent+1] = {"note",ch,n,v} end,
              SendMIDICC = function(ch,n,v,p) sent[#sent+1] = {"cc",ch,n,v} end,
              SendMIDISysex = function() end } }
launchpadX.clipMatrixAperture = proxy('ap')
''')
r=lua.eval('function(s) local f,e=load(s,"=lx") if not f then return e end local ok,err=pcall(f) return ok and "loaded" or tostring(err) end')(src)
print(r)
lua.execute(r'''
function step(name, fn, ...)
  local ok, err = pcall(fn, ...)
  print(name, ok and "ok" or ("ERR " .. tostring(err)))
end
''')
lua.execute(r'''
local lp = launchpadX
step("OnLoad", lp.OnLoad)
step("shift down", lp.HandleMIDICC, 0, 98, 127)
step("custom (perf on)", lp.HandleMIDICC, 0, 97, 127)
step("shift up", lp.HandleMIDICC, 0, 98, 0)
step("session button", lp.HandleMIDICC, 0, 95, 127)
for i=1,3 do clock = clock + 33; step("timer", lp.HandleTimer) end
step("clip press (note 11)", lp.HandleMIDINoteOn, 0, 11, 100)
local n0 = #sent
for i=1,20 do clock = clock + 33; step("timer"..i, lp.HandleTimer) end
print("LED messages during clip wave:", #sent - n0)
step("scene 3 button", lp.HandleMIDICC, 0, 69, 127)
for i=1,25 do clock = clock + 33; lp.HandleTimer() end
step("bottom-row pad press (note 81)", lp.HandleMIDINoteOn, 0, 81, 100)
for i=1,25 do clock = clock + 33; lp.HandleTimer() end
step("cycle fn (scene 8 button cc 19)", lp.HandleMIDICC, 0, 19, 127)
step("session button again", lp.HandleMIDICC, 0, 95, 127)
step("note button", lp.HandleMIDICC, 0, 96, 127)
step("session button", lp.HandleMIDICC, 0, 95, 127)
step("shift down", lp.HandleMIDICC, 0, 98, 127)
step("custom (perf off)", lp.HandleMIDICC, 0, 97, 127)
step("shift up", lp.HandleMIDICC, 0, 98, 0)
step("session button", lp.HandleMIDICC, 0, 95, 127)
step("session button (mixer)", lp.HandleMIDICC, 0, 95, 127)
''')

lua.execute(r'''
local lp = launchpadX
PLAY = true
step("perf on + session", function() lp.HandleMIDICC(0,98,127); lp.HandleMIDICC(0,97,127); lp.HandleMIDICC(0,98,0); lp.HandleMIDICC(0,95,127) end)
for i=1,40 do clock = clock + 33; lp.HandleTimer() end
local n = #sent
for i=1,30 do clock = clock + 33; lp.HandleTimer() end
print("LED messages in 30 ticks with playing clips:", #sent - n)
''')
