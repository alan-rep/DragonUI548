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

local AuctionHouseModule = {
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
    addon:RegisterModule("auctionhouse", AuctionHouseModule,
        localized("Auction House"),
        localized("Retail-style frame, tabs, and buttons for the Auction House window"),
        { lifecyclePrefix = "AuctionHouse", loadOnce = true })
end

local PANEL_X_NUDGE = 6

-- MoP 5.4.8 Blizzard_AuctionUI classic 6-tile frame art.
local STOCK_REGIONS = {
    "AuctionFrameTopLeft",
    "AuctionFrameTop",
    "AuctionFrameTopRight",
    "AuctionFrameBotLeft",
    "AuctionFrameBot",
    "AuctionFrameBotRight",
}

local ACTION_BUTTONS = {
    -- Browse tab
    "BrowseSearchButton",
    "BrowseResetButton",
    "BrowseBidButton",
    "BrowseBuyoutButton",
    "BrowseCloseButton",
    -- Bids tab
    "BidBidButton",
    "BidBuyoutButton",
    "BidCloseButton",
    -- Auctions tab
    "AuctionsCreateAuctionButton",
    "AuctionsCancelAuctionButton",
    "AuctionsCloseButton",
    "AuctionsStackSizeMaxButton",
    "AuctionsNumStacksMaxButton",
}

local TITLE_LABELS = {
    "BrowseTitle",
    "BidTitle",
    "AuctionsTitle",
    "AuctionatorTitle",
}

local chrome

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("auctionhouse")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiAHHidden then return end
    tex._duiAHHidden = true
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

local function dressPortrait()
    local portrait = _G.AuctionPortraitTexture
    if not (portrait and chrome) then return end
    if CP and CP.FitWindowPortrait then
        CP.FitWindowPortrait(portrait, chrome)
    end
    if portrait.SetDrawLayer then
        portrait:SetDrawLayer("ARTWORK", 1)
    end
end

local function dressTitles()
    if not chrome then return end
    for _, name in ipairs(TITLE_LABELS) do
        local label = _G[name]
        if label then
            label:ClearAllPoints()
            label:SetPoint("TOP", chrome, "TOP", 0, -6)
        end
    end
end

local function skinActionButtons()
    if not addon.SkinRedButton then return end
    for _, name in ipairs(ACTION_BUTTONS) do
        local btn = _G[name]
        if btn and not btn._duiAHBtnSkinned then
            btn._duiAHBtnSkinned = true
            addon.SkinRedButton(btn)
        end
    end
end

-- Optional compatibility polish when the third-party Auctionator addon adds its Buy/Sell/More tabs.
local function skinAuctionator()
    local panel = _G.Atr_Main_Panel
    if not panel or panel._duiAtrSkinned then return end
    panel._duiAtrSkinned = true

    -- Replace Auctionator's stretched CharacterCreate-LabelFrame bar with a sleek DragonUI header strip
    -- that only shows when column headings are visible (no floating dark bar on empty tabs).
    local headingsBar = _G.Atr_HeadingsBar
    local headingsMid = _G.Atr_HeadingsBarMiddle
    if headingsBar then
        if headingsMid then
            headingsMid:SetTexture(nil)
            headingsMid:SetAlpha(0)
        end
        local stripFrame = CreateFrame("Frame", nil, headingsBar)
        stripFrame:SetPoint("LEFT", headingsBar, "LEFT", 0, 0)
        stripFrame:SetSize(588, 22)
        stripFrame:Hide()

        local strip = stripFrame:CreateTexture(nil, "BACKGROUND")
        strip:SetTexture(0.06, 0.06, 0.07, 0.72)
        strip:SetAllPoints(stripFrame)

        local topLine = stripFrame:CreateTexture(nil, "BORDER")
        topLine:SetTexture(0.45, 0.40, 0.32, 0.45)
        topLine:SetPoint("TOPLEFT", stripFrame, "TOPLEFT", 0, 0)
        topLine:SetPoint("TOPRIGHT", stripFrame, "TOPRIGHT", 0, 0)
        topLine:SetHeight(1)

        local botLine = stripFrame:CreateTexture(nil, "BORDER")
        botLine:SetTexture(0.0, 0.0, 0.0, 0.75)
        botLine:SetPoint("BOTTOMLEFT", stripFrame, "BOTTOMLEFT", 0, 0)
        botLine:SetPoint("BOTTOMRIGHT", stripFrame, "BOTTOMRIGHT", 0, 0)
        botLine:SetHeight(1)

        local function syncStripVisibility()
            local h1 = _G.Atr_Col1_Heading
            local h1b = _G.Atr_Col1_Heading_Button
            if (h1 and h1:IsShown()) or (h1b and h1b:IsShown()) then
                stripFrame:Show()
            else
                stripFrame:Hide()
            end
        end
        headingsBar:HookScript("OnUpdate", syncStripVisibility)
        syncStripVisibility()
    end

    -- Soften Auctionator's pitch-black left list (Atr_Hlist) and hide its raw tooltip-border slice.
    local hlist = _G.Atr_Hlist
    if hlist then
        if hlist.SetBackdrop then
            hlist:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                tile = false,
                edgeSize = 1,
                insets = { left = 1, right = 1, top = 1, bottom = 1 },
            })
            hlist:SetBackdropColor(0.05, 0.05, 0.06, 0.65)
            hlist:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.65)
        end
        local regions = { hlist:GetRegions() }
        for _, r in ipairs(regions) do
            if r and r.GetObjectType and r:GetObjectType() == "Texture" then
                local tex = r.GetTexture and r:GetTexture()
                if type(tex) == "string" and tex:find("UI%-Tooltip%-Border") then
                    r:SetAlpha(0)
                    r:Hide()
                end
            end
        end
    end

    -- Give Auctionator's Sell item drop slot (Atr_SellControls_Tex) a visible inset frame
    -- (replaces the box that used to be baked into Auctionator's Atr_topleft texture).
    local sellSlot = _G.Atr_SellControls_Tex
    if sellSlot and not sellSlot._duiSlotBg then
        local bg = sellSlot:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture(0.05, 0.05, 0.06, 0.80)
        bg:SetPoint("TOPLEFT", sellSlot, "TOPLEFT", -2, 2)
        bg:SetPoint("BOTTOMRIGHT", sellSlot, "BOTTOMRIGHT", 2, -2)
        sellSlot._duiSlotBg = bg

        local border = CreateFrame("Frame", nil, sellSlot)
        border:SetPoint("TOPLEFT", sellSlot, "TOPLEFT", -3, 3)
        border:SetPoint("BOTTOMRIGHT", sellSlot, "BOTTOMRIGHT", 3, -3)
        border:SetBackdrop({
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        border:SetBackdropBorderColor(0.42, 0.37, 0.28, 0.85)
    end

    -- Nudge Auctionator's shopping-list dropdown slightly right so it clears the circular portrait rim.
    local dd = _G.Atr_DropDownSL
    if dd then
        dd:ClearAllPoints()
        dd:SetPoint("TOPLEFT", panel, "TOPLEFT", -162, -49)
    end
end

local function chainTabs()
    local frame = _G.AuctionFrame
    if not (frame and chrome and CP and CP.ReskinTab) then return end

    local numTabs = math_max(frame.numTabs or 3, 3)
    local visible = {}
    for i = 1, numTabs do
        local tab = _G["AuctionFrameTab" .. i]
        if tab and tab:IsShown() then
            if not tab._duiAHTabHooked then
                tab._duiAHTabHooked = true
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
    local maxStrip = (chrome:GetWidth() or 816) - startX - 8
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
    local frame = _G.AuctionFrame
    if not frame or frame._duiAHSkinned then return end
    if not (CP and CP.BuildWindowChrome) then return end
    frame._duiAHSkinned = true

    nudgePanel(frame)
    hideStockArt()

    -- Classic/MoP AuctionFrame (832x447) has slight outer art margins around its visible frame rect.
    chrome = CP.BuildWindowChrome(frame, 12, -11, -4, 8)
    tintBody()
    dressPortrait()
    dressTitles()

    if _G.AuctionFrameCloseButton and CP.ModernizeCloseButton then
        CP.ModernizeCloseButton(_G.AuctionFrameCloseButton, chrome)
        _G.AuctionFrameCloseButton:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    if _G.AuctionFrameMoneyFrame and addon.RegisterBlizzardMoneyFrame then
        addon.RegisterBlizzardMoneyFrame(_G.AuctionFrameMoneyFrame)
    end

    skinActionButtons()
    skinAuctionator()
    chainTabs()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockArt()
        tintBody()
        dressPortrait()
        dressTitles()
        skinActionButtons()
        skinAuctionator()
        chainTabs()
    end)

    if _G.AuctionFrameTab_OnClick and not frame._duiAHTabClickHooked then
        frame._duiAHTabClickHooked = true
        hooksecurefunc("AuctionFrameTab_OnClick", function()
            if not IsModuleEnabled() then return end
            dressTitles()
            skinActionButtons()
            skinAuctionator()
            chainTabs()
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Auction House reskin failed: " .. tostring(err))
    end
end

function addon.ApplyAuctionHouseSystem()
    if not IsModuleEnabled() then return end
    AuctionHouseModule.initialized = true
    AuctionHouseModule.applied = true
    if InCombatLockdown and InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("auctionhouse_apply", safeBuild)
        return
    end
    safeBuild()
end

function addon.RestoreAuctionHouseSystem()
    AuctionHouseModule.applied = false
end

function addon.RefreshAuctionHouseSystem()
    if IsModuleEnabled() then
        addon.ApplyAuctionHouseSystem()
    else
        addon.RestoreAuctionHouseSystem()
    end
end

-- Blizzard_AuctionUI loads on demand the first time the player talks to an Auctioneer.
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Blizzard_AuctionUI" then return end
    if not IsModuleEnabled() then return end
    addon.ApplyAuctionHouseSystem()
end)
