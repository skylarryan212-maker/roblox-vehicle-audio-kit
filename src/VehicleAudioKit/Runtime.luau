--!strict
-- Client-only. Feed existing, game-owned telemetry into one mixer.
local Budget = require(script.Parent.Budget)
local Mix = require(script.Parent.Mix)
local SoundService = game:GetService("SoundService")
type VoiceBank = {[string]: Sound}
export type Profile = {
	trackside: {Mix.Anchor}, cockpit: {Mix.Anchor}?,
	events: {[string]: string}?, volume: number?,
}
export type Telemetry = {rpm: number, load: number, running: boolean}
type Car = {
	emitter: BasePart | Attachment, profile: Profile, state: Telemetry,
	rpm: number?, load: number?, cockpitMix: number,
	spatial: VoiceBank, interior: VoiceBank,
}
local Kit = {}
Kit.__index = Kit
local function clear(bank: VoiceBank)
	for asset, sound in bank do sound:Destroy(); bank[asset] = nil end
end
local function write(bank: VoiceBank, layers: {Mix.Layer}, parent: Instance, spatial: boolean, distance: number)
	local wanted: {[string]: Mix.Layer} = {}
	for _, layer in layers do
		-- Stable slots are keyed by occurrence, not changing pitch.
		local n = 1
		local key = layer.asset .. ":" .. n
		while wanted[key] do n += 1; key = layer.asset .. ":" .. n end
		if layer.gain > 0.0001 then wanted[key] = layer end
	end
	for key, sound in bank do
		if not wanted[key] then sound:Destroy(); bank[key] = nil end
	end
	for key, layer in wanted do
		local sound = bank[key]
		if not sound then
			sound = Instance.new("Sound")
			sound.Name = "VehicleAudioKitLoop"
			sound.SoundId = layer.asset
			sound.Looped = true
			if spatial then
				sound.RollOffMinDistance = math.min(12, distance / 4)
				sound.RollOffMaxDistance = distance
			end
			sound.Volume = layer.gain
			sound.PlaybackSpeed = layer.speed
			sound.Parent = parent
			bank[key] = sound
			sound:Play()
		else
			sound.Volume = layer.gain
			sound.PlaybackSpeed = layer.speed
		end
	end
end
function Kit.new(options: {limit: number?, distance: number?, hysteresis: number?, fade: number?}?)
	local o = options or {}
	local distance = o.distance or 300
	return setmetatable({
		cars = {} :: {[string]: Car}, active = {} :: {[string]: boolean},
		budget = Budget.new(o.limit or 8, distance, o.hysteresis or 8, o.fade or 0.12),
		distance = distance, shots = {} :: {[string]: Sound}, focused = nil :: string?, cockpit = false,
	}, Kit)
end
function Kit:attach(id: string, emitter: BasePart | Attachment, profile: Profile)
	Mix.validate(profile.trackside)
	if profile.cockpit then Mix.validate(profile.cockpit) end
	self:detach(id)
	self.cars[id] = {emitter=emitter, profile=profile, state={rpm=0, load=0, running=false},
		cockpitMix=0, spatial={}, interior={}}
end
local function finite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end
function Kit:setTelemetry(id: string, state: Telemetry)
	local c = self.cars[id]
	if c and finite(state.rpm) and finite(state.load) then
		c.state = {rpm=math.max(0,state.rpm), load=math.clamp(state.load,0,1), running=state.running}
	end
end
function Kit:detach(id: string)
	local c = self.cars[id]
	if c then clear(c.spatial); clear(c.interior); self.cars[id] = nil end
	local sound = self.shots[id]
	if sound then sound:Destroy(); self.shots[id] = nil end
	self.active[id] = nil
end
function Kit:event(id: string, name: string): boolean
	local c = self.cars[id]
	if not c or not self.active[id] or not c.emitter.Parent then return false end
	local asset = c.profile.events and c.profile.events[name]
	if not asset or asset == "" then return false end
	local previous = self.shots[id]
	if previous then previous:Destroy() end
	local sound = Instance.new("Sound")
	sound.SoundId = asset
	sound.Volume = math.clamp(c.profile.volume or 0.7, 0, 1)
	sound.RollOffMaxDistance = self.distance
	sound.RollOffMinDistance = math.min(12, self.distance / 4)
	sound.Parent = if id == self.focused and self.cockpit and c.profile.cockpit then SoundService else c.emitter
	self.shots[id] = sound
	sound.Ended:Once(function()
		if self.shots[id] == sound then self.shots[id] = nil end
		sound:Destroy()
	end)
	task.delay(15, function()
		if self.shots[id] == sound then self.shots[id] = nil; sound:Destroy() end
	end)
	sound:Play()
	return true
end
function Kit:step(listener: Vector3, focused: string?, cockpit: boolean, dt: number)
	self.focused, self.cockpit = focused, cockpit
	local candidates: {Budget.Candidate} = {}
	for id, c in self.cars do
		if c.emitter:IsDescendantOf(workspace) and (c.state.running or id == focused) then
			local pos = if c.emitter:IsA("Attachment") then c.emitter.WorldPosition else c.emitter.Position
			table.insert(candidates, {id=id,distance=(pos-listener).Magnitude,focus=id==focused})
		end
	end
	local previous = self.active
	self.active = {}
	local alpha = 1 - math.exp(-math.clamp(dt, 0, 0.25) / 0.045)
	-- Release outgoing players before creating replacements, even on the handoff frame.
	local voices = self.budget:step(candidates, math.clamp(dt, 0, 0.25))
	for _, v in voices do self.active[v.id] = true end
	for id in previous do
		if not self.active[id] then
			local c = self.cars[id]
			if c then clear(c.spatial); clear(c.interior); c.rpm = nil; c.load = nil; c.cockpitMix = 0 end
			local s = self.shots[id]
			if s then s:Destroy(); self.shots[id] = nil end
		end
	end
	for _, v in voices do
		local c = self.cars[v.id]
		local oldRpm, oldLoad = c.rpm or c.state.rpm, c.load or c.state.load
		local rpm, load = oldRpm+(c.state.rpm-oldRpm)*alpha, oldLoad+(c.state.load-oldLoad)*alpha
		c.rpm, c.load = rpm, load
		local target = if cockpit and v.id == focused and c.profile.cockpit then 1 else 0
		local delta = math.clamp(dt / 0.12, 0, 1)
		c.cockpitMix = math.clamp(c.cockpitMix + (if target == 1 then delta else -delta), 0, 1)
		local gain = (if c.state.running then 1 else 0) * v.gain * math.clamp(c.profile.volume or 0.7, 0, 1)
		local outer = gain*(1-c.cockpitMix)
		local inner = gain*c.cockpitMix
		if outer > 0 then write(c.spatial, Mix.plan(c.profile.trackside, rpm, load, outer), c.emitter, true, self.distance) else clear(c.spatial) end
		if c.profile.cockpit and inner > 0 then write(c.interior, Mix.plan(c.profile.cockpit, rpm, load, inner), SoundService, false, self.distance) else clear(c.interior) end
	end
end
function Kit:destroy()
	for id in self.cars do self:detach(id) end
end
return Kit
