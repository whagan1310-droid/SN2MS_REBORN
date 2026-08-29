-- Apply / toggle handlers for built-in Cheat Toggles.
-- IMPROVEMENTS:
--   - Command OFF: use offTag when present (UnFreezeTime); do NOT re-fire
--     fire-and-forget commands (UnlockAllRecipes / UnlimitedPower) on OFF
--   - FastBuild uses onValue/offValue (value mode)

local UEHelpers = require("UEHelpers")
local CheatDefs = require("cheats.defs")
local Loops = require("cheats.loops")

local Apply = {}

local isValid = Loops.isValid
local log = Loops.log
local refillState = Loops.refillState
local originalBases = Loops.originalBases
local GODMODE_SNAPSHOT_KEY_PREFIX = Loops.GODMODE_SNAPSHOT_KEY_PREFIX

local defByKey = {}
for _, def in ipairs(CheatDefs) do
    defByKey[def.key] = def
end
Apply.defByKey = defByKey

local function showNotification(message, duration)
    duration = duration or 2000
    pcall(function()
        local pc = UEHelpers:GetPlayerController()
        local wbLib   = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
        local uwClass = StaticFindObject("/Script/UMG.UserWidget")
        local canvasCl = StaticFindObject("/Script/UMG.CanvasPanel")
        local textCl  = StaticFindObject("/Script/UMG.TextBlock")
        local imgCl   = StaticFindObject("/Script/UMG.Image")

        local root = wbLib:Create(pc, uwClass, pc)
        root.WidgetTree.RootWidget = StaticConstructObject(canvasCl, root)

        local bg = StaticConstructObject(imgCl, root)
        bg:SetColorAndOpacity({ R = 0.02, G = 0.04, B = 0.08, A = 0.85 })
        local bgs = root.WidgetTree.RootWidget:AddChildToCanvas(bg)
        bgs:SetAnchors({ Minimum = { X = 0.30, Y = 0.02 }, Maximum = { X = 0.70, Y = 0.06 } })
        bgs:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })

        local ac = StaticConstructObject(imgCl, root)
        ac:SetColorAndOpacity({ R = 0.00, G = 0.80, B = 1.00, A = 1.00 })
        local acs = root.WidgetTree.RootWidget:AddChildToCanvas(ac)
        acs:SetAnchors({ Minimum = { X = 0.30, Y = 0.06 }, Maximum = { X = 0.70, Y = 0.063 } })
        acs:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })

        local tt = StaticConstructObject(textCl, root)
        tt:SetText(FText(message))
        tt:SetColorAndOpacity({ SpecifiedColor = { R = 0.00, G = 0.85, B = 1.00, A = 1.00 }, ColorUseRule = 0 })
        local ts = root.WidgetTree.RootWidget:AddChildToCanvas(tt)
        ts:SetAnchors({ Minimum = { X = 0.50, Y = 0.04 }, Maximum = { X = 0.50, Y = 0.04 } })
        ts:SetAlignment({ X = 0.5, Y = 0.5 }); ts:SetAutoSize(true)

        root:AddToViewport(600)
        if ExecuteWithDelay then
            ExecuteWithDelay(duration, function()
                ExecuteInGameThread(function()
                    if root and root:IsValid() then
                        root:RemoveFromViewport()
                    end
                end)
            end)
        end
    end)
end

