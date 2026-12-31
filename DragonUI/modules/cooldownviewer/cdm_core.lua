-- Copyright (c) 2026 DragonUI548.
-- Retail-style Cooldown Manager (Essential Cooldowns, Utility Cooldowns, Tracked Buffs) for MoP 5.4.8.

local addon = select(2, ...)
if not addon then return end

addon.CooldownViewer = addon.CooldownViewer or {}
local CDM = addon.CooldownViewer

local _G = _G
local ipairs = ipairs
local math_floor = math.floor
local math_max = math.max
local string_format = string.format
local type = type
local CreateFrame = CreateFrame
local GetTime = GetTime
local GetSpellInfo = GetSpellInfo
local GetSpellCooldown = GetSpellCooldown
local GetSpellCharges = GetSpellCharges
local IsUsableSpell = IsUsableSpell
local IsSpellOverlayed = IsSpellOverlayed
local IsPlayerSpell = IsPlayerSpell
local IsSpellKnown = IsSpellKnown
local UnitBuff = UnitBuff
local UnitDebuff = UnitDebuff
local UnitAffectingCombat = UnitAffectingCombat
local UnitExists = UnitExists
local CooldownFrame_SetTimer = CooldownFrame_SetTimer

local OVERLAY_TEX = addon._dir .. "BossMods\\6704514-ui-hud-cooldownmanager-iconoverlay"
local FONT = (addon.Fonts and addon.Fonts.ARIALN) or STANDARD_TEXT_FONT or "Fonts\\ARIALN.TTF"

local function localized(key)
    local strings = addon.L
    local text = strings and strings[key]
    if type(text) ~= "string" or text == "" then
        return key
    end
    return text
end

CDM.initialized = false
CDM.applied = false

if addon.RegisterModule then
    addon:RegisterModule("cooldownviewer", CDM,
        localized("Cooldown Manager"),
        localized("Retail-style Essential Cooldowns, Utility Cooldowns, and Tracked Buffs for MoP 5.4.8"),
        { lifecyclePrefix = "CooldownViewer", loadOnce = false })
end

local function getCfg()
    local m = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.cooldownviewer
    return m or {}
end

local function isEnabled()
    return addon.IsModuleEnabled and addon:IsModuleEnabled("cooldownviewer")
end

local function isSpellAvailable(spellID)
    if not spellID then return false end
    if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
    if IsSpellKnown and IsSpellKnown(spellID) then return true end
    return false
end

local function formatRemaining(sec)
    if sec >= 3600 then
        return string_format("%dh", math_floor(sec / 3600 + 0.5))
    elseif sec >= 60 then
        return string_format("%dm", math_floor(sec / 60 + 0.5))
    elseif sec >= 5 then
        return string_format("%d", math_floor(sec + 0.5))
    elseif sec > 0 then
        return string_format("%.1f", sec)
    end
    return ""
end

local function shouldShowBars()
    if CDM._testMode or (addon.EditorMode and addon.EditorMode:IsActive()) then
        return true
    end
    local vis = getCfg().visibility or "always"
    if vis == "always" then
        return true
    elseif vis == "incombat" then
        return UnitAffectingCombat("player") and true or false
    elseif vis == "target" then
        return (UnitAffectingCombat("player") or UnitExists("target")) and true or false
    end
    return true
end

-- ============================================================================
-- ICON POOL & STYLING
-- ============================================================================

