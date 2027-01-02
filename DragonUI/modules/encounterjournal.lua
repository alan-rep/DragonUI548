-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for Blizzard_EncounterJournal (Codex des donjons).
-- Strictly visual & taint-safe: never modifies UIPanelWindows or secure handlers.

local addon = select(2, ...)
if not addon then return end

if (select(4, GetBuildInfo()) or 0) < 50000 then return end

local _G = _G
local ipairs = ipairs
local math_max = math.max
local pcall = pcall
local rawget = rawget
local strlower = string.lower
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsAddOnLoaded = IsAddOnLoaded
local UpdateUIPanelPositions = UpdateUIPanelPositions
local hooksecurefunc = hooksecurefunc

local EJModule = { initialized = false, applied = false }

local function localized(key)
    local strings = addon.L
    local text = type(strings) == "table" and rawget(strings, key)
    if type(text) ~= "string" or text == "" then return key end
    return text
end

if addon.RegisterModule then
    addon:RegisterModule("encounterjournal", EJModule,
        localized("Dungeon Journal"),
        localized("Retail-style frame, search bar, dropdowns, and buttons for the Dungeon Journal"),
        { lifecyclePrefix = "EncounterJournal", loadOnce = true })
end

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

local chrome

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("encounterjournal")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiEJHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiEJHidden = true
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

local function styleSearchBox(eb)
    if not eb or eb._duiEJInputSkinned then return end
    eb._duiEJInputSkinned = true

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

    local searchLabel = _G.SEARCH or "Search"
    eb:HookScript("OnEditFocusGained", function(self)
        if (self:GetText() or "") == searchLabel then
            self:SetText("")
            self:SetTextColor(1, 1, 1)
        end
    end)
end

local function getTierDropDown(frame)
    local f = frame or _G.EncounterJournal
    return _G.EncounterJournalInstanceSelectTierDropDown
        or (f and f.instanceSelect and f.instanceSelect.tierDropDown)
end

local function layoutDropDownBg(dd)
    local bg = dd and dd._duiEJDropBg
    if not bg then return end
    bg:ClearAllPoints()
    local w = dd.GetWidth and dd:GetWidth() or 0
    if w >= 64 then
        bg:SetPoint("TOPLEFT", dd, "TOPLEFT", 16, -2)
        bg:SetPoint("BOTTOMRIGHT", dd, "BOTTOMRIGHT", -16, 4)
    else
        bg:SetSize(140, 24)
        bg:SetPoint("TOPLEFT", dd, "TOPLEFT", 0, -2)
    end
end

local function skinDropDown(dd)
    if not dd or dd._duiEJDropSkinned or dd.displayMode == "MENU" then return end
    dd._duiEJDropSkinned = true

    local name = dd.GetName and dd:GetName()
    for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
        neuterTexture((name and _G[name .. suffix]) or dd[suffix])
    end

    local bg = CreateFrame("Frame", nil, dd)
    bg:EnableMouse(false)
    bg:SetFrameLevel(math_max(1, (dd:GetFrameLevel() or 2) - 1))
    bg:SetBackdrop(INPUT_BACKDROP)
    bg:SetBackdropColor(0, 0, 0, 0.55)
    bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    dd._duiEJDropBg = bg
    layoutDropDownBg(dd)
    dd:HookScript("OnShow", layoutDropDownBg)
    dd:HookScript("OnSizeChanged", layoutDropDownBg)

    local btn = (name and _G[name .. "Button"]) or dd.Button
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

    local text = (name and _G[name .. "Text"]) or dd.Text
    if text then
        text:ClearAllPoints()
        text:SetPoint("LEFT", bg, "LEFT", 8, 0)
        text:SetPoint("RIGHT", bg, "RIGHT", -24, 0)
        text:SetJustifyH("LEFT")
    end
end

