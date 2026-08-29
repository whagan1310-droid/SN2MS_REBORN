local ConfigManager = {}

local _dirsEnsured = {}
local function EnsureDir(path)
    local dir = path:match("(.*[/\\])")
    if not dir or _dirsEnsured[dir] then return end
    _dirsEnsured[dir] = true
    pcall(function() os.execute('mkdir "' .. dir:gsub("/", "\\") .. '" 2>nul') end)
end

function ConfigManager.Setup(modInfo, cheatDefs)
    local self = {}
    self.modInfo = modInfo
    self.cheatDefs = cheatDefs
    self.sharedPrefix = "SN2ModSettings/" .. modInfo.name .. "/"
    self.manifestPath = "./ue4ss/Mods/SN2MS_REBORN/registrations/" .. modInfo.name .. ".lua"
    self.savedPath    = "./ue4ss/Mods/SN2MS_REBORN/saved/" .. modInfo.name .. ".lua"
    self._sharedVarAvailable = false

    self.sharedKeys = {}
    for _, def in ipairs(cheatDefs) do
        self.sharedKeys[def.key] = self.sharedPrefix .. def.key
    end

    function self:WriteManifest()
        EnsureDir(self.manifestPath)
        local lines = {}
        for _, def in ipairs(self.cheatDefs) do
            if def.mode == "action" then
                -- One-shot actions: not exposed as persistent settings in the registration.
            elseif def.mode == "rotator" or def.mode == "rotator_swim" then
                local quotedOpts = {}
                for _, opt in ipairs(def.options or {}) do
                    quotedOpts[#quotedOpts + 1] = string.format("%q", opt)
                end
                local defaultVal = def.default or (def.options and def.options[1]) or ""
                table.insert(lines, string.format(
                    '        { key=%q, title=%q, type="rotator", options={%s}, default=%q, description=%q }',
                    def.key, def.title,
                    table.concat(quotedOpts, ","),
                    defaultVal,
                    def.description
                ))
            else
                table.insert(lines, string.format(
                    '        { key=%q, title=%q, type="toggle", default=false, description=%q }',
                    def.key, def.title, def.description
                ))
            end
        end

        local header = string.format('name=%q, display=%q, version=%q',
            self.modInfo.name, self.modInfo.display, self.modInfo.version)
        if self.modInfo.nexus_id and self.modInfo.nexus_id ~= "" then
            header = header .. string.format(', nexus_id=%q', self.modInfo.nexus_id)
        end

        local manifest = string.format(
            'return { %s, settings = {\n%s,\n} }\n',
            header,
            table.concat(lines, ",\n")
        )

        local f = io.open(self.manifestPath, "w")
        if f then
            pcall(function() f:write(manifest) end)
            pcall(function() f:close() end)
            return true
        end
        return false
    end

    function self:UpdateConfig(currentConfig)
        if not ModRef then
            if not self._sharedVarAvailable then
                self._sharedVarAvailable = false
            end
            return false
        end
        if not self._sharedVarAvailable then
            self._sharedVarAvailable = true
        end

        local changed = false
        local keys = self.sharedKeys
        for _, def in ipairs(self.cheatDefs) do
            local val = nil
            local sharedKey = keys[def.key]
            pcall(function()
                val = ModRef:GetSharedVariable(sharedKey)
            end)
            if val ~= nil then
                if type(val) == type(currentConfig[def.key]) and currentConfig[def.key] ~= val then
                    currentConfig[def.key] = val
                    changed = true
                end
            end
        end
        return changed
    end

    function self:ReadSavedConfig()
        local function try_read(path)
            local f = io.open(path, "r")
            if not f then return nil end
            local content = nil
            pcall(function() content = f:read("*all") end)
            pcall(function() f:close() end)
            if not content or content == "" then return nil end
            local loader = load(content)
            if not loader then return nil end
            local ok, data = pcall(loader)
            if not ok or type(data) ~= "table" then return nil end
            return data
        end
        local data = try_read(self.savedPath)
        if data then return data end
        -- Legacy CheatToggles / SN2ModSettings save location
        local legacy = "./ue4ss/Mods/SN2ModSettings/saved/" .. self.modInfo.name .. ".lua"
        return try_read(legacy)
    end

    function self:WriteSavedConfig(data)
        EnsureDir(self.savedPath)
        local f = io.open(self.savedPath, "w")
        if not f then return false end

        local success = pcall(function()
            f:write("return {\n")
            for _, def in ipairs(self.cheatDefs) do
                local value = data[def.key]
                if value == nil then
                    if def.mode == "rotator" or def.mode == "rotator_swim" then
                        value = ""
                    else
                        value = false
                    end
                end
                if def.mode == "rotator" or def.mode == "rotator_swim" then
                    f:write(string.format("    %s = %q,\n", def.key, tostring(value)))
                else
                    f:write(string.format("    %s = %s,\n", def.key, tostring(value)))
                end
            end
            f:write("}\n")
        end)

        pcall(function() f:close() end)
        return success
    end

    function self:ResetSharedVariable(key, value)
        if not ModRef then return false end
        local sharedKey = self.sharedKeys[key] or (self.sharedPrefix .. key)
        local ok = pcall(function()
            ModRef:SetSharedVariable(sharedKey, value)
        end)
        return ok
    end

    return self
end

return ConfigManager
