-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for Blizzard_TalentUI (Specialization, Talents, Pet Spec)
-- and Blizzard_GlyphUI (Glyphs). Strictly visual / taint-safe: never modifies UIPanelWindows,
-- SetAttribute, or secure button click handlers.

local addon = select(2, ...)
if not addon then return end

-- Only active on MoP 5.0+; WotLK 3.3.5a uses the custom 3-tree talent window.
if (select(4, GetBuildInfo()) or 0) < 50000 then return end

local _G = _G
local ipairs = ipairs
local math_floor = math.floor
local math_max = math.max
local pcall = pcall
local strlower = string.lower
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsAddOnLoaded = IsAddOnLoaded
local hooksecurefunc = hooksecurefunc

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("talents")
    end
    return true
end

local INPUT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local STOCK_REGION_NAMES = {
    "PlayerTalentFrameBg", "PlayerTalentFrameTitleBg", "PlayerTalentFrameTopTileStreaks",
    "PlayerTalentFramePortraitFrame", "PlayerTalentFrameTopBorder", "PlayerTalentFrameBottomBorder",
    "PlayerTalentFrameLeftBorder", "PlayerTalentFrameRightBorder",
    "PlayerTalentFrameTopLeftCorner", "PlayerTalentFrameTopRightCorner",
    "PlayerTalentFrameBotLeftCorner", "PlayerTalentFrameBotRightCorner",
    "PlayerTalentFrameBtnCornerLeft", "PlayerTalentFrameBtnCornerRight",
    "PlayerTalentFrameButtonBottomBorder", "PlayerTalentFrameTopFiligree",
    "PlayerTalentFrameBottomLine", "PlayerTalentFrameShadow",
}

local STOCK_REGION_KEYS = {
    "Bg", "TitleBg", "TopTileStreaks", "PortraitFrame",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
}

local ACTION_BUTTONS = {
    "PlayerTalentFrameSpecializationLearnButton",
    "PlayerTalentFramePetSpecializationLearnButton",
    "PlayerTalentFrameTalentsLearnButton",
    "PlayerTalentFrameActivateButton",
}

local chrome

local function neuterTexture(tex)
    if not tex or tex._duiTalentHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiTalentHidden = true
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
    local cp = CP()
    if chrome and cp and cp.TintWindowChrome then
        cp.TintWindowChrome(chrome)
    end
end

local function dressPortrait(frame)
    local cp = CP()
    local portrait = _G.PlayerTalentFramePortrait or (frame and frame.portrait)
    if not (portrait and chrome) then return end
    if cp and cp.FitWindowPortrait then
        cp.FitWindowPortrait(portrait, chrome)
    end
    if portrait.SetDrawLayer then
        portrait:SetDrawLayer("ARTWORK", 1)
    end
end

local function dressTitle(frame)
    local title = _G.PlayerTalentFrameTitleText or (frame and frame.TitleText)
    if not (title and chrome) then return end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
    title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
    title:SetHeight(16)
    title:SetJustifyH("CENTER")
end

