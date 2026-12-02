-- Vehicle panel (speed, fuel, engine), seatbelt and cruise control.

local SPEED_FACTOR = Config.UseMPH and 2.236936 or 3.6 -- metres per second to the display unit
local UNIT = Config.UseMPH and 'MPH' or 'KM/H'

-- Vehicle classes without seatbelts: motorcycles, cycles, boats, helicopters, planes, trains
local NO_BELT = { [8] = true, [13] = true, [14] = true, [15] = true, [16] = true, [21] = true }

local function notify(message, kind)
    Core.Functions.Notify(message, kind or 'primary', 2500)
end

local function fuelLevel(vehicle)
    if Config.FuelResource and GetResourceState(Config.FuelResource) == 'started' then
        local ok, fuel = pcall(function() return exports[Config.FuelResource]:GetFuel(vehicle) end)
        if ok and fuel then return fuel end
    end
    return GetVehicleFuelLevel(vehicle)
end

-- ── Seatbelt ──────────────────────────────────────────────────────────────

--- Buckles or unbuckles. Buckled, you can't fly through the windscreen or get out.
--- @param on boolean
--- @param silent boolean|nil skip the notification (used when leaving a vehicle resets it)
function SetSeatbelt(on, silent)
    on = on == true
    if Hud.seatbelt == on then return end
    Hud.seatbelt = on
    SetPedConfigFlag(PlayerPedId(), 32, not on) -- 32: can fly through the windscreen
    if Config.Seatbelt.Enabled and not silent then
        notify(on and 'Seatbelt on' or 'Seatbelt off', on and 'success' or 'error')
    end
end

-- Other resources (or an external seatbelt script) can set it
RegisterNetEvent('vanta-hud:client:SetSeatbelt', function(on) SetSeatbelt(on) end)
RegisterNetEvent('seatbelt:client:ToggleSeatbelt', function() SetSeatbelt(not Hud.seatbelt) end)
exports('IsSeatbeltOn', function() return Hud.seatbelt end)

if Config.Seatbelt.Enabled then
    RegisterCommand('seatbelt', function()
        if not Hud.inVehicle or NO_BELT[GetVehicleClass(Hud.vehicle)] then return end
        SetSeatbelt(not Hud.seatbelt)
    end, false)
    RegisterKeyMapping('seatbelt', 'Toggle seatbelt', 'keyboard', Config.Seatbelt.Key)

    -- While buckled, the exit key does nothing
    CreateThread(function()
        while true do
            if Hud.seatbelt and Hud.inVehicle then
                DisableControlAction(0, 75, true) -- exit vehicle
                Wait(0)
            else
                Wait(250)
            end
        end
    end)
end

-- ── Cruise control ────────────────────────────────────────────────────────

-- Holds the speed you set by working the throttle for you (the old version only capped the top speed,
-- so the car still slowed down when you let go). Brake, handbrake, a crash or leaving the driver's seat
-- turns it off. Holding the throttle goes faster, and the new speed is kept when you let go.
local CRUISE_THROTTLE = 71 -- INPUT_VEH_ACCELERATE
local CRUISE_CANCEL = { 72, 76 } -- brake / reverse, handbrake

local setCruise

local function cruiseLoop(vehicle, target)
    CreateThread(function()
        local ped = PlayerPedId()
        while Hud.cruise and Hud.vehicle == vehicle and GetPedInVehicleSeat(vehicle, -1) == ped and DoesEntityExist(vehicle) do
            local speed = GetEntitySpeed(vehicle)
            local cancelled = false
            for i = 1, #CRUISE_CANCEL do
                if IsControlPressed(0, CRUISE_CANCEL[i]) then cancelled = true end
            end
            if cancelled or speed < target * 0.5 or not GetIsVehicleEngineRunning(vehicle) then
                -- braked, or hit something hard
                setCruise(false)
                notify('Cruise control off')
                break
            end
            if IsControlPressed(0, CRUISE_THROTTLE) then
                if speed > target then target = speed end -- driver speeding up: keep the new speed
            elseif speed < target and IsVehicleOnAllWheels(vehicle) then
                -- gentle when close to the set speed, firmer further below it
                SetControlNormal(0, CRUISE_THROTTLE, math.min(1.0, 0.25 + (target - speed) * 0.35))
            end
            Wait(0)
        end
    end)
end

function setCruise(on)
    Hud.cruise = on
    if on and Hud.vehicle ~= 0 then cruiseLoop(Hud.vehicle, GetEntitySpeed(Hud.vehicle)) end
end

if Config.Cruise.Enabled then
    RegisterCommand('cruise', function()
        if not Hud.inVehicle or GetPedInVehicleSeat(Hud.vehicle, -1) ~= PlayerPedId() then return end
        if not Hud.cruise and GetEntitySpeed(Hud.vehicle) * SPEED_FACTOR < Config.Cruise.MinimumSpeed then
            return notify(('Cruise control needs at least %d %s'):format(Config.Cruise.MinimumSpeed, UNIT), 'error')
        end
        setCruise(not Hud.cruise)
        notify(Hud.cruise and 'Cruise control on' or 'Cruise control off')
    end, false)
    RegisterKeyMapping('cruise', 'Toggle cruise control', 'keyboard', Config.Cruise.Key)
end

-- ── Vehicle loop ──────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)
        local inVehicle = vehicle ~= 0

        if inVehicle ~= Hud.inVehicle or vehicle ~= Hud.vehicle then
            -- got in, got out, or switched vehicle: belt and cruise start off
            if Hud.cruise then setCruise(false) end
            Hud.vehicle, Hud.inVehicle = vehicle, inVehicle
            if Hud.seatbelt then SetSeatbelt(false, true) end
        end

        if inVehicle then
            local class = GetVehicleClass(vehicle)
            SendHud('vehicle', {
                show = true,
                speed = math.floor(GetEntitySpeed(vehicle) * SPEED_FACTOR + 0.5),
                unit = UNIT,
                fuel = math.floor(fuelLevel(vehicle) + 0.5),
                engine = math.floor(GetVehicleEngineHealth(vehicle) / 10 + 0.5),
                belt = Hud.seatbelt,
                beltEnabled = not NO_BELT[class],
                cruise = Hud.cruise,
                -- vanta-mechanicjob publishes these statebags when a car has service faults
                checkEngine = Entity(vehicle).state.checkEngine == true,
                faults = Entity(vehicle).state.mechFaults,
            })
            Wait(100)
        else
            SendHud('vehicle', { show = false })
            Wait(400)
        end
    end
end)
