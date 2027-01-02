-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for Mounts, Pets & Appearances:
--   * Blizzard_PetJournal (PetJournalParent: Mounts, Pets, and any server-added Appearances/Wardrobe tab)
--   * Blizzard_ItemAlterationUI (TransmogrifyFrame at the Ethereal Transmogrifier)

local addon = select(2, ...)
if not addon then return end

-- Only active on MoP 5.0+; WotLK 3.3.5a uses DragonUI's standalone Collections window.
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
local UpdateUIPanelPositions = UpdateUIPanelPositions
local hooksecurefunc = hooksecurefunc

local PANEL_X_NUDGE = 6

local INPUT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local STOCK_REGION_KEYS = {
    "Bg", "TitleBg", "TopTileStreaks", "PortraitFrame",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
    "TopFiligree", "BottomLine", "Shadow",
}

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("collections")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiColHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiColHidden = true
    tex:SetAlpha(0)
    tex:Hide()
    tex.Show = tex.Hide
end

local function hideStockChrome(frame, prefix)
    if prefix then
        for _, key in ipairs(STOCK_REGION_KEYS) do
            neuterTexture(_G[prefix .. key])
        end
    end
    if frame then
        for _, key in ipairs(STOCK_REGION_KEYS) do
            neuterTexture(frame[key])
        end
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

local function dressTitle(title, chrome)
    if not (title and chrome) then return end
    title:ClearAllPoints()
    title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
    title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
    title:SetHeight(16)
    title:SetJustifyH("CENTER")
end

local function styleInputBox(eb)
    if not eb or eb._duiColInputSkinned then return end
    eb._duiColInputSkinned = true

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

    local searchIcon = (name and _G[name .. "SearchIcon"]) or eb.searchIcon
    if searchIcon then
        searchIcon:ClearAllPoints()
        searchIcon:SetSize(13, 13)
        searchIcon:SetPoint("LEFT", eb, "LEFT", 3, -1)
        if eb.SetTextInsets then eb:SetTextInsets(18, 20, 0, 0) end
    elseif eb.SetTextInsets then
        eb:SetTextInsets(8, 8, 0, 0)
    end

    local instructions = (name and _G[name .. "Instructions"]) or eb.Instructions
    if instructions then
        instructions:ClearAllPoints()
        instructions:SetPoint("LEFT", eb, "LEFT", 18, 0)
    end

    local clear = (name and _G[name .. "ClearButton"]) or eb.clearButton
    if clear then
        clear:ClearAllPoints()
        clear:SetPoint("RIGHT", eb, "RIGHT", -3, 0)
    end

    -- Safety: if a custom search box puts literal SEARCH text inside the box, clear it on focus.
    local searchLabel = _G.SEARCH or "Search"
    eb:HookScript("OnEditFocusGained", function(self)
        if (self:GetText() or "") == searchLabel then
            self:SetText("")
            self:SetTextColor(1, 1, 1)
        end
    end)
end

local function skinDropDown(dd)
    if not dd or dd._duiColDropSkinned then return end
    dd._duiColDropSkinned = true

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
    dd._duiColDropBg = bg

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
    if btn._duiColBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") or name:find("Rotate") then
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

local function isDropDownFrame(frame)
    local name = frame and frame.GetName and frame:GetName()
    if not name or name == "" then return false end
    return (_G[name .. "Left"] and _G[name .. "Middle"] and _G[name .. "Right"] and _G[name .. "Button"]) and true or false
end

-- Recursively skins buttons, search/input EditBoxes, and classic UIDropDownMenus inside a panel
-- (covers MountJournal, PetJournal, and any server-added Appearances/Wardrobe tab automatically).
local function walkAndSkinControls(root, depth)
    if not root or (depth or 0) > 6 then return end
    local ot = root.GetObjectType and root:GetObjectType()
    if ot == "Button" then
        if addon.SkinRedButton and isRedSkinnableButton(root) then
            root._duiColBtnSkinned = true
            pcall(addon.SkinRedButton, root)
        end
    elseif ot == "EditBox" then
        styleInputBox(root)
    elseif ot == "Frame" and isDropDownFrame(root) then
        skinDropDown(root)
    end
    if root.GetChildren then
        local children = { root:GetChildren() }
        for i = 1, #children do
            walkAndSkinControls(children[i], (depth or 0) + 1)
        end
    end
end

