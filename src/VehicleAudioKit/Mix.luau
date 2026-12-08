--!strict
export type Anchor = {rpm: number, power: string, coast: string?}
export type Layer = {asset: string, gain: number, speed: number}
local Mix = {}
function Mix.validate(bank: {Anchor})
	assert(#bank > 0, "at least one RPM anchor is required")
	local previous = 0
	for _, a in bank do
		assert(a.rpm > previous and a.rpm < math.huge, "anchors must be finite, positive, and sorted by RPM")
		assert(type(a.power) == "string" and a.power ~= "", "power audio asset ID must be a nonempty string")
		assert(a.coast == nil or (type(a.coast) == "string" and a.coast ~= ""), "coast audio asset ID must be a nonempty string when set")
		previous = a.rpm
	end
end
function Mix.plan(bank: {Anchor}, rpm: number, load: number, gain: number): {Layer}
	rpm = math.max(0, rpm)
	load = math.clamp(load, 0, 1)
	local low, high = bank[1], bank[1]
	for _, a in bank do
		high = a
		if rpm <= a.rpm then break end
		low = a
	end
	local t = if low == high then 0 else math.clamp((rpm-low.rpm)/(high.rpm-low.rpm), 0, 1)
	local out: {Layer} = {}
	local function add(a: Anchor, weight: number)
		local speed = math.clamp(rpm / a.rpm, 0.5, 2)
		if a.coast and a.coast ~= a.power then
			if load > 0 then table.insert(out, {asset=a.power, gain=gain*weight*load, speed=speed}) end
			if load < 1 then table.insert(out, {asset=a.coast, gain=gain*weight*(1-load), speed=speed}) end
		else
			table.insert(out, {asset=a.power, gain=gain*weight, speed=speed})
		end
	end
	if t < 1 then add(low, 1-t) end
	if t > 0 then add(high, t) end
	return out
end
return Mix
