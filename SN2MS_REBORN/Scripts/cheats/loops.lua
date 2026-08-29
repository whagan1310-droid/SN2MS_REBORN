-- Refill + GodMode loops and shared player-attribute helpers.
-- IMPROVEMENT (refill): only write CurrentValue from Max; never BaseValue = Max.
-- IMPROVEMENT (godmode): snapshot Base for restore; re-assert CurrentValue=0;
--   also set Base=0 while active (needed for invuln) and restore Base on disable.

local UEHelpers = require("UEHelpers")

local Loops = {}

local function log(msg)
    print(string.format("[SN2MS_REBORN] [Cheats] %s", tostring(msg or "")))
end

local function isValid(obj)
    if not obj then return false end
    local ok, v = pcall(function() return obj:IsValid() end)
    return ok and v
end

Loops.isValid = isValid
Loops.log = log

if not _G.__CheatTogglesOriginalBases then _G.__CheatTogglesOriginalBases = {} end
local originalBases = _G.__CheatTogglesOriginalBases
Loops.originalBases = originalBases

if not _G.__CheatTogglesState then _G.__CheatTogglesState = {} end
local refillState = _G.__CheatTogglesState
Loops.refillState = refillState

local GODMODE_SNAPSHOT_KEY_PREFIX = "godmode:DamageMultiplier:"
Loops.GODMODE_SNAPSHOT_KEY_PREFIX = GODMODE_SNAPSHOT_KEY_PREFIX

local GODMODE_CACHE_KEY = "player:UWEHealthAttributeSet"
local GODMODE_LOOP_INTERVAL_MS = 5000
-- Fast enough that thirst/food bars don't visibly dip between top-ups.
local REFILL_INTERVAL_MS = 250

local _attrSetCache = {}
local _attrSetLeaf  = {}

local function _resolveAttributeSet(className, leaf, cacheKey)
    local cached = _attrSetCache[cacheKey]
    if cached and isValid(cached) then
        local ok, fullName = pcall(function() return cached:GetFullName() end)
        if ok and fullName and fullName:find(leaf .. ".", 1, true)
           and _attrSetLeaf[cacheKey] == leaf then
            return cached
        end
        _attrSetCache[cacheKey] = nil
        _attrSetLeaf[cacheKey]  = nil
    end

    local all = FindAllOf(className)
    if not all then return nil end
    for _, obj in ipairs(all) do
        if isValid(obj) then
            local ok, fullName = pcall(function() return obj:GetFullName() end)
            if ok and fullName and not fullName:find("Default__")
               and fullName:find(leaf .. ".", 1, true) then
                _attrSetCache[cacheKey] = obj
                _attrSetLeaf[cacheKey]  = leaf
                return obj
            end
        end
    end
    return nil
end
Loops.resolveAttributeSet = _resolveAttributeSet

local function _invalidateAttrCache(cacheKey)
    _attrSetCache[cacheKey] = nil
    _attrSetLeaf[cacheKey]  = nil
end
Loops.invalidateAttrCache = _invalidateAttrCache

function Loops.clearAllAttrCaches()
    _attrSetCache = {}
    _attrSetLeaf = {}
end

--- Stop all attribute write loops during LoadMap / lobby. Loops keep running but no-op
--- until refillState is set true again in a real world.
function Loops.pauseForMapTransition(reason)
    local n = 0
    for k, v in pairs(refillState) do
        if v then
            refillState[k] = false
            n = n + 1
        end
    end
    Loops.clearAllAttrCaches()
    if n > 0 or reason then
        log(string.format("Paused cheat loops for map transition (%s, cleared %d active)",
            tostring(reason or "?"), n))
    end
end

function Loops.getConfigComponent()
    local statics = nil
    pcall(function() statics = StaticFindObject("/Script/UWEGameConfiguration.Default__UWEGameConfigurationStatics") end)
    if not isValid(statics) then return nil end
    local world = nil
    pcall(function() world = UEHelpers:GetWorld() end)
    if not isValid(world) then return nil end
    local comp = nil
    pcall(function() comp = statics:GetConfigComponent(world) end)
    if isValid(comp) then return comp end
    return nil
end

function Loops.getPlayerAttributeSet(className)
    local player = nil
    pcall(function() player = UEHelpers:GetPlayer() end)
    if not isValid(player) then return nil end
    local ok, leaf = pcall(function() return player:GetFullName():match("([%w_]+)$") end)
    if not ok or not leaf then return nil end
    return _resolveAttributeSet(className, leaf, "player:" .. className)
