-- Tests vanta-hud's server stress handling and client message logic with stock Lua 5.4.
-- Usage (from the repo root): lua tools/test_hud.lua
local failures, passes = 0, 0
local function check(name, cond, detail)
    if cond then passes = passes + 1 else failures = failures + 1; print('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or '')) end
end

local function loadCfx(path)
    local f = assert(io.open(path, 'rb')); local src = f:read('a'); f:close()
    src = src:gsub('`([^`\n]*)`', "joaat('%1')")
    assert(load(src, '@' .. path, 't'))()
end
function joaat(s) return #s end

-- ── shared fakes ──
local now = 0
function GetGameTimer() return now end
local handlers, exported = {}, {}
function RegisterNetEvent(name, fn) handlers[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
local players = {}
local Core = {
    Config = { Compat = { QBCore = true } },
    Functions = {
        GetPlayer = function(src)
            local p = players[src]
            if not p then return nil end
            return { PlayerData = p, Functions = { SetMetaData = function(key, val) p.metadata[key] = val end } }
        end,
    },
}
exports = setmetatable({}, {
    __call = function(_, name, fn) exported[name] = fn end,
    __index = function() return { GetCoreObject = function() return Core end } end,
})

loadCfx('config.lua')
loadCfx('server.lua')

local function stress(src) return players[src].metadata.stress end
local function fire(name, src, ...) source = src; handlers[name](...) end

-- ── server: stress ──
players[1] = { metadata = { stress = 10 }, job = { name = 'unemployed', type = 'none' } }
fire('vanta-hud:server:GainStress', 1, 5)
check('gain adds', stress(1) == 15, stress(1))
fire('vanta-hud:server:GainStress', 1, 5)
check('gain rate-limited', stress(1) == 15, stress(1))
now = now + 1100
fire('vanta-hud:server:GainStress', 1, 999)
check('gain capped per change', stress(1) == 40, stress(1))
now = now + 1100
for _, bad in ipairs({ -50, 0, 'abc', 0 / 0 }) do fire('vanta-hud:server:GainStress', 1, bad); now = now + 1100 end
check('bad amounts ignored (negative, zero, text, NaN)', stress(1) == 40, stress(1))
fire('vanta-hud:server:RelieveStress', 1, 999)
check('relieve capped per change', stress(1) == 15, stress(1))
fire('vanta-hud:server:RelieveStress', 1, 10)
check('relieve rate-limited', stress(1) == 15, stress(1))
now = now + 2100
fire('vanta-hud:server:RelieveStress', 1, 25)
check('relieve never below 0', stress(1) == 0, stress(1))
for _ = 1, 10 do now = now + 1100; fire('vanta-hud:server:GainStress', 1, 25) end
check('gain never above 100', stress(1) == 100, stress(1))

players[2] = { metadata = { stress = 0 }, job = { name = 'police', type = 'leo' } }
fire('vanta-hud:server:GainStress', 2, 10)
check('exempt job gains nothing', stress(2) == 0)
players[2].metadata.stress = 50
now = now + 2100
fire('vanta-hud:server:RelieveStress', 2, 10)
check('exempt job can still relieve', stress(2) == 40)

check('old qb-hud event names work', handlers['hud:server:GainStress'] ~= nil and handlers['hud:server:RelieveStress'] ~= nil)
fire('vanta-hud:server:GainStress', 99, 5)
check('unknown player ignored', true)

check('export GainStress has no limit', exported.GainStress(1, 0) and exported.RelieveStress(1, 80) == 20 and exported.GainStress(1, 50) == 70)
check('export SetStress clamps', exported.SetStress(1, 250) == 100 and exported.SetStress(1, -5) == 0)

-- ── client: messages ──
local messages = {}
function SendNUIMessage(m) messages[#messages + 1] = m end
json = { encode = function(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        local v = t[k]
        parts[#parts + 1] = k .. '=' .. (type(v) == 'table' and json.encode(v) or tostring(v))
    end
    return '{' .. table.concat(parts, ',') .. '}'
end }
function CreateThread() end
function RegisterCommand() end
function RegisterNUICallback() end
function GetCurrentResourceName() return 'vanta-hud' end
function PlayerId() return 0 end
function GetPlayerServerId() return 12 end
LocalPlayer = { state = {} }
local playerData = { money = { cash = 100, bank = 500 }, metadata = {} }
Core.Functions.GetPlayerData = function() return playerData end
loadCfx('client/main.lua')

SendHud('status', { health = 50 })
SendHud('status', { health = 50 })
check('identical messages sent once', #messages == 1, #messages)
SendHud('status', { health = 49 })
check('changed message sent', #messages == 2)
SendHud('status', { health = 49 }, true)
check('forced message sent', #messages == 3)

messages = {}
handlers['Vanta:Client:OnPlayerLoaded']()
check('money sent on load', messages[1] and messages[1].action == 'money' and messages[1].cash == 100)
playerData.money.cash = 350
handlers['hud:client:OnMoneyChange']('cash', 250, false)
local m = messages[#messages]
check('money change flashes the delta', m.action == 'money' and m.delta == 250 and m.deltaType == 'cash' and m.minus == false and m.cash == 350)
local count = #messages
handlers['hud:client:OnMoneyChange']('cash', 250, false)
check('same change twice still flashes', #messages == count + 1)
handlers['hud:client:OnMoneyChange']('crypto', 5, false)
check('other money types ignored', #messages == count + 1)

-- player ID and job card
local function lastOf(action) for i = #messages, 1, -1 do if messages[i].action == action then return messages[i] end end end
messages = {}
playerData.job = { label = 'Taxi', onduty = true, grade = { name = 'Driver' } }
handlers['Vanta:Client:OnPlayerLoaded']()
local idm = lastOf('identity')
check('ID and job sent on load', idm and idm.id == 12 and idm.job == 'Taxi' and idm.grade == 'Driver' and idm.onduty == true)
handlers['Vanta:Client:OnJobUpdate']({ label = 'Police', onduty = false, grade = { name = 'Officer' } })
idm = lastOf('identity')
check('job change updates the card', idm.job == 'Police' and idm.grade == 'Officer' and idm.onduty == false)
handlers['Vanta:Client:SetDuty'](true)
check('going on duty updates the card', lastOf('identity').onduty == true)
handlers['Vanta:Client:OnJobUpdate']({ label = 'Civilian', onduty = true, grade = { name = 'No Grades' } })
check('placeholder grade hidden', lastOf('identity').grade == nil)

-- ── cruise control (client/vehicle.lua), stepped frame by frame ──
do
    local threads, commands = {}, {}
    CreateThread = function(fn) threads[#threads + 1] = coroutine.create(fn) end
    Wait = function() coroutine.yield() end
    RegisterCommand = function(name, fn) commands[name] = fn end
    RegisterKeyMapping = function() end
    local notes = {}
    Core.Functions.Notify = function(msg) notes[#notes + 1] = msg end
    local car = { speed = 20.0, wheels = true, engine = true }
    local pressed, throttle = {}, nil
    PlayerPedId = function() return 1 end
    GetVehiclePedIsIn = function() return 99 end
    GetPedInVehicleSeat = function() return 1 end
    GetEntitySpeed = function() return car.speed end
    DoesEntityExist = function() return true end
    IsVehicleOnAllWheels = function() return car.wheels end
    GetIsVehicleEngineRunning = function() return car.engine end
    IsControlPressed = function(_, c) return pressed[c] == true end
    SetControlNormal = function(_, c, v) if c == 71 then throttle = v end end
    SetPedConfigFlag = function() end
    GetVehicleClass = function() return 0 end
    GetVehicleEngineHealth = function() return 1000 end
    local vehState = { checkEngine = true, mechFaults = { 'Low oil' } }
    Entity = function() return { state = vehState } end
    GetVehicleFuelLevel = function() return 50 end
    GetResourceState = function() return 'missing' end
    Hud.inVehicle, Hud.vehicle, Hud.cruise = true, 99, false
    loadCfx('client/vehicle.lua')
    local frame = function()
        throttle = nil
        for i = #threads, 1, -1 do
            local co = threads[i]
            if coroutine.status(co) == 'dead' then table.remove(threads, i) else assert(coroutine.resume(co)) end
        end
    end
    Hud.inVehicle, Hud.vehicle = true, 99 -- the vehicle loop thread would set these; keep them
    commands['cruise']()
    check('cruise turns on', Hud.cruise == true)
    frame()
    check('at the set speed: no throttle', throttle == nil)
    car.speed = 18.0
    frame()
    check('slowing down: it presses the throttle', throttle and throttle > 0, throttle)
    car.speed = 20.0
    pressed[71] = true
    car.speed = 25.0
    frame()
    check('driver speeds up: no extra throttle', throttle == nil)
    pressed[71] = nil
    car.speed = 23.0
    frame()
    check('the new, higher speed is kept', throttle and throttle > 0, throttle)
    pressed[72] = true
    frame()
    check('braking turns it off', Hud.cruise == false and notes[#notes] == 'Cruise control off')
    pressed[72] = nil
    car.speed = 20.0
    commands['cruise']()
    frame()
    car.speed = 4.0 -- hit a wall
    frame()
    check('a crash turns it off', Hud.cruise == false)
    car.speed = 20.0
    commands['cruise']()
    frame()
    commands['cruise']()
    frame()
    check('pressing the key again turns it off', Hud.cruise == false)
    local lastVehicle
    for _, m in ipairs(messages) do if m.action == 'vehicle' and m.show then lastVehicle = m end end
    check('vehicle HUD gets the mechanic check-engine statebag', lastVehicle and lastVehicle.checkEngine == true and lastVehicle.faults[1] == 'Low oil')
    car.speed = 2.0
    commands['cruise']()
    check('too slow to start', Hud.cruise == false)
end

print(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
