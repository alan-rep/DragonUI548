-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)

local P = addon.Professions
local Art = P.Art
local Frame = { page = "crafting", built = false }
P.Frame = Frame

-- Forever's window is 673 x 594; it registers 750 with UIPanel so the side tabs fit (changes.md #1).
Frame.WIDTH, Frame.HEIGHT, Frame.HOST_WIDTH = 673, 594, 750

local CHROME_LEVEL, TOP_LEVEL = 20, 22
Frame.OVERVIEW_ICON = addon._dir .. "Professions\\OverviewIcon"

local ROCK = addon._dir .. "UI\\ui-background-rock"
local STREAK_Y, STREAK_H = 21, 43
local WINDOW_NINESLICE = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

local function ForeverAtlas()
    return addon.ForeverAtlas
end

local function CP()
    return addon.CharacterPanel
end

local function tintBody()
    if not Frame.rock then return end
    local cp = CP()
    local tint = (cp and cp.BodyTint and cp.BodyTint()) or { body = 1.0, streak = 1.0 }
    Frame.rock:SetVertexColor(tint.body, tint.body, tint.body)
    if Frame.streaks then
        Frame.streaks:SetAlpha(tint.streak)
    end
end

local function skinCloseButton(button)
    local atlas = ForeverAtlas()
    local function put(setter, getter, name)
        local info = atlas[name]
        button[setter](button, info[1])
        button[getter](button):SetTexCoord(info[4], info[5], info[6], info[7])
    end
    put("SetNormalTexture", "GetNormalTexture", "redbutton-exit")
    put("SetPushedTexture", "GetPushedTexture", "redbutton-exit-pressed")
    put("SetDisabledTexture", "GetDisabledTexture", "redbutton-exit-disabled")
    local hl = atlas["redbutton-highlight"]
    button:SetHighlightTexture(hl[1], "ADD")
    button:GetHighlightTexture():SetTexCoord(hl[4], hl[5], hl[6], hl[7])
    button:SetSize(24, 24)
end

-- Parks a stock widget we no longer show; Blizzard keeps driving it (state, events, scripts) out of sight.
function Frame.Retire(widget)
    if widget then widget:SetParent(Frame.holder) end
end

-- Moves a stock widget into our layout, keeping its scripts and name.
function Frame.Adopt(widget, parent, ...)
    widget:SetParent(parent)
    widget:ClearAllPoints()
    widget:SetPoint(...)
    return widget
end

function Frame.SetTitle(text)
    if Frame.title then Frame.title:SetText(text or "") end
end

-- SetPortraitToTexture re-renders the circle; every TradeSkillFrame_Update asks, so only a new icon pays for it.
function Frame.SetPortrait(icon)
    if not Frame.portrait then return end
    if icon then
        if icon ~= Frame.portraitIcon then
            SetPortraitToTexture(Frame.portrait, icon)
            Frame.portraitIcon = icon
        end
        Frame.portrait:Show()
    else
        Frame.portrait:Hide()
    end
end

local function restorePosition()
    if not Frame.position or InCombatLockdown() then return end
    local host = TradeSkillFrame
    if not host or not host:IsShown() then return end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", Frame.position[1], Frame.position[2])
end

local function startMove()
    if InCombatLockdown() then return end
    TradeSkillFrame:StartMoving()
end

local function stopMove()
    local host = TradeSkillFrame
    host:StopMovingOrSizing()
    host:SetUserPlaced(false)
    local left, top = host:GetLeft(), host:GetTop()
    if left and top then
        Frame.position = { left, top }
    end
end

function Frame.ApplyScale(scale)
    if not Frame.built then return end
    scale = tonumber(scale) or 1
    local host = TradeSkillFrame
    Frame.scaler:SetScale(scale)
    TradeSkillFrameCloseButton:SetScale(scale)
    host:SetSize(Frame.HOST_WIDTH * scale, Frame.HEIGHT * scale)
    host:SetHitRectInsets(0, (Frame.HOST_WIDTH - Frame.WIDTH) * scale, 0, 0)
    host:SetClampRectInsets(0, (Frame.HOST_WIDTH - Frame.WIDTH) * scale, 0, 0)
    P.Fire("Scale", scale)
