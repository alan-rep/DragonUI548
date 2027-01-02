-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
if not addon then return end

local _G = _G
local ipairs = ipairs
local pairs = pairs
local select = select
local type = type
local tonumber = tonumber
local floor = math.floor
local ceil = math.ceil
local max = math.max
local format = string.format
local CreateFrame = CreateFrame
local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local UnitAura = UnitAura
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitExists = UnitExists
local UnitGUID = UnitGUID
local IsAddOnLoaded = IsAddOnLoaded
local SetPortraitToTexture = SetPortraitToTexture

-- ============================================================================
-- DragonUI - Portrait CC & Cooldown Icons
-- Displays prioritized crowd control, immunity, interrupt, and major cooldown
-- icons inside unit frame portraits (Player, Target, Focus, Party).
-- ============================================================================

local PortraitCCModule = {
    initialized = false,
    applied = false,
}
addon.PortraitCCModule = PortraitCCModule

local function L(key)
    local t = addon.L
    return (t and rawget(t, key)) or key
end

if addon.RegisterModule then
    addon:RegisterModule("portrait_cc", PortraitCCModule,
        L("Portrait CC"),
        L("Show crowd control and major cooldown icons on unit frame portraits."),
        { lifecyclePrefix = "PortraitCC" })
end

-- Priority order (higher number wins when multiple tracked auras are active)
local CATEGORY_PRIORITY = {
    immunity      = 100,
    cc            = 95,
    interrupt     = 90,
    spellimmunity = 85,
    defensive     = 80,
    disarm        = 75,
    offensive     = 70,
    root          = 65,
    snare         = 50,
}

local FALLBACK_COLORS = {
    immunity      = { r = 1.00, g = 0.85, b = 0.10 },
    cc            = { r = 1.00, g = 0.15, b = 0.15 },
    interrupt     = { r = 0.85, g = 0.10, b = 0.85 },
    spellimmunity = { r = 0.30, g = 0.75, b = 1.00 },
    defensive     = { r = 0.25, g = 0.85, b = 0.45 },
    disarm        = { r = 0.90, g = 0.45, b = 0.20 },
    offensive     = { r = 1.00, g = 0.45, b = 0.10 },
    root          = { r = 0.65, g = 0.40, b = 0.15 },
    snare         = { r = 0.45, g = 0.65, b = 0.95 },
}

local FONT_PRESETS = {
    primary   = function() return (addon.Fonts and addon.Fonts.PRIMARY) or STANDARD_TEXT_FONT end,
    actionbar = function() return (addon.Fonts and addon.Fonts.ACTIONBAR) or STANDARD_TEXT_FONT end,
    narrow    = function() return (addon.Fonts and addon.Fonts.NARROW) or STANDARD_TEXT_FONT end,
    arial     = function() return (addon.Fonts and addon.Fonts.ARIALN) or "Fonts\\ARIALN.TTF" end,
    roboto    = function() return "Interface\\AddOns\\DragonUI\\Fonts\\RobotoCondensed-Bold.ttf" end,
    teen_bold = function() return "Interface\\AddOns\\DragonUI\\Fonts\\teen_bold.ttf" end,
    system    = function() return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF" end,
}

local TEST_PREVIEW_SPELLS = {
    player = { id = 853,   category = "cc",        duration = 6 },  -- Hammer of Justice
    target = { id = 118,   category = "cc",        duration = 8 },  -- Polymorph
    focus  = { id = 642,   category = "immunity",  duration = 8 },  -- Divine Shield
    party1 = { id = 33786, category = "cc",        duration = 6 },  -- Cyclone
    party2 = { id = 2094,  category = "cc",        duration = 8 },  -- Blind
    party3 = { id = 33206, category = "defensive", duration = 8 },  -- Pain Suppression
    party4 = { id = 122,   category = "root",      duration = 8 },  -- Frost Nova
}

