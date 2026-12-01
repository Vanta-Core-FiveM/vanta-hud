-- vanta-hud client: reads the player's state and tells the page what changed.
-- Messages are only sent when a value actually changes, so an idle HUD costs almost nothing.

Core = exports['vanta-core']:GetCoreObject({ 'Functions' })
PlayerData = {}
Hud = {
    hidden = false,    -- /hud toggled off
    inVehicle = false,
    vehicle = 0,
    seatbelt = false,
    cruise = false,
    talking = false,
    radio = false,
}

local sent = {} -- last value sent for each message, to skip repeats

--- Sends a message to the page unless it is identical to the last one of that kind.
function SendHud(action, data, force)
    data.action = action
    local key = json.encode(data)
    if not force and sent[action] == key then return end
    sent[action] = key
    SendNUIMessage(data)
end

local function round(v) return math.floor((v or 0) + 0.5) end

-- ── Player data from Vanta Core ──────────────────────────────────────────

local function sendMoney(delta, deltaType, minus)
    local money = PlayerData.money or {}
    SendHud('money', { cash = money.cash or 0, bank = money.bank or 0, delta = delta, deltaType = deltaType, minus = minus }, delta ~= nil)
end

--- Server ID and job, for the card under the money
local function sendIdentity()
    local job = PlayerData.job or {}
    local grade = type(job.grade) == 'table' and job.grade.name or nil
    SendHud('identity', {
        id = GetPlayerServerId(PlayerId()),
        job = job.label,
        grade = grade ~= 'No Grades' and grade or nil,
        onduty = job.onduty == true,
    })
end

local function loadPlayer()
    PlayerData = Core.Functions.GetPlayerData() or {}
    sendMoney()
    sendIdentity()
end

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', loadPlayer)
RegisterNetEvent('Vanta:Client:OnPlayerUnload', function() PlayerData = {} end)

-- Job changes and going on/off duty
RegisterNetEvent('Vanta:Client:OnJobUpdate', function(job)
    PlayerData.job = job
    sendIdentity()
end)
RegisterNetEvent('Vanta:Client:SetDuty', function(onDuty)
    PlayerData.job = PlayerData.job or {}
    PlayerData.job.onduty = onDuty == true
    sendIdentity()
end)

RegisterNetEvent('Vanta:Client:OnPlayerUpdated', function(key, val)
    if key == 'all' then
        PlayerData = val or {}
        sendMoney()
        sendIdentity()
    elseif key then
        PlayerData[key] = val
        if key == 'money' then sendMoney() end
        if key == 'job' then sendIdentity() end
    end
end)

-- Fired by Vanta Core when money changes; the page flashes the amount
RegisterNetEvent('hud:client:OnMoneyChange', function(moneyType, amount, isMinus)
    if moneyType ~= 'cash' and moneyType ~= 'bank' then return end
    PlayerData = Core.Functions.GetPlayerData() or PlayerData
    sendMoney(tonumber(amount) or 0, moneyType, isMinus == true)
end)

RegisterNetEvent('hud:client:UpdateNeeds', function(hunger, thirst)
    PlayerData.metadata = PlayerData.metadata or {}
    PlayerData.metadata.hunger, PlayerData.metadata.thirst = hunger, thirst
end)

AddEventHandler('onResourceStart', function(resource)
    if resource == GetCurrentResourceName() and LocalPlayer.state.isLoggedIn then loadPlayer() end
end)

-- ── Voice (pma-voice) ─────────────────────────────────────────────────────

AddEventHandler('pma-voice:radioActive', function(active) Hud.radio = active == true end)

local function voiceState()
    local proximity = LocalPlayer.state.proximity
    return {
        range = proximity and proximity.index or 2,
        talking = NetworkIsPlayerTalking(PlayerId()),
        radio = Hud.radio,
    }
end

-- ── Status ────────────────────────────────────────────────────────────────

local function healthPercent(ped)
    if IsEntityDead(ped) then return 0 end
    local max = GetEntityMaxHealth(ped) - 100
    if max <= 0 then return 0 end
    return math.max(0, math.min(100, (GetEntityHealth(ped) - 100) / max * 100))
end

local MAX_UNDERWATER = 10.0 -- seconds of air the game gives by default
local function oxygenPercent(ped)
    if not IsPedSwimmingUnderWater(ped) then return nil end
    return math.max(0, math.min(100, GetPlayerUnderwaterTimeRemaining(PlayerId()) / MAX_UNDERWATER * 100))
end

--- Sprint stamina left, 0-100. The native reports how much has been used, so it's turned around.
local function staminaPercent()
    return math.max(0, math.min(100, 100 - GetPlayerSprintStaminaRemaining(PlayerId())))
end

local function sendStatus()
    local ped = PlayerPedId()
    local meta = PlayerData.metadata or {}
    SendHud('status', {
        health = round(healthPercent(ped)),
        armor = GetPedArmour(ped),
        hunger = round(meta.hunger or 100),
        thirst = round(meta.thirst or 100),
        stress = round(meta.stress or 0),
        stamina = round(staminaPercent()),
        oxygen = oxygenPercent(ped) and round(oxygenPercent(ped)) or nil,
        voice = voiceState(),
    })