end

function Frame.Scale()
    local cfg = addon:GetModuleConfig("professions")
    return cfg and tonumber(cfg.scale) or 1
end

function Frame.ShowPage(page)
    Frame.page = page
    local overview = page == "overview"
    Frame.craft:SetShownCompat(not overview)
    Frame.overview:SetShownCompat(overview)
    tintBody()
    P.Fire("Page", page)
end

function Frame.Build()
    if Frame.built then return end
    local host = TradeSkillFrame

    for _, region in ipairs({ host:GetRegions() }) do
        region:Hide()
    end

    -- MoP 5.4.8 TradeSkillFrame uses ButtonFrameTemplate with child Inset/border frames that stretch to HOST_WIDTH (750).
    for _, name in ipairs({
        "TradeSkillFrameInset", "TradeSkillFrameBg", "TradeSkillFrameTitleBg", "TradeSkillFrameTopTileStreaks",
        "TradeSkillFramePortrait", "TradeSkillFramePortraitFrame", "TradeSkillFrameTopBorder",
        "TradeSkillFrameBottomBorder", "TradeSkillFrameLeftBorder", "TradeSkillFrameRightBorder",
        "TradeSkillFrameTopLeftCorner", "TradeSkillFrameTopRightCorner", "TradeSkillFrameBotLeftCorner",
        "TradeSkillFrameBotRightCorner", "TradeSkillFrameBtnCornerLeft", "TradeSkillFrameBtnCornerRight",
        "TradeSkillFrameButtonBottomBorder", "TradeSkillFrameHorizontalBarLeft",
    }) do
        local obj = _G[name]
        if obj then
            obj:Hide()
            if obj.GetRegions then
                for _, r in ipairs({ obj:GetRegions() }) do r:Hide() end
            end
        end
    end
    if host.Inset then
        host.Inset:Hide()
        for _, r in ipairs({ host.Inset:GetRegions() }) do r:Hide() end
    end

    Frame.holder = CreateFrame("Frame", nil, host)
    Frame.holder:Hide()

    local scaler = CreateFrame("Frame", "DragonUI_ProfessionsFrame", host)
    scaler:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    scaler:SetSize(Frame.HOST_WIDTH, Frame.HEIGHT)
    Frame.scaler = scaler

    local win = CreateFrame("Frame", nil, scaler)
    win:SetPoint("TOPLEFT", scaler, "TOPLEFT", 0, 0)
    win:SetSize(Frame.WIDTH, Frame.HEIGHT)
    Frame.win = win

    -- Unified DragonUI Retail body: tiled rock + top streaks, tinted with DragonUI's Dark/Stone theme.
    local rock = scaler:CreateTexture(nil, "BACKGROUND", nil, -6)
    rock:SetTexture(ROCK, "REPEAT", "REPEAT")
    rock:SetHorizTile(true)
    rock:SetVertTile(true)
    rock:SetPoint("TOPLEFT", win, "TOPLEFT", 2, -STREAK_Y)
    rock:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2)
    Frame.rock = rock
    Frame.bg = rock

    local streaks = scaler:CreateTexture(nil, "BORDER")
    streaks:SetAtlasTexture("_UI-Frame-TopTileStreaks")
    streaks:SetHorizTile(true)
    streaks:SetHeight(STREAK_H)
    streaks:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -STREAK_Y)
    streaks:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, -STREAK_Y)
    Frame.streaks = streaks
    tintBody()

    local level = scaler:GetFrameLevel()
    Frame.craft = CreateFrame("Frame", nil, scaler)
    Frame.craft:SetAllPoints(win)
    Frame.craft:SetFrameLevel(level + 2)
    Frame.overview = CreateFrame("Frame", nil, scaler)
    Frame.overview:SetAllPoints(win)
    Frame.overview:SetFrameLevel(level + 2)
    Frame.overview:Hide()

    -- Portrait sits above page content and directly under the PortraitFrameTemplate ring.
    local portraitHolder = CreateFrame("Frame", nil, scaler)
    portraitHolder:SetAllPoints(win)
    portraitHolder:EnableMouse(false)
    portraitHolder:SetFrameLevel(level + CHROME_LEVEL - 1)
    Frame.portrait = portraitHolder:CreateTexture(nil, "ARTWORK", nil, 1)
    Frame.portrait:SetSize(58, 58)
    Frame.portrait:SetPoint("TOPLEFT", win, "TOPLEFT", -3, 7)

    -- Unified DragonUI PortraitFrameTemplate nine-slice chrome (matches Character, Spellbook, AH, etc.).
    local chrome = CreateFrame("Frame", nil, scaler)
    chrome:SetAllPoints(win)
    chrome:EnableMouse(false)
    chrome:SetFrameLevel(level + CHROME_LEVEL)
    local layout = _G.DragonUI_NineSlice and _G.DragonUI_NineSlice.GetLayout and _G.DragonUI_NineSlice.GetLayout("PortraitFrameTemplate")
    if layout then
        for _, key in ipairs(WINDOW_NINESLICE) do
            chrome[key] = chrome:CreateTexture(nil, layout[key].layer or "OVERLAY")
        end
        _G.DragonUI_NineSlice.ApplyLayout(chrome, layout)
    end
    Frame.chrome = chrome

    local titleHolder = CreateFrame("Frame", nil, scaler)
    titleHolder:SetAllPoints(win)
    titleHolder:EnableMouse(false)
    titleHolder:SetFrameLevel(level + CHROME_LEVEL + 1)
    Frame.title = titleHolder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    Frame.title:SetHeight(16)
    Frame.title:SetPoint("TOPLEFT", win, "TOPLEFT", 58, -5)
    Frame.title:SetPoint("TOPRIGHT", win, "TOPRIGHT", -26, -5)
    Frame.title:SetJustifyH("CENTER")

    -- Make the Professions window freely movable from its title bar or background without tainting UIPanelWindows.
    host:SetMovable(true)
    host:SetClampedToScreen(true)
    host:EnableMouse(true)
    host:RegisterForDrag("LeftButton")
    host:SetScript("OnDragStart", startMove)
    host:SetScript("OnDragStop", stopMove)

    local dragBar = CreateFrame("Frame", nil, scaler)
    dragBar:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    dragBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -26, 0)
    dragBar:SetHeight(24)
    dragBar:SetFrameLevel(level + CHROME_LEVEL + 1)
    dragBar:EnableMouse(true)
    dragBar:RegisterForDrag("LeftButton")
    dragBar:SetScript("OnDragStart", startMove)
    dragBar:SetScript("OnDragStop", stopMove)

    if UpdateUIPanelPositions and not Frame.panelHooked then
        Frame.panelHooked = true
        hooksecurefunc("UpdateUIPanelPositions", restorePosition)
    end

    -- Its click hides the parent panel, so it stays TradeSkillFrame's child and only moves above the chrome.
    local close = TradeSkillFrameCloseButton
    local cp = CP()
    if cp and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(close, win, 1, 0)
    else
        close:ClearAllPoints()
        close:SetPoint("TOPRIGHT", win, "TOPRIGHT", 1, 0)
        skinCloseButton(close)
    end
    close:SetFrameLevel(level + TOP_LEVEL)

    Frame.Retire(TradeSkillCancelButton)

    Frame.built = true
    Frame.ApplyScale(Frame.Scale())
    Frame.ShowPage("crafting")
    P.Fire("Built")
    addon.ForeverUI.EnforceLayering(scaler)
