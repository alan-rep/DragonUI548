-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for Blizzard_AchievementUI (Hauts faits / Achievements).
-- Uses DragonUI's NoPortraitFrameTemplate nine-slice chrome + Retail tabs & dropdowns.
-- Strictly visual & taint-safe: never modifies UIPanelWindows or secure handlers.

local addon = select(2, ...)
if not addon then return end

if (select(4, GetBuildInfo()) or 0) < 50000 then return end

local _G = _G
local ipairs = ipairs
local math_floor = math.floor
local math_max = math.max
local pcall = pcall
local rawget = rawget
local strlower = string.lower
local type = type
local CreateFrame = CreateFrame
local IsAddOnLoaded = IsAddOnLoaded
local hooksecurefunc = hooksecurefunc

local AchModule = { initialized = false, applied = false }

local function localized(key)
    local strings = addon.L
    local text = type(strings) == "table" and rawget(strings, key)
    if type(text) ~= "string" or text == "" then return key end
    return text
end

if addon.RegisterModule then
    addon:RegisterModule("achievements", AchModule,
        localized("Achievements"),
        localized("Retail-style frame, tabs, and dropdowns for the Achievements window"),
        { lifecyclePrefix = "Achievements", loadOnce = true })
end

local ROCK = addon._dir .. "UI\\ui-background-rock"
local STREAK_Y, STREAK_H = 21, 43

local INPUT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local WINDOW_NINESLICE = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

local STOCK_ACH_TEXTURES = {
    "AchievementFrameBackground",
    "AchievementFrameHeaderLeft",
    "AchievementFrameHeaderRight",
    "AchievementFrameHeaderLeftDDLInset",
    "AchievementFrameHeaderRightDDLInset",
    "AchievementFrameMetalBorderLeft",
    "AchievementFrameMetalBorderRight",
    "AchievementFrameMetalBorderBottom",
    "AchievementFrameMetalBorderTop",
    "AchievementFrameMetalBorderTopLeft",
    "AchievementFrameMetalBorderTopRight",
    "AchievementFrameMetalBorderBottomLeft",
    "AchievementFrameMetalBorderBottomRight",
    "AchievementFrameWoodBorderTopLeft",
    "AchievementFrameWoodBorderTopRight",
    "AchievementFrameWoodBorderBottomLeft",
    "AchievementFrameWoodBorderBottomRight",
}

local chrome

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("achievements")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiAchHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiAchHidden = true
    tex:SetAlpha(0)
    tex:Hide()
    tex.Show = tex.Hide
end

local function hideStockArt()
    for _, name in ipairs(STOCK_ACH_TEXTURES) do
        neuterTexture(_G[name])
    end
    local header = _G.AchievementFrameHeader
    if header and header.GetRegions then
        local regions = { header:GetRegions() }
        for i = 1, #regions do
            local reg = regions[i]
            if reg and reg.GetObjectType and reg:GetObjectType() == "Texture" then
                neuterTexture(reg)
            end
        end
    end
end

local function buildNoPortraitChrome(frame)
    local c = CreateFrame("Frame", nil, frame)
    c:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    c:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)

    local rock = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    rock:SetTexture(ROCK, "REPEAT", "REPEAT")
    rock:SetHorizTile(true)
    rock:SetVertTile(true)
    rock:SetPoint("TOPLEFT", c, "TOPLEFT", 2, -STREAK_Y)
    rock:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -2, 2)
    c.rock = rock

    local streaks = frame:CreateTexture(nil, "BORDER")
    streaks:SetAtlasTexture("_UI-Frame-TopTileStreaks")
    streaks:SetHorizTile(true)
    streaks:SetHeight(STREAK_H)
    streaks:SetPoint("TOPLEFT", c, "TOPLEFT", 6, -STREAK_Y)
    streaks:SetPoint("TOPRIGHT", c, "TOPRIGHT", -2, -STREAK_Y)
    c.streaks = streaks

    local slicer = _G.DragonUI_NineSlice
    local layout = slicer and slicer.GetLayout and slicer.GetLayout("NoPortraitFrameTemplate")
    if layout then
        for _, key in ipairs(WINDOW_NINESLICE) do
            c[key] = frame:CreateTexture(nil, layout[key].layer or "OVERLAY")
        end
        slicer.ApplyLayout(c, layout)
    end

    return c
