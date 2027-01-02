-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

--[[
================================================================================
DragonUI Options Panel - Nameplates Tab
================================================================================
Nameplate styling split into sub-tabs for easier navigation.
================================================================================
]]

local addon = DragonUI
if not addon then return end

local LO = addon.LO
local C = addon.PanelControls
local Panel = addon.OptionsPanel

local DB = "modules.nameplates"
local AceGUI = LibStub("AceGUI-3.0")

-- Blizzard nameplate visibility CVars (Interface → Names → Unit Nameplates).
local function CVarBool(cvar)
    if not GetCVar then
        return false
    end
    local ok, val = pcall(GetCVar, cvar)
    return ok and val == "1"
end

local function SetCVarBool(cvar, on)
    if SetCVar then
        SetCVar(cvar, on and "1" or "0")
    end
end

-- Prefer the client's localized global; fall back to DragonUI LO.
local function ClientStr(globalName, loKey)
    local s = _G[globalName]
    if type(s) == "string" and s ~= "" then
        return s
    end
    return LO[loKey]
end

local function AddNameplateCVarToggle(parent, opts)
    return C:AddToggle(parent, {
        label = ClientStr(opts.labelGlobal, opts.labelKey),
        disabled = opts.disabled,
        getFunc = function()
            return CVarBool(opts.cvar)
        end,
        setFunc = function(val)
            SetCVarBool(opts.cvar, val)
            if opts.onChanged then
                opts.onChanged(val)
            end
        end,
    })
end

local function AddNameplateCVarColumn(parent, titleKey, masterCvar, subCvars, refreshSubDisabled)
    local col = AceGUI:Create("SimpleGroup")
    col:SetLayout("List")
    col:SetWidth(290)
    parent:AddChild(col)

    AddNameplateCVarToggle(col, {
        cvar = masterCvar,
        labelGlobal = masterCvar == "nameplateShowFriends"
            and "UNIT_NAMEPLATES_SHOW_FRIENDS" or "UNIT_NAMEPLATES_SHOW_ENEMIES",
        labelKey = titleKey,
        onChanged = refreshSubDisabled,
    })

    for _, sub in ipairs(subCvars) do
        local w = AddNameplateCVarToggle(col, {
            cvar = sub.cvar,
            labelGlobal = sub.labelGlobal,
            labelKey = sub.labelKey,
            disabled = function()
                return not CVarBool(masterCvar)
            end,
        })
        sub._widget = w
    end
    refreshSubDisabled()
    return col
end

-- ============================================================================
-- REFRESH
-- ============================================================================

local function RefreshNameplates()
    if not addon.db or not addon.db.profile then
        return
    end
    local cfg = addon.db.profile.modules and addon.db.profile.modules.nameplates
    if cfg and cfg.enabled == false then
        return
    end
    if addon.RefreshNameplates then
        addon:RefreshNameplates()
    elseif addon.ApplyNameplatesSystem then
        addon:ApplyNameplatesSystem()
    end
end

local function RefreshAndRebuildNameplates()
    RefreshNameplates()
    if Panel and Panel.SelectTab then
        Panel:SelectTab("nameplates")
    end
end

-- Force the quest name/loot indexes to rebuild (provider or name-mode toggle changed).
local function RefreshQuestNameResolution()
    local np = addon.Nameplates
    if np and np.quest then
        if np.quest.ClearIndex then np.quest.ClearIndex() end
        if np.quest.OnQuestLogChanged then np.quest.OnQuestLogChanged() end
    end
    RefreshNameplates()
end

local function IsBattleGroundHealersLoaded()
    return IsAddOnLoaded and IsAddOnLoaded("BattleGroundHealers") or false
end

local bghTestMarkedNames = {}

local function GetBGHTestLayout()
    local np = addon.Nameplates
    return np and np.layout
end

local function ClearBGHTestMarks()
    local layout = GetBGHTestLayout()
    if layout and layout.ClearBGHTestMarks then
        layout.ClearBGHTestMarks()
    end
    bghTestMarkedNames = {}
end

