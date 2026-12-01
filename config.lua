Config = {}

-- Show speed in miles per hour (true) or kilometres per hour (false)
Config.UseMPH = true

-- Only show GTA's minimap while in a vehicle (the rings move down to the corner on foot)
Config.MinimapOnlyInVehicle = true

-- Fuel comes from this resource's GetFuel export (e.g. 'LegacyFuel', 'cdn-fuel', 'ps-fuel').
-- nil uses the game's own fuel level.
Config.FuelResource = nil

-- Seatbelt: stops you flying through the windscreen in a crash, and you can't get out while buckled.
-- Turn it off if another resource handles seatbelts; it can still tell the HUD with the
-- 'vanta-hud:client:SetSeatbelt' event.
Config.Seatbelt = {
    Enabled = true,
    Key = 'B',
}

-- Cruise control: holds your current speed (it works the throttle for you). Brake, handbrake or the key
-- again turns it off; hold the throttle to go faster and it keeps the new speed.
Config.Cruise = {
    Enabled = true,
    Key = 'Y',
    MinimumSpeed = 10, -- in your speed unit
}

-- Stress builds up from shooting and from driving fast, and makes your screen shake.
Config.Stress = {
    Enabled = true,
    Shooting = { Chance = 0.10, Amount = { 1, 3 } },          -- chance per shot, and how much
    Speeding = { Unbuckled = 50, Buckled = 100, Amount = { 1, 3 }, Interval = 10 }, -- speeds in your unit, interval in seconds
    EffectsFrom = 50,                                          -- stress level where the screen starts to shake
    ExemptJobs = { police = true, ambulance = true },          -- jobs that never gain stress
    ExemptWeapons = {
        [`weapon_petrolcan`] = true,
        [`weapon_hazardcan`] = true,
        [`weapon_fireextinguisher`] = true,
        [`weapon_snowball`] = true,
        [`weapon_ball`] = true,
        [`weapon_flare`] = true,
        [`weapon_stungun`] = true,
    },
}

-- Most stress other resources can add or remove in one go, and how often (server-side limits, so a
-- modified client can't wipe its stress or max out someone's by spamming the events)
Config.StressLimits = {
    MaxPerChange = 25,
    GainCooldownMs = 1000,
    RelieveCooldownMs = 2000,
}

-- Command that hides or shows the HUD
Config.ToggleCommand = 'hud'
