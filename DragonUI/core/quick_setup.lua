-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

--[[
================================================================================
DragonUI - First-Run Quick Setup
================================================================================
Lightweight, non-intrusive onboarding popup shown once per account on first
install (and reopenable anytime via /dui setup or General -> Quick Setup).
Lets new users pick:
  1. Theme: Light vs Dark Mode
  2. Nameplate Auras: Advanced (Default) vs Minimalist + Enemy Cooldowns toggle
  3. Direct access to Editor Mode or Full Options
================================================================================
]]

local addon = select(2, ...)
local L = addon.L

local quickSetupFrame = nil

local function RefreshNameplateModules()
    local NP = addon.Nameplates
    if NP and NP.auras and NP.auras.RefreshAll then
        NP.auras.RefreshAll()
    end
    if NP and NP.aura_advanced and NP.aura_advanced.RefreshAll then
        NP.aura_advanced.RefreshAll()
    end
    if NP and NP.cooldowns and NP.cooldowns.RefreshAll then
        NP.cooldowns.RefreshAll()
    end
    if addon.RefreshNameplates then
        addon.RefreshNameplates()
    end
end

-- Shared nameplate aura preset applier (also used by DragonUI_Options tab_nameplates.lua)
function addon:ApplyNameplateAuraPreset(presetKey)
    if not (self.db and self.db.profile and self.db.profile.modules) then return end
    local np = self.db.profile.modules.nameplates
    if not np then return end
    local defNP = self.defaults and self.defaults.profile
        and self.defaults.profile.modules and self.defaults.profile.modules.nameplates

    if presetKey == "minimal" then
        np.showDebuffs = true
        np.auraMode = "simple"
        np.debuffCroppedStyle = false
        np.debuffBorderStyle = "default"
    else -- "advanced" (default)
        np.showDebuffs = true
        np.auraMode = "advanced"
        np.debuffCroppedStyle = true
        np.debuffBorderStyle = "default"
        if defNP and defNP.auraAdv and self.DeepCopy then
            np.auraAdv = self.DeepCopy(defNP.auraAdv)
        end
    end

    RefreshNameplateModules()
end

local function MarkDone()
    if addon.db and addon.db.global then
        addon.db.global.quickSetupDone = true
    end
end

local function SetChoiceActive(btn, active)
    if not btn then return end
    if active then
        btn:SetAlpha(1)
        if btn._activeRing then btn._activeRing:Show() end
    else
        btn:SetAlpha(0.72)
        if btn._activeRing then btn._activeRing:Hide() end
    end
end

local function DecorateChoiceButton(btn)
    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    ring:SetBlendMode("ADD")
    ring:SetVertexColor(1.0, 0.82, 0.0, 0.85)
    ring:SetPoint("TOPLEFT", btn, "TOPLEFT", -10, 6)
    ring:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 10, -6)
    ring:Hide()
    btn._activeRing = ring
    return btn
end