end

local function styleSearchBox(eb)
    if not eb or eb._duiAchInputSkinned then return end
    eb._duiAchInputSkinned = true

    local name = eb.GetName and eb:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right", "Mid" }) do
            neuterTexture(_G[name .. suffix])
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Mid" }) do
        neuterTexture(eb[key])
    end

    if addon.ForeverUI and addon.ForeverUI.SkinEditBox then
        addon.ForeverUI.SkinEditBox(eb, { height = 22 })
    elseif eb.SetBackdrop then
        eb:SetBackdrop(INPUT_BACKDROP)
        eb:SetBackdropColor(0, 0, 0, 0.55)
        eb:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    end
end

local function skinDropDown(dd)
    if not dd or dd._duiAchDropSkinned then return end
    dd._duiAchDropSkinned = true

    local name = dd.GetName and dd:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
            neuterTexture(_G[name .. suffix])
        end
    end

    local bg = CreateFrame("Frame", nil, dd)
    bg:EnableMouse(false)
    bg:SetFrameLevel(math_max(0, (dd:GetFrameLevel() or 1) - 1))
    bg:SetPoint("TOPLEFT", dd, "TOPLEFT", 16, -2)
    bg:SetPoint("BOTTOMRIGHT", dd, "BOTTOMRIGHT", -16, 4)
    bg:SetBackdrop(INPUT_BACKDROP)
    bg:SetBackdropColor(0, 0, 0, 0.55)
    bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    dd._duiAchDropBg = bg

    local btn = name and _G[name .. "Button"]
    if btn then
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", bg, "RIGHT", -2, 0)
        btn:SetSize(20, 20)
        local fAtlas = addon.ForeverAtlas
        if addon.ForeverUI and fAtlas and fAtlas["common-dropdown-a-button"] then
            local function setBtnTex(kind, atlasName, blend)
                local info = fAtlas[atlasName]
                if not info then return end
                btn["Set" .. kind .. "Texture"](btn, info[1])
                local t = btn["Get" .. kind .. "Texture"](btn)
                if t then
                    t:SetTexCoord(info[4], info[5], info[6], info[7])
                    if blend then t:SetBlendMode(blend) end
                end
            end
            setBtnTex("Normal", "common-dropdown-a-button")
            setBtnTex("Pushed", "common-dropdown-a-button-pressed")
            setBtnTex("Highlight", "common-dropdown-a-button-hover", "ADD")
            setBtnTex("Disabled", "common-dropdown-a-button-disabled")
        end
        btn:HookScript("OnEnter", function() bg:SetBackdropBorderColor(0.85, 0.68, 0.25, 1) end)
        btn:HookScript("OnLeave", function() bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9) end)
    end

    local text = name and _G[name .. "Text"]
    if text then
        text:ClearAllPoints()
        text:SetPoint("LEFT", bg, "LEFT", 8, 0)
        text:SetPoint("RIGHT", bg, "RIGHT", -24, 0)
        text:SetJustifyH("LEFT")
    end
end

