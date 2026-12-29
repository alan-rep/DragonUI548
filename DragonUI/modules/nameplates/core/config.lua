-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const

-- Nameplates config accessors.

NP.config = NP.config or {}

function NP.config.GetCfg()
    return addon:GetModuleConfig("nameplates") or {}
end

-- off | hybrid | safe | aggressive
-- hybrid: players aggressive; NPCs safe (names can collide).
function NP.config.GetOffTargetCastMode(cfg)
    cfg = cfg or NP.config.GetCfg()
    local mode = cfg.castBarOffTargetMode
    if mode == "off" or mode == "aggressive" or mode == "safe" or mode == "hybrid" then
        return mode
    end
    if cfg.castBarOffTargetSafeOnly == true then
        return "safe"
    end
    if cfg.castBarOffTarget == true then
        return "aggressive"
    end
    return "hybrid"
end

function NP.config.IsOffTargetCastMonitorActive(cfg)
    local mode = NP.config.GetOffTargetCastMode(cfg)
    return mode == "aggressive" or mode == "safe" or mode == "hybrid"
end

function NP.config.IsHybridCastMode(cfg)
    return NP.config.GetOffTargetCastMode(cfg) == "hybrid"
end

-- Effective off-target mode for one CLEU source (hybrid splits player vs NPC).
function NP.config.ResolveEffectiveCastMode(cfg, sourceIsPlayer)
    local mode = NP.config.GetOffTargetCastMode(cfg)
    -- Unit tokens (awesome_wotlk) or plate cast bars on every plate (patched exe) already say who casts.
    if (mode == "aggressive" or mode == "hybrid") and (C_NamePlate or NP.module._nativeCastPatch) then
        return "safe"
    end
    if mode ~= "hybrid" then
        return mode
    end
    if sourceIsPlayer == true then
        return "aggressive"
    end
    return "safe"
end

-- Hide pet/guardian cast bars (default on).
function NP.config.HidePetCasts(cfg)
    cfg = cfg or NP.config.GetCfg()
    return cfg.castBarHidePetCasts ~= false
end

function NP.config.IsModuleEnabled()
    local cfg = NP.config.GetCfg()
    return cfg.enabled ~= false
end

function NP.config.IsRetailBehavior()
    return false
end

-- "legacy" (and the earlier "classic" spelling) opt out; anything else is the modern skin.
function NP.config.IsRetailSkin()
    local style = NP.config.GetCfg().plateStyle
    return style ~= "legacy" and style ~= "classic"
end

function NP.config.IsTidyPlatesSkin()
    return false
end

function NP.config.IsBattleGroundHealersLoaded()
    return IsAddOnLoaded and IsAddOnLoaded("BattleGroundHealers") or false
end

function NP.config.IsBGHCompatEnabled()
    local cfg = NP.config.GetCfg()
    return cfg.bghCompatEnabled ~= false and NP.config.IsBattleGroundHealersLoaded()
end

-- Skips native-alpha force that fights external plate addons reading alpha/IsShown as identity.
function NP.config.IsPlateAlphaCompatEnabled()
    local cfg = NP.config.GetCfg()
    return cfg.nameplateAlphaCompat == true
end

function NP.config.GetBarRefSize()
    local cfg = NP.config.GetCfg()
    return cfg.barWidth or 150, cfg.barHeight or 9
end

function NP.config.GetStackBarGap()
    local cfg = NP.config.GetCfg()
    return cfg.castBarGap or 3
end

function NP.config.GetCastBarMetrics()
    local cfg = NP.config.GetCfg()
    local _, barH = NP.config.GetBarRefSize()
    return cfg.castBarHeight or barH, NP.config.GetStackBarGap()
end

-- The click area is the plate's rect, so a raised stack lifts the plate.
function NP.config.GetClickLift()
    local cfg = NP.config.GetCfg()
    local oy = cfg.offsetY or 0
    if oy > 0 then
        return oy
    end
    return 0
end

function NP.config.GetStackOffset()
    local cfg = NP.config.GetCfg()
    return cfg.offsetX or 0, (cfg.offsetY or 0) - NP.config.GetClickLift()
end

function NP.config.GetNameplateFontSizes()
    local cfg = NP.config.GetCfg()
    local scale = cfg.fontSize or 2
    return math.max(6, 9 + scale), math.max(6, 7 + scale)
end

function NP.config.GetNameplateFont()
    local key = NP.config.GetCfg().nameFont or "primary"
    if key == "roboto" then
        return C.TIDYPLATES_FONT
    elseif key == "teen_bold" then
        return C.NC_FONT
    end
    local addonKey = C.NAMEPLATE_FONT_MAP[key]
    if addonKey and addon.Fonts then
        return addon.Fonts[addonKey] or "Fonts\\FRIZQT__.TTF"
    end
    return "Fonts\\FRIZQT__.TTF"
end

-- Retail swaps the whole fill per cast type; the legacy skin only ever had two.
function NP.config.GetCastFillTexture(isChannel, notInterruptible, interrupted)
    if NP.config.IsRetailSkin() then
        local fills = NP.atlas.CAST_FILL
        if interrupted then
            return fills.interrupted
        elseif notInterruptible then
            return fills.uninterruptible
        end
        return isChannel and fills.channel or fills.standard
    end
    return isChannel and C.CAST_TEX_CHANNEL or C.CAST_TEX_STANDARD
end

-- Name position: "above" | "inside" | "below" (falls back to legacy nameOverlayHealthBar).
function NP.config.GetNamePosition()
    local cfg = NP.config.GetCfg()
    local pos = cfg.namePosition
    if pos == "above" or pos == "inside" or pos == "below" then
        return pos
    end
    return cfg.nameOverlayHealthBar == true and "inside" or "above"
end

function NP.config.IsNameOverlayBar()
    return NP.config.GetNamePosition() == "inside"
end

function NP.config.IsNameBelowBar()
    return NP.config.GetNamePosition() == "below"
end

local HEALTH_TEXT_FORMATS = { none = true, percent = true, value = true, valuePercent = true }
local HEALTH_TEXT_PLACEMENTS = { afterName = true, barRight = true, barCenter = true, barSplit = true }

function NP.config.GetHealthTextFormat()
    local fmt = NP.config.GetCfg().healthTextFormat
    return HEALTH_TEXT_FORMATS[fmt] and fmt or "percent"
end

-- A name inside the bar already owns its left side, so the health text has to share its line.
function NP.config.GetHealthTextPlacement()
    if NP.config.IsNameOverlayBar() then
        return "afterName"
    end
    local placement = NP.config.GetCfg().healthTextPosition
    return HEALTH_TEXT_PLACEMENTS[placement] and placement or "afterName"
end

function NP.config.IsPowerShown(plateData)
    local cfg = NP.config.GetCfg()
    if cfg.showPowerBar == false then return false end
    local po = plateData.minaPo
    return po and po.IsShown and po:IsShown()
end