local function CreateQuickSetupFrame()
    if quickSetupFrame then return quickSetupFrame end
    local FUI = addon.ForeverUI
    if not FUI or not FUI.CreateDialog then return nil end

    local f = FUI.CreateDialog("DragonUIQuickSetupFrame", UIParent, {
        width = 470,
        height = 355,
        title = L["DragonUI — Quick Setup"],
        strata = "DIALOG",
        closable = true,
        movable = true,
        solid = true,
        escClose = true,
        onClose = function()
            MarkDone()
        end,
    })
    f:SetPoint("CENTER")
    f:SetFrameLevel(120)

    local content = f.Content

    -- Welcome intro
    local intro = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    intro:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -4)
    intro:SetPoint("TOPRIGHT", content, "TOPRIGHT", -6, -4)
    intro:SetJustifyH("LEFT")
    intro:SetText(L["Welcome to DragonUI! Pick your starting look below — you can change everything anytime in /dui."])

    local div1 = FUI.CreateDivider(content)
    div1:SetPoint("TOPLEFT", intro, "BOTTOMLEFT", -2, -10)
    div1:SetPoint("TOPRIGHT", intro, "BOTTOMRIGHT", 2, -10)
    div1:SetHeight(1)

    -- 1. Theme
    local themeHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    themeHeader:SetPoint("TOPLEFT", div1, "BOTTOMLEFT", 2, -10)
    themeHeader:SetText(L["1. Interface Theme"])

    local lightBtn = DecorateChoiceButton(FUI.CreateButton(content, L["Light (Default)"], 195, 24))
    lightBtn:SetPoint("TOPLEFT", themeHeader, "BOTTOMLEFT", 0, -8)

    local darkBtn = DecorateChoiceButton(FUI.CreateButton(content, L["Dark Mode"], 195, 24))
    darkBtn:SetPoint("LEFT", lightBtn, "RIGHT", 14, 0)

    local div2 = FUI.CreateDivider(content)
    div2:SetPoint("TOPLEFT", lightBtn, "BOTTOMLEFT", -2, -12)
    div2:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, 0)
    div2:SetPoint("TOP", lightBtn, "BOTTOM", 0, -12)
    div2:SetHeight(1)

    -- 2. Nameplate Auras
    local auraHeader = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    auraHeader:SetPoint("TOPLEFT", div2, "BOTTOMLEFT", 2, -10)
    auraHeader:SetText(L["2. Nameplate Auras"])

    local advBtn = DecorateChoiceButton(FUI.CreateButton(content, L["Advanced (Default)"], 195, 24))
    advBtn:SetPoint("TOPLEFT", auraHeader, "BOTTOMLEFT", 0, -8)

    local minBtn = DecorateChoiceButton(FUI.CreateButton(content, L["Minimalist"], 195, 24))
    minBtn:SetPoint("LEFT", advBtn, "RIGHT", 14, 0)

    local auraDesc = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    auraDesc:SetPoint("TOPLEFT", advBtn, "BOTTOMLEFT", 2, -6)
    auraDesc:SetPoint("TOPRIGHT", content, "TOPRIGHT", -6, 0)
    auraDesc:SetJustifyH("LEFT")

    -- Enemy Cooldowns checkbox
    local cdCheck = CreateFrame("CheckButton", "DragonUIQuickSetupCooldownsCheck", content, "UICheckButtonTemplate")
    cdCheck:SetSize(24, 24)
    cdCheck:SetPoint("TOPLEFT", auraDesc, "BOTTOMLEFT", -4, -10)
    local cdLabel = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cdLabel:SetPoint("LEFT", cdCheck, "RIGHT", 4, 0)
    cdLabel:SetText(L["Show Enemy Cooldowns below nameplates"])

    local div3 = FUI.CreateDivider(content)
    div3:SetPoint("TOPLEFT", cdCheck, "BOTTOMLEFT", 2, -10)
    div3:SetPoint("TOPRIGHT", content, "TOPRIGHT", -4, 0)
    div3:SetPoint("TOP", cdCheck, "BOTTOM", 0, -10)
    div3:SetHeight(1)

    -- Footer actions
    local editorBtn = FUI.CreateButton(content, L["Editor Mode"], 125, 24)
    editorBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 4, 4)
    editorBtn:SetScript("OnClick", function()
        MarkDone()
        f:Hide()
        if addon.EditorMode then addon.EditorMode:Toggle() end
    end)

    local optionsBtn = FUI.CreateButton(content, L["Full Options"], 125, 24)
    optionsBtn:SetPoint("LEFT", editorBtn, "RIGHT", 10, 0)
    optionsBtn:SetScript("OnClick", function()
        MarkDone()
        f:Hide()
        if addon.ToggleOptionsUI then addon:ToggleOptionsUI() end
    end)

    local doneBtn = FUI.CreateButton(content, L["Done"], 115, 24)
    doneBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -4, 4)
    doneBtn:SetScript("OnClick", function()
        MarkDone()
        f:Hide()
    end)

    -- Sync state from DB
    local function SyncState()
        local p = addon.db and addon.db.profile
        local darkOn = p and p.modules and p.modules.darkmode and p.modules.darkmode.enabled and true or false
        SetChoiceActive(lightBtn, not darkOn)
        SetChoiceActive(darkBtn, darkOn)

        local np = p and p.modules and p.modules.nameplates
        local isMinimal = np and np.auraMode == "simple"
        SetChoiceActive(advBtn, not isMinimal)
        SetChoiceActive(minBtn, isMinimal)
        if isMinimal then
            auraDesc:SetText(L["Single clean row above nameplates — lightweight and distraction-free."])
        else
            auraDesc:SetText(L["Multi-row engine: your debuffs on top, CC & interrupts on the right, immunities & defensives on the left."])
        end

        local cdOn = np and np.cooldowns and np.cooldowns.enabled and true or false
        cdCheck:SetChecked(cdOn)
    end

    lightBtn:SetScript("OnClick", function()
        if addon.SetModuleEnabled then
            addon:SetModuleEnabled("darkmode", false)
        elseif addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.darkmode then
            addon.db.profile.modules.darkmode.enabled = false
        end
        SyncState()
    end)

    darkBtn:SetScript("OnClick", function()
        if addon.SetModuleEnabled then
            addon:SetModuleEnabled("darkmode", true)
        elseif addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.darkmode then
            addon.db.profile.modules.darkmode.enabled = true
        end
        if addon.ApplyDarkMode then
            addon.ApplyDarkMode(true)
        end
        SyncState()
    end)

    advBtn:SetScript("OnClick", function()
        addon:ApplyNameplateAuraPreset("advanced")
        SyncState()
    end)

    minBtn:SetScript("OnClick", function()
        addon:ApplyNameplateAuraPreset("minimal")
        SyncState()
    end)

    cdCheck:SetScript("OnClick", function(self)
        local np = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.nameplates
        if np and np.cooldowns then
            np.cooldowns.enabled = self:GetChecked() and true or false
            RefreshNameplateModules()
        end
    end)

    f.SyncState = SyncState
    quickSetupFrame = f
    return f
end

function addon:ShowQuickSetup()
    if InCombatLockdown() then
        self:Print(L["Cannot open Quick Setup during combat."])
        return
    end
    local f = CreateQuickSetupFrame()
    if not f then return end
    f.SyncState()
    f:Show()
    f:Raise()
end

-- Auto-show once per account shortly after DragonUI finishes loading
local delayFrame = CreateFrame("Frame")
delayFrame:Hide()
delayFrame:SetScript("OnUpdate", function(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 1.5 then return end
    self:Hide()
    if InCombatLockdown() then return end
    if addon.db and addon.db.global and not addon.db.global.quickSetupDone then
        addon:ShowQuickSetup()
    end
end)

if addon.core and addon.core.RegisterMessage then
    addon.core:RegisterMessage("DRAGONUI_READY", function()
        if addon.db and addon.db.global and not addon.db.global.quickSetupDone then
            delayFrame.elapsed = 0
            delayFrame:Show()
        end
    end)
end
