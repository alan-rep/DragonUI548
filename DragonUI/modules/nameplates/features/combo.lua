-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const

-- Nameplates combo points and MoP secondary class resources widget.

local POWER_SOUL_SHARDS = SPELL_POWER_SOUL_SHARDS or 7
local POWER_HOLY_POWER = SPELL_POWER_HOLY_POWER or 9
local POWER_CHI = SPELL_POWER_CHI or 12
local POWER_SHADOW_ORBS = SPELL_POWER_SHADOW_ORBS or 13
local POWER_BURNING_EMBERS = SPELL_POWER_BURNING_EMBERS or 14
local ARCANE_CHARGE_SPELL_ID = 36032

local FALLBACK_CLASS_COLORS = {
    MONK    = { r = 0.00, g = 1.00, b = 0.59 },
    PALADIN = { r = 0.96, g = 0.55, b = 0.73 },
    PRIEST  = { r = 1.00, g = 1.00, b = 1.00 },
    WARLOCK = { r = 0.58, g = 0.51, b = 0.79 },
    MAGE    = { r = 0.41, g = 0.80, b = 0.94 },
}

local POWER_RESOURCE_COLORS = {
    CHI            = { r = 0.00, g = 1.00, b = 0.59 },
    HOLY_POWER     = { r = 1.00, g = 0.85, b = 0.20 },
    SHADOW_ORBS    = { r = 0.68, g = 0.28, b = 0.95 },
    SOUL_SHARDS    = { r = 0.68, g = 0.40, b = 0.95 },
    BURNING_EMBERS = { r = 1.00, g = 0.42, b = 0.12 },
    ARCANE_CHARGES = { r = 0.28, g = 0.72, b = 1.00 },
}

-- Widths matching the 5-socket combo-1..5.tga (64x32, 12px pitch) so 3- or 4-point
-- resources stay cleanly centered without empty trailing sockets.
local COMBO_MAX_WIDTHS = {
    [3] = 39,
    [4] = 51,
    [5] = 64,
}

local function GetPlayerClassColor(classFile)
    if not classFile then return 1, 1, 1 end
    local tbl = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local color = (tbl and tbl[classFile]) or FALLBACK_CLASS_COLORS[classFile]
    if color then
        return color.r or 1, color.g or 1, color.b or 1
    end
    return 1, 1, 1
end

local function GetClassResourceColor(classFile, resourceKey, colorMode)
    if colorMode == "power" and resourceKey then
        local color = POWER_RESOURCE_COLORS[resourceKey]
        if color then
            return color.r, color.g, color.b
        end
    end
    return GetPlayerClassColor(classFile)
end

local function GetArcaneCharges()
    if not UnitDebuff then return 0, 4 end
    for i = 1, 40 do
        local name, _, _, count, _, _, _, _, _, _, spellId = UnitDebuff("player", i)
        if not name then break end
        if spellId == ARCANE_CHARGE_SPELL_ID then
            return (count and count > 0) and count or 1, 4
        end
    end
    return 0, 4
end

local function GetSecondaryClassResource()
    if not UnitClass or not UnitPower or not UnitPowerMax then
        return 0, 0, nil, nil
    end
    local _, classFile = UnitClass("player")
    if classFile == "MONK" then
        local maxP = UnitPowerMax("player", POWER_CHI) or 0
        if maxP > 0 then
            return UnitPower("player", POWER_CHI) or 0, maxP, classFile, "CHI"
        end
    elseif classFile == "PALADIN" then
        local maxP = UnitPowerMax("player", POWER_HOLY_POWER) or 0
        if maxP > 0 then
            return UnitPower("player", POWER_HOLY_POWER) or 0, maxP, classFile, "HOLY_POWER"
        end
    elseif classFile == "PRIEST" then
        local maxP = UnitPowerMax("player", POWER_SHADOW_ORBS) or 0
        if maxP > 0 then
            return UnitPower("player", POWER_SHADOW_ORBS) or 0, maxP, classFile, "SHADOW_ORBS"
        end
    elseif classFile == "WARLOCK" then
        local maxShards = UnitPowerMax("player", POWER_SOUL_SHARDS) or 0
        if maxShards > 0 then
            return UnitPower("player", POWER_SOUL_SHARDS) or 0, maxShards, classFile, "SOUL_SHARDS"
        end
        local maxEmbers = UnitPowerMax("player", POWER_BURNING_EMBERS) or 0
        if maxEmbers > 0 then
            return UnitPower("player", POWER_BURNING_EMBERS) or 0, maxEmbers, classFile, "BURNING_EMBERS"
        end
    elseif classFile == "MAGE" then
        local count, maxCharges = GetArcaneCharges()
        if count > 0 or (GetSpecialization and GetSpecialization() == 1) then
            return count, maxCharges, classFile, "ARCANE_CHARGES"
        end
    end
    return 0, 0, nil, nil
