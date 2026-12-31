-- Copyright (c) 2026 DragonUI548.
-- Retail-style Cooldown Manager (Essential Cooldowns, Utility Cooldowns, Tracked Buffs) for MoP 5.4.8.

local addon = select(2, ...)
if not addon then return end

addon.CooldownViewer = addon.CooldownViewer or {}
local CDM = addon.CooldownViewer

local _G = _G
local ipairs = ipairs
local pairs = pairs
local table_insert = table.insert
local table_remove = table.remove
local tonumber = tonumber
local tostring = tostring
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
local GetCursorInfo = GetCursorInfo
local GetSpellBookItemInfo = GetSpellBookItemInfo
local ClearCursor = ClearCursor
local CooldownFrame_SetTimer = CooldownFrame_SetTimer

-- 6704514 is a shared 256x128 atlas sheet; the 86x86 rounded icon bezel lives in its left cell.
local OVERLAY_TEX = addon._dir .. "BossMods\\6704514-ui-hud-cooldownmanager-iconoverlay"
local OVERLAY_L, OVERLAY_R, OVERLAY_T, OVERLAY_B = 0.003906, 0.339844, 0.007812, 0.679688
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

local function ensureCfg()
    if not addon.db or not addon.db.profile then return {} end
    addon.db.profile.modules = addon.db.profile.modules or {}
    addon.db.profile.modules.cooldownviewer = addon.db.profile.modules.cooldownviewer or {}
    return addon.db.profile.modules.cooldownviewer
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
-- PER-SPEC CUSTOM SPELL STORAGE
-- ============================================================================