end

function Frame.TopLevel()
    return Frame.scaler:GetFrameLevel() + TOP_LEVEL
end

-- Blizzard keeps writing the title into its own (hidden) font string; the Forever title mirrors it.
function Frame.RefreshHeader()
    if not Frame.built then return end
    if Frame.page == "overview" then
        Frame.SetTitle(TRADE_SKILLS)
        Frame.SetPortrait(Frame.OVERVIEW_ICON)
    else
        Frame.SetTitle(TradeSkillFrameTitleText:GetText())
        local Prof = P.Professions
        Frame.SetPortrait(Prof.IconFor(Prof.EntryForLine(P.Model.Rank())))
    end
end

P.On("Activate", Frame.Build)
P.On("Update", Frame.RefreshHeader)
P.On("Page", Frame.RefreshHeader)
P.On("ProfessionChanged", function()
    if Frame.built then Frame.ShowPage("crafting") end
end)

P.On("Show", function()
    if not Frame.built then return end
    Frame.ShowPage(Frame.openOnOverview and "overview" or "crafting")
    addon.ForeverUI.EnforceLayering(Frame.scaler)
    restorePosition()
end)

-- The Overview reads skill lines and the spellbook, so it opens with no trade skill behind the window.
function Frame.ToggleOverview()
    if not P.EnsureHost() then return end
    local host = TradeSkillFrame
    if host:IsShown() then
        if Frame.page == "overview" then HideUIPanel(host) else Frame.ShowPage("overview") end
        return
    end
    Frame.openOnOverview = true
    ShowUIPanel(host)
    Frame.openOnOverview = nil