local UNIT_SLOTS = {
    { unit = "player", cfgKey = "showPlayer", ufKey = "player", frameName = "PlayerFrame",       portraitName = "PlayerPortrait",       scaleFactor = 1.00 },
    { unit = "target", cfgKey = "showTarget", ufKey = "target", frameName = "TargetFrame",       portraitName = "TargetFramePortrait",  scaleFactor = 1.00 },
    { unit = "focus",  cfgKey = "showFocus",  ufKey = "focus",  frameName = "FocusFrame",        portraitName = "FocusFramePortrait",   scaleFactor = 1.00 },
    { unit = "party1", cfgKey = "showParty",  ufKey = "party",  frameName = "PartyMemberFrame1", portraitName = "PartyMemberFrame1Portrait", scaleFactor = 0.72 },
    { unit = "party2", cfgKey = "showParty",  ufKey = "party",  frameName = "PartyMemberFrame2", portraitName = "PartyMemberFrame2Portrait", scaleFactor = 0.72 },
    { unit = "party3", cfgKey = "showParty",  ufKey = "party",  frameName = "PartyMemberFrame3", portraitName = "PartyMemberFrame3Portrait", scaleFactor = 0.72 },
    { unit = "party4", cfgKey = "showParty",  ufKey = "party",  frameName = "PartyMemberFrame4", portraitName = "PartyMemberFrame4Portrait", scaleFactor = 0.72 },
}

local UNIT_TO_SLOT = {}
for _, slot in ipairs(UNIT_SLOTS) do
    UNIT_TO_SLOT[slot.unit] = slot
end

local overlays = {}          -- [unit] = overlay frame
local activeInterrupts = {}  -- [destGUID] = { icon, duration, expirationTime, spellId }
local testMode = false
local testModeStart = 0
local eventFrame
local updateFrame
local updateElapsed = 0

local function GetConfig()
    local mods = addon.db and addon.db.profile and addon.db.profile.modules
    return mods and mods.portrait_cc
end

local function IsExternalConflictLoaded()
    if not IsAddOnLoaded then return false end
    return (IsAddOnLoaded("BigDebuffs") or IsAddOnLoaded("LoseControl")) and true or false
end

local function IsEnabled()
    if IsExternalConflictLoaded() then return false end
    local cfg = GetConfig()
    return cfg and cfg.enabled ~= false
end

local function IsPortraitHidden(ufKey)
    local uf = addon.db and addon.db.profile and addon.db.profile.unitframe
    return uf and uf[ufKey] and uf[ufKey].portrait_off == true
end

local function GetAuraCategories()
    return addon.Nameplates and addon.Nameplates.aura_categories
end

local function ResolveFontPath(fontKey)
    local fn = FONT_PRESETS[fontKey or "teen_bold"] or FONT_PRESETS.system
    return fn()
end

local function GetCategoryColor(cat)
    local ac = GetAuraCategories()
    local c = (ac and ac.DEFAULT_COLORS and ac.DEFAULT_COLORS[cat]) or FALLBACK_COLORS[cat]
    if c then
        return c.r or 1, c.g or 1, c.b or 1
    end
    return 1, 1, 1
end

local function GetTimerColor(remaining, duration, category, colorMode)
    if colorMode == "category" then
        return GetCategoryColor(category)
    elseif colorMode == "nc_green" then
        if remaining <= 3 then
            return 1.0, 0.2, 0.2
        elseif remaining <= 5 then
            return 1.0, 0.85, 0.1
        end
        return 0.2, 1.0, 0.2
    elseif colorMode == "yellow" then
        if remaining <= 3 then
            return 1.0, 0.2, 0.2
        end
        return 1.0, 0.85, 0.1
    elseif colorMode == "redToGreen" then
        if remaining <= 3 then
            return 1.0, 0.15, 0.15
        elseif remaining <= 5 then
            return 1.0, 0.65, 0.1
        elseif duration and duration > 0 then
            local ratio = remaining / duration
            if ratio > 0.5 then
                return 0.2, 1.0, 0.2
            else
                return 1.0, 0.85, 0.1
            end
        end
        return 1.0, 1.0, 1.0
    end
    -- "white"
    if remaining <= 3 then
        return 1.0, 0.2, 0.2
    end
    return 1.0, 1.0, 1.0
end

local function FormatTimer(remaining, decimalThreshold)
    if remaining <= 0 then
        return ""
    end
    if decimalThreshold and decimalThreshold > 0 and remaining < decimalThreshold then
        return format("%.1f", remaining)
    end
    if remaining < 60 then
        return tostring(ceil(remaining))
    end
    if remaining < 3600 then
        return format("%dm", ceil(remaining / 60))
    end
    return format("%dh", ceil(remaining / 3600))
end

