-- Sticky flag cleanup on load / after leftover cheats.
-- IMPROVEMENTS:
--   - Log "incomplete" only ONCE, then silent retry
--   - Track pieces across ticks; mark complete when all pieces succeed
--     (do not require config+CM+health+survival all available in the same tick)

local UEHelpers = require("UEHelpers")
local Loops = require("cheats.loops")

local Sticky = {}

local isValid = Loops.isValid
local log = Loops.log
local originalBases = Loops.originalBases
local GODMODE_SNAPSHOT_KEY_PREFIX = Loops.GODMODE_SNAPSHOT_KEY_PREFIX

local stickyFlagsCleaned = false
local incompleteLogged = false

-- Per-piece success across ticks (best-effort; no all-at-once requirement)
local pieces = {
    config = false,
    cheatManager = false,
    health = false,
    survival = false,
}

local SURVIVAL_REPAIR_FIELDS = {
    { current = "Oxygen", max = "MaxOxygen" },
    { current = "Food",   max = "MaxFood"   },
    { current = "Water",  max = "MaxWater"  },
}

local function repairSurvivalBaseValues()
    local aset = Loops.getPlayerAttributeSet("UWESurvivalAttributeSet")
    if not isValid(aset) then return false end

    local snapshotsRestored = 0
    for snapKey, originalBase in pairs(originalBases) do
        if snapKey:find(":UWESurvivalAttributeSet:", 1, true) then
            for _, pair in ipairs(SURVIVAL_REPAIR_FIELDS) do
                if snapKey:find(":" .. pair.current .. ":", 1, true) then
                    pcall(function()
                        local curA = aset[pair.current]
                        if curA then
                            curA.BaseValue = originalBase
                            snapshotsRestored = snapshotsRestored + 1
                            log(string.format("Restored %s.BaseValue -> %s (from leftover snapshot)",
                                pair.current, tostring(originalBase)))
                        end
                    end)
                    originalBases[snapKey] = nil
                    break
                end
            end
        end
    end

    local clamped = 0
    for _, pair in ipairs(SURVIVAL_REPAIR_FIELDS) do
        pcall(function()
            local curA = aset[pair.current]
            local maxA = aset[pair.max]
            if curA and maxA then
                local base    = curA.BaseValue
                local maxBase = maxA.BaseValue
                if base and maxBase and maxBase > 0 and base > maxBase then
                    curA.BaseValue = maxBase
                    curA.CurrentValue = maxBase
                    clamped = clamped + 1
                    log(string.format("Clamped corrupted %s.BaseValue (%s) down to Max (%s)",
                        pair.current, tostring(base), tostring(maxBase)))
                end
            end
        end)
    end

    if snapshotsRestored > 0 or clamped > 0 then
        log(string.format("Survival repair: %d snapshot(s) restored, %d clamped",
            snapshotsRestored, clamped))
    end
    return true
end

function Sticky.isCleaned()
    return stickyFlagsCleaned
end

function Sticky.forceClearSurvivalBlocks(keepFlags)
    -- keepFlags: optional set of flag names that must stay true (active cheats).
    keepFlags = keepFlags or {}
    local comp = Loops.getConfigComponent()
    if not comp then return false end
    local cleared = false
    pcall(function()
        local settings = comp:GetGameSettings()
        local survivalFlags = { "bInvulnerable", "bBlockOxygenConsumption", "bBlockFoodConsumption", "bBlockWaterConsumption" }
        for _, f in ipairs(survivalFlags) do
            if settings.SurvivalSettings[f] == true and not keepFlags[f] then
                settings.SurvivalSettings[f] = false
                cleared = true
            end
        end
        if cleared then
            comp:OverrideGameSettings(settings)
            log("Force-cleared stuck SurvivalSettings block flags")
        end
    end)
    return cleared
end

