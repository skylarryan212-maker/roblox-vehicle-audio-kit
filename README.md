# Roblox Vehicle Audio Kit

A client-side race-grid audio director for Roblox. Bring your own engine loops and vehicle telemetry. It selects which cars get a playback slot, gives the player or spectated car priority, and uses a separate recording bank when the camera is in the cockpit.

This is **not** a sound generator, chassis, networking layer, or audio pack. It does not contain private game code, recordings, asset IDs, or car tunes.

## Using it

1. Copy `src/VehicleAudioKit` into `ReplicatedStorage` with Rojo, or create a Folder containing the three same-named ModuleScripts in Studio.
2. Add loops you are allowed to use in this experience. Use clean, steady recordings at known RPMs, ideally at several anchors across the range. Optional coast loops capture the difference between lifting and pulling at the same RPM. Use a separately recorded cockpit bank if you have one.
3. In a LocalScript, create **one mixer per client**, register each streamed-in car with a Part or Attachment on it, and feed it RPM, load (0–1), and running state from your existing simulation/replication. Keep IDs unique. Detach cars when they despawn. Call `step` once per frame.

```luau
local Runtime = require(game.ReplicatedStorage.VehicleAudioKit.Runtime)
local audio = Runtime.new({limit = 6, distance = 300, hysteresis = 10, fade = 0.12})

-- You provide these objects and permitted audio asset strings.
audio:attach(carId, exhaustAttachment, {
    trackside = {
        {rpm = 1500, power = lowLoadOn, coast = lowLoadOff},
        {rpm = 4000, power = midLoadOn, coast = midLoadOff},
    },
    cockpit = {{rpm = 3000, power = interiorLoop}},
    events = {start = ignitionClip, shift = shiftClip},
})

-- In your client update, for every car:
audio:setTelemetry(carId, {rpm = currentRpm, load = currentLoad, running = engineRunning})

-- Once per frame, after updating the cars:
audio:step(workspace.CurrentCamera.CFrame.Position, focusedCarId, isCockpit, dt)

-- At the actual gameplay event, not every frame:
audio:event(carId, "shift")

-- On despawn:
audio:detach(carId)
```

The custom ranking position should match the game's actual Roblox listener configuration. Call `destroy()` and disconnect your update loop when removing the mixer. For reliable ignition while stationary, focus the car or first let it acquire a slot with running telemetry, then send the event. An event returns false for an unallocated car or a missing event asset; this library does not queue or replay missed events. Unallocated cars are silent, not rendered at reduced quality.

## What's different

- [A-Chassis Sounds Lib](https://github.com/voldexroblox/AChassisSoundsLib-Public) already handles RPM and throttle layers and first-person EQ. If you just need a car sound mixer, start there.
- [AudioEngine](https://github.com/gmoddev/AudioEngine) handles general Roblox audio including voice budgets. This project handles a different job: selecting cars by distance and focus, reserving capacity across the grid, and blending recorded perspectives for the focused car.
- `Budget.luau` has no Roblox dependencies. If you already use another mixer, call it with `{id, distance, focus?}` per car and use its returned `{id, gain}` list to gate your playback. You don't have to replace your own engine mix.

## Prototype behavior and tests

The slot cap applies to **cars**, not individual `Sound` instances. A car uses up to four running loops per perspective (two RPM anchors, two load states). Cockpit switches can briefly overlap the two perspectives. It can also play one explicit one-shot per allocated car. An audible departing car fades before its slot is reused; a vanished car cannot fade. Hysteresis retains a currently assigned car around the distance cutoff between competitors. Sources past the configured range remain subject to Roblox spatial attenuation.

`luau tests/run.luau` runs the mix math and a 40-second, 24-car synthetic replay with six slots, a spectate switch and despawns. Use the demo LocalScript in a local Studio test place to check playback with your own assets: set its asset string and opt in. There are no audio assets to upload with this repository.

This is a prototype. The deterministic tests cover scheduling and gain calculations, not sound quality, decoder startup latency, codec behavior, streaming, or frame-time gains. A separate Studio smoke check exercised real Sound creation, reuse, cockpit routing, the one-shot path, and cleanup with a bundled fixture. Ship only after listening and profiling with your own sound pack and target devices. Roblox audio assets must be available to the experience. Sample phase alignment, seamless looping, and level matching are the sound author's responsibility.