local function EnsureOverlay(slot)
    local existing = overlays[slot.unit]
    if existing then return existing end

    local parentFrame = _G[slot.frameName]
    local portrait = _G[slot.portraitName]
    if not (parentFrame and portrait) then return nil end

    -- Layer 1: Circular spell icon seated above the portrait and beneath the metal ring.
    -- Expand slightly past the portrait opening so the metal ring covers the icon's outer bevel.
    local pad = (slot.scaleFactor and slot.scaleFactor < 1) and 1.5 or 2.5
    local ov = CreateFrame("Frame", "DragonUI_PortraitCC_" .. slot.unit, parentFrame)
    ov:EnableMouse(false)
    ov:SetPoint("TOPLEFT", portrait, "TOPLEFT", -pad, pad)
    ov:SetPoint("BOTTOMRIGHT", portrait, "BOTTOMRIGHT", pad, -pad)
    ov:SetFrameLevel(max(1, (parentFrame:GetFrameLevel() or 1) + 1))

    local icon = ov:CreateTexture(nil, "OVERLAY")
    icon:SetAllPoints(ov)
    ov.icon = icon

    -- Cooldown swipe (5.4.8 uses a square swipe unless SetSwipeTexture is available).
    local cd = CreateFrame("Cooldown", nil, ov, "CooldownFrameTemplate")
    cd:EnableMouse(false)
    local swipeInset = (slot.scaleFactor and slot.scaleFactor < 1) and 4 or 6
    cd:SetPoint("TOPLEFT", ov, "TOPLEFT", swipeInset, -swipeInset)
    cd:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", -swipeInset, swipeInset)
    cd:SetReverse(true)
    if cd.SetSwipeTexture then
        cd:SetSwipeTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        cd:ClearAllPoints()
        cd:SetAllPoints(ov)
    end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetAlpha then cd:SetAlpha(0.55) end
    cd.noCooldownCount = true -- prevent external cooldown-text addons from double-drawing
    ov.cooldown = cd

    -- Layer 2: Crisp timer text above the portrait ring & swipe.
    local textHolder = CreateFrame("Frame", nil, ov)
    textHolder:EnableMouse(false)
    textHolder:SetAllPoints(ov)
    textHolder:SetFrameLevel((parentFrame:GetFrameLevel() or 1) + 12)
    ov.textHolder = textHolder

    local timerText = textHolder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    timerText:SetPoint("CENTER", textHolder, "CENTER", 0, 0)
    timerText:SetJustifyH("CENTER")
    timerText:SetJustifyV("MIDDLE")
    timerText:SetShadowOffset(1, -1)
    timerText:SetShadowColor(0, 0, 0, 0.9)
    ov.timerText = timerText

    ov.slot = slot
    ov:Hide()
    overlays[slot.unit] = ov
    return ov
end

local function ApplyOverlayFont(ov, cfg)
    if not (ov and ov.timerText and cfg) then return end
    local fontKey = cfg.timerFont or "teen_bold"
    local baseSize = tonumber(cfg.timerFontSize) or 28
    local size = max(8, floor(baseSize * (ov.slot.scaleFactor or 1) + 0.5))
    if ov._fontKey == fontKey and ov._fontSize == size then return end
    local path = ResolveFontPath(fontKey)
    if not ov.timerText:SetFont(path, size, "OUTLINE") then
        ov.timerText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
    end
    ov._fontKey = fontKey
    ov._fontSize = size
end

local function HideOverlay(ov)
    if not ov then return end
    ov._active = nil
    ov._expirationTime = nil
    ov._duration = nil
    ov._category = nil
    ov._lastIcon = nil
    ov._lastStart = nil
    ov._lastDur = nil
    if ov.cooldown then
        ov.cooldown:Hide()
    end
    if ov.timerText then
        ov.timerText:SetText("")
        ov.timerText:Hide()
    end
    ov:Hide()
end