function Sticky.cleanStickyFlags(activeConfig)
    if stickyFlagsCleaned then return end

    -- Config: survival + crafting sticky flags (never wipe flags for cheats that are ON).
    if not pieces.config then
        local comp = Loops.getConfigComponent()
        if comp then
            pcall(function()
                local settings = comp:GetGameSettings()
                local changed = false
                local cfg = activeConfig or {}

                local flagForCheat = {
                    bBlockOxygenConsumption = cfg.Oxygen == true,
                    bBlockFoodConsumption = cfg.Hunger == true,
                    bBlockWaterConsumption = cfg.Thirst == true,
                    -- GodMode uses DamageMultiplier, not bInvulnerable; always clear leftover invuln.
                    bInvulnerable = false,
                }

                local survivalFlags = { "bInvulnerable", "bBlockOxygenConsumption", "bBlockFoodConsumption", "bBlockWaterConsumption" }
                for _, f in ipairs(survivalFlags) do
                    if settings.SurvivalSettings[f] == true and not flagForCheat[f] then
                        settings.SurvivalSettings[f] = false
                        changed = true
                    end
                end

                if settings.CraftingSettings.bEnableNoCost == true and cfg.NoCost ~= true then
                    settings.CraftingSettings.bEnableNoCost = false
                    changed = true
                    log("Cleared stuck bEnableNoCost")
                end

                if changed then
                    comp:OverrideGameSettings(settings)
                    log("Cleared stuck survival/crafting config flags")
                end
            end)
            pieces.config = true
        end
    end

    -- CheatManager: legacy tags
    if not pieces.cheatManager then
        local pc = nil
        pcall(function() pc = UEHelpers:GetPlayerController() end)
        if isValid(pc) and isValid(pc.CheatManager) then
            local legacyTags = {
                "Cheat.GodMode", "Cheat.NoSuffocate", "Cheat.NoStarve",
                "Cheat.NoDehydrate", "Cheat.Invisible"
            }
            for _, tag in ipairs(legacyTags) do
                local fn = nil
                pcall(function() fn = FName(tag) end)
                if fn then
                    local hasIt = false
                    pcall(function() hasIt = pc.CheatManager:HasTag({ TagName = fn }) end)
                    if hasIt then
                        pcall(function()
                            local lib = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
                            if isValid(lib) then
                                lib:ExecuteConsoleCommand(pc, "RemoveTag " .. tag, nil)
                                log("Removed stuck legacy tag: " .. tag)
                            end
                        end)
                    end
                end
            end
            pieces.cheatManager = true
        end
    end

    -- Health: DamageMultiplier restore
    if not pieces.health then
        local hset = Loops.getPlayerHealthAttributeSet()
        if isValid(hset) then
            local restoredFromSnapshot = false
            for snapKey, originalBase in pairs(originalBases) do
                if snapKey:sub(1, #GODMODE_SNAPSHOT_KEY_PREFIX) == GODMODE_SNAPSHOT_KEY_PREFIX then
                    pcall(function()
                        local a = hset.DamageMultiplier
                        if a then
                            a.BaseValue = originalBase
                            a.CurrentValue = originalBase
                            log(string.format("Restored DamageMultiplier.BaseValue -> %s (from leftover snapshot)",
                                tostring(originalBase)))
                            restoredFromSnapshot = true
                        end
                    end)
                    originalBases[snapKey] = nil
                end
            end
            if not restoredFromSnapshot then
                local ok, base = pcall(function() return hset.DamageMultiplier.BaseValue end)
                if ok and base ~= nil and base < 1.0 then
                    Loops.setAttributeBase(Loops.getPlayerHealthAttributeSet, "DamageMultiplier", 1.0)
                    log(string.format("Reset stuck DamageMultiplier (%s) to 1.0", tostring(base)))
                end
            end
            pieces.health = true
        end
    end

    -- Survival: base repair
    if not pieces.survival then
        local sset = Loops.getPlayerAttributeSet("UWESurvivalAttributeSet")
        if isValid(sset) then
            repairSurvivalBaseValues()
            pieces.survival = true
        end
    end

    if pieces.config and pieces.cheatManager and pieces.health and pieces.survival then
        stickyFlagsCleaned = true
        log("Sticky flag cleanup complete")
    else
        if not incompleteLogged then
            log("Sticky flag cleanup incomplete — will retry")
            incompleteLogged = true
        end
        -- silent retry thereafter
    end
end

return Sticky
