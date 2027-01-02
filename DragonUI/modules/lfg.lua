-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
if not addon then return end

local _G = _G
local ipairs = ipairs
local math_floor = math.floor
local math_max = math.max
local pcall = pcall
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UpdateUIPanelPositions = UpdateUIPanelPositions

local CP = addon.CharacterPanel

local LFGModule = {
    initialized = false,
    applied = false,
}

local function localized(key)
    local strings = addon.L
    local text = strings and strings[key]
    if type(text) ~= "string" or text == "" then
        return key
    end
    return text
end

if addon.RegisterModule then
    addon:RegisterModule("lfg", LFGModule,
        localized("Group Finder"),
        localized("Retail-style frame, tabs, and buttons for the Group Finder (Dungeons, Raids, Scenarios, and PvP)"),
        { lifecyclePrefix = "LFG", loadOnce = true })
end

local PANEL_X_NUDGE = 6

-- MoP 5.4.8 PVEFrame (PortraitFrameTemplate / ButtonFrameTemplate) outer chrome regions.
local STOCK_REGION_NAMES = {
    "PVEFrameBg", "PVEFrameTitleBg", "PVEFrameTopTileStreaks", "PVEFramePortraitFrame",
    "PVEFrameTopBorder", "PVEFrameBottomBorder", "PVEFrameLeftBorder", "PVEFrameRightBorder",
    "PVEFrameTopLeftCorner", "PVEFrameTopRightCorner", "PVEFrameBotLeftCorner", "PVEFrameBotRightCorner",
    "PVEFrameBtnCornerLeft", "PVEFrameBtnCornerRight", "PVEFrameButtonBottomBorder",
    "PVEFrameBlueBg", "PVEFrameTopFiligree", "PVEFrameBottomLine", "PVEFrameShadow",
}

local STOCK_REGION_KEYS = {
    "Bg", "TitleBg", "TopTileStreaks", "PortraitFrame",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
}

local ACTION_BUTTONS = {
    -- Dungeons (LFD)
    "LFDQueueFrameFindGroupButton",
    -- Raid Finder (LFR)
    "RaidFinderQueueFrameFindGroupButton",
    -- Scenarios (MoP)
    "ScenarioQueueFrameFindGroupButton",
    -- Flexible Raid (MoP 5.4)
    "FlexRaidFrameStartGroupButton",
    -- Other Raids / Raid Browser
    "LFRQueueFrameFindGroupButton",
    "LFRQueueFrameAcceptCommentButton",
    "LFRBrowseFrameSendMessageButton",
    "LFRBrowseFrameInviteButton",
    "LFRBrowseFrameRefreshButton",
    -- PvP (Blizzard_PVPUI, load-on-demand)
    "HonorFrameQueueButton",
    "ConquestJoinButton",
    "WarGameStartButton",
}

local chrome

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("lfg")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiLFGHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiLFGHidden = true
    tex:SetAlpha(0)
    tex:Hide()
    tex.Show = tex.Hide
end

local function hideStockArt(frame)
    for _, name in ipairs(STOCK_REGION_NAMES) do
        neuterTexture(_G[name])
    end
    if frame then
        for _, key in ipairs(STOCK_REGION_KEYS) do
            neuterTexture(frame[key])
        end
    end
end

local function tintBody()
    if chrome and CP and CP.TintWindowChrome then
        CP.TintWindowChrome(chrome)
    end
end

local function nudgePanel(frame)
    if not frame or not frame.SetAttribute or (InCombatLockdown and InCombatLockdown()) then return end
    if frame:GetAttribute("UIPanelLayout-xoffset") == PANEL_X_NUDGE then return end
    frame:SetAttribute("UIPanelLayout-xoffset", PANEL_X_NUDGE)
    if frame:IsShown() and UpdateUIPanelPositions then
        UpdateUIPanelPositions(frame)
    end
end

local function dressPortrait(frame)
    local portrait = _G.PVEFramePortrait or (frame and frame.portrait)
    if not (portrait and chrome) then return end
    if CP and CP.FitWindowPortrait then
        CP.FitWindowPortrait(portrait, chrome)
    end
    if portrait.SetDrawLayer then
        portrait:SetDrawLayer("ARTWORK", 1)
    end
end

local function dressTitle(frame)
    local title = _G.PVEFrameTitleText or (frame and frame.TitleText)
    if not (title and chrome) then return end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
    title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
    title:SetHeight(16)
    title:SetJustifyH("CENTER")
end

local function skinActionButtons()
    if not addon.SkinRedButton then return end
    for _, name in ipairs(ACTION_BUTTONS) do
        local btn = _G[name]
        if btn and not btn._duiLFGBtnSkinned then
            btn._duiLFGBtnSkinned = true
            addon.SkinRedButton(btn)
        end
    end
end

local function chainTabs()
    local frame = _G.PVEFrame
    if not (frame and chrome and CP and CP.ReskinTab) then return end

    local numTabs = math_max(frame.numTabs or 3, 3)
    local visible = {}
    for i = 1, numTabs do
        local tab = _G["PVEFrameTab" .. i]
        if tab and tab:IsShown() then
            if not tab._duiLFGTabHooked then
                tab._duiLFGTabHooked = true
                tab:HookScript("OnShow", chainTabs)
                tab:HookScript("OnHide", chainTabs)
            end
            tab._duiRelayout = chainTabs
            CP.ReskinTab(tab)
            visible[#visible + 1] = tab
        end
    end
    if #visible == 0 then return end

    local startX = CP.TAB_START_X or 11
    local gap = CP.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 563) - startX - 8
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

local function build()
    local frame = _G.PVEFrame
    if not frame or frame._duiLFGSkinned then return end
    if not (CP and CP.BuildWindowChrome) then return end
    frame._duiLFGSkinned = true

    nudgePanel(frame)
    hideStockArt(frame)

    chrome = CP.BuildWindowChrome(frame, 0, 0, 0, 0)
    tintBody()
    dressPortrait(frame)
    dressTitle(frame)

    local closeBtn = _G.PVEFrameCloseButton or frame.CloseButton
    if closeBtn and CP.ModernizeCloseButton then
        CP.ModernizeCloseButton(closeBtn, chrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    skinActionButtons()
    chainTabs()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockArt(frame)
        tintBody()
        dressPortrait(frame)
        dressTitle(frame)
        skinActionButtons()
        chainTabs()
    end)

    if _G.PVEFrame_ShowFrame and not frame._duiLFGShowHooked then
        frame._duiLFGShowHooked = true
        hooksecurefunc("PVEFrame_ShowFrame", function()
            if not IsModuleEnabled() then return end
            hideStockArt(frame)
            dressPortrait(frame)
            skinActionButtons()
            chainTabs()
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Group Finder reskin failed: " .. tostring(err))
    end
end

function addon.ApplyLFGSystem()
    if not IsModuleEnabled() then return end
    LFGModule.initialized = true
    LFGModule.applied = true
    if InCombatLockdown and InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("lfg_apply", safeBuild)
        return
    end
    safeBuild()
end

function addon.RestoreLFGSystem()
    LFGModule.applied = false
end

function addon.RefreshLFGSystem()
    if IsModuleEnabled() then
        addon.ApplyLFGSystem()
    else
        addon.RestoreLFGSystem()
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        addon.ApplyLFGSystem()
    elseif event == "ADDON_LOADED" and (name == "Blizzard_PVPUI" or name == "Blizzard_ChallengesUI") then
        skinActionButtons()
        chainTabs()
    end
end)
