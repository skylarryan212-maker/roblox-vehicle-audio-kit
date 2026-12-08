-- Put audio you own or can use in this experience here. Leave empty to view only the demo emitters.
local ASSET = ""
local RUN = false -- opt in; this creates local anchored demo emitters
if not RUN then return end
local RunService = game:GetService("RunService")
local kit = require(game:GetService("ReplicatedStorage").VehicleAudioKit.Runtime).new({limit=4})
local emitters = Instance.new("Folder")
emitters.Name = "VehicleAudioKitDemo"
emitters.Parent = workspace
local cars = {}
for i = 1, 16 do
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.Position = Vector3.new(i*12, 3, 0)
	p.Parent = emitters
	if ASSET ~= "" then kit:attach(tostring(i), p, {trackside={{rpm=2250,power=ASSET}}}) end
	cars[i] = p
end
local elapsed = 0
local connection = RunService.Heartbeat:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then return end
	elapsed += dt
	for i in cars do
		kit:setTelemetry(tostring(i), {rpm=2250+1000*math.sin(elapsed+i), load=0.5, running=true})
	end
	kit:step(camera.CFrame.Position, nil, false, dt)
end)
script.Destroying:Connect(function() connection:Disconnect(); kit:destroy(); emitters:Destroy() end)