local function styleRotatePair(leftBtn, rightBtn)
    local cp = CP()
    if not (cp and cp.StyleModelButton) then return end
    if leftBtn and not leftBtn._duiColRotSkinned then
        leftBtn._duiColRotSkinned = true
        pcall(cp.StyleModelButton, leftBtn, "common-icon-rotateright")
    end
    if rightBtn and not rightBtn._duiColRotSkinned then
        rightBtn._duiColRotSkinned = true
        pcall(cp.StyleModelButton, rightBtn, "common-icon-rotateleft")
    end
end

-- ============================================================================
-- 1. Blizzard_PetJournal (PetJournalParent: Mounts, Pets, ToyBox, Heirlooms, Appearances)
-- ============================================================================
local pjChrome
local polishPetJournalContents

local function isBottomTabCandidate(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if not btn:IsShown() then return false end
    local name = btn.GetName and btn:GetName() or ""
    local lower = strlower(name)
    if lower:find("close") or lower:find("portrait") or lower:find("rotate") or lower:find("filter") then
        return false
    end
    if name ~= "" and _G[name .. "Left"] and _G[name .. "Middle"] and _G[name .. "Right"] then
        return true
    end
    if btn.Left and btn.Middle and btn.Right then
        return true
    end
    if lower:find("tab%d*$") then
        return true
    end
    return false
end

local function ensureNamedTabPieces(tab)
    -- CP.ReskinTab expects _G[name .. key]; if a server-added tab only stores tab.Left etc.
    -- without global names, expose its regions under its global name so ReskinTab styles it identically.
    local name = tab.GetName and tab:GetName()
    if name and name ~= "" and _G[name .. "Left"] then
        return true
    end
    if not (name and name ~= "") then
        return false
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled", "Text" }) do
        if not _G[name .. key] and tab[key] then
            _G[name .. key] = tab[key]
        end
    end
    return _G[name .. "Left"] ~= nil
end

local function stripStockTabHighlights(tab)
    if not tab then return end
    local name = tab.GetName and tab:GetName()
    if name and name ~= "" then
        for _, suffix in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight", "HighlightTexture" }) do
            neuterTexture(_G[name .. suffix])
        end
    end
    for _, key in ipairs({ "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do
        neuterTexture(tab[key])
    end
    local keep = {}
    if tab._duiHighlight then
        for _, tex in ipairs(tab._duiHighlight) do
            keep[tex] = true
        end
    end
    if tab.GetRegions then
        local regions = { tab:GetRegions() }
        for i = 1, #regions do
            local reg = regions[i]
            if reg and not keep[reg] and reg.GetObjectType and reg:GetObjectType() == "Texture" then
                local layer = reg.GetDrawLayer and reg:GetDrawLayer()
                if layer == "HIGHLIGHT" then
                    neuterTexture(reg)
                end
            end
        end
    end
end

local function chainPetJournalTabs()
    local cp = CP()
    local frame = _G.PetJournalParent
    if not (frame and pjChrome and cp and cp.ReskinTab) then return end

    local visible = {}
    local seen = {}
    local function addTab(tab)
        if not (tab and tab:IsShown()) or seen[tab] then return end
        seen[tab] = true
        visible[#visible + 1] = tab
    end

    local numTabs = math_max(frame.numTabs or 2, 10)
    for i = 1, numTabs do
        addTab(_G["PetJournalParentTab" .. i])
    end
    for i = 1, 10 do
        local cTab = _G["CollectionsJournalTab" .. i]
        if cTab and cTab:GetParent() == frame then
            addTab(cTab)
        end
    end

    -- Discover any custom server-added tabs (Toy Box, Heirlooms, Appearances/Wardrobe)
    if frame.GetChildren then
        local children = { frame:GetChildren() }
        for i = 1, #children do
            local child = children[i]
            if not seen[child] and isBottomTabCandidate(child) then
                addTab(child)
            end
        end
    end

    if #visible == 0 then return end

    -- Preserve left-to-right tab order (ID first if assigned, otherwise visual X coordinate)
    table.sort(visible, function(a, b)
        local idA = (a.GetID and a:GetID()) or 0
        local idB = (b.GetID and b:GetID()) or 0
        if idA > 0 and idB > 0 and idA ~= idB then
            return idA < idB
        end
        return (a:GetLeft() or 0) < (b:GetLeft() or 0)
    end)

    local tabTexLower = strlower(addon._dir .. "UI\\uiframetabs")
    for _, tab in ipairs(visible) do
        if not tab._duiColTabHooked then
            tab._duiColTabHooked = true
            tab:HookScript("OnShow", chainPetJournalTabs)
            tab:HookScript("OnHide", chainPetJournalTabs)
            tab:HookScript("OnClick", function()
                if IsModuleEnabled() and polishPetJournalContents then
                    polishPetJournalContents()
                    -- Re-run on next frame so server-added tabs (Toy Box, Heirlooms, Appearances)
                    -- that overwrite tab textures or show sub-panel chrome after OnClick get re-skinned.
                    if not frame._duiColDefer then
                        frame._duiColDefer = CreateFrame("Frame", nil, frame)
                    end
                    frame._duiColDefer:SetScript("OnUpdate", function(self)
                        self:SetScript("OnUpdate", nil)
                        if IsModuleEnabled() and frame:IsShown() then
                            polishPetJournalContents()
                        end
                    end)
                end
            end)
        end
        tab._duiRelayout = chainPetJournalTabs
        if ensureNamedTabPieces(tab) then
            local tName = tab.GetName and tab:GetName()
            local leftTex = (tName and _G[tName .. "Left"]) or tab.Left
            local curTex = leftTex and leftTex.GetTexture and leftTex:GetTexture()
            if type(curTex) ~= "string" or strlower(curTex) ~= tabTexLower then
                tab._duiReskinned = nil
            end
            cp.ReskinTab(tab)
            stripStockTabHighlights(tab)
        end
    end

    local startX = cp.TAB_START_X or 11
    local gap = cp.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 703) - startX - 8
    local total = 0
    for i, tab in ipairs(visible) do
        total = total + (tab:GetWidth() or 62) + (i > 1 and gap or 0)
    end
    if total > maxStrip and #visible > 0 then
        local scale = maxStrip / total
        for _, tab in ipairs(visible) do
            local newW = math_max(54, math_floor((tab:GetWidth() or 62) * scale))
            tab:SetWidth(newW)
            local tName = tab.GetName and tab:GetName()
            local text = (tName and _G[tName .. "Text"]) or tab.Text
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
            tab:SetPoint("TOPLEFT", pjChrome, "BOTTOMLEFT", startX, 2)
        end
        prev = tab
    end
end

polishPetJournalContents = function()
    local frame = _G.PetJournalParent
    if not frame then return end

    hideStockChrome(frame, "PetJournalParent")
    if frame.GetChildren then
        local children = { frame:GetChildren() }
        for i = 1, #children do
            local child = children[i]
            if child and child ~= pjChrome and child.IsShown and child:IsShown() then
                local cName = child.GetName and child:GetName()
                if cName and (cName:find("ToyBox") or cName:find("Heirloom") or cName:find("Wardrobe") or cName:find("Collection")) then
                    hideStockChrome(child, cName)
                end
            end
        end
    end

    local cp = CP()
    if pjChrome and cp and cp.TintWindowChrome then
        cp.TintWindowChrome(pjChrome)
    end

    local portrait = _G.PetJournalParentPortrait or frame.portrait
    if portrait and pjChrome and cp and cp.FitWindowPortrait then
        cp.FitWindowPortrait(portrait, pjChrome)
        if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
    end
    dressTitle(_G.PetJournalParentTitleText or frame.TitleText, pjChrome)

    -- Known MountJournal / PetJournal search boxes & buttons
    if _G.MountJournalSearchBox then styleInputBox(_G.MountJournalSearchBox) end
    if _G.PetJournalSearchBox then styleInputBox(_G.PetJournalSearchBox) end

    local knownButtons = {
        "MountJournalMountButton",
        "MountJournalFilterButton",
        "PetJournalSummonButton",
        "PetJournalFindBattle",
        "PetJournalFilterButton",
    }
    if addon.SkinRedButton then
        for _, name in ipairs(knownButtons) do
            local btn = _G[name]
            if btn and not btn._duiColBtnSkinned then
                btn._duiColBtnSkinned = true
                pcall(addon.SkinRedButton, btn)
            end
        end
    end

    -- Rotate buttons on Mount & Pet model previews
    local mj = _G.MountJournal
    if mj and mj.MountDisplay and mj.MountDisplay.ModelFrame then
        local mf = mj.MountDisplay.ModelFrame
        styleRotatePair(mf.RotateLeftButton, mf.RotateRightButton)
    end
    styleRotatePair(_G.PetJournalPetCardModelFrameRotateLeftButton, _G.PetJournalPetCardModelFrameRotateRightButton)

    -- Dynamic pass picks up all remaining buttons, search boxes, and dropdowns across every tab
    -- (including server-added Toy Box, Heirlooms, and Appearances/Wardrobe tabs).
    walkAndSkinControls(frame, 0)
    for _, extraName in ipairs({ "ToyBox", "HeirloomsJournal", "WardrobeCollectionFrame", "CollectionsJournal" }) do
        local extra = _G[extraName]
        if extra and extra ~= frame then
            walkAndSkinControls(extra, 0)
        end
    end
    chainPetJournalTabs()
end

local function buildPetJournal()
    local frame = _G.PetJournalParent
    local cp = CP()
    if not frame or frame._duiColMoPSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiColMoPSkinned = true

    nudgePanel(frame)
    hideStockChrome(frame, "PetJournalParent")
    pjChrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)

    local closeBtn = _G.PetJournalParentCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, pjChrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    polishPetJournalContents()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockChrome(frame, "PetJournalParent")
        polishPetJournalContents()
    end)

    if _G.PetJournalParent_SetTab and not frame._duiColSetTabHooked then
        frame._duiColSetTabHooked = true
        hooksecurefunc("PetJournalParent_SetTab", function()
            if not IsModuleEnabled() then return end
            polishPetJournalContents()
        end)
    end
end

-- ============================================================================
-- 2. Blizzard_ItemAlterationUI (TransmogrifyFrame - Apparence / Transmogrification)
-- ============================================================================
local tmogChrome

local function polishTransmogFrame()
    local frame = _G.TransmogrifyFrame
    local cp = CP()
    if not frame then return end

    hideStockChrome(frame, "TransmogrifyFrame")
    if tmogChrome and cp and cp.TintWindowChrome then
        cp.TintWindowChrome(tmogChrome)
    end
    local portrait = _G.TransmogrifyFramePortrait or frame.portrait
    if portrait and tmogChrome and cp and cp.FitWindowPortrait then
        cp.FitWindowPortrait(portrait, tmogChrome)
        if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
    end
    dressTitle(_G.TransmogrifyFrameTitleText or frame.TitleText, tmogChrome)

    if _G.TransmogrifyApplyButton and addon.SkinRedButton and not _G.TransmogrifyApplyButton._duiColBtnSkinned then
        _G.TransmogrifyApplyButton._duiColBtnSkinned = true
        pcall(addon.SkinRedButton, _G.TransmogrifyApplyButton)
    end
    styleRotatePair(_G.TransmogrifyModelFrameRotateLeftButton, _G.TransmogrifyModelFrameRotateRightButton)
    walkAndSkinControls(frame, 0)
end

local function buildTransmogFrame()
    local frame = _G.TransmogrifyFrame
    local cp = CP()
    if not frame or frame._duiColTmogSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiColTmogSkinned = true

    nudgePanel(frame)
    hideStockChrome(frame, "TransmogrifyFrame")
    tmogChrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)

    local closeBtn = _G.TransmogrifyFrameCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, tmogChrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    polishTransmogFrame()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        polishTransmogFrame()
    end)
