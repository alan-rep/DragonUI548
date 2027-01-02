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

local GuildModule = {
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
    addon:RegisterModule("guild", GuildModule,
        localized("Guild Window"),
        localized("Retail-style frame, tabs, and buttons for the Guild window"),
        { lifecyclePrefix = "Guild", loadOnce = true })
end

local PANEL_X_NUDGE = 6

-- MoP 5.4.8 Blizzard_GuildUI (ButtonFrameTemplate) outer chrome regions.
local STOCK_REGIONS = {
    "GuildFrameBg", "GuildFrameTitleBg", "GuildFrameTopTileStreaks", "GuildFramePortraitFrame",
    "GuildFrameTopBorder", "GuildFrameBottomBorder", "GuildFrameLeftBorder", "GuildFrameRightBorder",
    "GuildFrameTopLeftCorner", "GuildFrameTopRightCorner", "GuildFrameBotLeftCorner", "GuildFrameBotRightCorner",
    "GuildFrameBtnCornerLeft", "GuildFrameBtnCornerRight", "GuildFrameButtonBottomBorder",
}

local ACTION_BUTTONS = {
    "GuildAddMemberButton",
    "GuildViewLogButton",
    "GuildControlButton",
    "GuildMemberRemoveButton",
    "GuildMemberGroupInviteButton",
    "GuildTextEditFrameAcceptButton",
    "GuildRecruitmentInviteButton",
    "GuildRecruitmentMessageButton",
    "GuildRecruitmentDeclineButton",
    "GuildRecruitmentListGuildButton",
}

local POPUP_CLOSE_BUTTONS = {
    { btn = "GuildMemberDetailCloseButton", owner = "GuildMemberDetailFrame" },
    { btn = "GuildTextEditFrameCloseButton", owner = "GuildTextEditFrame" },
    { btn = "GuildNewsFiltersFrameCloseButton", owner = "GuildNewsFiltersFrame" },
    { btn = "GuildLogFrameCloseButton", owner = "GuildLogFrame" },
}

local chrome

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("guild")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiGuildHidden then return end
    tex._duiGuildHidden = true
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

-- Fit MoP's native Guild Tabard crest (Background + Border + Emblem) cleanly INSIDE the
-- PortraitFrameTemplate metal ring (ARTWORK under OVERLAY), and keep GuildLevelFrame (level badge)
-- above the ring so it is never covered.
local function fitGuildCrest(frame)
    if not chrome then return end
    local bg = _G.GuildFrameTabardBackground
    local border = _G.GuildFrameTabardBorder
    local emblem = _G.GuildFrameTabardEmblem

    if bg then
        bg:ClearAllPoints()
        bg:SetSize(56, 56)
        bg:SetPoint("TOPLEFT", chrome, "TOPLEFT", -2, 4)
        if bg.SetDrawLayer then bg:SetDrawLayer("ARTWORK", 1) end
    end
    if border then
        border:ClearAllPoints()
        border:SetSize(56, 56)
        border:SetPoint("TOPLEFT", chrome, "TOPLEFT", -2, 4)
        if border.SetDrawLayer then border:SetDrawLayer("ARTWORK", 2) end
    end
    if emblem then
        emblem:ClearAllPoints()
        emblem:SetSize(44, 44)
        emblem:SetPoint("CENTER", bg or chrome, bg and "CENTER" or "TOPLEFT", bg and 0 or 26, bg and 0 or -24)
        if emblem.SetDrawLayer then emblem:SetDrawLayer("ARTWORK", 3) end
    end

    local levelFrame = _G.GuildLevelFrame
    if levelFrame then
        levelFrame:SetFrameLevel((frame:GetFrameLevel() or 1) + 15)
    end
end

local function dressTitle()
    local title = _G.GuildFrameTitleText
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
        if btn and not btn._duiGuildBtnSkinned then
            local text = btn.GetText and btn:GetText()
            if text and text ~= "" then
                btn._duiGuildBtnSkinned = true
                addon.SkinRedButton(btn)
            end
        end
    end
end

local function skinPopupCloseButtons()
    if not (CP and CP.ModernizeCloseButton) then return end
    for _, entry in ipairs(POPUP_CLOSE_BUTTONS) do
        local btn = _G[entry.btn]
        local owner = _G[entry.owner]
        if btn and owner and not btn._duiGuildCloseChecked then
            btn._duiGuildCloseChecked = true
            local text = btn.GetText and btn:GetText()
            if text and text ~= "" then
                if addon.SkinRedButton then
                    addon.SkinRedButton(btn)
                end
            else
                CP.ModernizeCloseButton(btn, owner, -2, -2)
            end
        end
    end
end

local function chainTabs()
    local frame = _G.GuildFrame
    if not (frame and chrome and CP and CP.ReskinTab) then return end

    local numTabs = frame.numTabs or 5
    local visible = {}
    for i = 1, numTabs do
        local tab = _G["GuildFrameTab" .. i]
        if tab and tab:IsShown() then
            tab._duiRelayout = chainTabs
            CP.ReskinTab(tab)
            visible[#visible + 1] = tab
        end
    end
    if #visible == 0 then return end

    -- GuildFrame has 5 bottom tabs across 338px; scale down cleanly so all 5 fit in every locale.
    local startX = CP.TAB_START_X or 11
    local gap = CP.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 338) - startX - 6
    local total = 0
    for i, tab in ipairs(visible) do
        total = total + (tab:GetWidth() or 62) + (i > 1 and gap or 0)
    end
    if total > maxStrip and #visible > 0 then
        gap = -2
        local effectiveStrip = maxStrip - gap * (#visible - 1)
        local rawSum = 0
        for _, tab in ipairs(visible) do
            rawSum = rawSum + (tab:GetWidth() or 62)
        end
        local scale = effectiveStrip / math_max(rawSum, 1)
        for _, tab in ipairs(visible) do
            local newW = math_max(52, math_floor((tab:GetWidth() or 62) * scale))
            tab:SetWidth(newW)
            local text = _G[tab:GetName() .. "Text"]
            if text then
                text:SetWidth(math_max(28, newW - 14))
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
    local frame = _G.GuildFrame
    if not frame then return end
    local numTabs = frame.numTabs or 5
    for i = 1, numTabs do
        local tab = _G["GuildFrameTab" .. i]
        if tab and not tab._duiGuildTabHooked then
            tab._duiGuildTabHooked = true
            tab._duiRelayout = chainTabs
            tab:HookScript("OnShow", chainTabs)
            tab:HookScript("OnHide", chainTabs)
        end
    end
    chainTabs()
end

local function build()
    local frame = _G.GuildFrame
    if not frame or frame._duiGuildSkinned then return end
    if not (CP and CP.BuildWindowChrome) then return end
    frame._duiGuildSkinned = true

    nudgePanel(frame)
    hideStockArt()

    chrome = CP.BuildWindowChrome(frame, 0, 0, 0, 0)
    tintBody()
    fitGuildCrest(frame)
    dressTitle()

    -- Dedicated title-bar drag strip above tab subframes so dragging works on every tab.
    if addon.AttachFrameDragHandle and not frame._duiTitleDrag then
        local titleDrag = CreateFrame("Frame", nil, frame)
        titleDrag:SetPoint("TOPLEFT", chrome, "TOPLEFT", 56, 0)
        titleDrag:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, 0)
        titleDrag:SetHeight(24)
        titleDrag:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
        addon.AttachFrameDragHandle(titleDrag, frame)
        frame._duiTitleDrag = titleDrag
    end

    if _G.GuildFrameCloseButton and CP.ModernizeCloseButton then
        CP.ModernizeCloseButton(_G.GuildFrameCloseButton, chrome)
        _G.GuildFrameCloseButton:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    dressTabs()
    skinActionButtons()
    skinPopupCloseButtons()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockArt()
        tintBody()
        fitGuildCrest(frame)
        skinActionButtons()
        skinPopupCloseButtons()
        chainTabs()
    end)

    if _G.GuildFrame_TabClicked and not frame._duiGuildTabHooked then
        frame._duiGuildTabHooked = true
        hooksecurefunc("GuildFrame_TabClicked", function()
            if not IsModuleEnabled() then return end
            skinActionButtons()
            chainTabs()
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Guild window reskin failed: " .. tostring(err))
    end
end

function addon.ApplyGuildSystem()
    if not IsModuleEnabled() then return end
    GuildModule.initialized = true
    GuildModule.applied = true
    if InCombatLockdown and InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("guild_apply", safeBuild)
        return
    end
    safeBuild()
end

function addon.RestoreGuildSystem()
    GuildModule.applied = false
end

function addon.RefreshGuildSystem()
    if IsModuleEnabled() then
        addon.ApplyGuildSystem()
    else
        addon.RestoreGuildSystem()
    end
end

-- Blizzard_GuildUI loads on demand the first time the player opens the Guild window.
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Blizzard_GuildUI" then return end
    if not IsModuleEnabled() then return end
    addon.ApplyGuildSystem()
end)
