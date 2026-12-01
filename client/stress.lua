-- Stress: gained from shooting and from driving fast, stored on the server, shown as a ring, and
-- shaking the screen once it gets high.

if not Config.Stress.Enabled then return end

local SPEED_FACTOR = Config.UseMPH and 2.236936 or 3.6
local cfg = Config.Stress

-- Vehicle classes that don't cause speeding stress: emergency, boats, helicopters, planes, trains
local NO_SPEED_STRESS = { [14] = true, [15] = true, [16] = true, [18] = true, [21] = true }

local function isExemptJob()
    local job = PlayerData.job
    return job and (cfg.ExemptJobs[job.name] or cfg.ExemptJobs[job.type]) or false
end

local function gain(range)
    if isExemptJob() then return end
    TriggerServerEvent('vanta-hud:server:GainStress', math.random(range[1], range[2]))
end

-- Shooting
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if LocalPlayer.state.isLoggedIn and IsPedArmed(ped, 4) then -- 4: guns
            if IsPedShooting(ped) and not cfg.ExemptWeapons[GetSelectedPedWeapon(ped)] and math.random() < cfg.Shooting.Chance then
                gain(cfg.Shooting.Amount)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- Speeding: checked every Interval seconds; the limit is lower without a seatbelt
CreateThread(function()
    while true do
        Wait(cfg.Speeding.Interval * 1000)
        if LocalPlayer.state.isLoggedIn and Hud.inVehicle and not NO_SPEED_STRESS[GetVehicleClass(Hud.vehicle)] then
            local speed = GetEntitySpeed(Hud.vehicle) * SPEED_FACTOR
            local limit = Hud.seatbelt and cfg.Speeding.Buckled or cfg.Speeding.Unbuckled
            if speed > limit then gain(cfg.Speeding.Amount) end
        end
    end
end)

-- Screen shake that gets stronger and more frequent with stress
CreateThread(function()
    while true do
        local stress = (PlayerData.metadata or {}).stress or 0
        if LocalPlayer.state.isLoggedIn and stress >= cfg.EffectsFrom then
            local level = (stress - cfg.EffectsFrom) / math.max(1, 100 - cfg.EffectsFrom) -- 0..1
            ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.03 + 0.09 * level)
            Wait(math.floor(20000 - 14000 * level)) -- every 20 s at the threshold, every 6 s at 100
        else
            Wait(2000)
        end
    end
end)