end

function Loops.getPlayerHealthAttributeSet()
    return Loops.getPlayerAttributeSet("UWEHealthAttributeSet")
end

function Loops.setAttributeBase(getAttrSet, field, value)
    local aset = getAttrSet()
    if not isValid(aset) then return nil end
    local ok, read = pcall(function()
        local a = aset[field]
        if not a then return nil end
        a.BaseValue = value
        a.CurrentValue = value
        return a.BaseValue
    end)
    if ok then return read end
    return nil
end

function Loops.setAttributeCurrent(getAttrSet, field, value)
    local aset = getAttrSet()
    if not isValid(aset) then return nil end
    local ok, read = pcall(function()
        local a = aset[field]
        if not a then return nil end
        a.CurrentValue = value
        return a.CurrentValue
    end)
    if ok then return read end
    return nil
end

function Loops.wipeAIMemory()
    pcall(function()
        local percs = FindAllOf("UWEAIPerceptionComponent")
        if percs then
            for _, p in ipairs(percs) do
                if p and p:IsValid() then
                    pcall(function() p:ForgetAll() end)
                end
            end
        end
    end)
end

-- ── Refill loops ───────────────────────────────────────────────
local refillLoopsStarted = {}

function Loops.getActorAttributeSet(actorClass, className, cacheKey)
    local actor = nil
    if actorClass and actorClass ~= "" then
        pcall(function() actor = FindFirstOf(actorClass) end)
    else
        pcall(function() actor = UEHelpers:GetPlayer() end)
    end
    if not isValid(actor) then return nil, nil end
    local ok, leaf = pcall(function() return actor:GetFullName():match("([%w_]+)$") end)
    if not ok or not leaf then return nil, nil end
    return _resolveAttributeSet(className, leaf, cacheKey), leaf
end

--- Refill CurrentValue from Max Current/Base. Does NOT write BaseValue = Max.
--- Optional actorClass (e.g. "SN2Tadpole") targets a vehicle instead of the player.
function Loops.ensureRefillLoop(key, currentField, maxField, attrSetType, actorClass)
    if refillLoopsStarted[key] then return end
    refillLoopsStarted[key] = true
    if not LoopAsync then return end

    local stateRef  = _G.__CheatTogglesState
    local className = attrSetType or "UWESurvivalAttributeSet"
    local cacheKey  = "refill:" .. key .. ":" .. className

    LoopAsync(REFILL_INTERVAL_MS, function()
        if not stateRef[key] then return false end

        -- Lobby / map unload: skip writes. Use UEHelpers world (not player:GetWorld) —
        -- GetWorld ObjectProperty can be 0xFF..FF and AV inside UE4SS push/traceback.
        local inWorld = false
        pcall(function()
            local world = UEHelpers:GetWorld()
            if not world or not world:IsValid() then return end
            local name = tostring(world:GetName() or "")
            local path = ""
            pcall(function() path = tostring(world:GetPathName() or "") end)
            local token = path ~= "" and path or name
            if token ~= ""
               and not token:find("ClientLobby", 1, true)
               and not token:find("MainMenu", 1, true)
               and not token:find("Lobby", 1, true) then
                inWorld = true
            end
        end)
        if not inWorld then
            _invalidateAttrCache(cacheKey)
            return false
        end

        local target, leaf = Loops.getActorAttributeSet(actorClass, className, cacheKey)
        if not target or not leaf then
            _invalidateAttrCache(cacheKey)
            return false
        end

        -- Snapshot Base only for leftover-corruption repair / old-version restore.
        local snapshotKey = cacheKey .. ":" .. currentField .. ":" .. leaf
        if originalBases[snapshotKey] == nil then
            local ok2, base = pcall(function() return target[currentField].BaseValue end)
            if ok2 and base ~= nil then
                originalBases[snapshotKey] = base
            end
        end

        local writeOk = pcall(function()
            local maxA = target[maxField]
            local curA = target[currentField]
            if maxA and curA then
                local maxVal = maxA.CurrentValue
                if not maxVal or maxVal <= 0 then
                    maxVal = maxA.BaseValue
                end
                if maxVal and maxVal > 0 then
                    -- IMPROVEMENT: only CurrentValue — never BaseValue = Max (avoids corruption)
                    curA.CurrentValue = maxVal
                end
            end
        end)
        if not writeOk then
            _invalidateAttrCache(cacheKey)
        end

        return false
    end)
