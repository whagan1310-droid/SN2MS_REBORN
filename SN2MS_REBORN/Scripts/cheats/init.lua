-- Built-in Cheat Toggles entry point for SN2 Mod Settings Framework.
-- Loaded via require("cheats.init") from Scripts/main.lua when builtin cheats are active.

local UEHelpers = require("UEHelpers")
local ConfigManager = require("bridge.ModConfig")
local CheatDefs = require("cheats.defs")
local Sticky = require("cheats.sticky")
local Loops = require("cheats.loops")
local Apply = require("cheats.apply")

local MOD_NAME = "CheatToggles"
local MOD_VERSION = "1.0.2"
local MOD_DISPLAY = "Cheat Toggles"

local log = Loops.log
local refillState = Loops.refillState
local isValid = Loops.isValid

local function safeCall(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        log("ERROR: " .. tostring(label) .. ": " .. tostring(err))
    end
    return ok
end

-- ── ConfigManager ──────────────────────────────────────────────
local ConfigLib = ConfigManager.Setup(
    { name = MOD_NAME, display = MOD_DISPLAY, version = MOD_VERSION },
    CheatDefs
)

-- SharedVariable prefix: SN2ModSettings/CheatToggles/...
local Config = {}
local previousConfig = {}
local _lastDesyncLogTime = {}
local tagSyncCounter = 0
local TAG_SYNC_EVERY_N_TICKS = 10
local MAIN_LOOP_INTERVAL_MS = 1500

local isGameReady = false
local hasRestoredOnce = false
local gameReadyCheckCount = 0
local skyboxFixApplied = false
local skyboxFixAttempts = 0

for _, def in ipairs(CheatDefs) do
    if def.mode == "rotator" or def.mode == "rotator_swim" then
        Config[def.key] = ""
        previousConfig[def.key] = ""
    elseif def.mode == "action" then
        Config[def.key] = false
        previousConfig[def.key] = false
    else
        Config[def.key] = false
        previousConfig[def.key] = false
    end

    if def.mode == "refill" or def.mode == "health" or def.mode == "perception"
       or def.mode == "perception_vehicle" then
        if refillState[def.key] == nil then refillState[def.key] = false end
    end
end

if ConfigLib:WriteManifest() then
    log("Manifest written")
else
    log("ERROR: FAILED to write manifest file")
end

local function LoadFromSharedVariable()
    return ConfigLib:UpdateConfig(Config)
end

local function readSavedConfig()
    return ConfigLib:ReadSavedConfig()
end

local function writeSavedConfig(data)
    return ConfigLib:WriteSavedConfig(data)
end

local function loadSavedConfigWithTypeCheck()
    local data = readSavedConfig()
    if not data then return false end
    local changed = false
    for _, def in ipairs(CheatDefs) do
        local v = data[def.key]
        if v ~= nil then
            if def.mode == "rotator" or def.mode == "rotator_swim" then
                if type(v) == "string" and type(Config[def.key]) == "string" and Config[def.key] ~= v then
                    Config[def.key] = v
                    changed = true
                end
            else
                if type(v) ~= "boolean" then
                    v = (v and v ~= 0) and true or false
                end
                if type(v) == type(Config[def.key]) and Config[def.key] ~= v then
                    Config[def.key] = v
                    changed = true
                end
            end
        end
    end
    return changed
end

local function vanillaValueForDef(def)
    if def.mode == "rotator" or def.mode == "rotator_swim" then
        if def.options and def.options[1] ~= nil then
            return def.options[1]
        end
        return nil
    end
    -- toggles / tags / commands / actions: OFF
    return false
end

local function persistVanillaConfig(reason)
    local data = {}
    for _, def in ipairs(CheatDefs) do
        local v = vanillaValueForDef(def)
        if v == nil then v = false end
        data[def.key] = v
        Config[def.key] = v
        previousConfig[def.key] = v
        pcall(function() ConfigLib:ResetSharedVariable(def.key, v) end)
    end
    pcall(function()
        for k, on in pairs(refillState) do
            if on then refillState[k] = false end
        end
    end)
    if writeSavedConfig(data) then
        log(string.format("Cheat toggles persisted vanilla (%s)", tostring(reason or "?")))
    else
        log(string.format("Cheat toggles vanilla persist failed (%s)", tostring(reason or "?")))
    end
end

--- Force all Cheat Toggles to OFF / first rotator option so the next boot
--- (and save reload) starts from a vanilla-ish state.
local function resetCheatsOnStartup()
    local data = readSavedConfig() or {}
    local resetCount = 0
    for _, def in ipairs(CheatDefs) do
        local vanilla = vanillaValueForDef(def)
        if vanilla == nil then vanilla = false end
        local cur = data[def.key]
        if cur == nil then cur = Config[def.key] end
        if cur ~= vanilla then
            data[def.key] = vanilla
            resetCount = resetCount + 1
            log(string.format("Startup reset cheat: %s -> %s", tostring(def.title), tostring(vanilla)))
            pcall(function() ConfigLib:ResetSharedVariable(def.key, vanilla) end)
        end
    end
    if resetCount > 0 then
        log(string.format("=== Startup: resetting %d cheat(s) to vanilla ===", resetCount))
        writeSavedConfig(data)
    else
        log("No cheats needed resetting")
    end
    for _, def in ipairs(CheatDefs) do
        local vanilla = vanillaValueForDef(def)
        if vanilla == nil then vanilla = false end
        Config[def.key] = vanilla
        previousConfig[def.key] = vanilla
    end
end

local function syncTagStates(pc)
    if Apply.isSyncSuppressed() then return false end
    local changed = false
    local now = os.time()
    for _, def in ipairs(CheatDefs) do
        if def.mode == "tag" then
            local engineState = Apply.checkHasTag(pc, def.tag)
            if engineState ~= Config[def.key] then
                local lastLog = _lastDesyncLogTime[def.key] or 0
                if now - lastLog >= 30 then
                    log(string.format("DESYNC: %s — Lua had %s, engine says %s → correcting",
                        def.title, tostring(Config[def.key]), tostring(engineState)))
                    _lastDesyncLogTime[def.key] = now
                end
                Config[def.key] = engineState
                previousConfig[def.key] = engineState
                changed = true
            end
        end
    end

    if changed then
        local data = nil
        pcall(function() data = ConfigLib:ReadSavedConfig() end)
        if type(data) ~= "table" then data = {} end
        for _, def in ipairs(CheatDefs) do
            if def.mode == "tag" then
                data[def.key] = Config[def.key]
            end
        end
        pcall(function() ConfigLib:WriteSavedConfig(data) end)

        if ModRef then
            for _, def in ipairs(CheatDefs) do
                if def.mode == "tag" then
                    pcall(function() ModRef:SetSharedVariable(ConfigLib.sharedPrefix .. def.key, Config[def.key]) end)
                end
            end
        end
        log("Tag state synced with engine")
    end
    return changed
end

local function fixBlackSkybox()
    log("Sending UnFreezeTime to fix potential black skybox issue")
    Apply.sendConsoleCommand("UnFreezeTime")
end

-- ── Map unload: kill attribute writes before lobby/teardown ────
local loopsArmedForWorld = false
local needsRearmAfterMap = false
local exitVanillaDone = false

local function isLobbyOrMenuWorld()
    -- Default false: only treat as lobby when we positively see lobby/menu names.
    -- (Default-true blocked all cheat applies in-save.)
    local lobby = false
    pcall(function()
        local world = UEHelpers:GetWorld()
        if not world or not world:IsValid() then return end
        local name = tostring(world:GetName() or "")
        local path = ""
        pcall(function() path = tostring(world:GetPathName() or "") end)
        local token = path ~= "" and path or name
        if token == "" then return end
        if token:find("ClientLobby", 1, true) or token:find("MainMenu", 1, true) then
            lobby = true
        end
    end)
    return lobby
end

local function pauseCheatLoops(reason)
    loopsArmedForWorld = false
    -- After exit vanilla reset, never request a re-arm (LoadMap during quit was
    -- re-arming cheats into lobby teardown and crashing).
    if exitVanillaDone then
        needsRearmAfterMap = false
    else
        needsRearmAfterMap = true
    end
    Loops.pauseForMapTransition(reason)
end

--- Persist all Cheat Toggle positions to vanilla. Avoid live Apply/console during
--- ExitGame — SaveBeforeExit often LoadMaps to lobby next; apply+rearm there AVs.
local function resetCheatsToVanillaOnExit(reason)
    if exitVanillaDone then return end
    exitVanillaDone = true
    log(string.format("Cheat toggles -> vanilla on exit (%s)", tostring(reason or "?")))

    loopsArmedForWorld = false
    needsRearmAfterMap = false
    pcall(function()
        for k, on in pairs(refillState) do
            if on then refillState[k] = false end
        end
    end)
    pcall(function() Loops.pauseForMapTransition(tostring(reason or "exit")) end)

    -- Toggle positions only (disk + SharedVariable + in-memory). No Apply.applyChanges.
    persistVanillaConfig(reason)
end

local function rearmCheatsFromConfig(reason)
    if exitVanillaDone then
        log("Skip cheat re-arm — exit vanilla reset already done")
        needsRearmAfterMap = false
        return
    end
    LoadFromSharedVariable()
    -- Clear leftover blocks only for cheats that are OFF; keep active ones.
    local keep = {}
    if Config.Oxygen == true then keep.bBlockOxygenConsumption = true end
    if Config.Hunger == true then keep.bBlockFoodConsumption = true end
    if Config.Thirst == true then keep.bBlockWaterConsumption = true end
    pcall(function() Sticky.forceClearSurvivalBlocks(keep) end)
    -- Force applyChanges to see ON→ON as a change after LoadMap cleared refillState.
    for _, def in ipairs(CheatDefs) do
        if def.mode == "refill" or def.mode == "health" or def.mode == "perception"
           or def.mode == "perception_vehicle" or def.mode == "config_craft" then
            if Config[def.key] == true then
                previousConfig[def.key] = false
            end
        end
    end
    Apply.applyChanges(Config, previousConfig, false)
    loopsArmedForWorld = true
    needsRearmAfterMap = false
    log(string.format("Re-armed cheats after map transition (%s)", tostring(reason or "?")))
end

pcall(function()
    RegisterLoadMapPreHook(function()
        pauseCheatLoops("LoadMapPre")
    end)
end)
pcall(function()
    RegisterLoadMapPostHook(function()
        pauseCheatLoops("LoadMapPost")
    end)
end)

-- Quit / Exit: clear cheat toggles so the next boot does not re-arm leftovers.
pcall(function()
    RegisterHook("/Script/Engine.KismetSystemLibrary:QuitGame", function()
        pcall(function() resetCheatsToVanillaOnExit("QuitGame") end)
    end)
end)
pcall(function()
    RegisterHook("/Game/Blueprints/UI/Lobby/WBP_SaveBeforeExitScreen.WBP_SaveBeforeExitScreen_C:ExitGame", function()
        pcall(function() resetCheatsToVanillaOnExit("SaveBeforeExitScreen:ExitGame") end)
    end)
end)
pcall(function()
    NotifyOnNewObject("/Game/Blueprints/UI/Lobby/WBP_SaveBeforeExitScreen.WBP_SaveBeforeExitScreen_C", function()
        pcall(function()
            RegisterHook("/Game/Blueprints/UI/Lobby/WBP_SaveBeforeExitScreen.WBP_SaveBeforeExitScreen_C:ExitGame", function()
                pcall(function() resetCheatsToVanillaOnExit("SaveBeforeExitScreen:ExitGame") end)
            end)
        end)
    end)
end)

-- ── Main loop ──────────────────────────────────────────────────
if LoopAsync then
    LoopAsync(MAIN_LOOP_INTERVAL_MS, function()
        ExecuteInGameThread(function()
            if not isGameReady then
                gameReadyCheckCount = gameReadyCheckCount + 1
                local pc = Apply.GetPlayerControllerFresh(true)
                if pc then
                    isGameReady = true
                    log("Game ready - player controller found")
                elseif gameReadyCheckCount > 60 then
                    isGameReady = true
                    log("Game ready (timeout failsafe)")
                end
                return
            end

            -- Lobby / unload: never re-arm refill from SharedVariables.
            if isLobbyOrMenuWorld() or not Apply.isPlayerInWorld() then
                if loopsArmedForWorld then
                    pauseCheatLoops(isLobbyOrMenuWorld() and "lobby" or "not-in-world")
                else
                    -- Clear by key only (never iterate CheatDefs here — UE4SS can
                    -- corrupt locals across ExecuteInGameThread boundaries).
                    pcall(function()
                        for k, v in pairs(refillState) do
                            if v then refillState[k] = false end
                        end
                    end)
                end
                return
            end

            -- Back in a save world after LoadMap: UI/SharedVar may still say ON while
            -- refillState was cleared — re-apply so Oxygen/Hunger/Thirst actually run.
            if needsRearmAfterMap and hasRestoredOnce then
                safeCall("rearmAfterMap", function()
                    rearmCheatsFromConfig("post-lobby")
                end)
            end

            if not skyboxFixApplied then
                skyboxFixAttempts = skyboxFixAttempts + 1
                if Apply.isPlayerInWorld() then
                    log("Player is in world - applying skybox fix")
                    fixBlackSkybox()
                    skyboxFixApplied = true
                elseif skyboxFixAttempts > 40 then
                    log("Skybox fix timeout - applying anyway")
                    fixBlackSkybox()
                    skyboxFixApplied = true
                else
                    if skyboxFixAttempts % 10 == 1 then
                        log("Waiting for player to load into world...")
                    end
                    return
                end
            end

            if not hasRestoredOnce then
                hasRestoredOnce = true
                safeCall("restoreState", function()
                    for _, def in ipairs(CheatDefs) do
                        if def.mode == "refill" then
                            Loops.ensureRefillLoop(def.key, def.refillCurrent, def.refillMax, def.refillAttrSet)
                        end
                    end

                    local loaded = LoadFromSharedVariable()
                    if not loaded then
                        local configLoaded = loadSavedConfigWithTypeCheck()
                        if not configLoaded then
                            log("No saved config found - using defaults (all cheats OFF)")
                        end
                    end

                    -- Clean leftovers only after Config is known (don't wipe active blocks).
                    Sticky.cleanStickyFlags(Config)

                    local pc = Apply.GetPlayerControllerFresh()
                    if pc then syncTagStates(pc) end

                    local count = 0
                    for _, def in ipairs(CheatDefs) do
                        -- Only skip session-only cheats; survival/god/etc. restore from save.
                        local shouldSkip = def.resetOnStartup == true
                        if shouldSkip then
                            if def.mode == "rotator" or def.mode == "rotator_swim" then
                                Config[def.key] = ""
                                previousConfig[def.key] = ""
                            else
                                Config[def.key] = false
                                previousConfig[def.key] = false
                            end
                        elseif def.mode == "rotator" or def.mode == "rotator_swim" then
                            if type(Config[def.key]) == "string" and Config[def.key] ~= "" then
                                count = count + 1
                            end
                        else
                            previousConfig[def.key] = false
                            if Config[def.key] == true then count = count + 1 end
                        end
                    end

                    if count > 0 then
                        log(string.format("=== Restoring %d enabled cheat(s) ===", count))
                        Apply.applyChanges(Config, previousConfig, true)
                        log("=== Restoration complete ===")
                    else
                        log("No cheats to restore")
                        for k, v in pairs(Config) do previousConfig[k] = v end
                    end

                    for _, def in ipairs(CheatDefs) do
                        if def.mode == "rotator" or def.mode == "rotator_swim" then
                            previousConfig[def.key] = Config[def.key]
                        end
                    end
                    loopsArmedForWorld = true
                end)
                return
            end

            if not Sticky.isCleaned() then Sticky.cleanStickyFlags(Config) end

            local pc = Apply.GetPlayerControllerFresh()
            if pc then
                if LoadFromSharedVariable() then
                    for _, def in ipairs(CheatDefs) do
                        if def.mode == "refill" or def.mode == "health" or def.mode == "perception"
                           or def.mode == "perception_vehicle" or def.mode == "config_craft" then
                            refillState[def.key] = Config[def.key]
                        end
                    end
                    Apply.applyChanges(Config, previousConfig, false)
                    loopsArmedForWorld = true
                end
            end

            tagSyncCounter = tagSyncCounter + 1
            if tagSyncCounter >= TAG_SYNC_EVERY_N_TICKS then
                tagSyncCounter = 0
                if pc then syncTagStates(pc) end
            end
        end)
    end)
end

resetCheatsOnStartup()

-- Re-apply Tadpole invisibility / invalidate power cache when a Tadpole streams in.
pcall(function()
    NotifyOnNewObject("/Script/Subnautica2.SN2Tadpole", function(newTadpole)
        if not newTadpole then return end
        ExecuteWithDelay(500, function()
            ExecuteInGameThread(function()
                Loops.invalidateAttrCache("refill:TadpolePower:UWEMechanicalAttributeSet")
                if refillState["TadpoleInvisible"] then
                    local tad = nil
                    pcall(function() tad = (newTadpole.get and newTadpole:get()) or newTadpole end)
                    if isValid(tad) then
                        local stim = tad.AIPerceptionStimuliSourceComponent
                        if isValid(stim) then
                            pcall(function() stim:UnregisterFromPerceptionSystem() end)
                            log("Auto-reapplied Tadpole Invisibility to newly streamed Tadpole")
                        end
                    end
                end
            end)
        end)
    end)
end)

print(string.format("[SN2MS_REBORN] Built-in Cheat Toggles loaded (%d cheats)", #CheatDefs))

return {
    ConfigLib = ConfigLib,
    CheatDefs = CheatDefs,
    Config = Config,
    previousConfig = previousConfig,
}