local function isRedSkinnableButton(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if btn._duiEJBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab") or name:find("CloseButton") or name:find("Scroll") or name:find("Rotate") or name:find("NavBar") then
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

local function walkAndSkinControls(root, depth)
    if not root or (depth or 0) > 6 then return end
    local ot = root.GetObjectType and root:GetObjectType()
    if ot == "Button" then
        if addon.SkinRedButton and isRedSkinnableButton(root) then
            root._duiEJBtnSkinned = true
            pcall(addon.SkinRedButton, root)
        end
    elseif ot == "EditBox" then
        styleSearchBox(root)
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
    if leftBtn and not leftBtn._duiEJRotSkinned then
        leftBtn._duiEJRotSkinned = true
        pcall(cp.StyleModelButton, leftBtn, "common-icon-rotateright")
    end
    if rightBtn and not rightBtn._duiEJRotSkinned then
        rightBtn._duiEJRotSkinned = true
        pcall(cp.StyleModelButton, rightBtn, "common-icon-rotateleft")
    end
end

local function positionSideTabs(frame)
    local ej = frame or _G.EncounterJournal
    local info = (ej and ej.encounter and ej.encounter.info) or _G.EncounterJournalEncounterFrameInfo
    if not (ej and info) then return end

    local overviewTab = _G.EncounterJournalEncounterFrameInfoOverviewTab or info.overviewTab
    local bossTab = _G.EncounterJournalEncounterFrameInfoBossTab or info.bossTab
    local lootTab = _G.EncounterJournalEncounterFrameInfoLootTab or info.lootTab
    local modelTab = _G.EncounterJournalEncounterFrameInfoModelTab or info.modelTab

    local ordered = {}
    if overviewTab then ordered[#ordered + 1] = overviewTab end
    if bossTab then ordered[#ordered + 1] = bossTab end
    if lootTab then ordered[#ordered + 1] = lootTab end
    if modelTab then ordered[#ordered + 1] = modelTab end

    if #ordered == 0 then return end
    ordered[1]:ClearAllPoints()
    ordered[1]:SetPoint("TOPLEFT", ej, "TOPRIGHT", -10, -35)
    for i = 2, #ordered do
        ordered[i]:ClearAllPoints()
        ordered[i]:SetPoint("TOP", ordered[i - 1], "BOTTOM", 0, 2)
    end
end

local function polishEJContents(frame)
    local cp = CP()
    if chrome and cp then
        if cp.TintWindowChrome then cp.TintWindowChrome(chrome) end
        local portrait = _G.EncounterJournalPortrait or frame.portrait
        if portrait and cp.FitWindowPortrait then
            cp.FitWindowPortrait(portrait, chrome)
            if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
        end
        local title = _G.EncounterJournalTitleText or frame.TitleText
        if title then
            title:ClearAllPoints()
            title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
            title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
            title:SetHeight(16)
            title:SetJustifyH("CENTER")
        end
    end

    local searchBox = _G.EncounterJournalSearchBox or frame.searchBox
    if searchBox then
        styleSearchBox(searchBox)
    end
    local tierDD = getTierDropDown(frame)
    if tierDD then
        skinDropDown(tierDD)
        layoutDropDownBg(tierDD)
    end

    styleRotatePair(
        _G.EncounterJournalEncounterFrameInfoModelFrameRotateLeftButton,
        _G.EncounterJournalEncounterFrameInfoModelFrameRotateRightButton
    )
    positionSideTabs(frame)

    walkAndSkinControls(frame, 0)
end

local function build()
    local frame = _G.EncounterJournal
    local cp = CP()
    if not frame or frame._duiEJSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiEJSkinned = true

    nudgePanel(frame)
    hideStockChrome(frame, "EncounterJournal")
    chrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)

    local closeBtn = _G.EncounterJournalCloseButton or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, chrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    polishEJContents(frame)

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        hideStockChrome(frame, "EncounterJournal")
        polishEJContents(frame)
    end)

    if _G.EncounterJournal_DisplayInstance and not frame._duiEJHooks then
        frame._duiEJHooks = true
        hooksecurefunc("EncounterJournal_DisplayInstance", function()
            if not IsModuleEnabled() then return end
            polishEJContents(frame)
        end)
        if _G.EncounterJournal_DisplayEncounter then
            hooksecurefunc("EncounterJournal_DisplayEncounter", function()
                if not IsModuleEnabled() then return end
                polishEJContents(frame)
            end)
        end
        if _G.EncounterJournal_SetTab then
            hooksecurefunc("EncounterJournal_SetTab", function()
                if not IsModuleEnabled() then return end
                positionSideTabs(frame)
            end)
        end
    end

    if _G.ToggleDropDownMenu and not frame._duiEJDropMenuHooked then
        frame._duiEJDropMenuHooked = true
        local function isDescendantOf(child, ancestor)
            local cur = child
            for _ = 1, 12 do
                if not cur then return false end
                if cur == ancestor then return true end
                cur = cur.GetParent and cur:GetParent()
            end
            return false
        end
        hooksecurefunc("ToggleDropDownMenu", function(level, _, dropDownFrame, anchorName)
            if not IsModuleEnabled() then return end
            if (level or 1) ~= 1 then return end
            if not (frame and frame:IsShown()) then return end
            local instSelect = frame.instanceSelect or _G.EncounterJournalInstanceSelect
            if not (instSelect and instSelect:IsShown()) then return end

            local activeDD = dropDownFrame or _G.UIDROPDOWNMENU_OPEN_MENU
            if type(activeDD) == "string" then activeDD = _G[activeDD] end
            local focus = GetMouseFocus and GetMouseFocus()

            local fromInstSelect = (activeDD and isDescendantOf(activeDD, instSelect))
                or (focus and isDescendantOf(focus, instSelect))
            if not fromInstSelect then return end

            local list = _G.DropDownList1
            if not (list and list:IsShown()) then return end

            local anchor
            if focus and focus ~= _G.WorldFrame and focus.GetObjectType and focus:GetObjectType() == "Button" and isDescendantOf(focus, instSelect) then
                anchor = focus
            elseif type(anchorName) == "table" then
                anchor = anchorName
            elseif type(anchorName) == "string" and anchorName ~= "cursor" and _G[anchorName] then
                anchor = _G[anchorName]
            else
                anchor = activeDD
            end
            if anchor then
                list:ClearAllPoints()
                list:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
            end
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Dungeon Journal reskin failed: " .. tostring(err))
    end
end

function addon.ApplyEncounterJournalSystem()
    if not IsModuleEnabled() then return end
    EJModule.initialized = true
    EJModule.applied = true
    if IsAddOnLoaded("Blizzard_EncounterJournal") then
        safeBuild()
    end
end

function addon.RestoreEncounterJournalSystem()
    EJModule.applied = false
end

function addon.RefreshEncounterJournalSystem()
    if IsModuleEnabled() then addon.ApplyEncounterJournalSystem() else addon.RestoreEncounterJournalSystem() end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        addon.ApplyEncounterJournalSystem()
    elseif event == "ADDON_LOADED" and name == "Blizzard_EncounterJournal" then
        safeBuild()
    end
end)