end
addon.ToggleProfessionsBook = Frame.ToggleOverview

-- Pushed while the Overview is up, as Forever's button is while its professions book is open.
local function syncMicroButton(page)
    local button = _G.ProfessionMicroButton
    if not button then return end
    if page == "overview" then
        button:SetButtonState("PUSHED", 1)
    else
        button:SetButtonState("NORMAL")
    end
end
P.On("Page", syncMicroButton)
P.On("Hide", syncMicroButton)

addon.RefreshProfessionsScale = function(scale)
    Frame.ApplyScale(scale or Frame.Scale())
end

-- ARL docks its scan button on TradeSkillFrame by the close button, under our chrome.
local function liftScanButton()
    local arl = _G.AckisRecipeList
    local button = type(arl) == "table" and arl.scan_button
    if not (P.active and Frame.built and button and button:GetParent() == TradeSkillFrame) then return end
    addon.ForeverUI.SkinButton(button)
    button:SetScale(Frame.scaler:GetScale())
    button:SetFrameStrata(Frame.scaler:GetFrameStrata())
    button:SetFrameLevel(Frame.TopLevel() - 1)
    -- Only ARL's default spot: its +4 offset tucks the button under our close button.
    if arl.db and arl.db.profile.scanbuttonlocation == "TR" then
        button:ClearAllPoints()
        button:SetPoint("RIGHT", TradeSkillFrameCloseButton, "LEFT", -4, 0)
    end
end
P.On("Scale", liftScanButton)

local scanHooked = false
local function hookScanButton()
    local arl = _G.AckisRecipeList
    if scanHooked or type(arl) ~= "table" or type(arl.TRADE_SKILL_SHOW) ~= "function" then return end
    scanHooked = true
    hooksecurefunc(arl, "TRADE_SKILL_SHOW", liftScanButton)
end

-- Everything the two pages draw for this character's professions; the TGA sheets are what slow PCs stall on.
addon:RegisterTextureWarmup(function()
    if not (P.Module.applied and addon:IsModuleEnabled("professions")) or P.YieldsTo() then return nil end
    local files = {}
    local function add(name)
        local info = name and P.Atlas[name]
        if info then files[#files + 1] = info[1] end
    end
    for _, name in ipairs({ "bg-crafting", "bg-overview", "banner-left", "card-base", "rankbar-fill", "favorite",
                            "small-Cooking", "small-Fishing", "small-FirstAid" }) do
        add(name)
    end
    for key in pairs(P.Professions.KnownKeys()) do
        add(Art.CardDrawing(key))
        add(Art.BannerDrawing(key))
        add(Art.Fill(key))
    end
    local edge = ForeverAtlas()["_ui-frame-metal-edgetop"]
    if edge then files[#files + 1] = edge[1] end
    return files
end)

hookScanButton()
-- AddonLoader can load ARL on the first TRADE_SKILL_SHOW, long after us.
if not scanHooked then
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ADDON_LOADED")
    watcher:SetScript("OnEvent", function(self)
        hookScanButton()
        if scanHooked then self:UnregisterEvent("ADDON_LOADED") end
    end)
end
