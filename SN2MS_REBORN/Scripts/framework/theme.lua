-- GlassTint theme helpers (Tier B). Vanilla is a no-op.
local Theme = {}

local CYAN = { R = 0.35, G = 0.85, B = 0.95, A = 1.0 }

local function log(msg)
    print(string.format("[SN2MS_REBORN] %s\n", msg))
end

local function class_name(obj)
    if not obj or not obj:IsValid() then return "" end
    local ok, c = pcall(function() return obj:GetClass() end)
    if not (ok and c and c:IsValid()) then return "" end
    local ok2, n = pcall(function() return c:GetFName():ToString() end)
    return (ok2 and n) or ""
end

local function walk(widget, depth, visit)
    if not widget or not widget:IsValid() or depth > 8 then return end
    visit(widget)
    local ok, count = pcall(function() return widget:GetChildrenCount() end)
    if not ok or not count then return end
    for i = 0, count - 1 do
        local okc, child = pcall(function() return widget:GetChildAt(i) end)
        if okc and child then walk(child, depth + 1, visit) end
    end
end

--- Apply best-effort glass/cyan accents to the injected Mods tab.
function Theme.ApplyGlassTintToModsTab(newTab, screen)
    if not newTab or not newTab:IsValid() then return end
    local tinted = 0

    pcall(function()
        if newTab.SetRenderOpacity then
            newTab:SetRenderOpacity(0.97)
            tinted = tinted + 1
        end
    end)

    walk(newTab, 0, function(w)
        local cn = class_name(w)
        if cn == "CommonTextBlock" or cn == "TextBlock" then
            pcall(function()
                w.ColorAndOpacity = CYAN
                tinted = tinted + 1
            end)
        elseif cn == "Border" or cn == "Image" then
            pcall(function()
                if w.SetRenderOpacity then w:SetRenderOpacity(0.85) end
                tinted = tinted + 1
            end)
        end
    end)

    if screen and screen:IsValid() then
        pcall(function()
            local side = screen.SidePanel_CommonTextBlock
            if side and side:IsValid() then
                side.ColorAndOpacity = CYAN
            end
        end)
    end

    log(string.format("GlassTint: applied accents (%d property touches)", tinted))
end

function Theme.GetUITheme(API)
    local v = API.GetValue("SN2MS_REBORN", "UITheme", "Vanilla")
    if v == "GlassTint" then return "GlassTint" end
    return "Vanilla"
end

return Theme