local function styleSearchBox(eb)
    if not eb or eb._duiTalentInputSkinned then return end
    eb._duiTalentInputSkinned = true

    local name = eb.GetName and eb:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right", "Mid" }) do
            neuterTexture(_G[name .. suffix])
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Mid" }) do
        neuterTexture(eb[key])
    end

    -- Match DragonUI's unified Retail search bar (ForeverUI common-search-border 3-slice + gold focus).
    if addon.ForeverUI and addon.ForeverUI.SkinEditBox then
        addon.ForeverUI.SkinEditBox(eb, { height = 22 })
    elseif eb.SetBackdrop then
        eb:SetBackdrop(INPUT_BACKDROP)
        eb:SetBackdropColor(0, 0, 0, 0.55)
        eb:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
        eb:HookScript("OnEditFocusGained", function(self)
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.85, 0.68, 0.25, 1) end
        end)
        eb:HookScript("OnEditFocusLost", function(self)
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9) end
        end)
    end

    if eb.SetTextInsets then
        eb:SetTextInsets(18, 20, 0, 0)
    end

    -- Magnifying glass icon on the left
    local searchIcon = (name and _G[name .. "SearchIcon"]) or eb.searchIcon
    if not searchIcon then
        searchIcon = eb:CreateTexture(nil, "OVERLAY")
        local info = addon.ForeverAtlas and addon.ForeverAtlas["common-search-magnifyingglass"]
        if info then
            searchIcon:SetTexture(info[1])
            searchIcon:SetTexCoord(info[4], info[5], info[6], info[7])
            searchIcon:SetVertexColor(0.75, 0.75, 0.75, 0.9)
        else
            searchIcon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
            searchIcon:SetVertexColor(0.7, 0.7, 0.7, 0.85)
        end
        eb._duiSearchIcon = searchIcon
    end
    searchIcon:ClearAllPoints()
    searchIcon:SetSize(13, 13)
    searchIcon:SetPoint("LEFT", eb, "LEFT", 3, -1)

    -- Non-editable placeholder hint (replaces Blizzard_GlyphUI's literal SEARCH text in the EditBox)
    local searchLabel = _G.SEARCH or "Search"
    local hint = (name and _G[name .. "Instructions"]) or eb.Instructions
    if not hint then
        hint = eb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetText(searchLabel)
        hint:SetTextColor(0.55, 0.55, 0.55, 0.9)
        eb._duiSearchHint = hint
    end
    hint:ClearAllPoints()
    hint:SetPoint("LEFT", eb, "LEFT", 18, 0)

    -- Clear "X" button on the right
    local clear = (name and _G[name .. "ClearButton"]) or eb.clearButton
    if not clear then
        clear = CreateFrame("Button", nil, eb)
        clear:SetSize(16, 16)
        local cTex = clear:CreateTexture(nil, "ARTWORK")
        cTex:SetAllPoints()
        local cInfo = addon.ForeverAtlas and addon.ForeverAtlas["common-search-clearbutton"]
        if cInfo then
            cTex:SetTexture(cInfo[1])
            cTex:SetTexCoord(cInfo[4], cInfo[5], cInfo[6], cInfo[7])
            cTex:SetVertexColor(0.8, 0.8, 0.8, 0.75)
        else
            cTex:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
            cTex:SetAlpha(0.6)
        end
        clear:SetScript("OnEnter", function() cTex:SetVertexColor(1, 1, 1, 1); cTex:SetAlpha(1) end)
        clear:SetScript("OnLeave", function() cTex:SetVertexColor(0.8, 0.8, 0.8, 0.75); cTex:SetAlpha(0.75) end)
        clear:SetScript("OnClick", function()
            eb:SetText("")
            eb:ClearFocus()
            if _G.SetGlyphNameFilter then
                pcall(_G.SetGlyphNameFilter, "")
            end
        end)
        clear:Hide()
        eb._duiClearBtn = clear
    end
    clear:ClearAllPoints()
    clear:SetPoint("RIGHT", eb, "RIGHT", -3, 0)

    local inSync = false
    local function syncPlaceholder(self, focused)
        if inSync then return end
        inSync = true
        local text = self:GetText() or ""
        if text == searchLabel then
            self:SetText("")
            text = ""
        end
        self:SetTextColor(1, 1, 1)
        local hasText = (text ~= "")
        if hasText or focused then
            hint:Hide()
        else
            hint:Show()
        end
        if clear then
            if hasText then clear:Show() else clear:Hide() end
        end
        inSync = false
    end

    eb:HookScript("OnShow", function(self) syncPlaceholder(self, self.HasFocus and self:HasFocus()) end)
    eb:HookScript("OnEditFocusGained", function(self) syncPlaceholder(self, true) end)
    eb:HookScript("OnEditFocusLost", function(self) syncPlaceholder(self, false) end)
    eb:HookScript("OnTextChanged", function(self) syncPlaceholder(self, self.HasFocus and self:HasFocus()) end)

    syncPlaceholder(eb, eb.HasFocus and eb:HasFocus())
end

local function skinDropDown(dd)
    if not dd or dd._duiTalentDropSkinned then return end
    dd._duiTalentDropSkinned = true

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
    dd._duiTalentDropBg = bg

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
    if btn._duiTalentBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") then return false end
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

local function skinButtonsIn(root)
    if not (root and addon.SkinRedButton) then return end
    if isRedSkinnableButton(root) then
        root._duiTalentBtnSkinned = true
        pcall(addon.SkinRedButton, root)
    end
    if root.GetChildren then
        local children = { root:GetChildren() }
        for i = 1, #children do
            skinButtonsIn(children[i])
        end
    end
end

local function skinActionButtons()
    if not addon.SkinRedButton then return end
    for _, name in ipairs(ACTION_BUTTONS) do
        local btn = _G[name]
        if btn and not btn._duiTalentBtnSkinned then
            btn._duiTalentBtnSkinned = true
            pcall(addon.SkinRedButton, btn)
        end
    end
end

-- Crop talent icons cleanly without touching any click or secure handlers.
local function polishTalentIcons()
    for tier = 1, 6 do
        for col = 1, 3 do
            local btn = _G["PlayerTalentFrameTalentsTalentRow" .. tier .. "Talent" .. col]
            if btn and not btn._duiTalentIconCropped then
                btn._duiTalentIconCropped = true
                local icon = btn.icon or _G["PlayerTalentFrameTalentsTalentRow" .. tier .. "Talent" .. col .. "IconTexture"]
                if icon and icon.SetTexCoord then
                    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
            end
        end
    end
end

-- Style the right-edge dual-spec tabs (PlayerSpecTab1 / PlayerSpecTab2).
local function skinSpecSideTabs()
    for i = 1, 2 do
        local tab = _G["PlayerSpecTab" .. i]
        if tab and not tab._duiSpecSideSkinned then
            tab._duiSpecSideSkinned = true
            local regions = { tab:GetRegions() }
            for r = 1, #regions do
                local reg = regions[r]
                if reg and reg:GetObjectType() == "Texture" then
                    local tex = reg:GetTexture()
                    if type(tex) == "string" and strlower(tex):find("spellbook%-skilllinetab") then
                        neuterTexture(reg)
                    end
                end
            end
            local bg = CreateFrame("Frame", nil, tab)
            bg:EnableMouse(false)
            bg:SetFrameLevel(math_max(0, (tab:GetFrameLevel() or 1) - 1))
            bg:SetPoint("TOPLEFT", tab, "TOPLEFT", -3, 3)
            bg:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 3, -3)
            bg:SetBackdrop(INPUT_BACKDROP)
            bg:SetBackdropColor(0.05, 0.05, 0.06, 0.88)
            bg:SetBackdropBorderColor(0.45, 0.42, 0.35, 0.95)
            local nt = tab:GetNormalTexture()
            if nt and nt.SetTexCoord then
                nt:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
        end
    end
