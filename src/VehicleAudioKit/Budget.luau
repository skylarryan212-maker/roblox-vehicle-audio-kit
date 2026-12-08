--!strict
export type Candidate = {id: string, distance: number, focus: boolean?}
export type Voice = {id: string, gain: number}
type Slot = {id: string, gain: number}
local Budget = {}
Budget.__index = Budget
function Budget.new(limit: number, range: number, hysteresis: number, fadeSeconds: number)
	assert(limit >= 1 and limit % 1 == 0 and range > 0 and hysteresis >= 0 and fadeSeconds > 0)
	return setmetatable({
		limit = limit, range = range, hysteresis = hysteresis, fadeSeconds = fadeSeconds,
		slots = {} :: {Slot},
	}, Budget)
end
function Budget:step(candidates: {Candidate}, dt: number): {Voice}
	local existing: {[string]: boolean} = {}
	for _, slot in self.slots do existing[slot.id] = true end
	local ranked = {}
	local valid: {[string]: boolean} = {}
	local present: {[string]: boolean} = {}
	for _, c in candidates do
		present[c.id] = true
		if not valid[c.id] and c.distance >= 0 and (c.focus or c.distance <= self.range) then
			valid[c.id] = true
			table.insert(ranked, {id = c.id, focus = c.focus == true,
				score = c.distance - (if existing[c.id] then self.hysteresis else 0)})
		end
	end
	table.sort(ranked, function(a, b)
		if a.focus ~= b.focus then return a.focus end
		if a.score == b.score then return a.id < b.id end
		return a.score < b.score
	end)
	local wanted: {[string]: boolean} = {}
	for i = 1, math.min(self.limit, #ranked) do wanted[ranked[i].id] = true end
	local blend = math.clamp(dt / self.fadeSeconds, 0, 1)
	local kept: {Slot} = {}
	local owned: {[string]: boolean} = {}
	for _, slot in self.slots do
		-- A vanished source cannot fade. A still-present source outside range can.
		slot.gain = math.clamp(slot.gain + (if wanted[slot.id] then blend else -blend), 0, 1)
		if present[slot.id] and (slot.gain > 0 or wanted[slot.id]) then
			owned[slot.id] = true
			table.insert(kept, slot)
		end
	end
	for i = 1, math.min(#ranked, self.limit) do
		local id = ranked[i].id
		if #kept < self.limit and not owned[id] then
			-- Initial gain is zero: no incoming voice jumps to full volume on a long frame.
			table.insert(kept, {id = id, gain = 0})
		end
	end
	self.slots = kept
	local out: {Voice} = {}
	for _, slot in kept do table.insert(out, {id = slot.id, gain = slot.gain}) end
	return out
end
return Budget