end

-- ── Minimap position ──────────────────────────────────────────────────────
-- GTA draws the minimap at a fixed fraction of the screen, inset from the corner by the safe zone:
-- width 1/(4 x aspect ratio) of the screen width, height 1/5.674 of the screen height, and an inset of
-- half of (1 - safe zone) on each axis. The page uses this to sit the status rings right above it.

local function sendAnchor()
    local inset = (1.0 - GetSafeZoneSize()) / 2
    local height = 1.0 / 5.674
    local bottom = 1.0 - inset
    SendHud('anchor', {
        left = inset,
        top = bottom - height,
        bottom = bottom,
        width = 1.0 / (4 * GetAspectRatio(false)),
        visible = IsRadarEnabled() and not IsRadarHidden(),
    })
end

-- ── Compass and location ──────────────────────────────────────────────────

local function cameraHeading()
    -- the camera's yaw is counter-clockwise from north; a compass reads clockwise
    return (360.0 - GetGameplayCamRot(2).z) % 360.0
end

local function sendLocation()
    local coords = GetEntityCoords(PlayerPedId())
    local streetHash, crossingHash = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local street = GetStreetNameFromHashKey(streetHash)
    local crossing = crossingHash ~= 0 and GetStreetNameFromHashKey(crossingHash) or ''
    if crossing ~= '' then street = street .. ' / ' .. crossing end
    SendHud('compass', { street = street, zone = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z)) })
end

-- ── Visibility ────────────────────────────────────────────────────────────

local function shouldShow()
    return not Hud.hidden and LocalPlayer.state.isLoggedIn == true and not IsPauseMenuActive() and not IsScreenFadedOut()
end

RegisterCommand(Config.ToggleCommand, function()
    Hud.hidden = not Hud.hidden
end, false)

-- ── Loops ─────────────────────────────────────────────────────────────────

-- Status, minimap and visibility: a few times a second is plenty
CreateThread(function()
    local lastRadar
    while true do
        local show = shouldShow()
        SendHud('visible', { show = show })
        if show then
            sendStatus()
            -- the minimap only shows in vehicles unless configured otherwise
            local radar = Hud.inVehicle or not Config.MinimapOnlyInVehicle
            if radar ~= lastRadar then DisplayRadar(radar); lastRadar = radar end
            sendAnchor()
        end
        Wait(250)
    end
end)

-- Compass needle follows the camera smoothly; street names change slowly
CreateThread(function()
    local lastHeading, nextLocation = -1, 0
    while true do
        if shouldShow() then
            local heading = round(cameraHeading())
            if heading ~= lastHeading then
                SendHud('compass', { heading = heading }, true)
                lastHeading = heading
            end
            if GetGameTimer() >= nextLocation then
                sendLocation()
                nextLocation = GetGameTimer() + 1000
            end
            Wait(Hud.inVehicle and 50 or 100)
        else
            Wait(500)
        end
    end
end)

-- GTA's own cash, area, street and vehicle-name text is replaced by the HUD
CreateThread(function()
    while true do
        if LocalPlayer.state.isLoggedIn then
            HideHudComponentThisFrame(3)  -- cash
            HideHudComponentThisFrame(4)  -- MP cash
            HideHudComponentThisFrame(6)  -- vehicle name
            HideHudComponentThisFrame(7)  -- area name
            HideHudComponentThisFrame(8)  -- vehicle class
            HideHudComponentThisFrame(9)  -- street name
            HideHudComponentThisFrame(13) -- cash change
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- GTA draws its own health and armour bars under the minimap; the rings replace them.
-- The minimap scaleform is told to hide them (mode 3). It has to be repeated while the map shows,
-- because the game sets them up again (e.g. when the big map is toggled).
CreateThread(function()
    local minimap = RequestScaleformMovie('minimap')
    local timeout = GetGameTimer() + 5000
    while not HasScaleformMovieLoaded(minimap) and GetGameTimer() < timeout do Wait(0) end
    -- toggling the big map once makes the game apply the change straight away
    SetRadarBigmapEnabled(true, false)
    Wait(0)
    SetRadarBigmapEnabled(false, false)
    while true do
        if IsRadarEnabled() and not IsRadarHidden() then
            BeginScaleformMovieMethod(minimap, 'SETUP_HEALTH_ARMOUR')
            ScaleformMovieMethodAddParamInt(3)
            EndScaleformMovieMethod()
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- Show sample-free state on resource restart for players already in game
CreateThread(function()
    Wait(1000)
    if LocalPlayer.state.isLoggedIn then loadPlayer() end
end)

-- The page asks for the accent colour (Config.UI.Accent in vanta-core) once it has loaded
RegisterNUICallback('vantaAccent', function(_, cb)
    cb({ accent = exports['vanta-core']:GetUIAccent() })
end)
