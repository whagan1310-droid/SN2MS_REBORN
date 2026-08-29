-- Duplicate CheatToggles detection + migration notes.
local Migrate = {}

local function log(msg)
    print(string.format("[SN2MS_REBORN] %s\n", msg))
end

local function file_exists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

--- True when the old standalone CheatToggles mod is still enabled.
function Migrate.OldCheatTogglesPresent()
    return file_exists("./ue4ss/Mods/CheatToggles/enabled.txt")
end

--- Log migration guidance once at startup.
function Migrate.RunStartupChecks(API)
    if Migrate.OldCheatTogglesPresent() then
        log("WARNING: Old CheatToggles mod is still enabled.")
        log("  Built-in cheats are DISABLED to avoid conflicts.")
        log("  Remove ue4ss/Mods/CheatToggles/ (or delete its enabled.txt), then restart.")
        return false
    end

    local saved = API.SAVED_DIR .. "CheatToggles.lua"
    if file_exists(saved) then
        log("Found saved/CheatToggles.lua — built-in cheats will reuse these values.")
    else
        log("No prior CheatToggles save — built-in cheats start at defaults.")
    end
    return true
end

return Migrate