end

local function chainTabs()
    local cp = CP()
    local frame = _G.PlayerTalentFrame
    if not (frame and chrome and cp and cp.ReskinTab) then return end

    local numTabs = math_max(frame.numTabs or 3, 4)
    local visible = {}
    for i = 1, numTabs do
        local tab = _G["PlayerTalentFrameTab" .. i]
        if tab and tab:IsShown() then
            if not tab._duiTalentTabHooked then
                tab._duiTalentTabHooked = true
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
    local maxStrip = (frame:GetWidth() or 646) - startX - 8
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

local function skinGlyphUI()
    local gf = _G.GlyphFrame
    if not gf then return end

    if _G.GlyphFrameSearchBox then
        styleSearchBox(_G.GlyphFrameSearchBox)
    end
    if _G.GlyphFrameFilterDropDown then
        skinDropDown(_G.GlyphFrameFilterDropDown)
    end
    skinButtonsIn(gf)
end

local function buildTalentFrame()
    local frame = _G.PlayerTalentFrame
    local cp = CP()
    if not frame or frame._duiTalentMoPSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    if InCombatLockdown and InCombatLockdown() then
        if addon.CombatQueue then
            addon.CombatQueue:Add("talents_mop_skin", buildTalentFrame)
        end
        return
    end
    frame._duiTalentMoPSkinned = true

    hideStockArt(frame)
    chrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)
    tintBody()
    dressPortrait(frame)
    dressTitle(frame)

    local closeBtn = _G.PlayerTalentFrameCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, chrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    skinActionButtons()
    skinSpecSideTabs()
    polishTalentIcons()
    chainTabs()
    skinGlyphUI()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockArt(frame)
        tintBody()
        dressPortrait(frame)
        dressTitle(frame)
        skinActionButtons()
        skinSpecSideTabs()
        polishTalentIcons()
        chainTabs()
        skinGlyphUI()
    end)

    if _G.PlayerTalentFrame_UpdateTabs and not frame._duiTalentTabsHooked then
        frame._duiTalentTabsHooked = true
        hooksecurefunc("PlayerTalentFrame_UpdateTabs", function()
            if not IsModuleEnabled() then return end
            skinActionButtons()
            chainTabs()
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(buildTalentFrame)
    if not ok and addon.Error then
        addon:Error("MoP Talent/Glyph reskin failed: " .. tostring(err))
    end
end

local function safeSkinGlyphs()
    local ok, err = pcall(skinGlyphUI)
    if not ok and addon.Error then
        addon:Error("MoP Glyph reskin failed: " .. tostring(err))
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        if IsAddOnLoaded("Blizzard_TalentUI") then
            safeBuild()
        end
        if IsAddOnLoaded("Blizzard_GlyphUI") then
            safeSkinGlyphs()
        end
    elseif event == "ADDON_LOADED" then
        if name == "Blizzard_TalentUI" then
            safeBuild()
        elseif name == "Blizzard_GlyphUI" then
            safeSkinGlyphs()
        end
    end
end)