local function cloneSpecDefaults(specData)
    local copy = { essential = {}, utility = {}, buffs = {} }
    if not specData then return copy end
    for _, id in ipairs(specData.essential or {}) do
        copy.essential[#copy.essential + 1] = id
    end
    for _, id in ipairs(specData.utility or {}) do
        copy.utility[#copy.utility + 1] = id
    end
    for _, entry in ipairs(specData.buffs or {}) do
        if type(entry) == "table" then
            copy.buffs[#copy.buffs + 1] = { id = entry.id, target = entry.target == true }
        else
            copy.buffs[#copy.buffs + 1] = { id = entry, target = false }
        end
    end
    return copy
end

local function getActiveSpecLists(createIfMissing)
    local defaults, specID = CDM.GetCurrentSpecData and CDM.GetCurrentSpecData()
    local specKey = tostring(specID or "default")
    local cfg = ensureCfg()
    local custom = cfg.customSpecs and cfg.customSpecs[specKey]
    if custom then
        return custom, specKey, true
    end
    if createIfMissing then
        cfg.customSpecs = cfg.customSpecs or {}
        cfg.customSpecs[specKey] = cloneSpecDefaults(defaults)
        return cfg.customSpecs[specKey], specKey, true
    end
    return defaults or { essential = {}, utility = {}, buffs = {} }, specKey, false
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
    overlay:SetTexCoord(OVERLAY_L, OVERLAY_R, OVERLAY_T, OVERLAY_B)
    overlay:SetPoint("TOPLEFT", btn, "TOPLEFT", -3, 3)
    overlay:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 3, -3)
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
    local specData, _, isCustom = getActiveSpecLists(false)
    if not specData then return end

    for _, kind in ipairs({ "essential", "utility" }) do
        local list = {}
        for _, spellID in ipairs(specData[kind] or {}) do
            -- In custom mode, show every spell the user explicitly added (if GetSpellInfo resolves);
            -- in preset mode, filter to spells currently known by the player.
            if isCustom or isSpellAvailable(spellID) then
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

-- ============================================================================
-- IN-GAME SPELL EDITOR (/duicdm edit or Options > Enhancements > Edit Spells)
-- ============================================================================

local editorFrame
local editorCategory = "essential"
local editorRows = {}

local function resolveSpellInput(raw)
    if type(raw) ~= "string" then return nil end
    local trimmed = raw:match("^%s*(.-)%s*$")
    if trimmed == "" then return nil end
    local num = tonumber(trimmed)
    if num then
        local name = GetSpellInfo(num)
        if name then return num, name end
        return nil
    end
    -- Try resolving spell name from player's spellbook via GetSpellInfo(name)
    local name, _, _, _, _, _, spellID = GetSpellInfo(trimmed)
    if name and spellID then
        return spellID, name
    end
    -- Fallback: scan player spellbook for exact (case-insensitive) match
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName and GetSpellBookItemInfo then
        local needle = trimmed:lower()
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, numSlots = GetSpellTabInfo(tab)
            for slot = (offset or 0) + 1, (offset or 0) + (numSlots or 0) do
                local sName = GetSpellBookItemName(slot, BOOKTYPE_SPELL)
                if sName and sName:lower() == needle then
                    local stype, sid = GetSpellBookItemInfo(slot, BOOKTYPE_SPELL)
                    if stype == "SPELL" and sid then
                        return sid, sName
                    end
                end
            end
        end
    end
    return nil
end

local function refreshEditorList()
    if not editorFrame or not editorFrame:IsShown() then return end
    local specData = getActiveSpecLists(false)
    local list = specData[editorCategory] or {}

    if editorFrame.targetCheck then
        if editorCategory == "buffs" then
            editorFrame.targetCheck:Show()
        else
            editorFrame.targetCheck:Hide()
        end
    end

    for _, tabBtn in ipairs(editorFrame.catTabs or {}) do
        if tabBtn._cat == editorCategory then
            tabBtn:SetBackdropBorderColor(0.95, 0.78, 0.25, 1)
            tabBtn.text:SetTextColor(1, 0.85, 0.2)
        else
            tabBtn:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.8)
            tabBtn.text:SetTextColor(0.82, 0.82, 0.82)
        end
    end

    local content = editorFrame.scrollChild
    local rowH = 28
    for i, entry in ipairs(list) do
        local row = editorRows[i]
        if not row then
            row = CreateFrame("Frame", nil, content)
            row:SetSize(372, rowH - 2)
            row:SetBackdrop({
                bgFile = "Interface\\Buttons\\WHITE8x8",
                edgeFile = "Interface\\Buttons\\WHITE8x8",
                edgeSize = 1,
            })
            row:SetBackdropColor(0.10, 0.10, 0.12, 0.85)
            row:SetBackdropBorderColor(0.26, 0.24, 0.20, 0.8)

            local ic = row:CreateTexture(nil, "ARTWORK")
            ic:SetSize(20, 20)
            ic:SetPoint("LEFT", row, "LEFT", 4, 0)
            ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            row.icon = ic

            local label = row:CreateFontString(nil, "OVERLAY")
            label:SetFont(FONT, 12, "OUTLINE")
            label:SetPoint("LEFT", ic, "RIGHT", 6, 0)
            label:SetPoint("RIGHT", row, "RIGHT", -92, 0)
            label:SetJustifyH("LEFT")
            row.label = label

            local function makeMiniBtn(text, xOff, onClick)
                local b = CreateFrame("Button", nil, row)
                b:SetSize(22, 20)
                b:SetPoint("RIGHT", row, "RIGHT", xOff, 0)
                b:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8x8",
                    edgeFile = "Interface\\Buttons\\WHITE8x8",
                    edgeSize = 1,
                })
                b:SetBackdropColor(0.18, 0.17, 0.16, 0.95)
                b:SetBackdropBorderColor(0.45, 0.40, 0.32, 0.9)
                local fs = b:CreateFontString(nil, "OVERLAY")
                fs:SetFont(FONT, 11, "OUTLINE")
                fs:SetPoint("CENTER", 0, 0)
                fs:SetText(text)
                b:SetScript("OnClick", onClick)
                return b
            end

            row.delBtn = makeMiniBtn("|cffff5555X|r", -4, function()
                local data = getActiveSpecLists(true)
                local tbl = data[editorCategory]
                if tbl and row._idx then
                    table_remove(tbl, row._idx)
                    rebuildSpecEntries()
                    CDM.RefreshAll()
                    refreshEditorList()
                end
            end)
            row.downBtn = makeMiniBtn("v", -30, function()
                local data = getActiveSpecLists(true)
                local tbl = data[editorCategory]
                local idx = row._idx
                if tbl and idx and idx < #tbl then
                    tbl[idx], tbl[idx + 1] = tbl[idx + 1], tbl[idx]
                    rebuildSpecEntries()
                    CDM.RefreshAll()
                    refreshEditorList()
                end
            end)
            row.upBtn = makeMiniBtn("^", -56, function()
                local data = getActiveSpecLists(true)
                local tbl = data[editorCategory]
                local idx = row._idx
                if tbl and idx and idx > 1 then
                    tbl[idx], tbl[idx - 1] = tbl[idx - 1], tbl[idx]
                    rebuildSpecEntries()
                    CDM.RefreshAll()
                    refreshEditorList()
                end
            end)

            editorRows[i] = row
        end

        row._idx = i
        local spellID = type(entry) == "table" and entry.id or entry
        local isTarget = type(entry) == "table" and entry.target == true
        local sName, _, sTex = GetSpellInfo(spellID)
        row.icon:SetTexture(sTex or "Interface\\Icons\\INV_Misc_QuestionMark")
        local tag = isTarget and (" |cff88ccff[" .. localized("Target") .. "]|r") or ""
        row.label:SetText(string_format("%s |cff999999(%d)|r%s", sName or tostring(spellID), spellID, tag))
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((i - 1) * rowH))
        row:Show()
    end

    for i = #list + 1, #editorRows do
        editorRows[i]:Hide()
    end
    content:SetHeight(math_max(220, #list * rowH + 8))
end

local function addSpellFromEditor(spellID)
    if not spellID then return end
    local data = getActiveSpecLists(true)
    local tbl = data[editorCategory]
    if not tbl then return end

    if editorCategory == "buffs" then
        local onTarget = editorFrame and editorFrame.targetCheck and editorFrame.targetCheck:GetChecked() and true or false
        for _, e in ipairs(tbl) do
            local eid = type(e) == "table" and e.id or e
            if eid == spellID then return end
        end
        table_insert(tbl, { id = spellID, target = onTarget })
    else
        for _, eid in ipairs(tbl) do
            if eid == spellID then return end
        end
        table_insert(tbl, spellID)
    end
    rebuildSpecEntries()
    CDM.RefreshAll()
    refreshEditorList()
end

local function ensureEditorFrame()
    if editorFrame then return editorFrame end

    local f = CreateFrame("Frame", "DragonUI_CDMSpellEditor", UIParent)
    f:SetSize(420, 420)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    f:SetBackdropColor(0.07, 0.07, 0.08, 0.96)
    f:SetBackdropBorderColor(0.45, 0.39, 0.28, 1)
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY")
    title:SetFont(FONT, 14, "OUTLINE")
    title:SetPoint("TOP", f, "TOP", 0, -10)
    title:SetTextColor(1, 0.84, 0.2)
    title:SetText(localized("Cooldown Manager") .. " - " .. localized("Edit Spells"))

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

    local cats = {
        { key = "essential", label = localized("CDMEssential") },
        { key = "utility",   label = localized("CDMUtility") },
        { key = "buffs",     label = localized("CDMBuffs") },
    }
    f.catTabs = {}
    for idx, c in ipairs(cats) do
        local tb = CreateFrame("Button", nil, f)
        tb:SetSize(126, 24)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", 14 + (idx - 1) * 133, -34)
        tb:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        tb:SetBackdropColor(0.13, 0.13, 0.15, 0.95)
        tb:SetBackdropBorderColor(0.32, 0.28, 0.22, 0.8)
        local tfs = tb:CreateFontString(nil, "OVERLAY")
        tfs:SetFont(FONT, 11, "OUTLINE")
        tfs:SetPoint("CENTER", 0, 0)
        tfs:SetText(c.label)
        tb.text = tfs
        tb._cat = c.key
        tb:SetScript("OnClick", function()
            editorCategory = c.key
            refreshEditorList()
        end)
        f.catTabs[idx] = tb
    end

    local scroll = CreateFrame("ScrollFrame", "DragonUI_CDMEditorScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -66)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -34, 96)

    local scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(372, 220)
    scroll:SetScrollChild(scrollChild)
    f.scrollChild = scrollChild

    local hint = f:CreateFontString(nil, "OVERLAY")
    hint:SetFont(FONT, 11, "OUTLINE")
    hint:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 72)
    hint:SetTextColor(0.75, 0.75, 0.75)
    hint:SetText(localized("Enter a Spell ID or Name, or drag a spell from your Spellbook:"))

    local editBox = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    editBox:SetSize(215, 22)
    editBox:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 18, 44)
    editBox:SetAutoFocus(false)

    local function handleDropOrAdd()
        local cursorType, slot, bookType, spellID = GetCursorInfo()
        if cursorType == "spell" then
            if not spellID and slot and GetSpellBookItemInfo then
                local _, sid = GetSpellBookItemInfo(slot, bookType or BOOKTYPE_SPELL)
                spellID = sid
            end
            ClearCursor()
            if spellID then
                addSpellFromEditor(spellID)
            end
            return true
        end
        return false
    end

    editBox:SetScript("OnReceiveDrag", handleDropOrAdd)
    editBox:SetScript("OnMouseUp", function()
        if GetCursorInfo() == "spell" then handleDropOrAdd() end
    end)
    editBox:SetScript("OnEnterPressed", function(self)
        local sid = resolveSpellInput(self:GetText())
        if sid then
            addSpellFromEditor(sid)
            self:SetText("")
        end
        self:ClearFocus()
    end)
    f:SetScript("OnReceiveDrag", handleDropOrAdd)

    local addBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    addBtn:SetSize(72, 22)
    addBtn:SetPoint("LEFT", editBox, "RIGHT", 6, 0)
    addBtn:SetText(localized("Add"))
    addBtn:SetScript("OnClick", function()
        if handleDropOrAdd() then return end
        local sid = resolveSpellInput(editBox:GetText())
        if sid then
            addSpellFromEditor(sid)
            editBox:SetText("")
        end
    end)

    local targetCheck = CreateFrame("CheckButton", "DragonUI_CDMTargetDebuffCheck", f, "UICheckButtonTemplate")
    targetCheck:SetSize(22, 22)
    targetCheck:SetPoint("LEFT", addBtn, "RIGHT", 6, 0)
    local tcLabel = _G[targetCheck:GetName() .. "Text"]
    if tcLabel then
        tcLabel:SetText(localized("Target"))
        tcLabel:SetFont(FONT, 11, "OUTLINE")
    end
    targetCheck:Hide()
    f.targetCheck = targetCheck

    local resetBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    resetBtn:SetSize(160, 22)
    resetBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 12)
    resetBtn:SetText(localized("Reset Spec Defaults"))
    resetBtn:SetScript("OnClick", function()
        local _, specKey = getActiveSpecLists(false)
        local cfg = ensureCfg()
        if cfg.customSpecs then
            cfg.customSpecs[specKey] = nil
        end
        rebuildSpecEntries()
        CDM.RefreshAll()
        refreshEditorList()
    end)

    editorFrame = f
    return f
end

function CDM.OpenSpellEditor()
    local f = ensureEditorFrame()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        refreshEditorList()
    end
end

-- ============================================================================
-- PUBLIC LIFECYCLE
-- ============================================================================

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
        refreshEditorList()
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
    elseif msg == "edit" or msg == "config" or msg == "spells" then
        CDM.OpenSpellEditor()
    else
        addon:Print("/duicdm test - " .. localized("Toggle Cooldown Manager preview mode."))
        addon:Print("/duicdm edit - " .. localized("Edit Spells"))
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if isEnabled() then
        addon.ApplyCooldownViewerSystem()
    end
end)
