-- Stress is stored in the player's metadata on the server.
--
-- Clients and other resources change it through events. Those come from clients, so each change is
-- capped (Config.StressLimits.MaxPerChange) and rate-limited per player: a modified client can't wipe
-- its stress or max it out instantly. Server code can use the exports, which have no limits.

local Core = exports['vanta-core']:GetCoreObject({ 'Functions', 'Config' })
local limits = Config.StressLimits
local lastChange = {} -- [src] = { gain = ms, relieve = ms }

local function isExempt(Player)
    local job = Player.PlayerData.job
    return job and (Config.Stress.ExemptJobs[job.name] or Config.Stress.ExemptJobs[job.type]) or false
end

--- Changes a player's stress by `amount` (negative relieves) and returns the new value, or nil if the
--- player isn't loaded.
local function changeStress(src, amount)
    local Player = Core.Functions.GetPlayer(src)
    if not Player then return nil end
    if amount > 0 and (not Config.Stress.Enabled or isExempt(Player)) then
        return Player.PlayerData.metadata.stress or 0
    end
    local current = tonumber(Player.PlayerData.metadata.stress) or 0
    local value = math.max(0, math.min(100, current + amount))
    if value ~= current then
        Player.Functions.SetMetaData('stress', value)
    end
    return value
end

--- Applies a client-requested change if it passes the limits.
local function limitedChange(src, amount, kind)
    amount = tonumber(amount)
    if not amount or amount ~= amount or amount <= 0 then return end -- also rejects NaN
    amount = math.min(amount, limits.MaxPerChange)
    local now = GetGameTimer()
    local last = lastChange[src] or {}
    local cooldown = kind == 'gain' and limits.GainCooldownMs or limits.RelieveCooldownMs
    if last[kind] and now - last[kind] < cooldown then return end
    last[kind] = now
    lastChange[src] = last
    changeStress(src, kind == 'gain' and amount or -amount)
end

local function onGain(amount) limitedChange(source, amount, 'gain') end
local function onRelieve(amount) limitedChange(source, amount, 'relieve') end

RegisterNetEvent('vanta-hud:server:GainStress', onGain)
RegisterNetEvent('vanta-hud:server:RelieveStress', onRelieve)

-- Old qb-hud names, still triggered by qb resources (eating, smoking, drugs...)
if Core.Config.Compat and Core.Config.Compat.QBCore then
    RegisterNetEvent('hud:server:GainStress', onGain)
    RegisterNetEvent('hud:server:RelieveStress', onRelieve)
end

AddEventHandler('playerDropped', function()
    lastChange[source] = nil
end)

-- Server-side, no limits
exports('GainStress', function(src, amount) return changeStress(src, math.abs(tonumber(amount) or 0)) end)
exports('RelieveStress', function(src, amount) return changeStress(src, -math.abs(tonumber(amount) or 0)) end)
exports('SetStress', function(src, value)
    local Player = Core.Functions.GetPlayer(src)
    if not Player then return nil end
    value = math.max(0, math.min(100, tonumber(value) or 0))
    Player.Functions.SetMetaData('stress', value)
    return value
end)
