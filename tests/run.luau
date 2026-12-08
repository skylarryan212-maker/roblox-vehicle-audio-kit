--!strict
local Budget = require("../src/VehicleAudioKit/Budget")
local Mix = require("../src/VehicleAudioKit/Mix")
local checks = 0
local function check(ok: boolean)
	checks += 1
	assert(ok, "failed assertion " .. checks)
end
local b = Budget.new(2, 100, 8, 0.1)
local initial = {{id="a",distance=10},{id="b",distance=20},{id="c",distance=30}}
local out = b:step(initial, 0.1)
check(#out == 2 and out[1].id == "a" and out[2].id == "b" and out[1].gain == 0)
out = b:step(initial, 0.1)
check(out[1].gain == 1 and out[2].gain == 1)
out = b:step({{id="a",distance=10},{id="b",distance=20},{id="c",distance=18}}, 0.1)
check(out[2].id == "b" and out[2].gain == 1)
local focus = {{id="a",distance=10},{id="b",distance=20},{id="c",distance=200,focus=true}}
out = b:step(focus, 0.05)
check(#out == 2 and out[2].id == "b" and out[2].gain == 0.5)
out = b:step(focus, 0.05)
check(#out == 2 and out[2].id == "c" and out[2].gain == 0)
out = b:step(focus, 0.05)
check(out[2].gain == 0.5)
out = b:step({}, 0)
check(#out == 0)

local bank = {{rpm=1000,power="p1",coast="c1"},{rpm=3000,power="p2",coast="c2"}}
Mix.validate(bank)
check(not pcall(Mix.validate, {{rpm=1000,power="a"},{rpm=1000,power="b"}}))
local layers = Mix.plan(bank, 2000, 0.25, 0.8)
check(#layers == 4)
local sum = 0
for _, layer in layers do sum += layer.gain end
check(math.abs(sum-0.8) < 1e-9)
check(layers[1].asset == "p1" and layers[2].asset == "c1" and layers[4].asset == "c2")
check(math.abs(layers[4].gain-0.3) < 1e-9 and layers[1].speed == 2)
check(Mix.plan(bank, 9000, 1, 1)[1].asset == "p2")
check(Mix.plan(bank, 0, 0, 1)[1].asset == "c1")

local transitions = 0
local old: {[string]: boolean} = {}
local race = Budget.new(6, 350, 12, 0.12)
for frame=1, 2400 do
	local t = frame / 60
	local entries: {Budget.Candidate} = {}
	local focused = if frame < 1200 then "23" else "24"
	for i=1, 24 do
		if frame < 2200 or i > 4 then
			table.insert(entries, {id=tostring(i), distance=math.abs((i*11-t*17)%420-210), focus=tostring(i)==focused})
		end
	end
	local voices = race:step(entries, 1/60)
	check(#voices <= 6)
	local seen: {[string]: boolean} = {}
	for _, voice in voices do
		check(not seen[voice.id] and voice.gain >= 0 and voice.gain <= 1)
		if not old[voice.id] then transitions += 1; check(voice.gain == 0) end
		seen[voice.id] = true
	end
	if frame > 20 and (frame < 1200 or frame > 1220) then check(seen[focused]) end
	old = seen
end
print(string.format("%d assertions; 24 cars, 2400 frames, max 6 simultaneous allocations, %d voice admissions",checks,transitions))
