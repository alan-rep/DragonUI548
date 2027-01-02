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

local SocialModule = {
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
    addon:RegisterModule("social", SocialModule,
        localized("Social Window"),
        localized("Retail-style frame, tabs, and buttons for the Friends and Social window"),
        { lifecyclePrefix = "Social", loadOnce = true })
end

local IS_MOP = (select(4, GetBuildInfo()) or 0) >= 50000
local PORTRAIT_TEX = addon._dir .. "Social\\626421-battlenet-portrait"
local PANEL_X_NUDGE = 6

-- MoP 5.4.8 ButtonFrameTemplate outer chrome regions on FriendsFrame.
local STOCK_REGIONS = {
    "FriendsFrameBg", "FriendsFrameTitleBg", "FriendsFrameTopTileStreaks", "FriendsFramePortraitFrame",
    "FriendsFrameTopBorder", "FriendsFrameBottomBorder", "FriendsFrameLeftBorder", "FriendsFrameRightBorder",
    "FriendsFrameTopLeftCorner", "FriendsFrameTopRightCorner", "FriendsFrameBotLeftCorner", "FriendsFrameBotRightCorner",
    "FriendsFrameBtnCornerLeft", "FriendsFrameBtnCornerRight", "FriendsFrameButtonBottomBorder",
    -- Legacy WotLK fallback region names
    "FriendsFrameTopLeft", "FriendsFrameTopRight", "FriendsFrameBottomLeft", "FriendsFrameBottomRight",
}

local ACTION_BUTTONS = {
    -- Friends / Ignore / Pending
    "FriendsFrameAddFriendButton",
    "FriendsFrameSendMessageButton",
    "FriendsFrameIgnorePlayerButton",
    "FriendsFrameUnsquelchButton",
    "FriendsFrameMutePlayerButton",
    "FriendsFrameGroupInviteButton",
    -- Who
    "WhoFrameWhoButton",
    "WhoFrameAddFriendButton",
    "WhoFrameGroupInviteButton",
    -- Chat / Channels
    "ChannelFrameNewButton",
    -- Raid
    "RaidFrameConvertToRaidButton",
    "RaidFrameRaidInfoButton",
    "RaidFrameNotInRaidRaidBrowserButton",
    "RaidInfoExtendButton",
    "RaidInfoCancelButton",
}

local chrome

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("social")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiSocialHidden then return end
    tex._duiSocialHidden = true
    tex:SetAlpha(0)
    tex:Hide()
    tex.Show = tex.Hide
end

local function hideStockArt()
    for _, name in ipairs(STOCK_REGIONS) do
        neuterTexture(_G[name])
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
    local portrait = _G.FriendsFrameIcon or _G.FriendsFramePortrait
    if not portrait then return end
    if portrait.SetTexture then
        portrait:SetTexture(PORTRAIT_TEX)
    end
    if CP and CP.FitWindowPortrait and chrome then
        CP.FitWindowPortrait(portrait, chrome)
    end
    if portrait.SetDrawLayer then
        portrait:SetDrawLayer("ARTWORK", 1)
    end
end

local function dressTitle(frame)
    local title = _G.FriendsFrameTitleText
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
        if btn and not btn._duiSocialBtnSkinned then
            btn._duiSocialBtnSkinned = true
            addon.SkinRedButton(btn)
        end
    end
end

local function chainTabs()
    local frame = _G.FriendsFrame
    if not (frame and chrome and CP and CP.ReskinTab) then return end

    local numTabs = frame.numTabs or (IS_MOP and 4 or 5)
    local visible = {}
    for i = 1, numTabs do
        local tab = _G["FriendsFrameTab" .. i]
        if tab and tab:IsShown() then
            tab._duiRelayout = chainTabs
            CP.ReskinTab(tab)
            visible[#visible + 1] = tab
        end
    end
    if #visible == 0 then return end

    -- Keep all tabs inside the window width even in verbose locales (deDE / frFR).
    local startX = CP.TAB_START_X or 11
    local gap = CP.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 338) - startX - 6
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
                text:SetWidth(math_max(28, newW - 18))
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

local function dressTabs()
    local frame = _G.FriendsFrame
    if not frame then return end
    local numTabs = frame.numTabs or (IS_MOP and 4 or 5)
    for i = 1, numTabs do
        local tab = _G["FriendsFrameTab" .. i]
        if tab and not tab._duiSocialTabHooked then
            tab._duiSocialTabHooked = true
            tab._duiRelayout = chainTabs
            tab:HookScript("OnShow", chainTabs)
            tab:HookScript("OnHide", chainTabs)
        end
    end
    chainTabs()
end

local function dressPopups()
    local raidInfo = _G.RaidInfoFrame
    if raidInfo and not raidInfo._duiSocialPopupSkinned then
        raidInfo._duiSocialPopupSkinned = true
        if _G.RaidInfoCloseButton and CP and CP.ModernizeCloseButton then
            CP.ModernizeCloseButton(_G.RaidInfoCloseButton, raidInfo, -2, -2)
        end
    end
end

local function build()
    local frame = _G.FriendsFrame
    if not frame or frame._duiSocialSkinned then return end
    if not (CP and CP.BuildWindowChrome) then return end
    frame._duiSocialSkinned = true

    nudgePanel(frame)
    hideStockArt()

    local left, top, right, bottom = 0, 0, 0, 0
    if not IS_MOP then
        left, top, right, bottom = 11, -12, -32, 76
    end

    chrome = CP.BuildWindowChrome(frame, left, top, right, bottom)
    tintBody()
    dressPortrait(frame)
    dressTitle(frame)

    if _G.FriendsFrameCloseButton and CP.ModernizeCloseButton then
        CP.ModernizeCloseButton(_G.FriendsFrameCloseButton, chrome)
        _G.FriendsFrameCloseButton:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    dressTabs()
    skinActionButtons()
    dressPopups()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockArt()
        tintBody()
        dressPortrait(frame)
        skinActionButtons()
        chainTabs()
    end)

    if _G.FriendsFrame_Update and not frame._duiSocialUpdateHooked then
        frame._duiSocialUpdateHooked = true
        hooksecurefunc("FriendsFrame_Update", function()
            if not IsModuleEnabled() then return end
            dressPortrait(frame)
            skinActionButtons()
            chainTabs()
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Social window reskin failed: " .. tostring(err))
    end
end

function addon.ApplySocialSystem()
    if not IsModuleEnabled() then return end
    SocialModule.initialized = true
    SocialModule.applied = true
    if InCombatLockdown and InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("social_apply", safeBuild)
        return
    end
    safeBuild()
end

function addon.RestoreSocialSystem()
    SocialModule.applied = false
end

function addon.RefreshSocialSystem()
    if IsModuleEnabled() then
        addon.ApplySocialSystem()
    else
        addon.RestoreSocialSystem()
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if not IsModuleEnabled() then return end
    addon.ApplySocialSystem()
end)