local function createIconButton(parent)
    local btn = CreateFrame("Frame", nil, parent)
    btn:SetSize(40, 40)

    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(btn)
    bg:SetTexture(0, 0, 0, 0.72)
    btn.bg = bg

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    btn.icon = icon

    local cd = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    cd:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    if cd.SetDrawEdge then cd:SetDrawEdge(true) end
    cd.noCooldownCount = true -- avoid double numbers with OmniCC / DragonUI cooldowns
    btn.cd = cd

    local overlay = btn:CreateTexture(nil, "OVERLAY", nil, 2)
    overlay:SetTexture(OVERLAY_TEX)
    overlay:SetTexCoord(0.015625, 0.875, 0.0078125, 0.4375)
    overlay:SetPoint("TOPLEFT", btn, "TOPLEFT", -6, 6)
    overlay:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 6, -7)
    btn.overlay = overlay

    -- Golden proc border (lights up when IsSpellOverlayed(spellID) is true)
    local glow = btn:CreateTexture(nil, "OVERLAY", nil, 3)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.85, 0.2, 0.9)
    glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -7, 7)
    glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 7, -7)
    glow:Hide()
    btn.glow = glow

    local textLayer = CreateFrame("Frame", nil, btn)
    textLayer:SetAllPoints(btn)
    textLayer:SetFrameLevel((btn:GetFrameLevel() or 1) + 5)

    local timer = textLayer:CreateFontString(nil, "OVERLAY")
    if not timer:SetFont(FONT, 15, "OUTLINE") then
        timer:SetFontObject("GameFontNormal")
    end
    timer:SetPoint("CENTER", textLayer, "CENTER", 0, 0)
    timer:SetTextColor(1, 1, 1)
    btn.timer = timer

    local count = textLayer:CreateFontString(nil, "OVERLAY")
    if not count:SetFont(FONT, 12, "OUTLINE") then
        count:SetFontObject("NumberFontNormalSmall")
    end
    count:SetPoint("BOTTOMRIGHT", textLayer, "BOTTOMRIGHT", -2, 2)
    count:SetTextColor(1, 1, 1)
    btn.count = count

    btn:EnableMouse(true)
    btn:SetScript("OnEnter", function(self)
        if not self._spellID or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self._spellID)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    return btn
end

-- ============================================================================
-- BAR CONTAINERS (Essential, Utility, Buffs)
-- ============================================================================

local BAR_DEFS = {
    { key = "essential", widget = "cdm_essential", editName = "CDMEssential", cfgKey = "showEssential", defaultY = -145 },
    { key = "utility",   widget = "cdm_utility",   editName = "CDMUtility",   cfgKey = "showUtility",   defaultY = -195 },
    { key = "buffs",     widget = "cdm_buffs",     editName = "CDMBuffs",     cfgKey = "showBuffs",     defaultY = -98  },
}

local bars = {}

local function applyBarPosition(bar, def)
    if addon.EditorMode and addon.EditorMode:IsActive() and bar.anchor:GetNumPoints() > 0 then
        return
    end
    local widgets = addon.db and addon.db.profile and addon.db.profile.widgets
    local cfg = widgets and widgets[def.widget]
    local anchor = (cfg and cfg.anchor) or "CENTER"
    local posX = (cfg and cfg.posX) or 0
    local posY = (cfg and cfg.posY) or def.defaultY
    bar.anchor:ClearAllPoints()
    bar.anchor:SetPoint(anchor, UIParent, anchor, posX, posY)
end

local function ensureBars()
    for _, def in ipairs(BAR_DEFS) do
        if not bars[def.key] then
            local anchor = addon.CreateUIFrame(220, 44, def.editName)
            local container = CreateFrame("Frame", "DragonUI_CDM_" .. def.key, UIParent)
            container:SetSize(220, 44)
            container:SetPoint("CENTER", anchor, "CENTER", 0, 0)
            container:SetFrameStrata("MEDIUM")

            local bar = {
                def = def,
                anchor = anchor,
                frame = container,
                icons = {},
                entries = {},
            }
            bars[def.key] = bar
            applyBarPosition(bar, def)

            if addon.RegisterEditableFrame then
                addon:RegisterEditableFrame({
                    name = def.widget,
                    frame = anchor,
                    configPath = { "widgets", def.widget },
                    editorVisible = function()
                        return isEnabled() and getCfg()[def.cfgKey] ~= false
                    end,
                    showTest = function()
                        CDM._editPreview = true
                        CDM.RefreshAll()
                    end,
                    hideTest = function()
                        CDM._editPreview = false
                        CDM.RefreshAll()
                    end,
                    onHide = function()
                        applyBarPosition(bar, def)
                        CDM.RefreshAll()
                    end,
                    module = CDM,
                })
            end
        end
    end