end

function Loops.restoreRefillSnapshots(key, currentField, attrSetType, actorClass)
    local className = attrSetType or "UWESurvivalAttributeSet"
    local cacheKey  = "refill:" .. key .. ":" .. className
    local prefix    = cacheKey .. ":" .. currentField .. ":"

    local aset = select(1, Loops.getActorAttributeSet(actorClass, className, cacheKey))
    for snapshotKey, originalBase in pairs(originalBases) do
        if snapshotKey:sub(1, #prefix) == prefix then
            if isValid(aset) then
                pcall(function()
                    local a = aset[currentField]
                    if a then
                        a.BaseValue = originalBase
                    end
                end)
            end
            originalBases[snapshotKey] = nil
        end
    end
end

--- Drop snapshots without writing Base back (survival OFF must not pin Base=Max).
function Loops.discardRefillSnapshots(key, currentField, attrSetType)
    local className = attrSetType or "UWESurvivalAttributeSet"
    local cacheKey  = "refill:" .. key .. ":" .. className
    local prefix    = cacheKey .. ":" .. currentField .. ":"
    for snapshotKey, _ in pairs(originalBases) do
        if snapshotKey:sub(1, #prefix) == prefix then
            originalBases[snapshotKey] = nil
        end
    end
end

-- ── GodMode loop ───────────────────────────────────────────────
local godModeLoopStarted = false

function Loops.godmodeSnapshotKey()
    local player = nil
    pcall(function() player = UEHelpers:GetPlayer() end)
    if not isValid(player) then return nil end
    local ok, leaf = pcall(function() return player:GetFullName():match("([%w_]+)$") end)
    if not ok or not leaf then return nil end
    return GODMODE_SNAPSHOT_KEY_PREFIX .. leaf
end

--- Re-assert DamageMultiplier CurrentValue=0 (and Base=0 while active for invuln).
function Loops.ensureGodModeLoop()
    if godModeLoopStarted then return end
    godModeLoopStarted = true
    if not LoopAsync then return end

    LoopAsync(GODMODE_LOOP_INTERVAL_MS, function()
        if not refillState["GodMode"] then return false end

        local player = nil
        pcall(function() player = UEHelpers:GetPlayer() end)
        if not isValid(player) then
            _invalidateAttrCache(GODMODE_CACHE_KEY)
            return false
        end

        local inWorld = false
        pcall(function()
            local world = UEHelpers:GetWorld()
            if not world or not world:IsValid() then return end
            local name = tostring(world:GetName() or "")
            local path = ""
            pcall(function() path = tostring(world:GetPathName() or "") end)
            local token = path ~= "" and path or name
            if token ~= ""
               and not token:find("ClientLobby", 1, true)
               and not token:find("MainMenu", 1, true)
               and not token:find("Lobby", 1, true) then
                inWorld = true
            end
        end)
        if not inWorld then
            _invalidateAttrCache(GODMODE_CACHE_KEY)
            return false
        end

        local ok, leaf = pcall(function() return player:GetFullName():match("([%w_]+)$") end)
        if not ok or not leaf then return false end

        local target = _resolveAttributeSet("UWEHealthAttributeSet", leaf, GODMODE_CACHE_KEY)
        if not target then return false end

        local snapKey = GODMODE_SNAPSHOT_KEY_PREFIX .. leaf
        if originalBases[snapKey] == nil then
            local ok2, base = pcall(function() return target.DamageMultiplier.BaseValue end)
            if ok2 and base ~= nil then originalBases[snapKey] = base end
        end

        -- Prefer CurrentValue=0 re-assert; also keep Base at 0 while active (game overwrites Current from Base).
        -- Base is snapshotted above and restored on disable — never left permanently zeroed.
        local writeOk = pcall(function()
            local a = target.DamageMultiplier
            if a then
                a.CurrentValue = 0.0
                a.BaseValue = 0.0
            end
        end)
        if not writeOk then
            _invalidateAttrCache(GODMODE_CACHE_KEY)
        end
        return false
    end)
end

Loops.startGodModeLoop = Loops.ensureGodModeLoop
Loops.GODMODE_CACHE_KEY = GODMODE_CACHE_KEY

return Loops