local function ScanUnitBestAura(unit, cfg)
    local ac = GetAuraCategories()
    local spellMap = ac and ac.SPELLS
    if not spellMap then return nil end

    local cats = cfg.categories or {}
    local bestPrio = -1
    local bestExp = 0
    local best = nil

    local function consider(icon, duration, expirationTime, spellId)
        if not (spellId and icon) then return end
        local cat = spellMap[spellId]
        if not cat or not cats[cat] then return end
        local prio = CATEGORY_PRIORITY[cat]
        if not prio then return end
        if prio > bestPrio or (prio == bestPrio and (expirationTime or 0) > bestExp) then
            bestPrio = prio
            bestExp = expirationTime or 0
            best = {
                icon = icon,
                duration = duration or 0,
                expirationTime = expirationTime or 0,
                category = cat,
                spellId = spellId,
            }
        end
    end

    -- Scan debuffs first
    for i = 1, 40 do
        local name, _, icon, _, _, duration, expirationTime, _, _, _, spellId = UnitDebuff(unit, i)
        if not name then break end
        consider(icon, duration, expirationTime, spellId)
    end

    -- Scan buffs (immunities, defensives, offensives, spell immunities)
    for i = 1, 40 do
        local name, _, icon, _, _, duration, expirationTime, _, _, _, spellId = UnitBuff(unit, i)
        if not name then break end
        consider(icon, duration, expirationTime, spellId)
    end

    -- Check tracked combat-log interrupt lockouts
    if cats.interrupt then
        local guid = UnitGUID(unit)
        local intr = guid and activeInterrupts[guid]
        if intr then
            local now = GetTime()
            if intr.expirationTime > now then
                local prio = CATEGORY_PRIORITY.interrupt
                if prio > bestPrio or (prio == bestPrio and intr.expirationTime > bestExp) then
                    bestPrio = prio
                    bestExp = intr.expirationTime
                    best = {
                        icon = intr.icon,
                        duration = intr.duration,
                        expirationTime = intr.expirationTime,
                        category = "interrupt",
                        spellId = intr.spellId,
                    }
                end
            else
                activeInterrupts[guid] = nil
            end
        end
    end

    return best
end

local function UpdateOverlayTimerText(ov, cfg, now)
    if not (ov and ov._active) then return end
    if cfg.showTimer == false then
        ov.timerText:Hide()
        return
    end

    local exp = ov._expirationTime or 0
    local dur = ov._duration or 0
    if exp <= 0 or dur <= 0 then
        ov.timerText:SetText("")
        ov.timerText:Hide()
        return
    end

    local remaining = exp - now
    if remaining <= 0 then
        if testMode then
            -- Loop test preview cleanly
            testModeStart = now
            ov._expirationTime = now + dur
            if ov.cooldown and cfg.showSwipe == true then
                ov.cooldown:SetCooldown(now, dur)
                ov.cooldown:Show()
            end
            remaining = dur
        else
            HideOverlay(ov)
            return
        end
    end

    local txt = FormatTimer(remaining, tonumber(cfg.timerDecimalThreshold) or 0)
    local r, g, b = GetTimerColor(remaining, dur, ov._category, cfg.timerColorMode or "white")
    ov.timerText:SetText(txt)
    ov.timerText:SetTextColor(r, g, b, 1)
    ov.timerText:Show()
end

local function UpdateUnit(unit)
    local slot = UNIT_TO_SLOT[unit]
    if not slot then return end

    local cfg = GetConfig()
    local ov = overlays[unit]

    if not (PortraitCCModule.applied and IsEnabled() and cfg and cfg[slot.cfgKey] ~= false)
        or IsPortraitHidden(slot.ufKey) then
        HideOverlay(ov)
        return
    end

    local parentFrame = _G[slot.frameName]
    if not (parentFrame and parentFrame:IsShown()) then
        HideOverlay(ov)
        return
    end

    local aura
    if testMode then
        local sample = TEST_PREVIEW_SPELLS[unit]
        if sample then
            local _, _, icon = GetSpellInfo(sample.id)
            local now = GetTime()
            if testModeStart <= 0 or (now - testModeStart) >= sample.duration then
                testModeStart = now
            end
            aura = {
                icon = icon or "Interface\\Icons\\Spell_Holy_SealOfMight",
                duration = sample.duration,
                expirationTime = testModeStart + sample.duration,
                category = sample.category,
                spellId = sample.id,
            }
        end
    else
        if not UnitExists(unit) then
            HideOverlay(ov)
            return
        end
        aura = ScanUnitBestAura(unit, cfg)
    end

    if not aura then
        HideOverlay(ov)
        return
    end

    ov = EnsureOverlay(slot)
    if not ov then return end

    -- Keep frame levels synced in case unit frames rebuilt
    local baseLevel = parentFrame:GetFrameLevel() or 1
    ov:SetFrameLevel(max(1, baseLevel + 1))
    ov.textHolder:SetFrameLevel(baseLevel + 12)

    ApplyOverlayFont(ov, cfg)

    if ov._lastIcon ~= aura.icon then
        SetPortraitToTexture(ov.icon, aura.icon)
        ov._lastIcon = aura.icon
    end

    ov._active = true
    ov._duration = aura.duration
    ov._expirationTime = aura.expirationTime
    ov._category = aura.category

    local start = (aura.expirationTime > 0 and aura.duration > 0) and (aura.expirationTime - aura.duration) or 0
    if cfg.showSwipe == true and start > 0 and aura.duration > 0 then
        if ov._lastStart ~= start or ov._lastDur ~= aura.duration or not ov.cooldown:IsShown() then
            ov.cooldown:SetCooldown(start, aura.duration)
            ov.cooldown:Show()
            ov._lastStart = start
            ov._lastDur = aura.duration
        end
    else
        ov.cooldown:Hide()
        ov._lastStart = nil
        ov._lastDur = nil
    end

    ov:Show()
    UpdateOverlayTimerText(ov, cfg, GetTime())