local function isRedSkinnableButton(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if btn._duiAchBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") then
        return false
    end
    local n = btn.GetNormalTexture and btn:GetNormalTexture()
    local tex = n and n.GetTexture and n:GetTexture()
    if type(tex) == "string" and strlower(tex):find("ui%-panel%-button") then
        return true
    end
    if btn.Left and btn.Middle and btn.Right then
        local lt = btn.Left.GetTexture and btn.Left:GetTexture()
        if type(lt) == "string" and strlower(lt):find("ui%-panel%-button") then
            return true
        end
    end
    return false
end

local function dressHeader()
    if not chrome then return end
    local title = _G.AchievementFrameHeaderTitle
    if title then
        title:ClearAllPoints()
        title:SetPoint("TOP", chrome, "TOP", 0, -5)
        title:SetJustifyH("CENTER")
        if title.SetDrawLayer then title:SetDrawLayer("OVERLAY", 6) end
    end
    local points = _G.AchievementFrameHeaderPoints
    if points then
        points:ClearAllPoints()
        points:SetPoint("TOPLEFT", chrome, "TOPLEFT", 16, -5)
        points:SetJustifyH("LEFT")
        if points.SetDrawLayer then points:SetDrawLayer("OVERLAY", 6) end
    end
    local shield = _G.AchievementFrameHeaderShieldStatusIcon
    if shield then
        neuterTexture(shield)
    end
end

local function chainTabs()
    local cp = CP()
    local frame = _G.AchievementFrame
    if not (frame and chrome and cp and cp.ReskinTab) then return end

    local visible = {}
    for i = 1, 4 do
        local tab = _G["AchievementFrameTab" .. i]
        if tab and tab:IsShown() then
            if not tab._duiAchTabHooked then
                tab._duiAchTabHooked = true
                tab:HookScript("OnShow", chainTabs)
                tab:HookScript("OnHide", chainTabs)
            end
            tab._duiRelayout = chainTabs
            cp.ReskinTab(tab)
            visible[#visible + 1] = tab
        end
    end
    if #visible == 0 then return end

    local startX = cp.TAB_START_X or 11
    local gap = cp.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 768) - startX - 8
    local total = 0
    for i, tab in ipairs(visible) do
        total = total + (tab:GetWidth() or 62) + (i > 1 and gap or 0)
    end
    if total > maxStrip and #visible > 0 then
        local scale = maxStrip / total
        for _, tab in ipairs(visible) do
            local newW = math_max(54, math_floor((tab:GetWidth() or 62) * scale))
            tab:SetWidth(newW)
            local text = _G[tab:GetName() .. "Text"]
            if text then
                text:SetWidth(math_max(28, newW - 16))
            end
        end
    end

    local prev
    for _, tab in ipairs(visible) do
        tab:ClearAllPoints()
        if prev then
            tab:SetPoint("TOPLEFT", prev, "TOPRIGHT", gap, 0)
        else
            tab:SetPoint("TOPLEFT", chrome, "BOTTOMLEFT", startX, 2)
        end
        prev = tab
    end
end

local function polishAchievements(frame)
    local cp = CP()
    hideStockArt()
    if chrome and cp and cp.TintWindowChrome then
        cp.TintWindowChrome(chrome)
    end
    dressHeader()
    if _G.AchievementFrameFilterDropDown then
        skinDropDown(_G.AchievementFrameFilterDropDown)
    end
    if _G.AchievementFrameSearchBox then
        styleSearchBox(_G.AchievementFrameSearchBox)
    end
    if frame and frame.GetChildren and addon.SkinRedButton then
        local children = { frame:GetChildren() }
        for i = 1, #children do
            local child = children[i]
            if isRedSkinnableButton(child) then
                child._duiAchBtnSkinned = true
                pcall(addon.SkinRedButton, child)
            end
        end
    end
    chainTabs()
end

local function build()
    local frame = _G.AchievementFrame
    local cp = CP()
    if not frame or frame._duiAchSkinned then return end
    if not cp then return end
    frame._duiAchSkinned = true

    hideStockArt()
    chrome = buildNoPortraitChrome(frame)

    local closeBtn = _G.AchievementFrameCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, chrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    polishAchievements(frame)

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        polishAchievements(frame)
    end)

    if _G.AchievementFrameBaseTab_OnClick and not frame._duiAchTabClickHooked then
        frame._duiAchTabClickHooked = true
        hooksecurefunc("AchievementFrameBaseTab_OnClick", function()
            if not IsModuleEnabled() then return end
            polishAchievements(frame)
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Achievements reskin failed: " .. tostring(err))
    end
end

function addon.ApplyAchievementsSystem()
    if not IsModuleEnabled() then return end
    AchModule.initialized = true
    AchModule.applied = true
    if IsAddOnLoaded("Blizzard_AchievementUI") then
        safeBuild()
    end
end

function addon.RestoreAchievementsSystem()
    AchModule.applied = false
end

function addon.RefreshAchievementsSystem()
    if IsModuleEnabled() then addon.ApplyAchievementsSystem() else addon.RestoreAchievementsSystem() end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        addon.ApplyAchievementsSystem()
    elseif event == "ADDON_LOADED" and name == "Blizzard_AchievementUI" then
        safeBuild()
    end
end)