end

local function PlayerHasComboPoints()
    if not UnitClass then return false end
    local _, classFile = UnitClass("player")
    if classFile == "ROGUE" then
        return true
    end
    if classFile == "DRUID" then
        if GetShapeshiftFormID and GetShapeshiftFormID() == 1 then
            return true
        end
        if UnitPowerType and UnitPowerType("player") == 3 then
            return true
        end
    end
    return false
end

function NP.widgets.ShouldShowComboWidget()
    local cfg = NP.config.GetCfg()
    return cfg.showComboPoints ~= false or cfg.showClassResources == true
end

function NP.widgets.GetPlayerComboResource()
    if not UnitExists("target") then
        return 0, 5, false, nil, nil, false
    end
    local cfg = NP.config.GetCfg()
    if cfg.showComboPoints ~= false then
        local cp = GetComboPoints("player") or 0
        if cp > 0 then
            return cp, 5, false, nil, nil, true
        end
    end
    local secPoints, secMax, secClass, secKey
    if cfg.showClassResources == true then
        secPoints, secMax, secClass, secKey = GetSecondaryClassResource()
        if secPoints and secPoints > 0 then
            return secPoints, secMax, true, secClass, secKey, true
        end
    end
    if cfg.alwaysShowClassResources == true and UnitCanAttack("player", "target") then
        if cfg.showComboPoints ~= false and PlayerHasComboPoints() then
            return 0, 5, false, nil, nil, true
        end
        if cfg.showClassResources == true and secMax and secMax > 0 then
            return 0, secMax, true, secClass, secKey, true
        end
    end
    return 0, 5, false, nil, nil, false
end

function NP.widgets.ShouldDisplayComboOnTarget()
    local _, _, _, _, _, shouldDisplay = NP.widgets.GetPlayerComboResource()
    return shouldDisplay == true
end

function NP.widgets.GetPlayerComboPoints()
    local points = NP.widgets.GetPlayerComboResource()
    return points or 0
end

function NP.widgets.UpdateComboTargetPlate()
    if not UnitExists("target") then
        NP.module.comboTargetPlate = nil
        return
    end
    -- Keyed by target GUID; GetTargetPlate() caches UpdateTargetContext's scan.
    local plate = NP.identity.GetTargetPlate()
    if not plate then
        local targetGUID = UnitGUID("target")
        if targetGUID then
            plate = NP.state.GUIDToPlate[targetGUID]
        end
    end
    NP.module.comboTargetPlate = plate
end

function NP.widgets.IsPlateComboTarget(plateData)
    if not plateData or not UnitExists("target") then
        return false
    end
    if NP.identity.PlateHasUniqueUnitMatch(plateData, "target") then
        return true
    end
    local targetGUID = UnitGUID("target")
    if targetGUID then
        local plateGUID = NP.state.GetPlateGUID(plateData)
        if plateGUID and plateGUID == targetGUID then
            return true
        end
    end
    return NP.module.comboTargetPlate ~= nil
        and plateData == NP.module.comboTargetPlate
end

function NP.widgets.EnsureComboWidget(plateData)
    if plateData._comboHost then return plateData._comboHost end
    local parent = plateData.visualRoot or plateData.plate
    if not parent then return nil end
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(C.COMBO_ICON_W, C.COMBO_ICON_H)
    host:Hide()
    local tex = host:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(host)
    if tex.SetHorizTile then tex:SetHorizTile(false) end
    if tex.SetVertTile then tex:SetVertTile(false) end
    host.icon = tex
    plateData._comboHost = host
    plateData._comboIcon = tex
    -- New frame; mark depth dirty for next pass.
    plateData._depthDirty = true
    return host
end