local function safeCall(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        log("ERROR: " .. tostring(label) .. ": " .. tostring(err))
    end
    return ok
end

-- ── PC + Kismet ────────────────────────────────────────────────
local PLAYER_CONTROLLER_CLASSES = {
    "SN2PlayerController",
    "BP_SN2PlayerController_C",
    "PlayerController"
}
local _confirmedPCClass = nil
local _cheatManagerConfirmed = false
local _kismetLibConfirmed = false
local _cachedPC = nil
local _cachedPCExpiry = 0
local PC_CACHE_MS = 2000
local _cachedLib = nil
local FNameCache = {}

local function _now_ms()
    return math.floor(os.clock() * 1000)
end

local function tagFName(t)
    local fn = FNameCache[t]
    if not fn then
        local ok, made = pcall(function() return FName(t) end)
        if ok then fn = made; FNameCache[t] = fn end
    end
    return fn
end

function Apply.GetPlayerControllerFresh(forceRefresh)
    if not forceRefresh then
        local pc = _cachedPC
        if pc and isValid(pc) and isValid(pc.CheatManager) and _now_ms() < _cachedPCExpiry then
            return pc
        end
    end

    local pc = nil
    safeCall("GetPC", function()
        pc = UEHelpers.GetPlayerController()
        if not isValid(pc) then pc = nil end
        if pc then
            if not pc.CheatManager then
                log("ERROR: PlayerController.CheatManager is nil")
                pc = nil
            elseif not isValid(pc.CheatManager) then
                log("WARNING: PlayerController.CheatManager not valid yet")
                pc = nil
            else
                if not _cheatManagerConfirmed then
                    log("CheatManager confirmed valid")
                    _cheatManagerConfirmed = true
                end
            end
        end
    end)

    if not pc and _confirmedPCClass then
        safeCall("GetPC:cached", function()
            local p = FindFirstOf(_confirmedPCClass)
            if isValid(p) and isValid(p.CheatManager) then
                pc = p
            end
        end)
        if not pc then _confirmedPCClass = nil end
    end

    if not pc then
        for _, className in ipairs(PLAYER_CONTROLLER_CLASSES) do
            safeCall("GetPC:FindFirst:" .. className, function()
                local p = FindFirstOf(className)
                if isValid(p) and isValid(p.CheatManager) then
                    pc = p
                    _confirmedPCClass = className
                    if not _cheatManagerConfirmed then
                        log(string.format("CheatManager confirmed valid (via '%s')", className))
                        _cheatManagerConfirmed = true
                    end
                end
            end)
            if pc then break end
        end
    end

    if pc then
        _cachedPC = pc
        _cachedPCExpiry = _now_ms() + PC_CACHE_MS
    else
        _cachedPC = nil
        _cachedPCExpiry = 0
    end
    return pc
end

local function GetKismetLibFresh()
    if _cachedLib and isValid(_cachedLib) then return _cachedLib end
    local lib = nil
    safeCall("GetKismetLib", function()
        lib = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        if not isValid(lib) then lib = nil end
        if lib and not _kismetLibConfirmed then
            log("KismetSystemLibrary confirmed valid")
            _kismetLibConfirmed = true
        end
    end)
    _cachedLib = lib
    return lib
end

function Apply.isPlayerInWorld()
    if _cachedPC and isValid(_cachedPC) then return true end
    local inWorld = false
    safeCall("isPlayerInWorld", function()
        local classesToTry = _confirmedPCClass and { _confirmedPCClass } or PLAYER_CONTROLLER_CLASSES
        for _, className in ipairs(classesToTry) do
            local pc = FindFirstOf(className)
            if isValid(pc) then inWorld = true; break end
        end
    end)
    return inWorld
end

function Apply.sendConsoleCommand(command)
    if not command or type(command) ~= "string" or command == "" then return false end
    local executed = false
    safeCall("sendConsoleCommand", function()
        local lib = GetKismetLibFresh()
        if not lib then return end
        local pc = Apply.GetPlayerControllerFresh()
        if not pc then return end
        lib:ExecuteConsoleCommand(pc, command, nil)
        log(string.format("Executed: %s", command))
        executed = true
    end)
    return executed
end

local function checkHasTag(pc, tag)
    if not pc or not pc.CheatManager then return false end
    if not isValid(pc.CheatManager) then return false end
    local fn = tagFName(tag)
    if not fn then return false end
    local ok, result = pcall(function()
        return pc.CheatManager:HasTag({ TagName = fn })
    end)
    return ok and result == true
end
Apply.checkHasTag = checkHasTag

-- ── Mode handlers ──────────────────────────────────────────────
local function toggleHealth(key, enable)
    local hset = Loops.getPlayerHealthAttributeSet()
    if not isValid(hset) then
        showNotification("Player not ready — try again in a moment")
        log("WARNING: toggleHealth: no health attribute set found")
        return false
    end

    local snapKey = Loops.godmodeSnapshotKey()
    if not snapKey then
        showNotification("Player not ready — try again in a moment")
        return false
    end

    if enable then
        if originalBases[snapKey] == nil then
            local ok, base = pcall(function() return hset.DamageMultiplier.BaseValue end)
            if ok and base ~= nil then originalBases[snapKey] = base end
        end
        -- Snapshot Base for restore; set Current=0 and Base=0 while active (invuln needs Base).
        local written = Loops.setAttributeBase(Loops.getPlayerHealthAttributeSet, "DamageMultiplier", 0.0)
        if written == nil then
            Loops.invalidateAttrCache(Loops.GODMODE_CACHE_KEY)
            showNotification("God Mode toggle failed — retry")
            return false
        end
        refillState[key] = enable
        Loops.ensureGodModeLoop()
        showNotification("God Mode Enabled")
        log(string.format("God Mode ON: snapshot=%s, DamageMultiplier set to 0.0",
            tostring(originalBases[snapKey])))
    else
        local original = originalBases[snapKey]
        local restoreValue = (original ~= nil) and original or 1.0
        local written = Loops.setAttributeBase(Loops.getPlayerHealthAttributeSet, "DamageMultiplier", restoreValue)
        if written == nil then
            Loops.invalidateAttrCache(Loops.GODMODE_CACHE_KEY)
            showNotification("God Mode toggle failed — retry")
            return false
        end
        for k in pairs(originalBases) do
            if k:sub(1, #GODMODE_SNAPSHOT_KEY_PREFIX) == GODMODE_SNAPSHOT_KEY_PREFIX then
                originalBases[k] = nil
            end
        end
        refillState[key] = enable
        showNotification("God Mode Disabled")
        log(string.format("God Mode OFF: BaseValue restored to %s", tostring(restoreValue)))
    end
    return true
end

local function setSurvivalBlockFlag(flagName, enable)
    if not flagName or flagName == "" then return false end
    local comp = Loops.getConfigComponent()
    if not comp then return false end
    local ok = false
    pcall(function()
        local settings = comp:GetGameSettings()
        if not settings or not settings.SurvivalSettings then return end
        -- Mutate nested field in place (UE4SS struct copy quirks).
        settings.SurvivalSettings[flagName] = enable and true or false
        comp:OverrideGameSettings(settings)
        local verify = comp:GetGameSettings()
        local got = verify and verify.SurvivalSettings and verify.SurvivalSettings[flagName]
        ok = (got == true) == (enable == true)
        if not ok then
            -- Retry once with full struct rewrite.
            settings = comp:GetGameSettings()
            local ss = settings.SurvivalSettings
            ss[flagName] = enable and true or false
            settings.SurvivalSettings = ss
            comp:OverrideGameSettings(settings)
            verify = comp:GetGameSettings()
            got = verify and verify.SurvivalSettings and verify.SurvivalSettings[flagName]
            ok = (got == true) == (enable == true)
        end
        log(string.format("SurvivalSettings.%s = %s (verify=%s)",
            flagName, tostring(enable), tostring(got)))
    end)
    return ok
end

local function clearSurvivalBlockFlag(flagName)
    if flagName and flagName ~= "" then
        return setSurvivalBlockFlag(flagName, false)
    end
    local comp = Loops.getConfigComponent()
    if not comp then return false end
    local cleared = false
    pcall(function()
        local settings = comp:GetGameSettings()
        local flags = { "bBlockOxygenConsumption", "bBlockFoodConsumption", "bBlockWaterConsumption", "bInvulnerable" }
        for _, f in ipairs(flags) do
            if settings.SurvivalSettings[f] == true then
                settings.SurvivalSettings[f] = false
                cleared = true
            end
        end
        if cleared then
            comp:OverrideGameSettings(settings)
            log("Cleared SurvivalSettings block flags (restore normal drain)")
        end
    end)
    return cleared
end

local function toggleRefill(key, enable, def)
    local className = def.refillAttrSet or "UWESurvivalAttributeSet"
    local blockFlag = def.survivalBlock
    local actorClass = def.refillActorClass

    -- Stop refill writes BEFORE clearing the block so we don't race a top-up.
    if not enable then
        refillState[key] = false
    end

    -- Survival drain: set ONLY this cheat's block flag (never wipe siblings).
    if blockFlag then
        setSurvivalBlockFlag(blockFlag, enable)
    elseif not enable and not actorClass then
        clearSurvivalBlockFlag(nil)
    end

    if enable then
        refillState[key] = true
        Loops.ensureRefillLoop(key, def.refillCurrent, def.refillMax, def.refillAttrSet, actorClass)
        -- One immediate top-up so the bar moves without waiting for the loop.
        pcall(function()
            local aset = select(1, Loops.getActorAttributeSet(actorClass, className, "refill:" .. key .. ":" .. className))
            if not isValid(aset) then return end
            local curA = aset[def.refillCurrent]
            local maxA = aset[def.refillMax]
            if curA and maxA then
                local maxVal = maxA.CurrentValue
                if not maxVal or maxVal <= 0 then maxVal = maxA.BaseValue end
                if maxVal and maxVal > 0 then
                    curA.CurrentValue = maxVal
                end
            end
        end)
        showNotification(def.title .. " Enabled")
        log(string.format("%s: refill loop ON%s", def.title,
            blockFlag and (" + " .. blockFlag) or (actorClass and (" @ " .. actorClass) or "")))
    else
        -- Do NOT restore BaseValue snapshots for survival attrs. Snapshotting a
        -- full bar then writing Base back pins GAS Current to Max → never drains.
        Loops.discardRefillSnapshots(key, def.refillCurrent, def.refillAttrSet)
        Loops.invalidateAttrCache("refill:" .. key .. ":" .. className)
        showNotification(def.title .. " Disabled")
        log(string.format("%s: refill loop OFF (drain restored)", def.title))
    end
    return true
end

local function togglePerception(key, enable)
    local player = nil
    pcall(function() player = UEHelpers:GetPlayer() end)
    if isValid(player) then
        local stim = player.AIPerceptionStimuliSourceComponent
        if isValid(stim) then
            if enable then
                pcall(function() stim:UnregisterFromPerceptionSystem() end)
                Loops.wipeAIMemory()
            else
                pcall(function() stim:RegisterWithPerceptionSystem() end)
            end
            refillState[key] = enable
            showNotification("Invisible " .. (enable and "Enabled" or "Disabled"))
            log(string.format("Invisible: perception %s", enable and "unregistered" or "registered"))
            return true
        end
    end
    showNotification("Player not found")
    log("WARNING: togglePerception: player or stimuli component not found")
    return false
end

local function togglePerceptionVehicle(key, enable)
    local tad = nil
    pcall(function() tad = FindFirstOf("SN2Tadpole") end)
    if isValid(tad) then
        local stim = tad.AIPerceptionStimuliSourceComponent
        if isValid(stim) then
            if enable then
                pcall(function() stim:UnregisterFromPerceptionSystem() end)
                Loops.wipeAIMemory()
            else
                pcall(function() stim:RegisterWithPerceptionSystem() end)
            end
            refillState[key] = enable
            showNotification("Tadpole Invisibility " .. (enable and "Enabled" or "Disabled"))
            log(string.format("TadpoleInvisible: perception %s", enable and "unregistered" or "registered"))
            return true
        end
        showNotification("Tadpole perception component not found")
        return false
    end
    showNotification("Tadpole not found")
    log("WARNING: togglePerceptionVehicle: Tadpole not found")
    return false
end

local function actionRecallTadpole()
    local pc = Apply.GetPlayerControllerFresh()
    if not (isValid(pc) and isValid(pc.Pawn)) then
        showNotification("Player not found")
        return false
    end
    local tadpole = nil
    pcall(function() tadpole = FindFirstOf("SN2Tadpole") end)
    if not isValid(tadpole) then
        showNotification("Tadpole not found. Must be within ~150m.")
        return false
    end
    local playerLoc = pc.Pawn:K2_GetActorLocation()
    local forward = pc.Pawn:GetActorForwardVector()
    local targetLoc = {
        X = playerLoc.X + (forward.X * 600),
        Y = playerLoc.Y + (forward.Y * 600),
        Z = playerLoc.Z + (forward.Z * 600),
    }
    pcall(function() tadpole:K2_SetActorLocation(targetLoc, false, {}, false) end)
    showNotification("Tadpole Recalled to player's position.")
    return true
end

local function actionTeleportToTadpole()
    local pc = Apply.GetPlayerControllerFresh()
    if not (isValid(pc) and isValid(pc.Pawn)) then
        showNotification("Player not found")
        return false
    end

    local pingSys = nil
    pcall(function() pingSys = FindFirstOf("UWEPingSystemComponent") end)
    if isValid(pingSys) and pingSys.ActivePings then
        local tadpoleLoc = nil
        pcall(function()
            pingSys.ActivePings:ForEach(function(_, item)
                local ping = (item and item.get) and item:get() or item
                if ping and not tadpoleLoc then
                    local ok, display = pcall(function() return ping.DisplayName:ToString() end)
                    if ok and display and string.find(string.lower(display), "tadpole", 1, true) then
                        tadpoleLoc = ping.Location
                    end
                end
            end)
        end)
        if tadpoleLoc then
            pcall(function()
                pc.Pawn:K2_SetActorLocation(
                    { X = tadpoleLoc.X, Y = tadpoleLoc.Y, Z = tadpoleLoc.Z + 150 },
                    false, {}, false
                )
            end)
            showNotification("Teleported player to Tadpole")
            return true
        end
    end

    local tadpole = nil
    pcall(function() tadpole = FindFirstOf("SN2Tadpole") end)
    if not isValid(tadpole) then
        showNotification("Tadpole not found")
        return false
    end
    local tLoc = tadpole:K2_GetActorLocation()
    local forward = tadpole:GetActorForwardVector()
    local targetLoc = {
        X = tLoc.X + (forward.X * 400),
        Y = tLoc.Y + (forward.Y * 400),
        Z = tLoc.Z + (forward.Z * 400),
    }
    pcall(function() pc.Pawn:K2_SetActorLocation(targetLoc, false, {}, false) end)
    showNotification("Teleported player to Tadpole")
    return true
end

local function applySwimSpeed(def, label)
    local speed = def.valueMap and def.valueMap[label]
    if type(speed) ~= "number" then return false end
    local actor = nil
    if def.target == "tadpole" then
        pcall(function() actor = FindFirstOf("SN2Tadpole") end)
        if not isValid(actor) then
            showNotification("No Tadpole nearby")
            return false
        end
    else
        pcall(function() actor = UEHelpers:GetPlayer() end)
        if not isValid(actor) then
            showNotification("Player not found")
            return false
        end
    end

    -- Prefer CharMoveComp.MaxSwimSpeed (same path as Tadpole_Chassis_Boost).
    -- SetBaseSwimSpeed on MovementSetComponent has caused hard crashes after swim.
    local comp = nil
    pcall(function() comp = actor.CharMoveComp end)
    if not isValid(comp) then
        pcall(function() comp = actor.CharacterMovement end)
    end
    if isValid(comp) then
        local ok = pcall(function() comp.MaxSwimSpeed = speed end)
        if ok then
            showNotification((def.title or "Speed") .. ": " .. tostring(label))
            log(string.format("%s → %s (MaxSwimSpeed=%.1f)", def.title, tostring(label), speed))
            return true
        end
    end

    -- Fallback only if move comp missing (logged; still avoid if possible)
    local mset = actor.MovementSetComponent
    if isValid(mset) then
        log("WARNING: MaxSwimSpeed path unavailable; skipping SetBaseSwimSpeed (crash-prone)")
        showNotification("Swim speed apply failed — move component missing")
    else
        showNotification("Movement component not found")
    end
    return false
end

local function toggleCraftingConfig(key, enable)
    local comp = Loops.getConfigComponent()
    if comp then
        pcall(function()
            local settings = comp:GetGameSettings()
            settings.CraftingSettings.bEnableNoCost = enable
            comp:OverrideGameSettings(settings)
        end)
        refillState[key] = enable
        showNotification("No Cost " .. (enable and "Enabled" or "Disabled"))
        log(string.format("No Cost: bEnableNoCost set to %s", tostring(enable)))
        return true
    end
    showNotification("Config not available")
    log("WARNING: toggleCraftingConfig: config component not found")
    return false
end

function Apply.runAction(key)
    local def = defByKey[key]
    if not def or def.mode ~= "action" then return false end
    if key == "RecallTadpole" then return actionRecallTadpole() end
    if key == "TeleportToTadpole" then return actionTeleportToTadpole() end
    return false
end

function Apply.executeCheatCommand(key, enable, Config, previousConfig)
    local def = defByKey[key]
    if not def then return false end
    local mode = def.mode
    local tag = def.tag

    if mode == "health" then
        return toggleHealth(key, enable)
    elseif mode == "refill" then
        return toggleRefill(key, enable, def)
    elseif mode == "perception" then
        return togglePerception(key, enable)
    elseif mode == "perception_vehicle" then
        return togglePerceptionVehicle(key, enable)
    elseif mode == "action" then
        -- Actions are fire-and-forget; Config should stay false.
        if enable then
            Apply.runAction(key)
        end
        if Config then Config[key] = false end
        if previousConfig then previousConfig[key] = false end
        return true
    elseif mode == "config_craft" then
        return toggleCraftingConfig(key, enable)
    elseif mode == "tag" then
        local pc = Apply.GetPlayerControllerFresh()
        if not pc then
            showNotification("Player not found")
            return false
        end
        local currentState = checkHasTag(pc, tag)
        if currentState == enable then
            if Config then Config[key] = enable end
            if previousConfig then previousConfig[key] = enable end
            return true
        end
        if enable then
            return Apply.sendConsoleCommand(string.format("AddTag %s", tag))
        else
            return Apply.sendConsoleCommand(string.format("RemoveTag %s", tag))
        end
    elseif mode == "command" then
        -- IMPROVEMENT: OFF uses offTag when present; fireOnOff re-fires same cmd (Fog)
        if not enable then
            if def.offTag then
                return Apply.sendConsoleCommand(def.offTag)
            end
            if def.fireOnOff then
                return Apply.sendConsoleCommand(tag)
            end
            -- UnlockAllRecipes / UnlimitedPower / etc.: OFF is a no-op success
            return true
        end
        return Apply.sendConsoleCommand(tag)
    elseif mode == "value" then
        -- FastBuild: onValue/offValue
        if enable then
            return Apply.sendConsoleCommand(string.format("%s %s", tag, def.onValue or "1"))
        else
            return Apply.sendConsoleCommand(string.format("%s %s", tag, def.offValue or "0"))
        end
    end
    return false
end

local isApplying = false
local syncSuppressed = false

function Apply.isSyncSuppressed()
    return syncSuppressed
end

function Apply.applyChanges(Config, previousConfig, initialSync)
    if isApplying then return end
    isApplying = true
    syncSuppressed = true

    local pc = Apply.GetPlayerControllerFresh()
    if not pc then
        isApplying = false
        syncSuppressed = false
        return
    end

    for key, value in pairs(Config) do
        if previousConfig[key] ~= value then
            local def = defByKey[key]
            if def and (def.mode == "rotator" or def.mode == "rotator_swim") then
                if def.mode == "rotator_swim" then
                    if type(value) == "string" and value ~= "" then
                        log(string.format("Swim rotator: %s selected %q", def.title, value))
                        local success = applySwimSpeed(def, value)
                        if success then
                            previousConfig[key] = value
                            log(string.format("Applied: %s → %s", def.title, value))
                        end
                    end
                else
                    local cmdMap = def.commandMap
                    if cmdMap and type(value) == "string" and value ~= "" and cmdMap[value] then
                        log(string.format("Rotator: %s selected %q", def.title, value))
                        local success = Apply.sendConsoleCommand(cmdMap[value])
                        if success then
                            previousConfig[key] = value
                            log(string.format("Applied: %s → %s", def.title, value))
                        end
                    end
                end
            elseif initialSync and not value then
                previousConfig[key] = false
            else
                local success = Apply.executeCheatCommand(key, value, Config, previousConfig)
                if success then
                    previousConfig[key] = value
                    log(string.format("Applied: %s = %s", def and def.title or key, tostring(value)))
                end
            end
        end
    end

    isApplying = false
    syncSuppressed = false
end

return Apply