end

-- ============================================================================
-- 3. Whitemane RebuffedCollectionsFrame (Toy Box, Heirlooms, Appearances)
-- ============================================================================
local rcChrome
local polishRebuffedCollections

local function chainRebuffedTabs()
    local cp = CP()
    local frame = _G.RebuffedCollectionsFrame
    if not (frame and rcChrome and cp and cp.ReskinTab) then return end

    local visible = {}
    local seen = {}
    for i = 1, 8 do
        local tab = _G["RebuffedCollectionsFrameTab" .. i]
        if tab and tab:IsShown() and not seen[tab] then
            seen[tab] = true
            visible[#visible + 1] = tab
        end
    end
    if #visible == 0 then return end

    table.sort(visible, function(a, b)
        local idA = (a.GetID and a:GetID()) or 0
        local idB = (b.GetID and b:GetID()) or 0
        if idA > 0 and idB > 0 and idA ~= idB then
            return idA < idB
        end
        return (a:GetLeft() or 0) < (b:GetLeft() or 0)
    end)

    for _, tab in ipairs(visible) do
        if not tab._duiRebTabHooked then
            tab._duiRebTabHooked = true
            tab:HookScript("OnShow", chainRebuffedTabs)
            tab:HookScript("OnHide", chainRebuffedTabs)
            tab:HookScript("OnClick", function()
                if IsModuleEnabled() and polishRebuffedCollections then
                    polishRebuffedCollections()
                end
            end)
        end
        tab._duiRelayout = chainRebuffedTabs
        if ensureNamedTabPieces(tab) then
            cp.ReskinTab(tab)
            stripStockTabHighlights(tab)
        end
    end

    local startX = cp.TAB_START_X or 11
    local gap = cp.TAB_GAP or 1
    local maxStrip = (frame:GetWidth() or 703) - startX - 8
    local total = 0
    for i, tab in ipairs(visible) do
        total = total + (tab:GetWidth() or 62) + (i > 1 and gap or 0)
    end
    if total > maxStrip and #visible > 0 then
        local scale = maxStrip / total
        for _, tab in ipairs(visible) do
            local newW = math_max(54, math_floor((tab:GetWidth() or 62) * scale))
            tab:SetWidth(newW)
            local tName = tab.GetName and tab:GetName()
            local text = (tName and _G[tName .. "Text"]) or tab.Text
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
            tab:SetPoint("TOPLEFT", rcChrome, "BOTTOMLEFT", startX, 2)
        end
        prev = tab
    end
end

polishRebuffedCollections = function()
    local frame = _G.RebuffedCollectionsFrame
    if not frame then return end

    hideStockChrome(frame, "RebuffedCollectionsFrame")
    local cp = CP()
    if rcChrome and cp and cp.TintWindowChrome then
        cp.TintWindowChrome(rcChrome)
    end

    local portrait = _G.RebuffedCollectionsFramePortrait or frame.portrait
    if portrait and rcChrome and cp and cp.FitWindowPortrait then
        cp.FitWindowPortrait(portrait, rcChrome)
        if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
    end
    dressTitle(_G.RebuffedCollectionsFrameTitleText or frame.TitleText, rcChrome)

    if frame.ToyBox and frame.ToyBox.SearchBox then
        styleInputBox(frame.ToyBox.SearchBox)
    end
    if frame.Heirlooms and frame.Heirlooms.SearchBox then
        styleInputBox(frame.Heirlooms.SearchBox)
    end

    walkAndSkinControls(frame, 0)
    if _G.RebuffedWardrobe then
        walkAndSkinControls(_G.RebuffedWardrobe, 0)
    end
    chainRebuffedTabs()
end

local function buildRebuffedCollections()
    local frame = _G.RebuffedCollectionsFrame
    local cp = CP()
    if not frame or frame._duiRebSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiRebSkinned = true

    nudgePanel(frame)
    hideStockChrome(frame, "RebuffedCollectionsFrame")
    rcChrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)

    local closeBtn = _G.RebuffedCollectionsFrameCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, rcChrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    if addon.MakeFrameMovable then
        addon.MakeFrameMovable(frame)
    end
    if addon.AttachFrameDragHandle and not frame._duiTitleDrag then
        local titleDrag = CreateFrame("Frame", nil, frame)
        titleDrag:SetPoint("TOPLEFT", rcChrome, "TOPLEFT", 56, 0)
        titleDrag:SetPoint("TOPRIGHT", rcChrome, "TOPRIGHT", -26, 0)
        titleDrag:SetHeight(24)
        titleDrag:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
        addon.AttachFrameDragHandle(titleDrag, frame)
        frame._duiTitleDrag = titleDrag
    end

    polishRebuffedCollections()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        polishRebuffedCollections()
    end)

    if frame.SetTab and not frame._duiRebSetTabHooked then
        frame._duiRebSetTabHooked = true
        hooksecurefunc(frame, "SetTab", function()
            if IsModuleEnabled() then
                polishRebuffedCollections()
            end
        end)
    end