local function ToggleBGHTestMarkTarget()
    local layout = GetBGHTestLayout()
    if not (layout and layout.SetBGHTestMark) then
        return
    end
    local name = UnitName("target")
    if not name or name == "" then
        return
    end

    local index = nil
    for i = 1, #bghTestMarkedNames do
        if bghTestMarkedNames[i] == name then
            index = i
            break
        end
    end

    if index then
        layout.SetBGHTestMark(name, nil)
        table.remove(bghTestMarkedNames, index)
        return
    end

    layout.SetBGHTestMark(name, UnitCanAttack("player", "target") and "ENEMY" or "FRIEND")
    bghTestMarkedNames[#bghTestMarkedNames + 1] = name
end

local function DisableBGHTestMode()
    local np = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.nameplates
    if not np then
        return
    end
    if np.bghTestMode then
        np.bghTestMode = false
    end
    ClearBGHTestMarks()
end

local function DisableAllNameplateTestModes()
    DisableBGHTestMode()
    local np = addon.Nameplates
    if np then
        if np.aura_advanced and np.aura_advanced.IsTestMode and np.aura_advanced.IsTestMode() then
            np.aura_advanced.SetTestMode(false)
        end
        if np.cooldowns and np.cooldowns.IsTestMode and np.cooldowns.IsTestMode() then
            np.cooldowns.SetTestMode(false)
        end
    end
    if _G.DragonUIGlowShowcaseFrame and _G.DragonUIGlowShowcaseFrame:IsShown() then
        _G.DragonUIGlowShowcaseFrame:Hide()
    end
end

local function EnsureOptionsPanelHideHook()
    if not Panel or not Panel.frame or Panel._bghTestHideHooked then
        return
    end
    Panel._bghTestHideHooked = true
    Panel.frame:HookScript("OnHide", function()
        DisableAllNameplateTestModes()
    end)
    if not Panel._npTestCombatFrame then
        local f = CreateFrame("Frame")
        f:RegisterEvent("PLAYER_REGEN_DISABLED")
        f:SetScript("OnEvent", function()
            DisableAllNameplateTestModes()
        end)
        Panel._npTestCombatFrame = f
    end
end

-- ============================================================================
-- ACTIVE SUB-TAB STATE
-- ============================================================================

local activeSubTab = "general"
local activeAuraAdvTab = "general"

local subTabs = {
    { key = "general",   label = LO["General"] },
    { key = "layout",    label = LO["Layout"] },
    { key = "health",    label = LO["Name & Health"] },
    { key = "target",    label = LO["Target & Threat"] },
    { key = "bars",      label = LO["Bars"] },
    { key = "icons",     label = LO["Icons"] },
    { key = "quest",     label = LO["Quest"] },
    { key = "debuffs",   label = LO["Auras"] },
    { key = "cooldowns", label = LO["Enemy Cooldowns"] },
}

function addon.SetNameplateSubTab(key)
    activeSubTab = key or "general"
end

-- Search navigation sub-tab setter.
Panel.subTabSetters = Panel.subTabSetters or {}
Panel.subTabSetters["nameplates"] = function(key, subKey2)
    activeSubTab = key or "general"
    if subKey2 and activeSubTab == "debuffs" then
        activeAuraAdvTab = subKey2
    end
end

-- ============================================================================
-- SUB-TAB BUILDERS
-- ============================================================================

-- The modern capsule paints its own background, so the two background pickers have nothing to set.
local function RetailChromeOwnsBackground()
    local style = C:GetDBValue(DB .. ".plateStyle")
    return style ~= "legacy" and style ~= "classic"
end

-- Modern draws every plate text with the retail font recipe, so the font pickers only reach Heritage.
local ModernOwnsText = RetailChromeOwnsBackground

-- Tank and DPS mode return before the retail branch in ResolveAggroColor, so only
-- the default palette changes: orange for tanking, yellow for gaining or losing.
local function UsesRetailThreatColors()
    if not RetailChromeOwnsBackground() then
        return false
    end
    if C:GetDBValue(DB .. ".retailThreatColors") == false then
        return false
    end
    return C:GetDBValue(DB .. ".tankMode") ~= true and C:GetDBValue(DB .. ".dpsMode") ~= true
end

local function BuildGeneralSubTab(scroll)
    C:AddSpacer(scroll)

    local general = C:AddSection(scroll, LO["General"])

    C:AddModuleToggle(general, {
        label = LO["Enable Nameplates Module"],
        desc = LO["Apply DragonUI nameplate styling."],
        moduleName = "nameplates",
    })

    if GetCVar and GetCVar("nameplateMotion") ~= nil then
        -- MoP 5.4.8 native CVar (Interface -> Names -> Nameplate Motion Type).
        C:AddDropdown(general, {
            label = ClientStr("UNIT_NAMEPLATES_TYPES", "Allow Nameplate Overlap"),
            values = {
                ["0"] = ClientStr("UNIT_NAMEPLATES_TYPE_1", "Overlapping Nameplates") or "Overlapping Nameplates",
                ["1"] = ClientStr("UNIT_NAMEPLATES_TYPE_2", "Stacking Nameplates") or "Stacking Nameplates",
                ["2"] = ClientStr("UNIT_NAMEPLATES_TYPE_3", "Spreading Nameplates") or "Spreading Nameplates",
            },
            width = 240,
            getFunc = function()
                return tostring(GetCVar("nameplateMotion") or "0")
            end,
            setFunc = function(val)
                pcall(SetCVar, "nameplateMotion", tostring(val or "0"))
            end,
        })
    else
        C:AddToggle(general, {
            label = LO["Allow Nameplate Overlap"],
            desc = LO["Allow native nameplates to overlap. Retail-like Stacking enables this automatically because its custom stacking algorithm requires overlap."],
            getFunc = function()
                return GetCVar("nameplateAllowOverlap") == "1"
            end,
            setFunc = function(val)
                pcall(SetCVar, "nameplateAllowOverlap", val and "1" or "0")
            end,
        })
    end

    C:AddToggle(general, {
        label = LO["Depth Ordering"],
        desc = LO["Order overlapping nameplates by depth."]
            .. " " .. (LO["(Requires Allow Nameplate Overlap.)"] or ""),
        dbPath = DB .. ".depthSortingEnabled",
        callback = RefreshNameplates,
    })

    local styleSection = C:AddSection(scroll, LO["Plate Style"])
    local function NormalizedPlateStyle()
        local style = C:GetDBValue(DB .. ".plateStyle")
        return (style == "legacy" or style == "classic") and "legacy" or "modern"
    end
    local seededStyle = NormalizedPlateStyle()
    local function IsLegacyStyle()
        return NormalizedPlateStyle() == "legacy"
    end

    C:AddDropdown(styleSection, {
        label = LO["Nameplate Art"],
        desc = LO["PlateStyleDesc"],
        values = {
            modern = LO["Modern"],
            legacy = LO["Heritage"],
        },
        width = 220,
        getFunc = NormalizedPlateStyle,
        setFunc = function(val)
            C:SetDBValue(DB .. ".plateStyle", val)
        end,
        -- Each style is authored against its own bar size, so seed it on the switch;
        -- all settings stay modularly editable afterwards.
        callback = function()
            local style = NormalizedPlateStyle()
            -- Re-picking the value already selected fires this too, and would wipe tuned sliders.
            if style ~= seededStyle then
                seededStyle = style
                local modern = style == "modern"
                C:SetDBValue(DB .. ".barWidth", modern and 148 or 150)
                C:SetDBValue(DB .. ".barHeight", modern and 16 or 9)
                C:SetDBValue(DB .. ".castBarHeight", modern and 12 or 9)
                C:SetDBValue(DB .. ".fontSize", 2)
                C:SetDBValue(DB .. ".castBarSpellNameFontSize", 9)
                local iconSize = C:GetDBValue(DB .. ".debuffIconSize") or 24
                C:SetDBValue(DB .. ".debuffCooldownFontSize",
                    modern and math.min(16, math.max(8, math.floor(iconSize * 0.55 + 0.5))) or 10)
                if modern then
                    C:SetDBValue(DB .. ".nameFont", "primary")
                    C:SetDBValue(DB .. ".showCastBarSpellName", true)
                    C:SetDBValue(DB .. ".castBarModernIconLeft", true)
                end
                C:SetDBValue(DB .. ".threatGlow", not modern)
                C:SetDBValue(DB .. ".debuffCroppedStyle", false)
                C:SetDBValue(DB .. ".debuffBorderStyle", "default")
            end
            RefreshNameplates()
            if Panel and Panel.SelectTab then
                Panel:SelectTab("nameplates")
            end
        end,
    })

    C:AddToggle(styleSection, {
        label = LO["Target Selection Border"],
        desc = LO["Draw the white glowing border around the current target's health bar."],
        dbPath = DB .. ".retailSelectionBorder",
        disabled = IsLegacyStyle,
        callback = RefreshNameplates,
    })

    C:AddToggle(styleSection, {
        label = LO["Dim Non-Target Plates"],
        desc = LO["Lay the retail dim overlay over every nameplate that is not your target."],
        dbPath = DB .. ".retailDeselectedOverlay",
        disabled = IsLegacyStyle,
        callback = RefreshNameplates,
    })

    C:AddToggle(styleSection, {
        label = LO["Mouseover Highlight"],
        desc = LO["Wash the health bar with a bright overlay while the cursor is over the nameplate."],
        dbPath = DB .. ".retailMouseoverHighlight",
        disabled = IsLegacyStyle,
        callback = RefreshNameplates,
    })

    C:AddToggle(styleSection, {
        label = LO["Retail Threat Colors"],
        desc = LO["Use retail's yellow and orange threat steps instead of the yellow, orange and red set."],
        dbPath = DB .. ".retailThreatColors",
        disabled = IsLegacyStyle,
        callback = function()
            RefreshNameplates()
            if Panel and Panel.SelectTab then
                Panel:SelectTab("nameplates")
            end
        end,
    })

    local unitPlates = C:AddSection(scroll, LO["Unit Nameplates"])
    local unitCols = C:AddRow(unitPlates, { layout = "Flow" })

    local friendlySubCvars = {
        {
            cvar = "nameplateShowFriendlyPets",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_FRIENDLY_PETS",
            labelKey = "Pets",
        },
        {
            cvar = "nameplateShowFriendlyGuardians",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_FRIENDLY_GUARDIANS",
            labelKey = "Guardians",
        },
        {
            cvar = "nameplateShowFriendlyTotems",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_FRIENDLY_TOTEMS",
            labelKey = "Totems",
        },
    }
    local enemySubCvars = {
        {
            cvar = "nameplateShowEnemyPets",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_ENEMY_PETS",
            labelKey = "Pets",
        },
        {
            cvar = "nameplateShowEnemyGuardians",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_ENEMY_GUARDIANS",
            labelKey = "Guardians",
        },
        {
            cvar = "nameplateShowEnemyTotems",
            labelGlobal = "UNIT_NAMEPLATES_SHOW_ENEMY_TOTEMS",
            labelKey = "Totems",
        },
    }

    local function RefreshFriendlySubDisabled()
        local on = CVarBool("nameplateShowFriends")
        for _, sub in ipairs(friendlySubCvars) do
            if sub._widget then
                sub._widget:SetDisabled(not on)
            end
        end
    end
    local function RefreshEnemySubDisabled()
        local on = CVarBool("nameplateShowEnemies")
        for _, sub in ipairs(enemySubCvars) do
            if sub._widget then
                sub._widget:SetDisabled(not on)
            end
        end
    end

    AddNameplateCVarColumn(unitCols, "Friendly Units", "nameplateShowFriends",
        friendlySubCvars, RefreshFriendlySubDisabled)
    AddNameplateCVarColumn(unitCols, "Enemy Units", "nameplateShowEnemies",
        enemySubCvars, RefreshEnemySubDisabled)

    local opacity = C:AddSection(scroll, LO["Opacity"])

    C:AddToggle(opacity, {
        label = LO["Disable Non-Target Fade"],
        desc = LO["Keep all nameplates fully opaque when you have a target."],
        dbPath = DB .. ".disableNonTargetFade",
        callback = RefreshNameplates,
    })

    C:AddSlider(opacity, {
        label = LO["Background Plates Opacity"],
        desc = LO["Controls the opacity of non-target nameplates while fade is active (0.0 - 1.0)."],
        dbPath = DB .. ".opacityNonTarget",
        min = 0.0, max = 1.0, step = 0.01,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddToggle(opacity, {
        label = LO["No Target: Full Opacity"],
        desc = LO["When you have no target, show all nameplates at full opacity."],
        dbPath = DB .. ".opacityFullNoTarget",
        callback = RefreshNameplates,
    })

    C:AddToggle(opacity, {
        label = LO["Party/Raid: Full Opacity"],
        desc = LO["Always show party and raid member nameplates at full opacity, regardless of target or fade settings. Does not affect pets or NPCs."],
        dbPath = DB .. ".opacityFullParty",
        callback = RefreshNameplates,
    })

    C:AddToggle(opacity, {
        label = LO["Fade In on Reveal"],
        desc = LO["Smoothly fade nameplates in when they appear instead of popping in instantly."],
        dbPath = DB .. ".fadeInOnShow",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddSlider(opacity, {
        label = LO["Fade-In Duration (s)"],
        desc = LO["How long nameplates take to fade in when revealed (seconds)."],
        dbPath = DB .. ".fadeInDuration",
        min = 0.05, max = 0.6, step = 0.05,
        width = 200,
        disabled = function()
            return C:GetDBValue(DB .. ".fadeInOnShow") == false
        end,
        callback = RefreshNameplates,
    })

    local addonCompat = C:AddSection(scroll, LO["Addon Compatibility"])
    C:AddDescription(addonCompat, LO["Enable this if you use an external nameplate addon (PlateBuffs, Crosshairs, ...) that isn't detecting DragonUI's nameplates correctly."])
    C:AddToggle(addonCompat, {
        label = LO["Nameplate Addon Compatibility"],
        desc = LO["Stops overriding the nameplate's native transparency/visibility, which some external addons rely on to find their target. Non-target nameplates will dim like vanilla."],
        dbPath = DB .. ".nameplateAlphaCompat",
        requiresReload = true,
    })
    C:AddDescription(addonCompat, LO["Enable this if you use an addon (Icicle, ...) that attaches its own widgets to DragonUI's nameplate health bar."])
    C:AddToggle(addonCompat, {
        label = LO["Nameplate Health Bar Compatibility"],
        desc = LO["Hides the native health bar by fading its individual textures instead of the whole bar, for addons that attach widgets directly to it."],
        dbPath = DB .. ".nameplateBarAlphaCompat",
        callback = RefreshNameplates,
    })

    local resetSection = C:AddSection(scroll, LO["Reset"])
    C:AddButton(resetSection, {
        label = LO["Reset Nameplates"],
        desc = LO["Reset all Nameplates settings to their default values."],
        callback = function()
            StaticPopupDialogs["DRAGONUI_RESET_NAMEPLATES"] = StaticPopupDialogs["DRAGONUI_RESET_NAMEPLATES"] or {
                text = LO["Reset all Nameplates settings to defaults?"],
                button1 = LO["Yes"],
                button2 = LO["No"],
                OnAccept = function()
                    local src = addon.defaults and addon.defaults.profile
                        and addon.defaults.profile.modules and addon.defaults.profile.modules.nameplates
                    local mods = addon.db and addon.db.profile and addon.db.profile.modules
                    if not src or not mods then return end
                    local wasEnabled = mods.nameplates and mods.nameplates.enabled
                    local function deepCopy(t)
                        if type(t) ~= "table" then return t end
                        local copy = {}
                        for k, v in pairs(t) do copy[k] = deepCopy(v) end
                        return copy
                    end
                    mods.nameplates = deepCopy(src)
                    if wasEnabled ~= nil then mods.nameplates.enabled = wasEnabled end
                    if addon.Nameplates and addon.Nameplates.cooldowns and addon.Nameplates.cooldowns.RefreshAllPlates then
                        addon.Nameplates.cooldowns.RefreshAllPlates()
                    end
                    RefreshAndRebuildNameplates()
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
            StaticPopup_Show("DRAGONUI_RESET_NAMEPLATES")
        end,
    })
end

local function BuildLayoutSubTab(scroll)
    C:AddSpacer(scroll)

    local sizePos = C:AddSection(scroll, LO["Size & Position"])

    C:AddSlider(sizePos, {
        label = LO["Bar Width"],
        dbPath = DB .. ".barWidth",
        min = 80, max = 240, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddSlider(sizePos, {
        label = LO["Bar Height"],
        dbPath = DB .. ".barHeight",
        min = 3, max = 20, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddSlider(sizePos, {
        label = LO["Bar Stack Gap"],
        desc = LO["Vertical spacing between health, power, and cast bars (pixels)."],
        dbPath = DB .. ".castBarGap",
        min = 0, max = 15, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddSlider(sizePos, {
        label = LO["Offset X"],
        dbPath = DB .. ".offsetX",
        min = -50, max = 50, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddSlider(sizePos, {
        label = LO["Offset Y"],
        dbPath = DB .. ".offsetY",
        min = -50, max = 50, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    local clampControls = {}
    local function SetClampControlsDisabled(disabled)
        for _, w in ipairs(clampControls) do
            if w and w.SetDisabled then
                w:SetDisabled(disabled)
            end
        end
    end
    local function UpdateClampControlStates()
        local cfg = addon.db.profile.modules and addon.db.profile.modules.nameplates
        local anyClamp = cfg and (cfg.clampTarget == true or cfg.clampBoss == true)
        SetClampControlsDisabled(not anyClamp)
    end

    C:AddToggle(sizePos, {
        label = LO["Clamp Target to Screen"],
        desc = LO["Keep the target nameplate visible at the top of the screen. Extends WorldFrame height when enabled."],
        dbPath = DB .. ".clampTarget",
        callback = function()
            RefreshNameplates()
            UpdateClampControlStates()
        end,
    })

    C:AddToggle(sizePos, {
        label = LO["Clamp Bosses to Screen"],
        desc = LO["Keep hostile boss and world-boss nameplates visible at the top of the screen wherever they appear."],
        dbPath = DB .. ".clampBoss",
        callback = function()
            RefreshNameplates()
            UpdateClampControlStates()
        end,
    })

    clampControls[#clampControls + 1] = C:AddSlider(sizePos, {
        label = LO["Clamp Top Inset"],
        desc = LO["Distance below the top edge where clamped nameplates stop."],
        dbPath = DB .. ".clampTopInset",
        min = 0, max = 200, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    UpdateClampControlStates()

    local clickboxSection = C:AddSection(scroll, LO["Clickbox"])

    local CLICKBOX_AUTO_SHOW_IDLE = 3
    local showClickboxToggle

    local function RefreshShowClickboxWidget(value)
        local panel = addon.OptionsPanel
        if not (panel and panel.IsOpen and panel:IsOpen()) then return end
        if showClickboxToggle and showClickboxToggle.SetValue then
            showClickboxToggle:SetValue(value and true or false)
        end
    end

    local function OnClickboxSliderChanged()
        RefreshNameplates()
        local NP = addon.Nameplates
        if not (NP and NP.clickbox and NP.module) then return end
        if not C:GetDBValue(DB .. ".showClickbox") then
            C:SetDBValue(DB .. ".showClickbox", true)
            -- Flags the Show as ours, so only an auto-enable is auto-disabled when the sliders go idle.
            NP.module._clickboxSliderAutoShow = true
            RefreshShowClickboxWidget(true)
        end
        NP.module._clickboxSliderIdleUntil = GetTime() + CLICKBOX_AUTO_SHOW_IDLE
        NP.clickbox.RefreshAllOverlays()
    end

    C:AddSlider(clickboxSection, {
        label = LO["Clickbox Width Factor"],
        desc = LO["Scales the nameplate clickbox relative to its original size. Changes made during combat are applied when combat ends."],
        dbPath = DB .. ".clickboxWidthFactor",
        min = 0.25, max = 1.5, step = 0.01,
        width = 200,
        callback = OnClickboxSliderChanged,
    })

    C:AddSlider(clickboxSection, {
        label = LO["Clickbox Height Factor"],
        desc = LO["Scales the nameplate clickbox relative to its original size. Changes made during combat are applied when combat ends."],
        dbPath = DB .. ".clickboxHeightFactor",
        min = 0.25, max = 2.5, step = 0.01,
        width = 200,
        callback = OnClickboxSliderChanged,
    })

    C:AddSlider(clickboxSection, {
        label = LO["Totem Click Padding"],
        desc = LO["Extra clickable padding on totem nameplates (easier to click)."],
        dbPath = DB .. ".totemClickPadding",
        min = 0, max = 24, step = 1,
        width = 200,
        callback = OnClickboxSliderChanged,
    })

    showClickboxToggle = C:AddToggle(clickboxSection, {
        label = LO["Show Clickbox"],
        desc = LO["Displays the box selection space (clickbox) of nameplates."],
        dbPath = DB .. ".showClickbox",
        callback = function()
            local NP = addon.Nameplates
            if NP and NP.clickbox and NP.module then
                -- Toggling by hand takes ownership of the setting; drop any pending auto-off.
                NP.module._clickboxSliderAutoShow = nil
                NP.module._clickboxSliderIdleUntil = nil
                NP.clickbox.RefreshAll()
                NP.clickbox.RefreshAllOverlays()
            end
        end,
    })

    if addon.Nameplates and addon.Nameplates.module then
        addon.Nameplates.module._clickboxToggleRefresh = RefreshShowClickboxWidget
    end
end

local function BuildHealthSubTab(scroll)
    C:AddSpacer(scroll)

    local function GetNP()
        return addon.db.profile.modules and addon.db.profile.modules.nameplates or {}
    end

    -- Controls that grey out with another setting, refreshed in place so the panel keeps its scroll.
    local dependents = {}
    local function Depends(widget, isDisabled)
        dependents[widget] = isDisabled
        return widget
    end
    local function RefreshDependents()
        for widget, isDisabled in pairs(dependents) do
            if widget.SetDisabled then
                widget:SetDisabled(isDisabled())
            end
        end
        RefreshNameplates()
    end
    -- For changes that add or remove controls.
    local function RebuildKeepingScroll()
        RefreshNameplates()
        if not Panel or not Panel.SelectTab then return end
        local savedScroll = Panel.scrollWidget and Panel.scrollWidget.scrollbar
            and Panel.scrollWidget.scrollbar:GetValue() or 0
        Panel:SelectTab("nameplates")
        if savedScroll > 0 and Panel.scrollWidget and Panel.scrollWidget.scrollbar then
            Panel.scrollWidget.scrollbar:SetValue(savedScroll)
            Panel.scrollWidget:SetScroll(savedScroll)
        end
    end

    local function GetNamePosition()
        local np = GetNP()
        if np.namePosition == "above" or np.namePosition == "inside" or np.namePosition == "below" then
            return np.namePosition
        end
        return np.nameOverlayHealthBar == true and "inside" or "above"
    end
    local function IsNameInsideBar()
        return GetNamePosition() == "inside"
    end
    local function IsLevelAlwaysShown()
        return GetNP().showLevelAlways == true
    end
    local function IsHealthTextOff()
        return GetNP().healthTextFormat == "none"
    end
    -- A name inside the bar pins the text to the bar's right end, so there is nothing to choose.
    local function IsHealthTextPositionLocked()
        return IsHealthTextOff() or IsNameInsideBar()
    end
    local function IsHealthTextFontSizeUnused()
        return ModernOwnsText() or IsHealthTextPositionLocked()
            or (GetNP().healthTextPosition or "afterName") == "afterName"
    end
    local function HasNoFriendlyClassBars()
        local np = GetNP()
        return not (np.friendlyClassColors or np.partyClassColors)
    end
    local function HasNoEnemyClassBars()
        return GetNP().enemyPlayerClassColors == false
    end

    local nameSection = C:AddSection(scroll, LO["Name"])

    local placeRow = C:AddRow(nameSection)
    C:AddDropdown(placeRow, {
        label = LO["Name Position"],
        values = {
            above = LO["Above the Health Bar"],
            inside = LO["Inside the Health Bar"],
            below = LO["Below the Health Bar"],
        },
        width = 220,
        getFunc = function()
            return GetNamePosition()
        end,
        setFunc = function(value)
            C:SetDBValue(DB .. ".namePosition", value)
            C:SetDBValue(DB .. ".nameOverlayHealthBar", value == "inside")
        end,
        -- The health text section explains a different layout for each position.
        callback = RebuildKeepingScroll,
    })
    C:AddSlider(placeRow, {
        label = LO["Vertical Offset"],
        desc = LO["Moves the name up or down relative to its anchor position."],
        dbPath = DB .. ".nameOverlayOffsetY",
        min = -20, max = 20, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddSlider(nameSection, {
        label = LO["Horizontal Padding"],
        desc = LO["Inset the name, level, and health text from the left and right edges of the health bar. Does not affect the elite icon."],
        dbPath = DB .. ".nameRowPaddingX",
        min = 0, max = 40, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })

    C:AddToggle(nameSection, {
        label = LO["Center Name"],
        desc = LO["Center the name in the space the health text leaves free."],
        dbPath = DB .. ".centerNameOnly",
        callback = RefreshNameplates,
    })

    local fontRow = C:AddRow(nameSection)
    C:AddDropdown(fontRow, {
        label = LO["Font"],
        dbPath = DB .. ".nameFont",
        values = {
            primary = LO["Primary Font"],
            actionbar = LO["Actionbar Font"],
            narrow = LO["Narrow Font"],
            arial = LO["Arial Font"],
            roboto = LO["Roboto Condensed"],
            teen_bold = LO["Teen Bold (NC)"],
        },
        width = 220,
        callback = RefreshNameplates,
    })
    C:AddSlider(fontRow, {
        label = LO["Font Size"],
        desc = LO["Font size of the name, and of the health text when it follows the name (1-10, default 2)."],
        dbPath = DB .. ".fontSize",
        min = -2, max = 10, step = 1,
        width = 200,
        callback = RefreshNameplates,
    })
    if ModernOwnsText() then
        -- One setting per name position, so inside and above keep their own choice.
        local function OutlineKey()
            return DB .. (IsNameInsideBar() and ".retailTextOutlineInside" or ".retailTextOutlineAbove")
        end
        C:AddToggle(nameSection, {
            label = LO["Text Outline"],
            desc = LO["Black outline on the name and health text."],
            getFunc = function()
                local value = C:GetDBValue(OutlineKey())
                if IsNameInsideBar() then
                    return value ~= false
                end
                return value == true
            end,
            setFunc = function(value)
                C:SetDBValue(OutlineKey(), value and true or false)
            end,
            callback = RefreshNameplates,
        })
    end

    local levelSection = C:AddSection(scroll, LO["Level"])

    C:AddToggle(levelSection, {
        label = LO["Show Level Always"],
        desc = LO["Always show the unit level next to the name."],
        dbPath = DB .. ".showLevelAlways",
        callback = RefreshDependents,
    })
    Depends(C:AddToggle(levelSection, {
        label = LO["Show Level In Name When Targeted"],
        dbPath = DB .. ".showLevelInName",
        disabled = IsLevelAlwaysShown,
        callback = RefreshNameplates,
    }), IsLevelAlwaysShown)
    Depends(C:AddToggle(levelSection, {
        label = LO["Show Level on Hover"],
        dbPath = DB .. ".showLevelOnHover",
        disabled = IsLevelAlwaysShown,
        callback = RefreshNameplates,
    }), IsLevelAlwaysShown)
    C:AddDropdown(levelSection, {
        label = LO["Level Format"],
        dbPath = DB .. ".levelTextFormat",
        values = {
            brackets = "[LVL]",
            parentheses = "(LVL)",
            plain = "LVL",
        },
        width = 220,
        callback = RefreshNameplates,
    })

    local healthTextSection = C:AddSection(scroll, LO["Health Text"])

    local textRow = C:AddRow(healthTextSection)
    C:AddDropdown(textRow, {
        label = LO["Show"],
        desc = LO["What the health text shows. With both, the value comes first."],
        dbPath = DB .. ".healthTextFormat",
        values = {
            none = LO["None"],
            percent = LO["Percent"],
            value = LO["Value"],
            valuePercent = LO["Value and Percent"],
        },
        width = 200,
        callback = RefreshDependents,
    })
    Depends(C:AddDropdown(textRow, {
        label = LO["Position"],
        desc = LO["After the name, the name is shortened so the two never overlap. With the name inside the health bar, the text always sits at the bar's right end."],
        dbPath = DB .. ".healthTextPosition",
        -- Show what the plate draws: a name inside the bar forces the text after it.
        getFunc = function()
            return IsNameInsideBar() and "afterName" or (GetNP().healthTextPosition or "afterName")
        end,
        values = {
            afterName = LO["After the Name"],
            barCenter = LO["Inside the Bar, Centered"],
            barRight = LO["Inside the Bar, Right"],
            barSplit = LO["Inside the Bar, Value Left and Percent Right"],
        },
        width = 260,
        disabled = IsHealthTextPositionLocked,
        callback = RefreshDependents,
    }), IsHealthTextPositionLocked)
    Depends(C:AddSlider(textRow, {
        label = LO["Font Size"],
        desc = LO["Font size of the health text inside the bar (1-10). After the name, or in the Modern style, it matches the name."],
        dbPath = DB .. ".healthNumberFontSize",
        min = 1, max = 10, step = 1,
        width = 200,
        disabled = IsHealthTextFontSizeUnused,
        callback = RefreshNameplates,
    }), IsHealthTextFontSizeUnused)

    if IsNameInsideBar() then
        C:AddDescription(healthTextSection, LO["The name is inside the health bar, so the health text sits at the bar's right end, after the name."])
    end

    local barSection = C:AddSection(scroll, LO["Health Bar"])

    if RetailChromeOwnsBackground() then
        C:AddDescription(barSection, LO["The Modern style draws its own bar background."])
    end
    C:AddDropdown(barSection, {
        label = LO["Health Bar Background"],
        desc = LO["Choose the background texture used behind the health bar fill."],
        dbPath = DB .. ".healthBarBackground",
        disabled = RetailChromeOwnsBackground,
        values = {
            black = LO["Black"],
            castbar = LO["Same as Castbar"],
        },
        width = 200,
        callback = RefreshNameplates,
    })
    C:AddToggle(barSection, {
        label = LO["Gray Tapped Units"],
        desc = LO["Grays the health bar when a unit is tapped by another player or group."],
        dbPath = DB .. ".tapDeniedGray",
        callback = function()
            if addon.Nameplates and addon.Nameplates.tap then
                local np = addon.db.profile.modules and addon.db.profile.modules.nameplates
                if np and np.tapDeniedGray == false then
                    addon.Nameplates.tap.WipeCache()
                end
            end
            RefreshNameplates()
        end,
    })

    local colorSection = C:AddSection(scroll, LO["Colors"])

    C:AddHeading(colorSection, LO["Friendly Units"])
    local friendlyColorRow = C:AddRow(colorSection)
    C:AddColorPicker(friendlyColorRow, {
        label = LO["Friendly Player Color"],
        dbPath = DB .. ".friendlyPlayerColor",
        callback = RefreshNameplates,
    })
    C:AddColorPicker(friendlyColorRow, {
        label = LO["Friendly NPC Color"],
        dbPath = DB .. ".friendlyNPCColor",
        callback = RefreshNameplates,
    })
    C:AddToggle(colorSection, {
        label = LO["Party Class Colors"],
        desc = LO["Use class colors for party member nameplates instead of the friendly player color."],
        dbPath = DB .. ".partyClassColors",
        callback = RefreshDependents,
    })
    C:AddToggle(colorSection, {
        label = LO["Friendly Class Colors"],
        desc = LO["Class-color every friendly player, not just your group. Party and raid show automatically; others fill in when you target or mouse over them, or instantly with awesome_wotlk."],
        dbPath = DB .. ".friendlyClassColors",
        callback = RefreshDependents,
    })
    C:AddToggle(colorSection, {
        label = LO["Remember Players and NPCs"],
        desc = LO["Remember the class, guild and title of players you have seen and the titles of NPCs you have hovered, so they show at once next time. Used only by the class color, guild and title options. When off, everything learned is forgotten at logout."],
        dbPath = DB .. ".unitCacheRemember",
        callback = RefreshNameplates,
    })
    C:AddButton(colorSection, {
        label = LO["Forget Learned Players and NPCs"],
        desc = LO["Delete the players learned on this realm and every learned NPC title."],
        callback = function()
            StaticPopupDialogs["DRAGONUI_FORGET_UNIT_CACHE"] = StaticPopupDialogs["DRAGONUI_FORGET_UNIT_CACHE"] or {
                text = LO["Forget every player and NPC title that nameplates have learned?"],
                button1 = LO["Yes"],
                button2 = LO["No"],
                OnAccept = function()
                    local NP = addon.Nameplates
                    if NP and NP.unitcache then
                        NP.unitcache.Forget()
                    end
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
            StaticPopup_Show("DRAGONUI_FORGET_UNIT_CACHE")
        end,
    })

    C:AddHeading(colorSection, LO["Enemy Units"])
    C:AddToggle(colorSection, {
        label = LO["Enemy Player Class Colors"],
        desc = LO["Use class colors for enemy player nameplates."],
        dbPath = DB .. ".enemyPlayerClassColors",
        callback = RefreshDependents,
    })

    C:AddHeading(colorSection, LO["Name Text"])
    C:AddToggle(colorSection, {
        label = LO["Name Reaction Colors"],
        desc = LO["Tint name text with the health bar reaction color (red/yellow/green/blue)."],
        dbPath = DB .. ".nameReactionColors",
        callback = RefreshNameplates,
    })
    Depends(C:AddToggle(colorSection, {
        label = LO["Class Colors on Friendly Names"],
        desc = LO["Color friendly player names by class. Needs Party Class Colors or Friendly Class Colors."],
        dbPath = DB .. ".friendlyNameClassColors",
        disabled = HasNoFriendlyClassBars,
        callback = RefreshNameplates,
    }), HasNoFriendlyClassBars)
    Depends(C:AddToggle(colorSection, {
        label = LO["Class Colors on Enemy Names"],
        desc = LO["Color enemy player names by class. Needs Enemy Player Class Colors."],
        dbPath = DB .. ".enemyNameClassColors",
        disabled = HasNoEnemyClassBars,
        callback = RefreshNameplates,
    }), HasNoEnemyClassBars)

    local headline = C:AddSection(scroll, LO["Headline Mode"])

    C:AddToggle(headline, {
        label = LO["Enable Headline Mode"],
        desc = LO["Hide health, power and cast bars on friendly nameplates, showing only the name."],
        dbPath = DB .. ".friendlyNameOnly",
        callback = RebuildKeepingScroll,
    })

    if GetNP().friendlyNameOnly == true then
        C:AddColorPicker(headline, {
            label = LO["Name Text Color"],
            dbPath = DB .. ".friendlyNameOnlyColor",
            callback = RefreshNameplates,
        })

        C:AddLabel(headline, LO["Friendly Players"])
        C:AddDescription(headline, LO["Class colors, title, guild and AFK read from the unit: party/raid show automatically; others fill in when you target or mouse over them, or instantly with awesome_wotlk."])

        C:AddToggle(headline, {
            label = LO["Party / Raid Members"],
            desc = LO["Apply headline mode to your party and raid members."],
            dbPath = DB .. ".friendlyNameOnlyParty",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["All Friendly Players"],
            desc = LO["Apply headline mode to all friendly players, not just your group."],
            dbPath = DB .. ".friendlyNameOnlyAll",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show Class Colors"],
            desc = LO["Show friendly player names in their class color."],
            dbPath = DB .. ".friendlyNameOnlyClassColor",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show Player Title"],
            desc = LO["Show the player's title with their name (e.g. \"Arthas Jenkins\")."],
            dbPath = DB .. ".friendlyNameOnlyTitle",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show Guild Name"],
            desc = LO["Show the player's guild name below their name."],
            dbPath = DB .. ".friendlyNameOnlyGuild",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show AFK Status"],
            desc = LO["Show an <AFK> tag for away players."],
            dbPath = DB .. ".friendlyNameOnlyAFK",
            callback = RefreshNameplates,
        })

        C:AddLabel(headline, LO["Friendly NPCs"])
        C:AddDescription(headline, LO["NPC titles fill in when you target or mouse over the NPC, or instantly with awesome_wotlk."])

        C:AddToggle(headline, {
            label = LO["Headline Mode for NPCs"],
            desc = LO["Apply headline mode to friendly NPCs."],
            dbPath = DB .. ".friendlyNPCNameOnly",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show NPC Title"],
            desc = LO["Show the NPC's title or occupation below its name (e.g. <General Supplies>)."],
            dbPath = DB .. ".friendlyNPCNameOnlyTitle",
            callback = RefreshNameplates,
        })
        C:AddToggle(headline, {
            label = LO["Show Full Plate on Target"],
            desc = LO["When headline mode is active, show health, power and cast bars on your current target."],
            dbPath = DB .. ".headlineExcludeTarget",
            callback = RefreshNameplates,
        })
    end
end

local function BuildTargetSubTab(scroll)
    C:AddSpacer(scroll)

    local targetThreat = C:AddSection(scroll, LO["Target & Threat"])

    C:AddToggle(targetThreat, {
        label = LO["Show Target Highlight"],
        desc = LO["White border glow on the current target nameplate."],
        dbPath = DB .. ".showTargetHighlight",
        callback = RefreshNameplates,
    })

    C:AddToggle(targetThreat, {
        label = LO["Show Target Arrows"],
        desc = LO["Left/right arrows on the targeted nameplate."],
        dbPath = DB .. ".showTargetArrows",
        callback = RefreshNameplates,
    })

    C:AddToggle(targetThreat, {
        label = LO["Only Show Target Nameplate"],
        desc = LO["Show only your target's hostile nameplate. In combat, also show hostile NPCs attacking you. Friendly plates are never hidden by this."],
        dbPath = DB .. ".onlyTargetPlates",
        callback = RefreshNameplates,
    })

    C:AddToggle(targetThreat, {
        label = LO["Show Threat Glow"],
        desc = UsesRetailThreatColors()
            and LO["Color the glow and health bar by threat status (orange = tanking, yellow = gaining or losing)."]
            or LO["Color the glow and health bar by threat status (red = tanking, orange = losing, yellow = gaining)."],
        dbPath = DB .. ".threatGlow",
        callback = RefreshNameplates,
    })

    -- Tank Mode / DPS Mode are mutually exclusive — enabling one clears the other.
    local function AddThreatRoleToggle(roleKey, otherKey, label, desc)
        C:AddToggle(targetThreat, {
            label = label,
            desc = desc,
            dbPath = DB .. "." .. roleKey,
            callback = function()
                local conflicted = C:GetDBValue(DB .. "." .. roleKey)
                    and C:GetDBValue(DB .. "." .. otherKey)
                if conflicted then
                    C:SetDBValue(DB .. "." .. otherKey, false)
                end
                RefreshNameplates()
                -- Always redraw: the threat-glow description depends on this role too.
                if Panel.currentTab then
                    Panel:SelectTab(Panel.currentTab)
                end
            end,
        })
    end

    AddThreatRoleToggle(
        "tankMode", "dpsMode",
        LO["Tank Mode"],
        LO["Inverts threat colors for a tank: green means you hold aggro, red means you lost it."]
    )
    AddThreatRoleToggle(
        "dpsMode", "tankMode",
        LO["DPS Mode"],
        LO["In combat, colors by threat for DPS: green = no aggro, yellow = transition, red = you have aggro."]
    )
end

local function BuildBarsSubTab(scroll)
    C:AddSpacer(scroll)

    local powerSection = C:AddSection(scroll, LO["Power Bar"])
    local function IsPowerBarDisabled()
        return not C:GetDBValue(DB .. ".showPowerBar")
    end

    C:AddToggle(powerSection, {
        label = LO["Show Power Bar"],
        dbPath = DB .. ".showPowerBar",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddToggle(powerSection, {
        label = LO["Power Bar — Players Only"],
        dbPath = DB .. ".powerPlayersOnly",
        disabled = IsPowerBarDisabled,
        callback = RefreshNameplates,
    })

    C:AddToggle(powerSection, {
        label = LO["Show Power Bar Text"],
        desc = LO["Show numeric values (current / percent) on the power bar."],
        dbPath = DB .. ".showPowerBarText",
        disabled = IsPowerBarDisabled,
        callback = RefreshNameplates,
    })

    C:AddDropdown(powerSection, {
        label = LO["Power Bar Background"],
        desc = LO["Choose the background texture used behind the power bar fill."],
        dbPath = DB .. ".powerBarBackground",
        values = {
            black = LO["Black"],
            castbar = LO["Same as Castbar"],
        },
        width = 200,
        disabled = function()
            return IsPowerBarDisabled() or RetailChromeOwnsBackground()
        end,
        callback = RefreshNameplates,
    })

    local castSection = C:AddSection(scroll, LO["Cast Bar"])
    local function IsCastBarDisabled()
        return not C:GetDBValue(DB .. ".showCastBar")
    end

    C:AddToggle(castSection, {
        label = LO["Show Cast Bars"],
        desc = LO["Show cast bars when the unit is known for sure: your target, focus, mouseover, arena enemies, or a group member's target."],
        dbPath = DB .. ".showCastBar",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddSlider(castSection, {
        label = LO["Cast Bar Height"],
        dbPath = DB .. ".castBarHeight",
        min = 3, max = 20, step = 1,
        width = 200,
        disabled = IsCastBarDisabled,
        callback = RefreshNameplates,
    })

    C:AddToggle(castSection, {
        label = LO["Show Spell Name"],
        desc = LO["Show the spell name text on the cast bar."],
        dbPath = DB .. ".showCastBarSpellName",
        disabled = IsCastBarDisabled,
        callback = RefreshAndRebuildNameplates,
    })

    local function IsSpellNameDisabled()
        return IsCastBarDisabled() or not C:GetDBValue(DB .. ".showCastBarSpellName")
    end

    C:AddSlider(castSection, {
        label = LO["Spell Name Font Size"],
        dbPath = DB .. ".castBarSpellNameFontSize",
        min = 6, max = 16, step = 1,
        width = 200,
        disabled = IsSpellNameDisabled,
        callback = RefreshNameplates,
    })

    C:AddSlider(castSection, {
        label = LO["Spell Name Offset X"],
        dbPath = DB .. ".castBarSpellNameOffsetX",
        min = -50, max = 50, step = 1,
        width = 200,
        disabled = IsSpellNameDisabled,
        callback = RefreshNameplates,
    })

    C:AddSlider(castSection, {
        label = LO["Spell Name Offset Y"],
        dbPath = DB .. ".castBarSpellNameOffsetY",
        min = -20, max = 20, step = 1,
        width = 200,
        disabled = IsSpellNameDisabled,
        callback = RefreshNameplates,
    })

    C:AddToggle(castSection, {
        label = LO["Modern Icon Border"],
        desc = LO["Modern Icon Border Desc"],
        dbPath = DB .. ".castBarModernIconBorder",
        disabled = IsCastBarDisabled,
        callback = RefreshNameplates,
    })

    C:AddToggle(castSection, {
        label = LO["Spell Icon Left of Bar"],
        desc = LO["Modern style: show the spell icon to the left of the cast bar instead of under it."],
        dbPath = DB .. ".castBarModernIconLeft",
        disabled = function()
            local style = C:GetDBValue(DB .. ".plateStyle")
            return IsCastBarDisabled() or (style ~= "modern" and style ~= nil)
        end,
        callback = RefreshNameplates,
    })

    C:AddToggle(castSection, {
        label = LO["Show Party/Raid Cast Bars"],
        desc = LO["Also show cast bars on party and raid allies, even when you are not targeting them."],
        dbPath = DB .. ".showPartyRaidCastBars",
        disabled = IsCastBarDisabled,
        callback = RefreshNameplates,
    })

    C:AddToggle(castSection, {
        label = LO["Hide Pet Casts"],
        desc = LO["Hide Pet Casts Desc"],
        dbPath = DB .. ".castBarHidePetCasts",
        disabled = IsCastBarDisabled,
        callback = RefreshNameplates,
    })

    local offTargetSection = C:AddSection(scroll, LO["Off-Target Cast Bars"])

    local function GetOffTargetCastMode()
        local mode = C:GetDBValue(DB .. ".castBarOffTargetMode")
        if mode == "off" or mode == "aggressive" or mode == "safe" or mode == "hybrid" then
            return mode
        end
        if C:GetDBValue(DB .. ".castBarOffTargetSafeOnly") then
            return "safe"
        end
        if C:GetDBValue(DB .. ".castBarOffTarget") then
            return "aggressive"
        end
        return "safe"
    end

    -- The three nested checkboxes (enable / aggressive / players-only) collapse to
    -- one of the four engine modes. Reaction filters (hostile/enemy-player only) are
    -- intentionally gone: 3.3.5a only ever shows enemy OR ally plates (CVar), so they
    -- were redundant; we clear their legacy DB values so they never affect this UI.
    local function ApplyOffTargetState(enabled, aggressive, playersOnly)
        local mode
        if not enabled then
            mode = "off"
        elseif not aggressive then
            mode = "safe"
        elseif playersOnly then
            mode = "hybrid"
        else
            mode = "aggressive"
        end
        C:SetDBValue(DB .. ".castBarOffTargetMode", mode)
        C:SetDBValue(DB .. ".castBarOffTarget", mode == "aggressive")
        C:SetDBValue(DB .. ".castBarOffTargetSafeOnly", mode == "safe")
        C:SetDBValue(DB .. ".castBarPvPAggressive", false)
        C:SetDBValue(DB .. ".castBarOffTargetHostileOnly", false)
    end

    local function RebuildNameplatesTab()
        RefreshNameplates()
        if Panel and Panel.SelectTab then
            Panel:SelectTab("nameplates")
        end
    end

    local offTargetMode = GetOffTargetCastMode()
    local offTargetEnabled = offTargetMode ~= "off"
    local offTargetAggressive = offTargetMode == "aggressive" or offTargetMode == "hybrid"
    local offTargetPlayersOnly = offTargetMode == "hybrid"

    C:AddToggle(offTargetSection, {
        label = LO["Enable Off-Target Detection"],
        desc = LO["Enable Off-Target Detection Desc"],
        getFunc = function() return GetOffTargetCastMode() ~= "off" end,
        setFunc = function(value)
            ApplyOffTargetState(value, offTargetAggressive, offTargetPlayersOnly)
        end,
        disabled = IsCastBarDisabled,
        callback = RebuildNameplatesTab,
    })

    if offTargetEnabled then
        local aggressiveDesc = LO["Off-Target Aggressive Mode Desc"] .. "\n\n" .. LO["Off-Target Aggressive Warning"]
            .. "\n\n" .. LO["Off-Target Aggressive Ignored"]

        C:AddToggle(offTargetSection, {
            label = LO["Off-Target Aggressive Mode"],
            desc = aggressiveDesc,
            getFunc = function()
                local m = GetOffTargetCastMode()
                return m == "aggressive" or m == "hybrid"
            end,
            setFunc = function(value)
                ApplyOffTargetState(true, value, offTargetPlayersOnly)
            end,
            disabled = IsCastBarDisabled,
            callback = RebuildNameplatesTab,
        })

        if offTargetAggressive then
            local playersOnlyDesc = LO["Off-Target Players Only Desc"] .. "\n\n" .. LO["Off-Target Players Only Warning"]
                .. "\n\n" .. LO["Off-Target Aggressive Ignored"]

            C:AddToggle(offTargetSection, {
                label = LO["Off-Target Players Only"],
                desc = playersOnlyDesc,
                getFunc = function() return GetOffTargetCastMode() == "hybrid" end,
                setFunc = function(value)
                    ApplyOffTargetState(true, true, value)
                end,
                disabled = IsCastBarDisabled,
                callback = RebuildNameplatesTab,
            })
        end
    end
end

local function BuildIconsSubTab(scroll)
    C:AddSpacer(scroll)

    local iconSection = C:AddSection(scroll, LO["Icons & Markers"])

    local function RebuildIconsSubTab()
        RefreshNameplates()
        if Panel and Panel.SelectTab then
            Panel:SelectTab("nameplates")
        end
    end

    C:AddToggle(iconSection, {
        label = LO["Show Raid Markers"],
        desc = LO["Show raid target markers (skull, cross, star, etc.) on nameplates."],
        dbPath = DB .. ".showRaidMarkers",
        callback = RebuildIconsSubTab,
    })

    -- Nested under Show Raid Markers (same pattern as off-target cast options).
    if (Panel and Panel.indexing) or C:GetDBValue(DB .. ".showRaidMarkers") then
        C:AddToggle(iconSection, {
            label = LO["Beside Bar Layout"],
            desc = LO["Place the raid marker beside the bar (as with DragonUI debuffs). Useful with other aura addons."],
            dbPath = DB .. ".raidMarkerDebuffLayout",
            indent = 18,
            callback = RefreshNameplates,
        })
    end

    C:AddToggle(iconSection, {
        label = LO["Color Health Bar by Raid Marker"],
        desc = LO["Colors the health bar with the raid marker's color, on both allies and enemies."],
        dbPath = DB .. ".raidMarkHealthColor",
        callback = RefreshNameplates,
    })

    C:AddToggle(iconSection, {
        label = LO["Show Elite Icon"],
        desc = LO["Show elite/rare dragon icon on nameplates."],
        dbPath = DB .. ".showEliteIcon",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddDropdown(iconSection, {
        label = LO["Elite Icon Style"],
        desc = LO["Choose dragon or star style for elite and rare nameplate icons."],
        dbPath = DB .. ".eliteIconStyle",
        values = {
            dragon = LO["Dragon"],
            star = LO["Star"],
        },
        width = 220,
        disabled = function()
            return not C:GetDBValue(DB .. ".showEliteIcon")
        end,
        callback = RefreshNameplates,
    })

    C:AddSlider(iconSection, {
        label = LO["Elite Icon Vertical Offset"],
        desc = LO["Fine-tune the elite/rare icon's vertical position."],
        dbPath = DB .. ".eliteIconOffsetY",
        min = -20, max = 20, step = 1,
        width = 200,
        disabled = function()
            return not C:GetDBValue(DB .. ".showEliteIcon")
        end,
        callback = RefreshNameplates,
    })

    C:AddToggle(iconSection, {
        label = LO["Show Combo Points"],
        desc = LO["Show combo points on the current target nameplate."],
        dbPath = DB .. ".showComboPoints",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddToggle(iconSection, {
        label = LO["Show Class Resources"],
        desc = LO["Show class resources (Chi, Holy Power, Shadow Orbs, Soul Shards, Burning Embers, Arcane Charges) on the current target nameplate in your class color."],
        dbPath = DB .. ".showClassResources",
        callback = RefreshAndRebuildNameplates,
    })

    C:AddDropdown(iconSection, {
        label = LO["Class Resource Color"],
        desc = LO["Choose whether class resources use your class color or the resource's own color (e.g. yellow for Holy Power, purple for Shadow Orbs)."],
        dbPath = DB .. ".classResourceColorMode",
        values = {
            class = LO["Class Color"],
            power = LO["Power Color"],
        },
        width = 220,
        disabled = function()
            return not C:GetDBValue(DB .. ".showClassResources")
        end,
        callback = RefreshNameplates,
    })

    C:AddToggle(iconSection, {
        label = LO["Always Show Resources (at 0)"],
        desc = LO["AlwaysShowResourcesDesc"],
        dbPath = DB .. ".alwaysShowClassResources",
        disabled = function()
            return C:GetDBValue(DB .. ".showComboPoints") == false
                and not C:GetDBValue(DB .. ".showClassResources")
        end,
        callback = RefreshNameplates,
    })

    C:AddDropdown(iconSection, {
        label = LO["Resource Points Position"],
        desc = LO["ResourcePointsPositionDesc"],
        dbPath = DB .. ".classResourcePosition",
        values = {
            top = LO["Above Nameplate"],
            barTop = LO["Health Bar Top Edge"],
            barBottom = LO["Health Bar Bottom Edge"],
        },
        width = 240,
        disabled = function()
            return C:GetDBValue(DB .. ".showComboPoints") == false
                and not C:GetDBValue(DB .. ".showClassResources")
        end,
        callback = RefreshNameplates,
    })

    C:AddToggle(iconSection, {
        label = LO["No Gap Above Resources"],
        desc = LO["NoGapAboveResourcesDesc"],
        dbPath = DB .. ".classResourceNoAuraGap",
        disabled = function()
            return C:GetDBValue(DB .. ".showComboPoints") == false
                and not C:GetDBValue(DB .. ".showClassResources")
        end,
        callback = RefreshNameplates,
    })

    local function IsTotemIconsDisabled()
        return not C:GetDBValue(DB .. ".showTotemIcons")
    end
    local totemIconOnlyToggle, totemTimerToggle, totemNormalModeBox, totemPositionDropdown

    local function RefreshTotemControlStates(val)
        local disabled = not val
        if totemIconOnlyToggle and totemIconOnlyToggle.SetDisabled then
            totemIconOnlyToggle:SetDisabled(disabled)
        end
        if totemTimerToggle and totemTimerToggle.SetDisabled then
            totemTimerToggle:SetDisabled(disabled)
        end
        if totemNormalModeBox and totemNormalModeBox.SetDisabled then
            totemNormalModeBox:SetDisabled(disabled)
        end
        if totemPositionDropdown and totemPositionDropdown.SetDisabled then
            totemPositionDropdown:SetDisabled(disabled)
        end
    end

    C:AddToggle(iconSection, {
        label = LO["Show Totem Icons"],
        desc = LO["Show icons for recognized shaman totems. DragonUI uses localized spell names and automatically learns your own active totems."],
        dbPath = DB .. ".showTotemIcons",
        callback = RefreshAndRebuildNameplates,
    })

    totemIconOnlyToggle = C:AddToggle(iconSection, {
        label = LO["Totem Icon Only"],
        desc = LO["Hide the totem's nameplate entirely and show only its icon."],
        dbPath = DB .. ".totemIconOnly",
        disabled = IsTotemIconsDisabled,
        callback = RefreshNameplates,
    })

    totemTimerToggle = C:AddToggle(iconSection, {
        label = LO["Show Totem Life Timer"],
        desc = LO["Show remaining life on your own totems (requires their icon to be known)."],
        dbPath = DB .. ".showTotemTimer",
        disabled = IsTotemIconsDisabled,
        callback = RefreshNameplates,
    })

    totemNormalModeBox = C:AddEditBox(iconSection, {
        label = LO["Totems Without Icon"],
        desc = LO["Comma-separated, exact totem names (as shown in-game) that should never get a totem icon and render as a normal nameplate instead."],
        dbPath = DB .. ".totemNormalModeList",
        disabled = IsTotemIconsDisabled,
        callback = RefreshNameplates,
    })

    totemPositionDropdown = C:AddDropdown(iconSection, {
        label = LO["Totem Icon Position"],
        desc = LO["Choose where the totem icon is anchored around the nameplate."],
        dbPath = DB .. ".totemIconPosition",
        values = {
            top = LO["Top"],
            left = LO["Left"],
            right = LO["Right"],
        },
        width = 220,
        disabled = IsTotemIconsDisabled,
        callback = RefreshNameplates,
    })

    RefreshTotemControlStates(not IsTotemIconsDisabled())

    local bghCompat = C:AddSection(scroll, LO["BG Healer Icon"])
    if IsBattleGroundHealersLoaded() then
        C:AddDescription(bghCompat, LO["Override BattleGroundHealers icon position on DragonUI nameplates."])
    else
        C:AddDescription(bghCompat, LO["This feature is available only when BattleGroundHealers is loaded."])
    end

    local function IsBGHCompatConfigDisabled()
        local np = addon.db.profile.modules and addon.db.profile.modules.nameplates
        return (not IsBattleGroundHealersLoaded()) or (np and np.bghCompatEnabled == false)
    end

    C:AddToggle(bghCompat, {
        label = LO["BattleGroundHealers Compatibility"],
        desc = LO["Keep BG healer marks attached to DragonUI nameplates."],
        dbPath = DB .. ".bghCompatEnabled",
        disabled = function()
            return not IsBattleGroundHealersLoaded()
        end,
        callback = function(val)
            if not val then
                ClearBGHTestMarks()
            end
            RefreshNameplates()
            if Panel and Panel.SelectTab then
                Panel:SelectTab("nameplates")
            end
        end,
    })

    C:AddDropdown(bghCompat, {
        label = LO["Anchor"],
        dbPath = DB .. ".bghIconAnchor",
        values = {
            left = LO["Left"],
            top = LO["Top"],
            right = LO["Right"],
            bottom = LO["Bottom"],
        },
        disabled = IsBGHCompatConfigDisabled,
        callback = RefreshNameplates,
    })

    C:AddSlider(bghCompat, {
        label = LO["Offset X"],
        dbPath = DB .. ".bghIconOffsetX",
        min = -120, max = 120, step = 1,
        width = 200,
        disabled = IsBGHCompatConfigDisabled,
        callback = RefreshNameplates,
    })

    C:AddSlider(bghCompat, {
        label = LO["Offset Y"],
        dbPath = DB .. ".bghIconOffsetY",
        min = -120, max = 120, step = 1,
        width = 200,
        disabled = IsBGHCompatConfigDisabled,
        callback = RefreshNameplates,
    })

    C:AddSlider(bghCompat, {
        label = LO["Icon Size"],
        dbPath = DB .. ".bghIconSize",
        min = 12, max = 60, step = 1,
        width = 200,
        disabled = IsBGHCompatConfigDisabled,
        callback = RefreshNameplates,
    })

    local markTargetButton
    C:AddToggle(bghCompat, {
        label = LO["Enable Test Mode"],
        desc = LO["Enable manual marking for BattleGroundHealers compatibility checks."],
        dbPath = DB .. ".bghTestMode",
        disabled = IsBGHCompatConfigDisabled,
        callback = function(val)
            if not val then
                ClearBGHTestMarks()
            end
            if markTargetButton and markTargetButton.SetDisabled then
                markTargetButton:SetDisabled(not val)
            end
        end,
    })

    markTargetButton = C:AddButton(bghCompat, {
        label = LO["Mark Target"],
        desc = LO["Toggle BattleGroundHealers mark on your current target while test mode is enabled."],
        disabled = function()
            local np = addon.db.profile.modules and addon.db.profile.modules.nameplates
            if IsBGHCompatConfigDisabled() then
                return true
            end
            return not (np and np.bghTestMode == true)
        end,
        callback = ToggleBGHTestMarkTarget,
    })
end

local function BuildQuestSubTab(scroll)
    C:AddSpacer(scroll)

    local function IsQuestIconsDisabled()
        return not C:GetDBValue(DB .. ".questIcons.enabled")
    end

    -- X / Y / Size sliders in one row, bound to icons[keyGetter()] (the selected texture).
    local function AddIconRow(parent, keyGetter)
        local function field(f)
            return DB .. ".questIcons.icons." .. keyGetter() .. "." .. f
        end
        local row = C:AddRow(parent)
        C:AddSlider(row, {
            label = LO["Offset X"],
            getFunc = function() return C:GetDBValue(field("x")) end,
            setFunc = function(v) C:SetDBValue(field("x"), v) end,
            min = -200, max = 200, step = 1, width = 150,
            disabled = IsQuestIconsDisabled,
            callback = RefreshNameplates,
        })
        C:AddSlider(row, {
            label = LO["Offset Y"],
            getFunc = function() return C:GetDBValue(field("y")) end,
            setFunc = function(v) C:SetDBValue(field("y"), v) end,
            min = -200, max = 200, step = 1, width = 150,
            disabled = IsQuestIconsDisabled,
            callback = RefreshNameplates,
        })
        C:AddSlider(row, {
            label = LO["Size"],
            getFunc = function() return C:GetDBValue(field("size")) end,
            setFunc = function(v) C:SetDBValue(field("size"), v) end,
            min = 8, max = 128, step = 1, width = 150,
            disabled = IsQuestIconsDisabled,
            callback = RefreshNameplates,
        })
    end

    -- General
    local general = C:AddSection(scroll, LO["Quest Icons"])
    C:AddToggle(general, {
        label = LO["Show Quest Icons"],
        desc = LO["Show kill/loot icons over your quest-objective mobs. Without awesome_wotlk, only your target, mouseover and focus show them."],
        dbPath = DB .. ".questIcons.enabled",
        callback = RefreshAndRebuildNameplates,
    })
    C:AddToggle(general, {
        label = LO["Resolve By Name"],
        desc = LO["Match plate names to your active objectives so icons show on every plate without awesome_wotlk. Kill objectives work on their own; loot needs a quest addon below."],
        dbPath = DB .. ".questIcons.nameResolution",
        disabled = IsQuestIconsDisabled,
        callback = RefreshQuestNameResolution,
    })
    C:AddDropdown(general, {
        label = LO["Loot Database"],
        desc = LO["Which quest addon supplies loot data (which mob drops a quest item). Auto picks the best loaded one."],
        dbPath = DB .. ".questIcons.lootProvider",
        values = {
            auto = LO["Auto"],
            off = LO["Off"],
            pfquest = "pfQuest",
            questie = "Questie",
            questhelper = "QuestHelper",
        },
        width = 220,
        disabled = IsQuestIconsDisabled,
        callback = RefreshQuestNameResolution,
    })
    C:AddDropdown(general, {
        label = LO["Icons With Questie"],
        desc = LO["Who draws quest icons on plates when Questie is loaded with its own nameplate icons on. DragonUI disables Questie's (needs reload); Questie hides DragonUI's."],
        dbPath = DB .. ".questIcons.questieCoexist",
        values = {
            ask = LO["Ask"],
            dragonui = "DragonUI",
            questie = "Questie",
        },
        width = 220,
        disabled = function() return IsQuestIconsDisabled() or not (_G.Questie or _G.QuestieLoader) end,
        callback = function()
            local np = addon.Nameplates
            if not (np and np.quest_coexist) then return end
            local val = C:GetDBValue(DB .. ".questIcons.questieCoexist")
            if np.quest_coexist.ApplyChoice then np.quest_coexist.ApplyChoice(val) end
            if val == "ask" and np.quest_coexist.Check then np.quest_coexist.Check() end
        end,
    })
    C:AddToggle(general, {
        label = LO["Pointer Mode"],
        desc = LO["Show a single quest marker on any objective mob instead of separate kill/loot icons."],
        dbPath = DB .. ".questIcons.pointerMode",
        disabled = IsQuestIconsDisabled,
        callback = RefreshAndRebuildNameplates,
    })
    C:AddButton(general, {
        label = LO["Reset Learned Quest Loot"],
        desc = LO["Forget which mobs nameplates learned drop your quest items. They are learned again as you play."],
        callback = function()
            StaticPopupDialogs["DRAGONUI_RESET_QUEST_LOOT"] = StaticPopupDialogs["DRAGONUI_RESET_QUEST_LOOT"] or {
                text = LO["Forget every quest item source that nameplates have learned?"],
                button1 = LO["Yes"],
                button2 = LO["No"],
                OnAccept = function()
                    local global = addon.db and addon.db.global
                    if global and type(global.questLootLearned) == "table" then
                        wipe(global.questLootLearned)
                    end
                    RefreshQuestNameResolution()
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
            StaticPopup_Show("DRAGONUI_RESET_QUEST_LOOT")
        end,
    })

    -- Test preview (tuning aid)
    local test = C:AddSection(scroll, LO["Test Preview"])
    C:AddDescription(test, LO["Force one icon on all enemy nameplates so you can position and size it. Set to Off when done."])
    C:AddDropdown(test, {
        label = LO["Preview Icon"],
        dbPath = DB .. ".questIcons.testIcon",
        values = {
            off = LO["Off"],
            sword = LO["Sword"],
            skull = LO["Skull"],
            elite = LO["Elite"],
            bag = LO["Bag"],
            chest = LO["Chest"],
            pointer = LO["Pointer"],
        },
        width = 220,
        disabled = IsQuestIconsDisabled,
        callback = RefreshNameplates,
    })

    -- Kill icon: style + position/size of the selected texture
    local killS = C:AddSection(scroll, LO["Kill Icon"])
    C:AddDropdown(killS, {
        label = LO["Icon"],
        desc = LO["Choose the icon shown for kill objectives."],
        dbPath = DB .. ".questIcons.killIcon",
        values = {
            sword = LO["Sword"],
            skull = LO["Skull"],
        },
        width = 220,
        disabled = IsQuestIconsDisabled,
        callback = RefreshAndRebuildNameplates,
    })
    AddIconRow(killS, function() return C:GetDBValue(DB .. ".questIcons.killIcon") end)

    -- Elite kill icon (auto-override for elite/rare kill objectives)
    local eliteS = C:AddSection(scroll, LO["Elite Kill Icon"])
    C:AddToggle(eliteS, {
        label = LO["Enabled"],
        desc = LO["Show a distinct icon on elite and rare kill objectives."],
        dbPath = DB .. ".questIcons.eliteKillIcon",
        disabled = IsQuestIconsDisabled,
        callback = RefreshNameplates,
    })
    AddIconRow(eliteS, function() return "elite" end)

    -- Loot icon
    local lootS = C:AddSection(scroll, LO["Loot Icon"])
    C:AddDropdown(lootS, {
        label = LO["Icon"],
        desc = LO["Choose the icon shown for loot/collect objectives."],
        dbPath = DB .. ".questIcons.lootIcon",
        values = {
            bag = LO["Bag"],
            chest = LO["Chest"],
        },
        width = 220,
        disabled = IsQuestIconsDisabled,
        callback = RefreshAndRebuildNameplates,
    })
    AddIconRow(lootS, function() return C:GetDBValue(DB .. ".questIcons.lootIcon") end)

    -- Pointer icon
    local ptrS = C:AddSection(scroll, LO["Pointer Icon"])
    AddIconRow(ptrS, function() return "pointer" end)
end

local CUSTOM_OVERRIDE_KEY = "__custom__"
local pendingOverrideSelection = nil
local pendingOverrideSpellId = ""
local editingCustomOverrideKey = nil
local editingCustomOverrideText = ""

local function CollectSpellbookOverrideChoices(existingOverrides, includeSpellId)
    local values = {}
    local order = {}
    local entries = {}
    local seenId = {}
    local nameCount = {}
    includeSpellId = tonumber(includeSpellId)

    local function AddSpell(spellID, fallbackName, fallbackIcon)
        spellID = tonumber(spellID)
        if not spellID or spellID <= 0 or seenId[spellID] then return end
        if spellID ~= includeSpellId and type(existingOverrides) == "table"
            and (existingOverrides[tostring(spellID)] ~= nil or existingOverrides[spellID] ~= nil) then
            return
        end
        local name, icon
        if GetSpellInfo then
            name, _, icon = GetSpellInfo(spellID)
        end
        name = name or fallbackName
        if not name or name == "" then return end
        icon = icon or fallbackIcon or "Interface\\Icons\\INV_Misc_QuestionMark"
        seenId[spellID] = true
        nameCount[name] = (nameCount[name] or 0) + 1
        entries[#entries + 1] = { id = spellID, name = name, icon = icon }
    end

    local getName = GetSpellBookItemName or GetSpellName
    local numTabs = GetNumSpellTabs and GetNumSpellTabs() or 0
    for tab = 1, numTabs do
        local _, _, offset, numSlots, isGuild, offSpecID = GetSpellTabInfo(tab)
        if not isGuild and (offSpecID == nil or offSpecID == 0) then
            local startSlot = (offset or 0) + 1
            local endSlot = (offset or 0) + (numSlots or 0)
            for slot = startSlot, endSlot do
                local skillType, actionID
                if GetSpellBookItemInfo then
                    skillType, actionID = GetSpellBookItemInfo(slot, "spell")
                end
                if skillType == "FLYOUT" and actionID and GetFlyoutInfo and GetFlyoutSlotInfo then
                    local _, _, numFlyoutSlots, isKnown = GetFlyoutInfo(actionID)
                    if isKnown and numFlyoutSlots and numFlyoutSlots > 0 then
                        for i = 1, numFlyoutSlots do
                            local fSpellID, _, fKnown, fName = GetFlyoutSlotInfo(actionID, i)
                            if fKnown and fSpellID and not (IsPassiveSpell and IsPassiveSpell(fSpellID)) then
                                AddSpell(fSpellID, fName)
                            end
                        end
                    end
                elseif skillType ~= "FUTURESPELL" and not (IsPassiveSpell and IsPassiveSpell(slot, "spell")) then
                    local sName = getName and getName(slot, "spell")
                    local sLink = GetSpellLink and GetSpellLink(slot, "spell")
                    local sId = (sLink and tonumber(sLink:match("spell:(%d+)"))) or actionID
                    local sIcon = GetSpellTexture and GetSpellTexture(slot, "spell")
                    if sId then
                        AddSpell(sId, sName, sIcon)
                    end
                end
            end
        end
    end

    if HasPetSpells then
        local numPet = HasPetSpells()
        if type(numPet) == "number" and numPet > 0 then
            for slot = 1, numPet do
                if not (IsPassiveSpell and IsPassiveSpell(slot, "pet")) then
                    local sName = getName and getName(slot, "pet")
                    local sLink = GetSpellLink and GetSpellLink(slot, "pet")
                    local _, actionID
                    if GetSpellBookItemInfo then
                        _, actionID = GetSpellBookItemInfo(slot, "pet")
                    end
                    local sId = (sLink and tonumber(sLink:match("spell:(%d+)"))) or actionID
                    local sIcon = GetSpellTexture and GetSpellTexture(slot, "pet")
                    if sId then
                        AddSpell(sId, sName, sIcon)
                    end
                end
            end
        end
    end

    if includeSpellId and includeSpellId > 0 and not seenId[includeSpellId] then
        AddSpell(includeSpellId, "Spell " .. includeSpellId)
    end

    table.sort(entries, function(a, b)
        local la, lb = string.lower(a.name), string.lower(b.name)
        if la ~= lb then return la < lb end
        return a.id < b.id
    end)

    for _, entry in ipairs(entries) do
        local key = tostring(entry.id)
        local label = string.format("|T%s:14:14:0:0:64:64:4:60:4:60|t %s", entry.icon, entry.name)
        if nameCount[entry.name] and nameCount[entry.name] > 1 then
            label = label .. " (" .. entry.id .. ")"
        end
        values[key] = label
        order[#order + 1] = key
    end

    values[CUSTOM_OVERRIDE_KEY] = (LO["Spell ID"] or "Spell ID") .. "..."
    order[#order + 1] = CUSTOM_OVERRIDE_KEY

    return values, order
end

local function BuildDebuffsSubTab(scroll)
    C:AddSpacer(scroll)

    local ADV_DB = DB .. ".auraAdv"

    local function IsDebuffsDisabled()
        return not C:GetDBValue(DB .. ".showDebuffs")
    end
    local function IsCooldownTextDisabled()
        return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".showDebuffCooldown")
    end
    local function IsCooldownSwipeDisabled()
        return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".debuffCooldownSwipe")
    end
    local function IsBuffsDisabled()
        return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".showBuffs")
    end
    local function IsColorDisabled()
        return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".debuffHighlightCC")
    end
    local function IsFriendlyAurasDisabled()
        return not C:GetDBValue(DB .. ".showFriendlyAuras")
    end

    local dynamicWidgets = {}
    local function RegisterDynamicWidget(widget, disabledFunc)
        table.insert(dynamicWidgets, { widget = widget, disabledFunc = disabledFunc })
        return widget
    end
    local function RefreshDisabledStates()
        for _, entry in ipairs(dynamicWidgets) do
            if entry.widget and entry.widget.SetDisabled and entry.disabledFunc then
                entry.widget:SetDisabled(entry.disabledFunc())
            end
        end
        RefreshNameplates()
    end
    local function RebuildAuraUI()
        RefreshNameplates()
        if Panel and Panel.SelectTab then
            Panel:SelectTab("nameplates")
        end
    end
    local function OnPositionSliderChanged()
        RefreshNameplates()
        if addon.Nameplates and addon.Nameplates.auras then
            addon.Nameplates.auras.EnablePreview(10)
        end
    end
    local function Track(widget, disabledFunc)
        if widget and disabledFunc then RegisterDynamicWidget(widget, disabledFunc) end
        return widget
    end

    -- Top master controls: Enable + Simple/Advanced mode switch
    local modeSection = C:AddSection(scroll, LO["Auras"])

    local modeRow = C:AddRow(modeSection)
    C:AddToggle(modeRow, {
        label = LO["Show Auras"],
        desc = LO["Show buffs and debuffs above nameplates."],
        dbPath = DB .. ".showDebuffs",
        callback = RebuildAuraUI,
    })

    C:AddDropdown(modeRow, {
        label = LO["Aura Engine Mode"],
        desc = LO["AuraEngineModeDesc"],
        dbPath = DB .. ".auraMode",
        values = {
            simple = LO["Simple Mode (1 Line)"],
            advanced = LO["Advanced Mode (Multi-Row)"],
        },
        width = 240,
        disabled = IsDebuffsDisabled,
        callback = RebuildAuraUI,
    })

    local presetRow = C:AddRow(modeSection)
    C:AddButton(presetRow, {
        label = LO["Advanced (Default)"],
        desc = LO["Apply the default multi-row aura setup (your debuffs on top, CC & interrupts on the right, immunities & defensives on the left)."],
        disabled = IsDebuffsDisabled,
        callback = function()
            StaticPopupDialogs["DRAGONUI_RESET_AURA_PRESET"] = StaticPopupDialogs["DRAGONUI_RESET_AURA_PRESET"] or {
                text = LO["Reset all Advanced Aura settings to defaults?"],
                button1 = LO["Yes"],
                button2 = LO["No"],
                OnAccept = function()
                    if addon.ApplyNameplateAuraPreset then
                        addon:ApplyNameplateAuraPreset("advanced")
                    end
                    RebuildAuraUI()
                end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
            StaticPopup_Show("DRAGONUI_RESET_AURA_PRESET")
        end,
    })
    C:AddButton(presetRow, {
        label = LO["Minimalist"],
        desc = LO["Switch to the clean single-row aura engine above nameplates."],
        disabled = IsDebuffsDisabled,
        callback = function()
            if addon.ApplyNameplateAuraPreset then
                addon:ApplyNameplateAuraPreset("minimal")
            end
            RebuildAuraUI()
        end,
    })

    local auraMode = C:GetDBValue(DB .. ".auraMode") or "simple"

    -- ========================================================================
    -- ADVANCED MODE (SkomsPlateBuffs-style multi-row engine)
    -- ========================================================================
    if auraMode == "advanced" or (Panel and Panel.indexing) then
        local advSubTabs = {
            { key = "general",    label = LO["General"] },
            { key = "rows",       label = LO["Rows"] },
            { key = "timers",     label = LO["Timers"] },
            { key = "categories", label = LO["Categories & Glows"] },
            { key = "filters",    label = LO["Filters"] },
        }

        local rowDropdownValues = {
            left = LO["Row Left"],
            right = LO["Row Right"],
            top1 = LO["Top Row 1"],
            top2 = LO["Top Row 2"],
            top3 = LO["Top Row 3"],
            top4 = LO["Top Row 4"],
            top5 = LO["Top Row 5"],
            top6 = LO["Top Row 6"],
        }

        local glowStyleValues = {
            none = LO["None"],
            border = LO["Glow Border"],
            pixel = LO["Glow Pixel"],
            shine = LO["Glow Shine"],
            proc = LO["Glow Proc"],
        }
        local glowStyleOrder = { "none", "border", "pixel", "shine", "proc" }

        local anchorValues = {
            CENTER = LO["Center"],
            TOP = LO["Top"],
            BOTTOM = LO["Bottom"],
            LEFT = LO["Left"],
            RIGHT = LO["Right"],
            TOPLEFT = LO["Top Left"],
            TOPRIGHT = LO["Top Right"],
            BOTTOMLEFT = LO["Bottom Left"],
            BOTTOMRIGHT = LO["Bottom Right"],
        }

        local fontValues = {
            primary = LO["Primary Font"],
            actionbar = LO["Actionbar Font"],
            narrow = LO["Narrow Font"],
            arial = LO["Arial Font"],
            roboto = LO["Roboto Condensed"],
            teen_bold = LO["Teen Bold (NC)"],
        }

        local borderStyleValues = {
            default = LO["Default"],
            thin = LO["Border Thin"],
            square = LO["Border Square"],
            thinsquare = LO["Border Thin Square"],
            tidyplates = LO["TidyPlates Neon"],
            nameplatecooldowns = LO["NameplateCooldowns"],
            none = LO["None"],
        }

        local borderColorModeValues = {
            type = LO["Dispel Type"],
            category = LO["PvP Category"],
            custom = LO["Custom Color"],
            off = LO["Off"],
        }

        local function BuildAdvGeneral(parent)
            local sec = C:AddSection(parent, LO["General"])
            local topRow = C:AddRow(sec)
            C:AddToggle(topRow, {
                label = LO["Aura Test Mode"],
                desc = LO["AuraTestModeDesc"],
                getFunc = function()
                    return addon.Nameplates and addon.Nameplates.aura_advanced
                        and addon.Nameplates.aura_advanced.IsTestMode() or false
                end,
                setFunc = function(val)
                    if addon.Nameplates and addon.Nameplates.aura_advanced then
                        addon.Nameplates.aura_advanced.SetTestMode(val)
                    end
                end,
                disabled = IsDebuffsDisabled,
            })

            local r1 = C:AddRow(sec)
            C:AddSlider(r1, {
                label = LO["Max Aura Icons"],
                dbPath = ADV_DB .. ".maxAuras",
                min = 4, max = 40, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(r1, {
                label = LO["Top Row Count"],
                dbPath = ADV_DB .. ".topRowCount",
                min = 1, max = 6, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RebuildAuraUI,
            })

            local r2 = C:AddRow(sec)
            C:AddSlider(r2, {
                label = LO["Target Aura Scale"],
                dbPath = ADV_DB .. ".targetScale",
                min = 0.5, max = 2.0, step = 0.05, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(r2, {
                label = LO["Friendly Aura Scale"],
                dbPath = ADV_DB .. ".friendlyScale",
                min = 0.5, max = 2.0, step = 0.05, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local r3 = C:AddRow(sec)
            C:AddSlider(r3, {
                label = LO["Horizontal Spacing"],
                dbPath = ADV_DB .. ".rowSpacingX",
                min = 0, max = 16, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(r3, {
                label = LO["Vertical Spacing"],
                dbPath = ADV_DB .. ".rowSpacingY",
                min = 0, max = 20, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local r4 = C:AddRow(sec)
            C:AddSlider(r4, {
                label = LO["Aura Horizontal Offset"],
                dbPath = DB .. ".debuffOffsetX",
                min = -240, max = 240, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(r4, {
                label = LO["Aura Vertical Offset"],
                dbPath = DB .. ".debuffOffsetY",
                min = -240, max = 240, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            C:AddToggle(sec, {
                label = LO["Friendly Single Row"],
                desc = LO["FriendlySingleRowDesc"],
                dbPath = ADV_DB .. ".friendlySingleRow",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
        end

        local function BuildAdvRows(parent)
            local function IsCroppedRowsDisabled()
                return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".debuffCroppedStyle")
            end

            local appSec = C:AddSection(parent, LO["Icon Appearance"])
            C:AddToggle(appSec, {
                label = LO["TidyPlates Cropped Icons"],
                desc = LO["TidyPlatesCroppedDesc"],
                dbPath = DB .. ".debuffCroppedStyle",
                disabled = IsDebuffsDisabled,
                callback = RefreshDisabledStates,
            })
            local a1 = C:AddRow(appSec)
            C:AddSlider(a1, {
                label = LO["Icon Width"],
                dbPath = ADV_DB .. ".iconWidth",
                min = 12, max = 48, step = 1, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(a1, {
                label = LO["Icon Height"],
                dbPath = ADV_DB .. ".iconHeight",
                min = 12, max = 48, step = 1, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(a1, {
                label = LO["Icon Zoom"],
                dbPath = ADV_DB .. ".iconZoom",
                min = 0.0, max = 0.25, step = 0.01, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local bSec = C:AddSection(parent, LO["Border Colors"])
            local b1 = C:AddRow(bSec)
            C:AddDropdown(b1, {
                label = LO["Border Color Mode"],
                desc = LO["BorderColorModeDesc"],
                dbPath = DB .. ".debuffBorderColorMode",
                values = borderColorModeValues,
                width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddColorPicker(b1, {
                label = LO["Custom Border Color"],
                dbPath = DB .. ".debuffBorderCustomColor",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(b1, {
                label = LO["Border Scale"],
                dbPath = ADV_DB .. ".borderScale",
                min = 0.8, max = 1.4, step = 0.02, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local dispelRow = C:AddRow(bSec, { layout = "Flow" })
            local dispelColors = {
                { key = "Magic", label = LO["Magic"] },
                { key = "Curse", label = LO["Curse"] },
                { key = "Disease", label = LO["Disease"] },
                { key = "Poison", label = LO["Poison"] },
                { key = "Enrage", label = LO["Enrage"] },
                { key = "none", label = LO["No Dispel Type"] },
                { key = "Buff", label = LO["Buffs"] },
            }
            for _, entry in ipairs(dispelColors) do
                C:AddColorPicker(dispelRow, {
                    label = entry.label,
                    dbPath = DB .. ".auraColors." .. entry.key,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
            end

            local topCount = math.max(1, math.min(6, C:GetDBValue(ADV_DB .. ".topRowCount") or 2))
            local rowDefs = {
                { key = "left",  label = LO["Row Left"] },
                { key = "right", label = LO["Row Right"] },
            }
            for i = 1, topCount do
                rowDefs[#rowDefs + 1] = { key = "top" .. i, label = LO["Top Row " .. i] }
            end

            for _, rd in ipairs(rowDefs) do
                local rowKey = rd.key
                local rp = ADV_DB .. ".rows." .. rowKey
                local sec = C:AddSection(parent, rd.label)
                local r1 = C:AddRow(sec)
                C:AddToggle(r1, {
                    label = LO["Enabled"],
                    dbPath = rp .. ".enabled",
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddDropdown(r1, {
                    label = LO["Aura Border Style"],
                    dbPath = rp .. ".borderStyle",
                    values = borderStyleValues,
                    width = 160,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddDropdown(r1, {
                    label = LO["Grow Direction"],
                    dbPath = rp .. ".grow",
                    values = {
                        LEFT = LO["Left"],
                        CENTER = LO["Center"],
                        RIGHT = LO["Right"],
                    },
                    width = 140,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                local r2 = C:AddRow(sec)
                Track(C:AddToggle(r2, {
                    label = LO["TidyPlates Cropped Icons"],
                    desc = LO["TidyPlatesCroppedDesc"],
                    disabled = IsCroppedRowsDisabled,
                    getFunc = function()
                        local v = C:GetDBValue(ADV_DB .. ".croppedRows." .. rowKey)
                        return v ~= false
                    end,
                    setFunc = function(val)
                        C:SetDBValue(ADV_DB .. ".croppedRows." .. rowKey, val and true or false)
                    end,
                    callback = RefreshNameplates,
                }), IsCroppedRowsDisabled)
                Track(C:AddToggle(r2, {
                    label = LO["TidyPlates Timer Position"],
                    desc = LO["TidyPlatesTimerPosDesc"],
                    disabled = IsDebuffsDisabled,
                    getFunc = function()
                        return C:GetDBValue(ADV_DB .. ".croppedTimerTidyPlates." .. rowKey) == true
                    end,
                    setFunc = function(val)
                        C:SetDBValue(ADV_DB .. ".croppedTimerTidyPlates." .. rowKey, val and true or false)
                    end,
                    callback = RefreshNameplates,
                }), IsDebuffsDisabled)
                Track(C:AddToggle(r2, {
                    label = LO["Only My Debuffs"],
                    desc = LO["OnlyMyDebuffsRowDesc"],
                    dbPath = rp .. ".onlyMyDebuffs",
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                }), IsDebuffsDisabled)
                local r3 = C:AddRow(sec)
                C:AddSlider(r3, {
                    label = LO["Icons Per Row"],
                    dbPath = rp .. ".iconsPerRow",
                    min = 1, max = 12, step = 1, width = 150,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddSlider(r3, {
                    label = LO["Scale"],
                    dbPath = rp .. ".iconScale",
                    min = 0.5, max = 2.0, step = 0.05, width = 150,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                local r4 = C:AddRow(sec)
                C:AddSlider(r4, {
                    label = LO["Offset X"],
                    dbPath = rp .. ".offsetX",
                    min = -100, max = 100, step = 1, width = 150,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddSlider(r4, {
                    label = LO["Offset Y"],
                    dbPath = rp .. ".offsetY",
                    min = -100, max = 100, step = 1, width = 150,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
            end
        end

        local function BuildAdvTimers(parent)
            local tSec = C:AddSection(parent, LO["Primary Timer"])
            local t1 = C:AddRow(tSec)
            C:AddToggle(t1, {
                label = LO["Show Cooldown Text"],
                dbPath = ADV_DB .. ".showTimer",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddDropdown(t1, {
                label = LO["Timer Color"],
                getFunc = function()
                    local m = C:GetDBValue(ADV_DB .. ".timerColorMode")
                    if m == "nc_green" or m == "redToGreen" or m == "white" then return m end
                    return C:GetDBValue(ADV_DB .. ".timerRedToGreen") == true and "redToGreen" or "white"
                end,
                setFunc = function(val)
                    C:SetDBValue(ADV_DB .. ".timerColorMode", val)
                    C:SetDBValue(ADV_DB .. ".timerRedToGreen", val == "redToGreen")
                end,
                values = {
                    white = LO["White"],
                    redToGreen = LO["Timer Red-to-Green"],
                    nc_green = LO["NameplateCooldowns Green"],
                },
                width = 200,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            local t2 = C:AddRow(tSec)
            C:AddDropdown(t2, {
                label = LO["Font"],
                dbPath = ADV_DB .. ".timerFont",
                values = fontValues,
                width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(t2, {
                label = LO["Font Size"],
                dbPath = ADV_DB .. ".timerFontSize",
                min = 6, max = 22, step = 1, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            local t3 = C:AddRow(tSec)
            C:AddDropdown(t3, {
                label = LO["Anchor"],
                dbPath = ADV_DB .. ".timerAnchor",
                values = anchorValues,
                width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(t3, {
                label = LO["Offset X"],
                dbPath = ADV_DB .. ".timerOffsetX",
                min = -20, max = 20, step = 1, width = 140,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(t3, {
                label = LO["Offset Y"],
                dbPath = ADV_DB .. ".timerOffsetY",
                min = -20, max = 20, step = 1, width = 140,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            local t4 = C:AddRow(tSec)
            C:AddSlider(t4, {
                label = LO["Decimal Threshold (s)"],
                dbPath = ADV_DB .. ".timerDecimalThreshold",
                min = 0, max = 10, step = 1, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(t4, {
                label = LO["Decimal Precision"],
                dbPath = ADV_DB .. ".timerDecimalPrecision",
                min = 0, max = 2, step = 1, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(t4, {
                label = LO["Max Timer Cap (s)"],
                dbPath = ADV_DB .. ".timerMaxDuration",
                min = 0, max = 3600, step = 30, width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local altSec = C:AddSection(parent, LO["Alt Timer Below Icon"])
            local a1 = C:AddRow(altSec)
            C:AddToggle(a1, {
                label = LO["Show Alt Timer"],
                dbPath = ADV_DB .. ".showAltTimer",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(a1, {
                label = LO["Font Size"],
                dbPath = ADV_DB .. ".altTimerFontSize",
                min = 6, max = 16, step = 1, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(a1, {
                label = LO["Backdrop Opacity"],
                dbPath = ADV_DB .. ".altTimerBgAlpha",
                min = 0.0, max = 1.0, step = 0.05, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local stSec = C:AddSection(parent, LO["Stacks & Swipe"])
            local s1 = C:AddRow(stSec)
            C:AddToggle(s1, {
                label = LO["Show Stacks"],
                dbPath = ADV_DB .. ".showStacks",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(s1, {
                label = LO["Stack Font Size"],
                dbPath = ADV_DB .. ".stackFontSize",
                min = 6, max = 18, step = 1, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddDropdown(s1, {
                label = LO["Anchor"],
                dbPath = ADV_DB .. ".stackAnchor",
                values = anchorValues,
                width = 160,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local sw1 = C:AddRow(stSec)
            C:AddToggle(sw1, {
                label = LO["Show Cooldown Swipe"],
                dbPath = ADV_DB .. ".showSwipe",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddDropdown(sw1, {
                label = LO["Cooldown Swipe Style"],
                dbPath = ADV_DB .. ".swipeStyle",
                values = {
                    vertical = LO["Swipe Vertical"],
                    radial = LO["Swipe Radial"],
                    radial_clean = LO["Swipe Radial (No Glow)"],
                    edge = LO["Swipe Edge"],
                },
                order = { "radial", "radial_clean", "vertical", "edge" },
                width = 185,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(sw1, {
                label = LO["Swipe Opacity"],
                dbPath = ADV_DB .. ".swipeAlpha",
                min = 0.1, max = 1.0, step = 0.05, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddToggle(stSec, {
                label = LO["Swipe Target Only"],
                dbPath = ADV_DB .. ".swipeTargetOnly",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local animSec = C:AddSection(parent, LO["Expiration Animations"])
            local an1 = C:AddRow(animSec)
            C:AddToggle(an1, {
                label = LO["Enable Blink"],
                dbPath = ADV_DB .. ".blinkEnabled",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(an1, {
                label = LO["Blink Threshold (s)"],
                dbPath = ADV_DB .. ".blinkThreshold",
                min = 0.5, max = 10.0, step = 0.5, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(an1, {
                label = LO["Blink Speed"],
                dbPath = ADV_DB .. ".blinkSpeed",
                min = 1.0, max = 10.0, step = 0.5, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local an2 = C:AddRow(animSec)
            C:AddToggle(an2, {
                label = LO["Enable Fade"],
                dbPath = ADV_DB .. ".fadeEnabled",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(an2, {
                label = LO["Fade Threshold (s)"],
                dbPath = ADV_DB .. ".fadeThreshold",
                min = 0.5, max = 10.0, step = 0.5, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(an2, {
                label = LO["Fade Min Opacity"],
                dbPath = ADV_DB .. ".fadeMinAlpha",
                min = 0.1, max = 0.9, step = 0.05, width = 150,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
        end

        local function BuildAdvCategories(parent)
            local function GetNormalizedGlowStyle()
                local v = C:GetDBValue(ADV_DB .. ".glowStyle")
                if v == "button" or not v then return "border" end
                return v
            end
            local function GetNormalizedDispelGlowStyle()
                local v = C:GetDBValue(ADV_DB .. ".dispelGlowStyle")
                if v == "button" then return "border" end
                return v or "same"
            end
            local function IsPulseGlowDisabled()
                if IsDebuffsDisabled() then return true end
                local g = GetNormalizedGlowStyle()
                local dOn = C:GetDBValue(ADV_DB .. ".dispelGlowEnabled") == true
                local d = GetNormalizedDispelGlowStyle()
                local effD = (d == "same") and g or d
                return (g ~= "border") and not (dOn and effD == "border")
            end
            local function IsGlowColorModeDisabled()
                return IsDebuffsDisabled() or GetNormalizedGlowStyle() == "none"
            end
            local function IsGlowCustomColorDisabled()
                return IsGlowColorModeDisabled() or (C:GetDBValue(ADV_DB .. ".glowColorMode") or "category") ~= "default"
            end
            local function IsDispelGlowOptsDisabled()
                return IsDebuffsDisabled() or not C:GetDBValue(ADV_DB .. ".dispelGlowEnabled")
            end

            local gSec = C:AddSection(parent, LO["Category Glows"])
            local g1 = C:AddRow(gSec)
            C:AddDropdown(g1, {
                label = LO["Glow Style"],
                values = glowStyleValues,
                order = glowStyleOrder,
                width = 180,
                getFunc = GetNormalizedGlowStyle,
                setFunc = function(val)
                    C:SetDBValue(ADV_DB .. ".glowStyle", val)
                end,
                disabled = IsDebuffsDisabled,
                callback = RefreshDisabledStates,
            })
            Track(C:AddToggle(g1, {
                label = LO["Pulse Glow"],
                dbPath = ADV_DB .. ".glowPulse",
                disabled = IsPulseGlowDisabled,
                callback = RefreshNameplates,
            }), IsPulseGlowDisabled)
            C:AddButton(g1, {
                label = LO["Glow Showcase"],
                desc = LO["GlowShowcaseDesc"],
                disabled = IsDebuffsDisabled,
                callback = function()
                    if addon.Nameplates and addon.Nameplates.aura_advanced then
                        addon.Nameplates.aura_advanced.ToggleGlowShowcase()
                    end
                end,
            })

            local g2 = C:AddRow(gSec)
            Track(C:AddDropdown(g2, {
                label = LO["Glow Color Mode"],
                dbPath = ADV_DB .. ".glowColorMode",
                values = {
                    category = LO["PvP Category"],
                    type = LO["Dispel Type"],
                    default = LO["Custom Color"],
                },
                order = { "category", "type", "default" },
                width = 180,
                disabled = IsGlowColorModeDisabled,
                callback = RefreshDisabledStates,
            }), IsGlowColorModeDisabled)
            Track(C:AddColorPicker(g2, {
                label = LO["Custom Glow Color"],
                dbPath = ADV_DB .. ".glowCustomColor",
                disabled = IsGlowCustomColorDisabled,
                callback = RefreshNameplates,
            }), IsGlowCustomColorDisabled)

            local dSec = C:AddSection(parent, LO["Dispel & Purge Glow"])
            local d1 = C:AddRow(dSec)
            C:AddToggle(d1, {
                label = LO["Highlight Dispellable Auras"],
                desc = LO["DispelGlowDesc"],
                dbPath = ADV_DB .. ".dispelGlowEnabled",
                disabled = IsDebuffsDisabled,
                callback = RefreshDisabledStates,
            })
            Track(C:AddDropdown(d1, {
                label = LO["Dispel Glow Style"],
                values = {
                    same = LO["Same as Glow Style"],
                    border = LO["Glow Border"],
                    pixel = LO["Glow Pixel"],
                    shine = LO["Glow Shine"],
                    proc = LO["Glow Proc"],
                },
                order = { "same", "border", "pixel", "shine", "proc" },
                width = 180,
                getFunc = GetNormalizedDispelGlowStyle,
                setFunc = function(val)
                    C:SetDBValue(ADV_DB .. ".dispelGlowStyle", val)
                end,
                disabled = IsDispelGlowOptsDisabled,
                callback = RefreshDisabledStates,
            }), IsDispelGlowOptsDisabled)
            Track(C:AddColorPicker(d1, {
                label = LO["Dispel Glow Color"],
                dbPath = ADV_DB .. ".dispelGlowColor",
                disabled = IsDispelGlowOptsDisabled,
                callback = RefreshNameplates,
            }), IsDispelGlowOptsDisabled)

            local iSec = C:AddSection(parent, LO["Interrupts as Debuffs"])
            local i1 = C:AddRow(iSec)
            C:AddToggle(i1, {
                label = LO["Show Interrupts"],
                desc = LO["ShowInterruptsDesc"],
                dbPath = ADV_DB .. ".interruptsEnabled",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddColorPicker(i1, {
                label = LO["Interrupt Color"],
                dbPath = ADV_DB .. ".interruptColor",
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            local i2 = C:AddRow(iSec)
            C:AddSlider(i2, {
                label = LO["Interrupt Duration Reduction (%)"],
                dbPath = ADV_DB .. ".interruptDurationReduction",
                min = 0, max = 30, step = 1, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })
            C:AddSlider(i2, {
                label = LO["Interrupt Scale"],
                dbPath = ADV_DB .. ".interruptScale",
                min = 0.8, max = 2.0, step = 0.05, width = 180,
                disabled = IsDebuffsDisabled,
                callback = RefreshNameplates,
            })

            local catDefs = {
                { key = "cc",            label = LO["Cat_cc"] },
                { key = "interrupt",     label = LO["Cat_interrupt"] },
                { key = "immunity",      label = LO["Cat_immunity"] },
                { key = "spellimmunity", label = LO["Cat_spellimmunity"] },
                { key = "defensive",     label = LO["Cat_defensive"] },
                { key = "offensive",     label = LO["Cat_offensive"] },
                { key = "disarm",        label = LO["Cat_disarm"] },
                { key = "root",          label = LO["Cat_root"] },
                { key = "shield",        label = LO["Cat_shield"] },
                { key = "healreduce",    label = LO["Cat_healreduce"] },
                { key = "speed",         label = LO["Cat_speed"] },
                { key = "snare",         label = LO["Cat_snare"] },
                { key = "mydebuffs",     label = LO["Cat_mydebuffs"] },
                { key = "otherbuff",     label = LO["Cat_otherbuff"] },
            }

            local catSec = C:AddSection(parent, LO["Aura Categories"])
            for _, cd in ipairs(catDefs) do
                local cp = ADV_DB .. ".categories." .. cd.key
                C:AddHeading(catSec, cd.label)
                local r1 = C:AddRow(catSec)
                C:AddToggle(r1, {
                    label = LO["Enabled"],
                    dbPath = cp .. ".enabled",
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddToggle(r1, {
                    label = LO["Glow"],
                    dbPath = cp .. ".glow",
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddColorPicker(r1, {
                    label = LO["Color"],
                    dbPath = cp .. ".color",
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                local r2 = C:AddRow(catSec)
                C:AddDropdown(r2, {
                    label = LO["Row"],
                    dbPath = cp .. ".row",
                    values = rowDropdownValues,
                    width = 160,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddSlider(r2, {
                    label = LO["Priority"],
                    dbPath = cp .. ".priority",
                    min = 1, max = 100, step = 1, width = 140,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
                C:AddSlider(r2, {
                    label = LO["Scale"],
                    dbPath = cp .. ".scale",
                    min = 0.5, max = 2.0, step = 0.05, width = 140,
                    disabled = IsDebuffsDisabled,
                    callback = RefreshNameplates,
                })
            end
        end

        local function BuildAdvFilters(parent)
            local uSec = C:AddSection(parent, LO["Unit & Reaction Filters"])
            local u1 = C:AddRow(uSec)
            C:AddToggle(u1, { label = LO["Show on Players"], dbPath = ADV_DB .. ".showOnPlayers", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(u1, { label = LO["Show on NPCs"], dbPath = ADV_DB .. ".showOnNPCs", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            local u2 = C:AddRow(uSec)
            C:AddToggle(u2, { label = LO["Show on Hostile"], dbPath = ADV_DB .. ".showOnHostile", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(u2, { label = LO["Show on Neutral"], dbPath = ADV_DB .. ".showOnNeutral", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(u2, { label = LO["Show on Friendly"], dbPath = ADV_DB .. ".showOnFriendly", disabled = IsDebuffsDisabled, callback = RefreshNameplates })

            local cSec = C:AddSection(parent, LO["Condition Filters"])
            local c1 = C:AddRow(cSec)
            C:AddToggle(c1, { label = LO["Combat Only"], dbPath = ADV_DB .. ".combatOnly", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(c1, { label = LO["Target Only"], dbPath = ADV_DB .. ".targetOnly", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            local c2 = C:AddRow(cSec)
            C:AddToggle(c2, { label = LO["Blacklist Totems"], dbPath = ADV_DB .. ".blacklistTotems", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(c2, { label = LO["Hide Buffs Without Duration"], dbPath = ADV_DB .. ".hideNoDurationBuffs", disabled = IsDebuffsDisabled, callback = RefreshNameplates })
            C:AddToggle(cSec, { label = LO["Auto-Learn My Debuffs"], dbPath = ADV_DB .. ".learnMyDebuffs", disabled = IsDebuffsDisabled, callback = RefreshNameplates })

            -- Per-spell overrides
            local ovSec = C:AddSection(parent, LO["Per-Spell Overrides"])
            C:AddDescription(ovSec, LO["PerSpellOverridesDesc"])
            local overrides = C:GetDBValue(ADV_DB .. ".spellOverrides")
            local function RebuildOverridesKeepingScroll()
                RefreshNameplates()
                if not Panel or not Panel.SelectTab then return end
                local savedScroll = Panel.scrollWidget and Panel.scrollWidget.scrollbar
                    and Panel.scrollWidget.scrollbar:GetValue() or 0
                Panel:SelectTab("nameplates")
                if savedScroll > 0 and Panel.scrollWidget and Panel.scrollWidget.scrollbar then
                    Panel.scrollWidget.scrollbar:SetValue(savedScroll)
                    Panel.scrollWidget:SetScroll(savedScroll)
                end
            end

            local spellValues, spellOrder = {}, {}
            if not (Panel and Panel.indexing) then
                spellValues, spellOrder = CollectSpellbookOverrideChoices(overrides)
                if pendingOverrideSelection and pendingOverrideSelection ~= CUSTOM_OVERRIDE_KEY
                    and spellValues[pendingOverrideSelection] == nil then
                    pendingOverrideSelection = nil
                end
            end

            local addRow = C:AddRow(ovSec)
            local overrideSpellBox
            local function CommitSpellOverride(rawText)
                local id
                local isCustom = (rawText ~= nil or pendingOverrideSelection == CUSTOM_OVERRIDE_KEY)
                if isCustom then
                    local text = rawText
                    if (not text or text == "") and overrideSpellBox and overrideSpellBox.GetText then
                        text = overrideSpellBox:GetText()
                    end
                    if not text or text == "" then
                        text = pendingOverrideSpellId
                    end
                    local digits = type(text) == "string" and text:match("%d+") or tostring(text or "")
                    id = tonumber(digits)
                elseif pendingOverrideSelection then
                    id = tonumber(pendingOverrideSelection)
                end
                if not id or id <= 0 then return end
                local key = tostring(id)
                local tbl = C:GetDBValue(ADV_DB .. ".spellOverrides")
                if type(tbl) ~= "table" then
                    tbl = {}
                    C:SetDBValue(ADV_DB .. ".spellOverrides", tbl)
                end
                -- Normalize any legacy numeric key into string key so dbPath lookups match
                if tbl[id] ~= nil and tbl[key] == nil then
                    tbl[key] = tbl[id]
                    tbl[id] = nil
                end
                if not tbl[key] then
                    tbl[key] = { mode = isCustom and "show" or "show_mine", scale = 1.0, glow = "inherit", row = "inherit", priority = 0 }
                end
                pendingOverrideSpellId = ""
                pendingOverrideSelection = nil
                RebuildOverridesKeepingScroll()
            end

            C:AddDropdown(addRow, {
                label = LO["Spell"],
                values = spellValues,
                order = spellOrder,
                width = 240,
                maxHeight = 320,
                getFunc = function() return pendingOverrideSelection end,
                setFunc = function(v)
                    local wasCustom = (pendingOverrideSelection == CUSTOM_OVERRIDE_KEY)
                    pendingOverrideSelection = v
                    if v ~= CUSTOM_OVERRIDE_KEY then
                        pendingOverrideSpellId = ""
                    end
                    if wasCustom ~= (v == CUSTOM_OVERRIDE_KEY) then
                        RebuildOverridesKeepingScroll()
                    end
                end,
                disabled = IsDebuffsDisabled,
            })

            if (Panel and Panel.indexing) or pendingOverrideSelection == CUSTOM_OVERRIDE_KEY then
                overrideSpellBox = C:AddEditBox(addRow, {
                    label = LO["Spell ID"],
                    width = 140,
                    getFunc = function() return pendingOverrideSpellId end,
                    setFunc = function(v) pendingOverrideSpellId = v or "" end,
                    callback = function(v) CommitSpellOverride(v) end,
                    disabled = IsDebuffsDisabled,
                })
            end

            C:AddButton(addRow, {
                label = LO["Add Override"],
                disabled = IsDebuffsDisabled,
                callback = function() CommitSpellOverride() end,
            })
            if type(overrides) == "table" then
                -- Migrate any legacy numeric keys to string keys so GetDBValue/SetDBValue stay in sync
                local toMigrate = {}
                for k, v in pairs(overrides) do
                    if type(k) == "number" then
                        toMigrate[#toMigrate + 1] = { k, v }
                    end
                end
                for i = 1, #toMigrate do
                    local nk, nv = toMigrate[i][1], toMigrate[i][2]
                    local sk = tostring(nk)
                    if overrides[sk] == nil then
                        overrides[sk] = nv
                    end
                    overrides[nk] = nil
                end

                local priorityValues = { ["0"] = LO["Default"] }
                local priorityOrder = { "0" }
                for p = 1, 20 do
                    local pk = tostring(p)
                    priorityValues[pk] = pk
                    priorityOrder[#priorityOrder + 1] = pk
                end

                local function NormalizedPriorityRank(entry)
                    local p = entry and tonumber(entry.priority) or 0
                    if p >= 1 and p <= 20 then
                        return math.floor(p)
                    end
                    return 0
                end

                local sortedIds = {}
                local seen = {}
                for sid in pairs(overrides) do
                    local n = tonumber(sid)
                    if n and not seen[n] then
                        seen[n] = true
                        sortedIds[#sortedIds + 1] = n
                    end
                end
                table.sort(sortedIds, function(a, b)
                    local pa = NormalizedPriorityRank(overrides[tostring(a)])
                    local pb = NormalizedPriorityRank(overrides[tostring(b)])
                    if (pa > 0) ~= (pb > 0) then return pa > 0 end
                    if pa ~= pb then return pa < pb end
                    local na = (GetSpellInfo and GetSpellInfo(a)) or ("Spell " .. a)
                    local nb = (GetSpellInfo and GetSpellInfo(b)) or ("Spell " .. b)
                    if na ~= nb then return string.lower(na) < string.lower(nb) end
                    return a < b
                end)

                local function SwapOverrideSpell(oldKey, oldSid, newId)
                    newId = tonumber(newId)
                    if not newId or newId <= 0 then return end
                    local newKey = tostring(newId)
                    if newKey == oldKey then
                        editingCustomOverrideKey = nil
                        editingCustomOverrideText = ""
                        RebuildOverridesKeepingScroll()
                        return
                    end
                    local existing = overrides[oldKey] or overrides[oldSid]
                    if type(existing) ~= "table" then return end
                    overrides[newKey] = existing
                    overrides[newId] = nil
                    overrides[oldKey] = nil
                    overrides[oldSid] = nil
                    editingCustomOverrideKey = nil
                    editingCustomOverrideText = ""
                    RebuildOverridesKeepingScroll()
                end

                local rowWithInherit = { inherit = LO["Inherit"] }
                for k, v in pairs(rowDropdownValues) do rowWithInherit[k] = v end

                for _, sid in ipairs(sortedIds) do
                    local key = tostring(sid)
                    local ovEntry = overrides[key]
                    local sName, sIcon
                    if GetSpellInfo then
                        sName, _, sIcon = GetSpellInfo(sid)
                    end
                    sName = sName or ("Spell " .. sid)
                    sIcon = sIcon or "Interface\\Icons\\INV_Misc_QuestionMark"
                    local rank = NormalizedPriorityRank(ovEntry)
                    local headingText = string.format("|T%s:14:14:0:0:64:64:4:60:4:60|t %s (%d)", sIcon, sName, sid)
                    if rank > 0 then
                        headingText = "#" .. rank .. "  " .. headingText
                    end
                    C:AddHeading(ovSec, headingText)

                    local op = ADV_DB .. ".spellOverrides." .. key
                    local itemSpellValues, itemSpellOrder = {}, {}
                    if not (Panel and Panel.indexing) then
                        itemSpellValues, itemSpellOrder = CollectSpellbookOverrideChoices(overrides, sid)
                    end

                    local row1 = C:AddRow(ovSec)
                    C:AddDropdown(row1, {
                        label = LO["Spell"],
                        values = itemSpellValues,
                        order = itemSpellOrder,
                        width = 220,
                        maxHeight = 320,
                        getFunc = function()
                            if editingCustomOverrideKey == key then
                                return CUSTOM_OVERRIDE_KEY
                            end
                            return key
                        end,
                        setFunc = function(v)
                            if v == CUSTOM_OVERRIDE_KEY then
                                editingCustomOverrideKey = key
                                editingCustomOverrideText = key
                                RebuildOverridesKeepingScroll()
                            else
                                SwapOverrideSpell(key, sid, v)
                            end
                        end,
                        disabled = IsDebuffsDisabled,
                    })
                    if editingCustomOverrideKey == key then
                        C:AddEditBox(row1, {
                            label = LO["Spell ID"],
                            width = 110,
                            getFunc = function() return editingCustomOverrideText end,
                            setFunc = function(v) editingCustomOverrideText = v or "" end,
                            callback = function(v)
                                local digits = type(v) == "string" and v:match("%d+") or tostring(v or "")
                                SwapOverrideSpell(key, sid, digits)
                            end,
                            disabled = IsDebuffsDisabled,
                        })
                    end
                    C:AddDropdown(row1, {
                        label = LO["Priority"],
                        values = priorityValues,
                        order = priorityOrder,
                        width = 120,
                        maxHeight = 280,
                        getFunc = function()
                            return tostring(NormalizedPriorityRank(overrides[key]))
                        end,
                        setFunc = function(v)
                            if type(overrides[key]) == "table" then
                                overrides[key].priority = tonumber(v) or 0
                            end
                            RebuildOverridesKeepingScroll()
                        end,
                        disabled = IsDebuffsDisabled,
                    })
                    C:AddDropdown(row1, {
                        label = LO["Mode"],
                        dbPath = op .. ".mode",
                        values = {
                            show_mine = LO["Always Show (Mine)"],
                            show = LO["Always Show (All)"],
                            hide = LO["Always Hide"],
                        },
                        order = { "show_mine", "show", "hide" },
                        width = 190,
                        disabled = IsDebuffsDisabled,
                        callback = RefreshNameplates,
                    })

                    local row2 = C:AddRow(ovSec)
                    C:AddDropdown(row2, {
                        label = LO["Row"],
                        dbPath = op .. ".row",
                        values = rowWithInherit,
                        width = 135,
                        disabled = IsDebuffsDisabled,
                        callback = RefreshNameplates,
                    })
                    C:AddDropdown(row2, {
                        label = LO["Glow"],
                        dbPath = op .. ".glow",
                        values = { inherit = LO["Inherit"], on = LO["On"], off = LO["Off"] },
                        width = 115,
                        disabled = IsDebuffsDisabled,
                        callback = RefreshNameplates,
                    })
                    C:AddSlider(row2, {
                        label = LO["Scale"],
                        dbPath = op .. ".scale",
                        min = 0.5, max = 2.0, step = 0.05, width = 140,
                        disabled = IsDebuffsDisabled,
                        callback = RefreshNameplates,
                    })
                    C:AddButton(row2, {
                        label = LO["Remove"],
                        width = 100,
                        disabled = IsDebuffsDisabled,
                        callback = function()
                            overrides[key] = nil
                            overrides[sid] = nil
                            if editingCustomOverrideKey == key then
                                editingCustomOverrideKey = nil
                                editingCustomOverrideText = ""
                            end
                            RebuildOverridesKeepingScroll()
                        end,
                    })
                end
            end
        end

        local advBuilders = {
            general    = BuildAdvGeneral,
            rows       = BuildAdvRows,
            timers     = BuildAdvTimers,
            categories = BuildAdvCategories,
            filters    = BuildAdvFilters,
        }

        C:AddSubTabs(scroll, advSubTabs, activeAuraAdvTab, function(key)
            activeAuraAdvTab = key
            Panel:SelectTab("nameplates", nil, true)
        end, advBuilders)

        if not Panel.indexing then
            local b = advBuilders[activeAuraAdvTab] or BuildAdvGeneral
            b(scroll)
            return
        end
    end

    -- ========================================================================
    -- SIMPLE MODE (DragonUI 1-line engine + modular border & cropped options)
    -- ========================================================================

    local rowSection = C:AddSection(scroll, LO["Aura Row"])

    Track(C:AddSlider(rowSection, {
        label = LO["Max Aura Icons"],
        desc = LO["Buffs and debuffs share these slots."],
        dbPath = DB .. ".maxDebuffs",
        min = 1, max = 9, step = 1,
        width = 200,
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    Track(C:AddSlider(rowSection, {
        label = LO["Aura Icon Size"],
        dbPath = DB .. ".debuffIconSize",
        min = 10, max = 42, step = 1,
        width = 200,
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    local simpleCropRow = C:AddRow(rowSection)
    Track(C:AddToggle(simpleCropRow, {
        label = LO["TidyPlates Cropped Icons"],
        desc = LO["TidyPlatesCroppedDesc"],
        dbPath = DB .. ".debuffCroppedStyle",
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)
    Track(C:AddToggle(simpleCropRow, {
        label = LO["TidyPlates Timer Position"],
        desc = LO["TidyPlatesTimerPosDesc"],
        dbPath = DB .. ".debuffTidyPlatesTimer",
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    Track(C:AddDropdown(rowSection, {
        label = LO["Aura Border Style"],
        dbPath = DB .. ".debuffBorderStyle",
        values = {
            default = LO["Default"],
            thin = LO["Border Thin"],
            square = LO["Border Square"],
            thinsquare = LO["Border Thin Square"],
            tidyplates = LO["TidyPlates Neon"],
            nameplatecooldowns = LO["NameplateCooldowns"],
            none = LO["None"],
        },
        width = 220,
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    Track(C:AddToggle(rowSection, {
        label = LO["Modern Icon Border"],
        desc = LO["Modern Icon Border Debuff Desc"],
        dbPath = DB .. ".debuffModernIconBorder",
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    Track(C:AddSlider(rowSection, {
        label = LO["Aura Horizontal Offset"],
        dbPath = DB .. ".debuffOffsetX",
        min = -240, max = 240, step = 1,
        width = 200,
        disabled = IsDebuffsDisabled,
        callback = OnPositionSliderChanged,
    }), IsDebuffsDisabled)

    Track(C:AddSlider(rowSection, {
        label = LO["Aura Vertical Offset"],
        dbPath = DB .. ".debuffOffsetY",
        min = -240, max = 240, step = 1,
        width = 200,
        disabled = IsDebuffsDisabled,
        callback = OnPositionSliderChanged,
    }), IsDebuffsDisabled)

    Track(C:AddToggle(rowSection, {
        label = LO["Show Debuff Position Debug Box"],
        desc = LO["Displays a box showing where the debuff icon row starts and ends, even when no debuffs are active."],
        dbPath = DB .. ".showDebuffPositionDebug",
        disabled = IsDebuffsDisabled,
        callback = function()
            if addon.Nameplates and addon.Nameplates.auras then
                addon.Nameplates.module._debuffPreviewUntil = nil
                addon.Nameplates.auras.RefreshAllPreviewOverlays()
            end
        end,
    }), IsDebuffsDisabled)

    C:AddSpacer(scroll)

    local timerSection = C:AddSection(scroll, LO["Timers"])

    Track(C:AddToggle(timerSection, {
        label = LO["Show Cooldown Text"],
        desc = LO["Time left on each icon."],
        dbPath = DB .. ".showDebuffCooldown",
        disabled = IsDebuffsDisabled,
        callback = RefreshDisabledStates,
    }), IsDebuffsDisabled)

    local simpleTimerFontRow = C:AddRow(timerSection)
    Track(C:AddDropdown(simpleTimerFontRow, {
        label = LO["Font"],
        dbPath = DB .. ".debuffCooldownFont",
        values = {
            system = LO["Default"],
            primary = LO["Primary Font"],
            actionbar = LO["Actionbar Font"],
            narrow = LO["Narrow Font"],
            arial = LO["Arial Font"],
            roboto = LO["Roboto Condensed"],
            teen_bold = LO["Teen Bold (NC)"],
        },
        width = 180,
        disabled = IsCooldownTextDisabled,
        callback = RefreshNameplates,
    }), IsCooldownTextDisabled)
    Track(C:AddDropdown(simpleTimerFontRow, {
        label = LO["Timer Color"],
        dbPath = DB .. ".debuffCooldownColorMode",
        values = {
            white = LO["White"],
            redToGreen = LO["Timer Red-to-Green"],
            nc_green = LO["NameplateCooldowns Green"],
        },
        width = 180,
        disabled = IsCooldownTextDisabled,
        callback = RefreshNameplates,
    }), IsCooldownTextDisabled)

    Track(C:AddSlider(timerSection, {
        label = LO["Cooldown Font Size"],
        dbPath = DB .. ".debuffCooldownFontSize",
        min = 6, max = 16, step = 1,
        width = 200,
        disabled = IsCooldownTextDisabled,
        callback = RefreshNameplates,
    }), IsCooldownTextDisabled)

    Track(C:AddDropdown(timerSection, {
        label = LO["Cooldown Text Position"],
        dbPath = DB .. ".debuffCooldownTextAnchor",
        values = {
            center = LO["Center"],
            topleft = LO["Top Left"],
            topright = LO["Top Right"],
            bottomleft = LO["Bottom Left"],
            bottomright = LO["Bottom Right"],
        },
        width = 220,
        disabled = IsCooldownTextDisabled,
        callback = RefreshNameplates,
    }), IsCooldownTextDisabled)

    Track(C:AddToggle(timerSection, {
        label = LO["Show Cooldown Swipe"],
        desc = LO["Radial sweep over the icon as it runs out."],
        dbPath = DB .. ".debuffCooldownSwipe",
        disabled = IsDebuffsDisabled,
        callback = RefreshDisabledStates,
    }), IsDebuffsDisabled)

    Track(C:AddDropdown(timerSection, {
        label = LO["Cooldown Swipe Style"],
        dbPath = DB .. ".debuffCooldownSwipeStyle",
        values = {
            vertical = LO["Shade Fill"],
            pie = LO["Quadrant Sweep"],
            squareSwirl = LO["Square Radial Sweep"],
            squareSwirlClean = LO["Swipe Radial (No Glow)"],
        },
        order = { "squareSwirl", "squareSwirlClean", "vertical", "pie" },
        width = 220,
        disabled = IsCooldownSwipeDisabled,
        callback = RefreshNameplates,
    }), IsCooldownSwipeDisabled)

    C:AddSpacer(scroll)

    local orderSection = C:AddSection(scroll, LO["Icon Order"])

    C:AddLabel(orderSection, LO["Importance: crowd control first, then enemy defensives, then your own debuffs."])
    C:AddLabel(orderSection, LO["Time Remaining: whatever expires soonest goes first."])

    Track(C:AddDropdown(orderSection, {
        label = LO["Order Icons By"],
        dbPath = DB .. ".auraSortMode",
        values = {
            priority = LO["Importance"],
            chronological = LO["Time Remaining"],
        },
        width = 220,
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    C:AddSpacer(scroll)

    local sizeSection = C:AddSection(scroll, LO["Highlighted Auras"])

    C:AddLabel(sizeSection, LO["Highlighted auras draw larger than the rest."])

    local function IsHighlightListDisabled()
        local mode = C:GetDBValue(DB .. ".auraHighlightMode")
        return IsDebuffsDisabled() or (mode ~= "list" and mode ~= "ccAndList")
    end
    local function IsHighlightScaleDisabled()
        return IsDebuffsDisabled() or C:GetDBValue(DB .. ".auraHighlightMode") == "none"
    end

    Track(C:AddDropdown(sizeSection, {
        label = LO["What Gets Highlighted"],
        dbPath = DB .. ".auraHighlightMode",
        values = {
            cc = LO["Crowd Control"],
            list = LO["Spell List Only"],
            ccAndList = LO["Crowd Control + List"],
            none = LO["Nothing"],
        },
        width = 220,
        disabled = IsDebuffsDisabled,
        callback = RefreshDisabledStates,
    }), IsDebuffsDisabled)

    Track(C:AddSlider(sizeSection, {
        label = LO["Highlight Size"],
        desc = LO["Multiplier over the base icon size."],
        dbPath = DB .. ".auraHighlightScale",
        min = 1, max = 2, step = 0.05,
        width = 200,
        disabled = IsHighlightScaleDisabled,
        callback = RefreshNameplates,
    }), IsHighlightScaleDisabled)

    C:AddHeading(sizeSection, LO["Always Highlight These Spells"])
    C:AddSpellFilterList(sizeSection, {
        dbPath = DB .. ".auraHighlightList",
        disabled = IsHighlightListDisabled,
        callback = RefreshNameplates,
        rebuildUI = RebuildAuraUI,
        registerDynamic = RegisterDynamicWidget,
    })

    C:AddSpacer(scroll)

    local colorSection = C:AddSection(scroll, LO["Border Colors"])

    C:AddLabel(colorSection, LO["Blizzard's dispel colors, editable below."])

    C:AddToggle(colorSection, {
        label = LO["Colored Aura Borders"],
        dbPath = DB .. ".debuffHighlightCC",
        disabled = IsDebuffsDisabled,
        callback = RefreshDisabledStates,
    })

    local bcRow = C:AddRow(colorSection)
    Track(C:AddDropdown(bcRow, {
        label = LO["Border Color Mode"],
        desc = LO["BorderColorModeDesc"],
        dbPath = DB .. ".debuffBorderColorMode",
        values = {
            type = LO["Dispel Type"],
            category = LO["PvP Category"],
            custom = LO["Custom Color"],
            off = LO["Off"],
        },
        width = 200,
        disabled = IsColorDisabled,
        callback = RefreshNameplates,
    }), IsColorDisabled)
    Track(C:AddColorPicker(bcRow, {
        label = LO["Custom Border Color"],
        dbPath = DB .. ".debuffBorderCustomColor",
        disabled = IsColorDisabled,
        callback = RefreshNameplates,
    }), IsColorDisabled)

    local dispelRow = C:AddRow(colorSection, { layout = "Flow" })
    local dispelColors = {
        { key = "Magic", label = LO["Magic"] },
        { key = "Curse", label = LO["Curse"] },
        { key = "Disease", label = LO["Disease"] },
        { key = "Poison", label = LO["Poison"] },
        { key = "Enrage", label = LO["Enrage"] },
        { key = "none", label = LO["No Dispel Type"] },
        { key = "Buff", label = LO["Buffs"] },
    }
    for _, entry in ipairs(dispelColors) do
        Track(C:AddColorPicker(dispelRow, {
            label = entry.label,
            dbPath = DB .. ".auraColors." .. entry.key,
            disabled = IsColorDisabled,
            callback = RefreshNameplates,
        }), IsColorDisabled)
    end

    local function IsCCColorDisabled()
        return IsColorDisabled() or not C:GetDBValue(DB .. ".auraColorCCEnabled")
    end

    Track(C:AddToggle(colorSection, {
        label = LO["Separate Color for Crowd Control"],
        dbPath = DB .. ".auraColorCCEnabled",
        disabled = IsColorDisabled,
        callback = RefreshDisabledStates,
    }), IsColorDisabled)

    Track(C:AddColorPicker(colorSection, {
        label = LO["Crowd Control"],
        dbPath = DB .. ".auraColors.CrowdControl",
        disabled = IsCCColorDisabled,
        callback = RefreshNameplates,
    }), IsCCColorDisabled)

    C:AddSpacer(scroll)

    local debuffSection = C:AddSection(scroll, LO["Debuffs"])

    Track(C:AddToggle(debuffSection, {
        label = LO["Only Show on Target & Focus"],
        desc = LO["Hide auras on every nameplate except your target and focus."],
        dbPath = DB .. ".debuffOnlyTargetFocus",
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
    }), IsDebuffsDisabled)

    local function IsOtherCCDisabled()
        return IsDebuffsDisabled() or not C:GetDBValue(DB .. ".debuffOnlyMine")
    end

    Track(C:AddToggle(debuffSection, {
        label = LO["Only My Debuffs"],
        desc = LO["Only show debuffs you applied yourself."],
        dbPath = DB .. ".debuffOnlyMine",
        disabled = IsDebuffsDisabled,
        callback = RefreshDisabledStates,
    }), IsDebuffsDisabled)

    Track(C:AddToggle(debuffSection, {
        label = LO["Always Show Others' Crowd Control"],
        desc = LO["Enemy crowd control matters no matter who cast it."],
        dbPath = DB .. ".debuffIncludeOtherCC",
        disabled = IsOtherCCDisabled,
        callback = RefreshNameplates,
    }), IsOtherCCDisabled)

    local function IsDebuffListDisabled()
        local mode = C:GetDBValue(DB .. ".debuffFilterMode")
        return IsDebuffsDisabled() or (mode ~= "whitelist" and mode ~= "blacklist")
    end

    Track(C:AddDropdown(debuffSection, {
        label = LO["Debuff List Mode"],
        dbPath = DB .. ".debuffFilterMode",
        values = {
            all = LO["All"],
            whitelist = LO["Whitelist"],
            blacklist = LO["Blacklist"],
        },
        width = 220,
        disabled = IsDebuffsDisabled,
        callback = RebuildAuraUI,
    }), IsDebuffsDisabled)

    local debuffListMode = C:GetDBValue(DB .. ".debuffFilterMode")
    if debuffListMode ~= "all" then
        C:AddHeading(debuffSection, LO["Debuff List"])
        local rules = {
            dbPath = DB .. ".debuffFilterRules",
            editable = debuffListMode == "whitelist",
            label = LO["Show"],
            values = {
                any = LO["Always (anyone's)"],
                default = LO["Follow 'Only My Debuffs'"],
                mine = LO["Only Mine"],
            },
        }
        if rules.editable then
            C:AddLabel(debuffSection, LO["Each listed spell can decide whose casts it shows, whatever 'Only My Debuffs' says."])
        end
        C:AddSpellFilterList(debuffSection, {
            dbPath = DB .. ".debuffFilterList",
            disabled = IsDebuffListDisabled,
            callback = RefreshNameplates,
            rebuildUI = RebuildAuraUI,
            registerDynamic = RegisterDynamicWidget,
            rules = rules,
        })
    end

    C:AddSpacer(scroll)

    local buffSection = C:AddSection(scroll, LO["Enemy Buffs"])

    C:AddToggle(buffSection, {
        label = LO["Show Enemy Buffs"],
        desc = LO["Buffs share the row with debuffs, ordered by priority."],
        dbPath = DB .. ".showBuffs",
        disabled = IsDebuffsDisabled,
        callback = RebuildAuraUI,
    })

    Track(C:AddDropdown(buffSection, {
        label = LO["Which Buffs"],
        dbPath = DB .. ".buffFilterMode",
        values = {
            purgeable = LO["Purgeable & Defensive"],
            all = LO["All"],
            whitelist = LO["Whitelist"],
            blacklist = LO["Blacklist"],
        },
        width = 220,
        disabled = IsBuffsDisabled,
        callback = RebuildAuraUI,
    }), IsBuffsDisabled)

    local buffMode = C:GetDBValue(DB .. ".buffFilterMode") or "purgeable"
    if buffMode == "purgeable" then
        C:AddLabel(buffSection, LO["Shows buffs you can dispel or steal, plus the defensive cooldowns listed here."])
        C:AddHeading(buffSection, LO["Defensive Buff List"])
        C:AddSpellFilterList(buffSection, {
            dbPath = DB .. ".defensiveBuffList",
            disabled = IsBuffsDisabled,
            callback = RefreshNameplates,
            rebuildUI = RebuildAuraUI,
            registerDynamic = RegisterDynamicWidget,
        })
    elseif buffMode == "whitelist" or buffMode == "blacklist" then
        C:AddHeading(buffSection, LO["Buff List"])
        C:AddSpellFilterList(buffSection, {
            dbPath = DB .. ".buffFilterList",
            disabled = IsBuffsDisabled,
            callback = RefreshNameplates,
            rebuildUI = RebuildAuraUI,
            registerDynamic = RegisterDynamicWidget,
        })
    end

    C:AddSpacer(scroll)

    local friendlySection = C:AddSection(scroll, LO["Friendly Plates"])

    C:AddToggle(friendlySection, {
        label = LO["Show Auras on Allies"],
        desc = LO["An ally carries dozens of auras, so you pick below what earns a slot."],
        dbPath = DB .. ".showFriendlyAuras",
        callback = RebuildAuraUI,
    })

    C:AddHeading(friendlySection, LO["Debuffs on the Ally"])

    Track(C:AddToggle(friendlySection, {
        label = LO["Always Show Crowd Control"],
        desc = LO["Stuns, fears and polymorphs on an ally, listed or not."],
        dbPath = DB .. ".friendlyIncludeCC",
        disabled = IsFriendlyAurasDisabled,
        callback = RefreshNameplates,
    }), IsFriendlyAurasDisabled)

    Track(C:AddToggle(friendlySection, {
        label = LO["Show All Debuffs"],
        desc = LO["Every debuff, not just crowd control. Useful for spotting what to dispel."],
        dbPath = DB .. ".friendlyIncludeAllDebuffs",
        disabled = IsFriendlyAurasDisabled,
        callback = RefreshNameplates,
    }), IsFriendlyAurasDisabled)

    C:AddHeading(friendlySection, LO["Buffs the Ally Carries"])

    Track(C:AddToggle(friendlySection, {
        label = LO["Always Show Defensive Cooldowns"],
        desc = LO["Uses the defensive buff list from the Enemy Buffs section."],
        dbPath = DB .. ".friendlyIncludeDefensive",
        disabled = IsFriendlyAurasDisabled,
        callback = RefreshNameplates,
    }), IsFriendlyAurasDisabled)

    C:AddHeading(friendlySection, LO["Also Show These Spells"])

    C:AddLabel(friendlySection, LO["Listed spells always show, buff or debuff, on top of everything above."])
    C:AddSpellFilterList(friendlySection, {
        dbPath = DB .. ".friendlyAuraFilterList",
        disabled = IsFriendlyAurasDisabled,
        callback = RefreshNameplates,
        rebuildUI = RebuildAuraUI,
        registerDynamic = RegisterDynamicWidget,
    })

    C:AddSpacer(scroll)

    local ccSection = C:AddSection(scroll, LO["Crowd Control"])

    C:AddLabel(ccSection, LO["Stuns, fears, roots and polymorphs are detected automatically. Add anything the game does not flag."])

    C:AddSpellFilterList(ccSection, {
        dbPath = DB .. ".ccExtraList",
        disabled = IsDebuffsDisabled,
        callback = RefreshNameplates,
        rebuildUI = RebuildAuraUI,
        registerDynamic = RegisterDynamicWidget,
    })
end
local activeCooldownClass = "WARRIOR"
local cooldownSpellFilter = ""

local function BuildCooldownsSubTab(scroll)
    C:AddSpacer(scroll)

    local CD_DB = DB .. ".cooldowns"

    local function IsCooldownsDisabled()
        return not C:GetDBValue(CD_DB .. ".enabled")
    end
    local function IsTimerDisabled()
        return IsCooldownsDisabled() or C:GetDBValue(CD_DB .. ".showTimer") == false
    end
    local function IsSwipeDisabled()
        return IsCooldownsDisabled() or not C:GetDBValue(CD_DB .. ".showSwipe")
    end
    local function RefreshCooldowns()
        if addon.Nameplates and addon.Nameplates.cooldowns and addon.Nameplates.cooldowns.RefreshAllPlates then
            addon.Nameplates.cooldowns.RefreshAllPlates()
        end
        RefreshNameplates()
    end
    local function RebuildCooldownsUI()
        RefreshCooldowns()
        if Panel and Panel.SelectTab then
            Panel:SelectTab("nameplates")
        end
    end

    local borderValues = {
        nameplatecooldowns = LO["NameplateCooldowns"],
        default = LO["Default"],
        thin = LO["Border Thin"],
        square = LO["Border Square"],
        thinsquare = LO["Border Thin Square"],
        tidyplates = LO["TidyPlates Neon"],
        none = LO["None"],
    }
    local fontValues = {
        teen_bold = LO["Teen Bold (NC)"],
        primary = LO["Primary Font"],
        actionbar = LO["Actionbar Font"],
        narrow = LO["Narrow Font"],
        arial = LO["Arial Font"],
        roboto = LO["Roboto Condensed"],
    }
    local colorModeValues = {
        nc_green = LO["NameplateCooldowns Green"],
        white = LO["White"],
        redToGreen = LO["Timer Red-to-Green"],
    }

    -- General
    local genSec = C:AddSection(scroll, LO["Bottom Cooldowns Row"])
    local genRow1 = C:AddRow(genSec)
    C:AddToggle(genRow1, {
        label = LO["Enable Bottom Cooldowns"],
        desc = LO["EnableBottomCooldownsDesc"],
        dbPath = CD_DB .. ".enabled",
        callback = RebuildCooldownsUI,
    })
    C:AddToggle(genRow1, {
        label = LO["Cooldowns Test Mode"],
        desc = LO["CooldownsTestModeDesc"],
        getFunc = function()
            return addon.Nameplates and addon.Nameplates.cooldowns
                and addon.Nameplates.cooldowns.IsTestMode() or false
        end,
        setFunc = function(val)
            if addon.Nameplates and addon.Nameplates.cooldowns then
                addon.Nameplates.cooldowns.SetTestMode(val)
            end
        end,
        disabled = IsCooldownsDisabled,
    })

    C:AddToggle(genSec, {
        label = LO["Follow Target/Focus Dimming"],
        desc = LO["CooldownsFollowAlphaDesc"],
        dbPath = CD_DB .. ".followPlateAlpha",
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })

    C:AddToggle(genSec, {
        label = LO["Anchor Below Castbar"],
        desc = LO["CooldownsAnchorBelowCastbarDesc"],
        dbPath = CD_DB .. ".anchorBelowCastbar",
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })

    -- Style
    local styleSec = C:AddSection(scroll, LO["Icon Appearance"])
    local sRow1 = C:AddRow(styleSec)
    C:AddDropdown(sRow1, {
        label = LO["Aura Border Style"],
        dbPath = CD_DB .. ".borderStyle",
        values = borderValues,
        width = 200,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddToggle(sRow1, {
        label = LO["TidyPlates Cropped Icons"],
        desc = LO["TidyPlatesCroppedDesc"],
        dbPath = CD_DB .. ".cropped",
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })

    local sRow2 = C:AddRow(styleSec)
    C:AddToggle(sRow2, {
        label = LO["Highlight Interrupts"],
        desc = LO["HighlightInterruptsDesc"],
        dbPath = CD_DB .. ".highlightInterrupts",
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddToggle(sRow2, {
        label = LO["Highlight PvP Trinkets"],
        desc = LO["HighlightTrinketsDesc"],
        dbPath = CD_DB .. ".highlightTrinkets",
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })

    local tRow1 = C:AddRow(styleSec)
    C:AddToggle(tRow1, {
        label = LO["Show Cooldown Text"],
        dbPath = CD_DB .. ".showTimer",
        disabled = IsCooldownsDisabled,
        callback = RebuildCooldownsUI,
    })
    C:AddDropdown(tRow1, {
        label = LO["Font"],
        dbPath = CD_DB .. ".timerFont",
        values = fontValues,
        width = 180,
        disabled = IsTimerDisabled,
        callback = RefreshCooldowns,
    })
    local tRow2 = C:AddRow(styleSec)
    C:AddDropdown(tRow2, {
        label = LO["Timer Color"],
        dbPath = CD_DB .. ".timerColorMode",
        values = colorModeValues,
        width = 200,
        disabled = IsTimerDisabled,
        callback = RefreshCooldowns,
    })
    C:AddSlider(tRow2, {
        label = LO["Font Size"],
        dbPath = CD_DB .. ".timerFontSize",
        min = 6, max = 22, step = 1, width = 160,
        disabled = IsTimerDisabled,
        callback = RefreshCooldowns,
    })

    local swRow = C:AddRow(styleSec)
    C:AddToggle(swRow, {
        label = LO["Show Cooldown Swipe"],
        dbPath = CD_DB .. ".showSwipe",
        disabled = IsCooldownsDisabled,
        callback = RebuildCooldownsUI,
    })
    C:AddSlider(swRow, {
        label = LO["Swipe Opacity"],
        dbPath = CD_DB .. ".swipeAlpha",
        min = 0.1, max = 1.0, step = 0.05, width = 160,
        disabled = IsSwipeDisabled,
        callback = RefreshCooldowns,
    })

    -- Layout
    local laySec = C:AddSection(scroll, LO["Layout"])
    local lRow1 = C:AddRow(laySec)
    C:AddSlider(lRow1, {
        label = LO["Icon Size"],
        dbPath = CD_DB .. ".iconSize",
        min = 12, max = 48, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddSlider(lRow1, {
        label = LO["Scale"],
        dbPath = CD_DB .. ".iconScale",
        min = 0.5, max = 2.0, step = 0.05, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    local lRow2 = C:AddRow(laySec)
    C:AddSlider(lRow2, {
        label = LO["Icons Per Row"],
        dbPath = CD_DB .. ".iconsPerRow",
        min = 1, max = 12, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddDropdown(lRow2, {
        label = LO["Grow Direction"],
        dbPath = CD_DB .. ".grow",
        values = {
            LEFT = LO["Left"],
            CENTER = LO["Center"],
            RIGHT = LO["Right"],
        },
        width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    local lRow3 = C:AddRow(laySec)
    C:AddSlider(lRow3, {
        label = LO["Horizontal Spacing"],
        dbPath = CD_DB .. ".spacingX",
        min = 0, max = 16, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddSlider(lRow3, {
        label = LO["Vertical Spacing"],
        dbPath = CD_DB .. ".spacingY",
        min = 0, max = 16, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    local lRow4 = C:AddRow(laySec)
    C:AddSlider(lRow4, {
        label = LO["Offset X"],
        dbPath = CD_DB .. ".offsetX",
        min = -150, max = 150, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })
    C:AddSlider(lRow4, {
        label = LO["Offset Y"],
        dbPath = CD_DB .. ".offsetY",
        min = -150, max = 150, step = 1, width = 160,
        disabled = IsCooldownsDisabled,
        callback = RefreshCooldowns,
    })

    -- Tracked Spells (Per Class)
    local spSec = C:AddSection(scroll, LO["Tracked Spells"])
    local CD = addon.Nameplates and addon.Nameplates.cooldowns
    if CD and CD.CLASS_ORDER and CD.CD_GROUPS then
        local classValues = {}
        for _, cls in ipairs(CD.CLASS_ORDER) do
            if cls == "MISC" then
                classValues[cls] = LO["Misc / Trinkets"]
            else
                local locName = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]
                classValues[cls] = locName or cls
            end
        end
        local clsRow = C:AddRow(spSec)
        C:AddDropdown(clsRow, {
            label = LO["Class"],
            getFunc = function() return activeCooldownClass end,
            setFunc = function(val) activeCooldownClass = val or "WARRIOR" end,
            values = classValues,
            width = 180,
            disabled = IsCooldownsDisabled,
            callback = RebuildCooldownsUI,
        })
        C:AddButton(clsRow, {
            label = LO["Enable All"],
            disabled = IsCooldownsDisabled,
            callback = function()
                local disabled = C:GetDBValue(CD_DB .. ".disabledSpells")
                if type(disabled) == "table" then
                    local grp = CD.CD_GROUPS[activeCooldownClass]
                    if grp then
                        for sid in pairs(grp) do
                            disabled[sid] = nil
                            disabled[tostring(sid)] = nil
                        end
                    end
                end
                RebuildCooldownsUI()
            end,
        })
        C:AddButton(clsRow, {
            label = LO["Disable All"],
            disabled = IsCooldownsDisabled,
            callback = function()
                local disabled = C:GetDBValue(CD_DB .. ".disabledSpells")
                if type(disabled) ~= "table" then
                    disabled = {}
                    C:SetDBValue(CD_DB .. ".disabledSpells", disabled)
                end
                local grp = CD.CD_GROUPS[activeCooldownClass]
                if grp then
                    for sid in pairs(grp) do
                        disabled[sid] = true
                    end
                end
                RebuildCooldownsUI()
            end,
        })

        local filterRow = C:AddRow(spSec)
        C:AddEditBox(filterRow, {
            label = LO["Filter Spells"],
            width = 220,
            disabled = IsCooldownsDisabled,
            getFunc = function() return cooldownSpellFilter end,
            setFunc = function(val) cooldownSpellFilter = val or "" end,
            callback = RebuildCooldownsUI,
        })
        C:AddButton(filterRow, {
            label = LO["Clear"],
            width = 90,
            disabled = IsCooldownsDisabled,
            callback = function()
                if cooldownSpellFilter ~= "" then
                    cooldownSpellFilter = ""
                    RebuildCooldownsUI()
                end
            end,
        })

        if not (Panel and Panel.indexing) then
            local grp = CD.CD_GROUPS[activeCooldownClass]
            if grp then
                local faction = UnitFactionGroup and UnitFactionGroup("player")
                local trinketIcon = (faction == "Alliance")
                    and "Interface\\Icons\\INV_Jewelry_TrinketPVP_01"
                    or "Interface\\Icons\\INV_Jewelry_TrinketPVP_02"
                local needle = string.lower((cooldownSpellFilter or ""):match("^%s*(.-)%s*$") or "")
                local list = {}
                for sid, dur in pairs(grp) do
                    local sName, sIcon
                    if GetSpellInfo then
                        sName, _, sIcon = GetSpellInfo(sid)
                    end
                    local displayName = sName or ("Spell " .. sid)
                    if needle == ""
                        or string.find(string.lower(displayName), needle, 1, true)
                        or string.find(tostring(sid), needle, 1, true) then
                        if sid == 42292 then
                            sIcon = trinketIcon
                        end
                        list[#list + 1] = {
                            id = sid,
                            name = displayName,
                            icon = sIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
                            dur = dur,
                        }
                    end
                end
                table.sort(list, function(a, b)
                    if a.name ~= b.name then return a.name < b.name end
                    return a.id < b.id
                end)
                if #list == 0 then
                    C:AddDescription(spSec, LO["No spells match your filter."])
                end
                for _, entry in ipairs(list) do
                    local sid = entry.id
                    local dur = entry.dur
                    local iconTex = entry.icon
                    local label = string.format("%s (%ds)", entry.name, dur)
                    local cb
                    local function IsSpellTracked()
                        local disabled = C:GetDBValue(CD_DB .. ".disabledSpells")
                        if type(disabled) ~= "table" then return true end
                        return not (disabled[sid] == true or disabled[tostring(sid)] == true)
                    end
                    cb = C:AddToggle(spSec, {
                        label = label,
                        relWidth = 0.5,
                        disabled = IsCooldownsDisabled,
                        getFunc = IsSpellTracked,
                        setFunc = function(val)
                            local disabled = C:GetDBValue(CD_DB .. ".disabledSpells")
                            if type(disabled) ~= "table" then
                                disabled = {}
                                C:SetDBValue(CD_DB .. ".disabledSpells", disabled)
                            end
                            if val then
                                disabled[sid] = nil
                                disabled[tostring(sid)] = nil
                            else
                                disabled[sid] = true
                            end
                            if cb and cb.image then
                                cb.image:SetAlpha(val and 1.0 or 0.35)
                            end
                        end,
                        callback = RefreshCooldowns,
                    })
                    if cb then
                        if cb.SetImage then
                            cb:SetImage(iconTex, 0.08, 0.92, 0.08, 0.92)
                        end
                        if cb.image then
                            cb.image:SetSize(20, 20)
                            cb.image:SetAlpha(IsSpellTracked() and 1.0 or 0.35)
                        end
                        cb:SetCallback("OnEnter", function(w)
                            GameTooltip:SetOwner(w.frame, "ANCHOR_CURSOR")
                            if GameTooltip.SetSpellByID then
                                GameTooltip:SetSpellByID(sid)
                            else
                                GameTooltip:SetHyperlink("spell:" .. sid)
                            end
                            GameTooltip:AddLine(string.format("%s: %ds  (ID: %d)", LO["Cooldowns"] or "Cooldown", dur, sid), 0.7, 1, 0)
                            GameTooltip:Show()
                        end)
                        cb:SetCallback("OnLeave", function()
                            GameTooltip:Hide()
                        end)
                    end
                end
            end
        end
    end
end

-- ============================================================================
-- SUB-TAB DISPATCH
-- ============================================================================

local subTabBuilders = {
    general   = BuildGeneralSubTab,
    layout    = BuildLayoutSubTab,
    health    = BuildHealthSubTab,
    target    = BuildTargetSubTab,
    bars      = BuildBarsSubTab,
    icons     = BuildIconsSubTab,
    quest     = BuildQuestSubTab,
    debuffs   = BuildDebuffsSubTab,
    cooldowns = BuildCooldownsSubTab,
}

-- ============================================================================
-- MAIN TAB BUILDER
-- ============================================================================

local function BuildNameplatesTab(scroll)
    EnsureOptionsPanelHideHook()
    C:AddSubTabs(scroll, subTabs, activeSubTab, function(key)
        activeSubTab = key
        Panel:SelectTab("nameplates", nil, true)
    end, subTabBuilders)

    if not Panel.indexing then
        local builder = subTabBuilders[activeSubTab]
        if builder then builder(scroll) end
    end
end

Panel:RegisterTab("nameplates", LO["Nameplates"], BuildNameplatesTab, 6.5)