end

-- ============================================================================
-- DATA COLLECTION & LAYOUT
-- ============================================================================

local function rebuildSpecEntries()
    if not CDM.GetCurrentSpecData then return end
    local specData = CDM.GetCurrentSpecData()
    if not specData then return end

    for _, kind in ipairs({ "essential", "utility" }) do
        local list = {}
        for _, spellID in ipairs(specData[kind] or {}) do
            if isSpellAvailable(spellID) then
                local name, _, tex = GetSpellInfo(spellID)
                if name and tex then
                    list[#list + 1] = { id = spellID, name = name, icon = tex }
                end
            end
        end
        if bars[kind] then
            bars[kind].entries = list
        end
    end

    local buffList = {}
    for _, entry in ipairs(specData.buffs or {}) do
        local spellID = type(entry) == "table" and entry.id or entry
        local onTarget = type(entry) == "table" and entry.target == true
        local name, _, tex = GetSpellInfo(spellID)
        if name and tex then
            buffList[#buffList + 1] = { id = spellID, name = name, icon = tex, target = onTarget }
        end
    end
    if bars.buffs then
        bars.buffs.entries = buffList
    end
end

local function layoutBarIcons(bar, visibleCount)
    local cfg = getCfg()
    local size = tonumber(cfg.iconSize) or 40
    local spacing = tonumber(cfg.spacing) or 4
    local count = math_max(visibleCount, 0)
    local totalW = count > 0 and (count * size + (count - 1) * spacing) or size
    bar.frame:SetSize(totalW, size)
    bar.anchor:SetSize(math_max(totalW, 120), math_max(size, 36))

    local startX = -totalW / 2 + size / 2
    local idx = 0
    for i = 1, #bar.icons do
        local btn = bar.icons[i]
        if btn:IsShown() then
            btn:SetSize(size, size)
            btn:ClearAllPoints()
            btn:SetPoint("CENTER", bar.frame, "CENTER", startX + idx * (size + spacing), 0)
            idx = idx + 1
        end
    end
end

local function updateSpellBar(bar)
    local cfg = getCfg()
    if cfg[bar.def.cfgKey] == false or not shouldShowBars() then
        bar.frame:Hide()
        return
    end

    local now = GetTime()
    local showTimer = cfg.showTimer ~= false
    local desat = cfg.desaturate ~= false
    local entries = bar.entries or {}
    local preview = CDM._testMode or CDM._editPreview

    local shown = 0
    for i, entry in ipairs(entries) do
        local btn = bar.icons[i]
        if not btn then
            btn = createIconButton(bar.frame)
            bar.icons[i] = btn
        end
        btn._spellID = entry.id
        btn.icon:SetTexture(entry.icon)

        local charges, maxCharges, chStart, chDur
        if GetSpellCharges then
            charges, maxCharges, chStart, chDur = GetSpellCharges(entry.id)
        end

        local start, duration, enabled = GetSpellCooldown(entry.id)
        local remaining = 0
        local onCD = false

        if preview then
            if i % 2 == 0 then
                remaining = 4.5 + i * 2
                onCD = true
                CooldownFrame_SetTimer(btn.cd, now - 3, remaining + 3, 1)
            else
                CooldownFrame_SetTimer(btn.cd, 0, 0, 0)
            end
        elseif maxCharges and maxCharges > 1 then
            btn.count:SetText(charges)
            btn.count:Show()
            if charges == 0 and chStart and chDur and chDur > 1.5 then
                remaining = (chStart + chDur) - now
                onCD = remaining > 0
                CooldownFrame_SetTimer(btn.cd, chStart, chDur, 1)
            elseif charges < maxCharges and chStart and chDur and chDur > 1.5 then
                CooldownFrame_SetTimer(btn.cd, chStart, chDur, 1)
            else
                CooldownFrame_SetTimer(btn.cd, 0, 0, 0)
            end
        else
            btn.count:Hide()
            if start and duration and duration > 1.5 and enabled == 1 then
                remaining = (start + duration) - now
                onCD = remaining > 0
                CooldownFrame_SetTimer(btn.cd, start, duration, 1)
            else
                CooldownFrame_SetTimer(btn.cd, 0, 0, 0)
            end
        end

        if maxCharges and maxCharges > 1 and not preview then
            btn.count:SetText(charges)
            btn.count:Show()
        elseif preview and i == 1 then
            btn.count:SetText("2")
            btn.count:Show()
        else
            btn.count:Hide()
        end

        if showTimer and onCD and remaining > 0 then
            btn.timer:SetText(formatRemaining(remaining))
            btn.timer:Show()
        else
            btn.timer:Hide()
        end

        local usable, noMana = IsUsableSpell(entry.id)
        if desat and onCD then
            btn.icon:SetDesaturated(true)
            btn.icon:SetVertexColor(0.55, 0.55, 0.55)
        elseif noMana then
            btn.icon:SetDesaturated(false)
            btn.icon:SetVertexColor(0.35, 0.45, 1.0)
        elseif usable == false and not preview then
            btn.icon:SetDesaturated(false)
            btn.icon:SetVertexColor(0.55, 0.55, 0.55)
        else
            btn.icon:SetDesaturated(false)
            btn.icon:SetVertexColor(1, 1, 1)
        end

        local proc = (preview and i == 1) or (IsSpellOverlayed and IsSpellOverlayed(entry.id))
        if proc then btn.glow:Show() else btn.glow:Hide() end

        btn:Show()
        shown = shown + 1
    end

    for i = shown + 1, #bar.icons do
        bar.icons[i]:Hide()
    end

    if shown > 0 or preview then
        layoutBarIcons(bar, shown)
        bar.frame:Show()
    else
        bar.frame:Hide()
    end
end

local function findAura(entry)
    if entry.target then
        if not UnitExists("target") then return nil end
        for i = 1, 40 do
            local name, _, icon, count, _, duration, expires, _, _, _, spellId = UnitDebuff("target", i, "PLAYER")
            if not name then break end
            if spellId == entry.id or name == entry.name then
                return icon, count, duration, expires
            end
        end
    else
        for i = 1, 40 do
            local name, _, icon, count, _, duration, expires, _, _, _, spellId = UnitBuff("player", i)
            if not name then break end
            if spellId == entry.id or name == entry.name then
                return icon, count, duration, expires
            end
        end
    end
    return nil
end

local function updateBuffBar(bar)
    local cfg = getCfg()
    if cfg.showBuffs == false or not shouldShowBars() then
        bar.frame:Hide()
        return
    end

    local now = GetTime()
    local showTimer = cfg.showTimer ~= false
    local entries = bar.entries or {}
    local preview = CDM._testMode or CDM._editPreview

    local shown = 0
    for i, entry in ipairs(entries) do
        local icon, count, duration, expires = findAura(entry)
        if icon or preview then
            shown = shown + 1
            local btn = bar.icons[shown]
            if not btn then
                btn = createIconButton(bar.frame)
                bar.icons[shown] = btn
            end
            btn._spellID = entry.id
            btn.icon:SetTexture(icon or entry.icon)
            btn.icon:SetDesaturated(false)
            btn.icon:SetVertexColor(1, 1, 1)
            btn.glow:Hide()

            local remaining = 0
            if preview and not icon then
                remaining = 8 + i * 3
                CooldownFrame_SetTimer(btn.cd, now - 2, remaining + 2, 1)
                count = (i == 1) and 3 or 0
            elseif duration and duration > 0 and expires and expires > now then
                remaining = expires - now
                CooldownFrame_SetTimer(btn.cd, expires - duration, duration, 1)
            else
                CooldownFrame_SetTimer(btn.cd, 0, 0, 0)
            end

            if count and count > 1 then
                btn.count:SetText(count)
                btn.count:Show()
            else
                btn.count:Hide()
            end

            if showTimer and remaining > 0 then
                btn.timer:SetText(formatRemaining(remaining))
                btn.timer:Show()
            else
                btn.timer:Hide()
            end

            btn:Show()
        end
    end

    for i = shown + 1, #bar.icons do
        bar.icons[i]:Hide()
    end

    if shown > 0 then
        layoutBarIcons(bar, shown)
        bar.frame:Show()
    else
        bar.frame:Hide()
    end
end

function CDM.RefreshAll()
    if not CDM.applied then return end
    ensureBars()
    if bars.essential then updateSpellBar(bars.essential) end
    if bars.utility then updateSpellBar(bars.utility) end
    if bars.buffs then updateBuffBar(bars.buffs) end
end

function CDM.ApplyConfig()
    if not CDM.applied then return end
    ensureBars()
    for _, def in ipairs(BAR_DEFS) do
        if bars[def.key] then
            applyBarPosition(bars[def.key], def)
        end
    end
    rebuildSpecEntries()
    CDM.RefreshAll()
end

function CDM.RunTest()
    if not isEnabled() then
        addon:Print(localized("Enable Cooldown Manager first in DragonUI Options > Enhancements."))
        return
    end
    if not CDM.applied then
        addon.ApplyCooldownViewerSystem()
    end
    CDM._testMode = not CDM._testMode
    CDM.RefreshAll()
    if CDM._testMode then
        addon:Print(localized("Cooldown Manager test mode enabled (run /duicdm test again to stop)."))
    else
        addon:Print(localized("Cooldown Manager test mode disabled."))
    end
end

-- ============================================================================
-- TICKER & EVENTS
-- ============================================================================

local ticker = CreateFrame("Frame")
ticker:Hide()
local elapsedAcc = 0
ticker:SetScript("OnUpdate", function(_, dt)
    elapsedAcc = elapsedAcc + dt
    if elapsedAcc < 0.1 then return end
    elapsedAcc = 0
    CDM.RefreshAll()
end)

local evFrame = CreateFrame("Frame")
evFrame:SetScript("OnEvent", function(_, event, arg1)
    if not CDM.applied then return end
    if event == "SPELLS_CHANGED" or event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
        rebuildSpecEntries()
        CDM.RefreshAll()
    elseif event == "UNIT_AURA" then
        if arg1 == "player" or arg1 == "target" then
            if bars.buffs then updateBuffBar(bars.buffs) end
        end
    else
        CDM.RefreshAll()
    end
end)

local WATCHED_EVENTS = {
    "SPELLS_CHANGED",
    "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_TALENT_UPDATE",
    "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_CHARGES",
    "SPELL_UPDATE_USABLE",
    "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
    "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
    "UNIT_AURA",
    "PLAYER_TARGET_CHANGED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
}

function addon.ApplyCooldownViewerSystem()
    if not isEnabled() then return end
    CDM.initialized = true
    CDM.applied = true
    ensureBars()
    rebuildSpecEntries()
    for _, ev in ipairs(WATCHED_EVENTS) do
        pcall(evFrame.RegisterEvent, evFrame, ev)
    end
    ticker:Show()
    CDM.ApplyConfig()
end

function addon.RestoreCooldownViewerSystem()
    CDM.applied = false
    CDM._testMode = false
    ticker:Hide()
    evFrame:UnregisterAllEvents()
    for _, bar in pairs(bars) do
        if bar.frame then bar.frame:Hide() end
    end
end

function addon.RefreshCooldownViewerSystem()
    if isEnabled() then
        addon.ApplyCooldownViewerSystem()
    else
        addon.RestoreCooldownViewerSystem()
    end
end

SLASH_DRAGONUICDM1 = "/duicdm"
SlashCmdList["DRAGONUICDM"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "test" then
        CDM.RunTest()
    else
        addon:Print("/duicdm test - " .. localized("Toggle Cooldown Manager preview mode."))
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if isEnabled() then
        addon.ApplyCooldownViewerSystem()
    end
end)