function NP.widgets.LayoutComboWidget(plateData)
    local host = plateData._comboHost
    local hp = plateData.minaHp
    local plate = plateData.plate
    if not host or not hp or not plate then return false end
    -- Keep _comboHost inside visualRoot so it shares the target plate's LOW strata and draws over minaHp/minaTarget.
    local wantParent = plateData.visualRoot or plate
    if host.GetParent and host:GetParent() ~= wantParent then
        host:SetParent(wantParent)
        plateData._depthDirty = true
    end
    -- Frame level owned by layout depth sort.
    host:SetSize(plateData._comboWidth or C.COMBO_ICON_W, C.COMBO_ICON_H)
    host:ClearAllPoints()
    local cfg = NP.config.GetCfg()
    local pos = cfg.classResourcePosition or "top"
    if pos == "barTop" then
        -- Center pips on the top edge of the health bar (-1 compensates for the circles' +1px center in the 32px TGA).
        host:SetPoint("CENTER", hp, "TOP", 0, -1)
    elseif pos == "barBottom" then
        -- Center pips on the bottom edge of the health bar.
        host:SetPoint("CENTER", hp, "BOTTOM", 0, -1)
    else
        local namePos = NP.config.GetNamePosition and NP.config.GetNamePosition()
            or (NP.config.IsNameOverlayBar() and "inside" or "above")
        if namePos == "above" and plateData.minaNameRow then
            -- Anchor above the name row; -5 compensates for the 7px transparent bottom margin in combo-*.tga.
            host:SetPoint("BOTTOM", plateData.minaNameRow, "TOP", 0, -5)
        else
            -- Name is inside or below the health bar: sit snugly above the health bar.
            local topInset = (NP.retail_chrome and NP.retail_chrome.GetTopInset and NP.config.IsRetailSkin())
                and NP.retail_chrome.GetTopInset() or 0
            host:SetPoint("BOTTOM", hp, "TOP", 0, -4 + topInset)
        end
    end
    return true
end

function NP.widgets.SyncComboPoints(plateData)
    local host = plateData._comboHost
    if not NP.widgets.ShouldShowComboWidget() then
        if host then host:Hide() end
        if NP.widgets and NP.widgets.ReflowTopOverlays then
            NP.widgets.ReflowTopOverlays(plateData)
        end
        return
    end
    if not NP.widgets.IsPlateComboTarget(plateData) then
        if host then host:Hide() end
        if NP.widgets and NP.widgets.ReflowTopOverlays then
            NP.widgets.ReflowTopOverlays(plateData)
        end
        return
    end
    local points, maxPoints, isClassResource, classFile, resourceKey, shouldDisplay = NP.widgets.GetPlayerComboResource()
    if not shouldDisplay then
        if host then host:Hide() end
        if NP.widgets and NP.widgets.ReflowTopOverlays then
            NP.widgets.ReflowTopOverlays(plateData)
        end
        return
    end
    local displayPoints = math.max(0, math.min(points or 0, 5))
    local displayMax = isClassResource and math.min(math.max(maxPoints or 5, displayPoints, 3), 5) or 5
    local width = COMBO_MAX_WIDTHS[displayMax] or C.COMBO_ICON_W
    plateData._comboWidth = width

    host = NP.widgets.EnsureComboWidget(plateData)
    if not host or not NP.widgets.LayoutComboWidget(plateData) then
        if host then host:Hide() end
        return
    end
    if isClassResource then
        local cfg = NP.config.GetCfg()
        local r, g, b = GetClassResourceColor(classFile, resourceKey, cfg.classResourceColorMode)
        host.icon:SetTexture((C.COMBO_CLASS_TEX or C.COMBO_TEX) .. displayPoints)
        host.icon:SetTexCoord(0, width / C.COMBO_ICON_W, 0, 1)
        if host.icon.SetDesaturated then
            host.icon:SetDesaturated(false)
        end
        host.icon:SetVertexColor(r, g, b, 1)
    else
        host.icon:SetTexture(C.COMBO_TEX .. displayPoints)
        host.icon:SetTexCoord(0, width / C.COMBO_ICON_W, 0, 1)
        if host.icon.SetDesaturated then
            host.icon:SetDesaturated(false)
        end
        host.icon:SetVertexColor(1, 1, 1, 1)
    end
    host:Show()
    if NP.widgets and NP.widgets.ReflowTopOverlays then
        NP.widgets.ReflowTopOverlays(plateData)
    end
end

function NP.widgets.RefreshAllComboPoints()
    NP.widgets.UpdateComboTargetPlate()
    local targetPlate = NP.module.comboTargetPlate
    for _, plateData in pairs(NP.module.plates) do
        if plateData ~= targetPlate then
            local host = plateData._comboHost
            if host then host:Hide() end
        else
            NP.widgets.SyncComboPoints(plateData)
        end
    end
end

NP.widgets.Register("Combo", {
    Ensure = function(plateData)
        return NP.widgets.EnsureComboWidget(plateData) ~= nil
    end,
    Layout = function(plateData)
        return NP.widgets.LayoutComboWidget(plateData)
    end,
    Sync = function(plateData)
        NP.widgets.SyncComboPoints(plateData)
    end,
    Hide = function(plateData)
        local host = plateData and plateData._comboHost
        if host then
            host:Hide()
        end
    end,
})