end

local function UpdateAllUnits()
    for _, slot in ipairs(UNIT_SLOTS) do
        UpdateUnit(slot.unit)
    end
end

local function OnCombatLogEvent(_, _, ...)
    if not (PortraitCCModule.applied and IsEnabled()) then return end
    local cfg = GetConfig()
    if not (cfg and cfg.categories and cfg.categories.interrupt) then return end

    local subEvent = select(2, ...)
    if subEvent ~= "SPELL_INTERRUPT" then return end

    local destGUID = select(8, ...)
    local spellId = select(12, ...)
    if not (destGUID and spellId) then return end

    local ac = GetAuraCategories()
    local dur = ac and ac.INTERRUPT_DURATIONS and ac.INTERRUPT_DURATIONS[spellId]
    if not dur or dur <= 0 then return end

    local _, _, icon = GetSpellInfo(spellId)
    if not icon then return end

    activeInterrupts[destGUID] = {
        icon = icon,
        duration = dur,
        expirationTime = GetTime() + dur,
        spellId = spellId,
    }

    for _, slot in ipairs(UNIT_SLOTS) do
        if UnitExists(slot.unit) and UnitGUID(slot.unit) == destGUID then
            UpdateUnit(slot.unit)
        end
    end
end

local function EnsureFrames()
    if not eventFrame then
        eventFrame = CreateFrame("Frame")
        eventFrame:SetScript("OnEvent", function(_, event, arg1, ...)
            if event == "UNIT_AURA" then
                if UNIT_TO_SLOT[arg1] then
                    UpdateUnit(arg1)
                end
            elseif event == "PLAYER_TARGET_CHANGED" then
                UpdateUnit("target")
            elseif event == "PLAYER_FOCUS_CHANGED" then
                UpdateUnit("focus")
            elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
                OnCombatLogEvent(nil, event, arg1, ...)
            elseif event == "PLAYER_REGEN_DISABLED" then
                if testMode then
                    testMode = false
                    UpdateAllUnits()
                end
            else
                UpdateAllUnits()
            end
        end)
    end

    if not updateFrame then
        updateFrame = CreateFrame("Frame")
        updateFrame:Hide()
        updateFrame:SetScript("OnUpdate", function(_, elapsed)
            updateElapsed = updateElapsed + elapsed
            if updateElapsed < 0.08 then return end
            updateElapsed = 0

            local cfg = GetConfig()
            if not (PortraitCCModule.applied and IsEnabled() and cfg) then return end

            local now = GetTime()
            for _, ov in pairs(overlays) do
                if ov._active then
                    UpdateOverlayTimerText(ov, cfg, now)
                end
            end
        end)
    end
end

function PortraitCCModule.IsTestMode()
    return testMode
end

function PortraitCCModule.SetTestMode(enabled)
    testMode = enabled and true or false
    testModeStart = testMode and GetTime() or 0
    UpdateAllUnits()
end

function addon.ApplyPortraitCCSystem()
    PortraitCCModule.initialized = true
    if not IsEnabled() then
        addon.RestorePortraitCCSystem()
        return
    end

    EnsureFrames()
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("UNIT_AURA")
    eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
    eventFrame:RegisterEvent("PLAYER_FOCUS_CHANGED")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    updateFrame:Show()
    PortraitCCModule.applied = true

    -- Clear font cache so any style edits apply immediately
    for _, ov in pairs(overlays) do
        ov._fontKey = nil
        ov._fontSize = nil
    end

    UpdateAllUnits()
end

function addon.RestorePortraitCCSystem()
    testMode = false
    PortraitCCModule.applied = false
    if eventFrame then
        eventFrame:UnregisterAllEvents()
    end
    if updateFrame then
        updateFrame:Hide()
    end
    for _, ov in pairs(overlays) do
        HideOverlay(ov)
    end
end

function addon.RefreshPortraitCCSystem()
    if IsEnabled() then
        addon.ApplyPortraitCCSystem()
    else
        addon.RestorePortraitCCSystem()
    end
end

-- Auto-start on PLAYER_LOGIN
local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    addon.RefreshPortraitCCSystem()
end)