end

local function safeRun(label, fn)
    local ok, err = pcall(fn)
    if not ok and addon.Error then
        addon:Error(label .. " reskin failed: " .. tostring(err))
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        if IsAddOnLoaded("Blizzard_PetJournal") then
            safeRun("PetJournal", buildPetJournal)
        end
        if IsAddOnLoaded("Blizzard_ItemAlterationUI") then
            safeRun("Transmogrify", buildTransmogFrame)
        end
        if _G.RebuffedCollectionsFrame then
            safeRun("RebuffedCollections", buildRebuffedCollections)
        end
    elseif event == "ADDON_LOADED" then
        if name == "Blizzard_PetJournal" then
            safeRun("PetJournal", buildPetJournal)
        elseif name == "Blizzard_ItemAlterationUI" then
            safeRun("Transmogrify", buildTransmogFrame)
        end
        if _G.RebuffedCollectionsFrame and not _G.RebuffedCollectionsFrame._duiRebSkinned then
            safeRun("RebuffedCollections", buildRebuffedCollections)
        end
        if pjChrome and type(name) == "string" then
            local lower = strlower(name)
            if lower:find("collection") or lower:find("toy") or lower:find("heirloom") or lower:find("wardrobe") then
                safeRun("PetJournalExtra", polishPetJournalContents)
            end
        end
    end
end)
