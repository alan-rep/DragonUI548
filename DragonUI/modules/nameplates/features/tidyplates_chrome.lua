-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
NP.tidyplates_chrome = NP.tidyplates_chrome or {}
local C = NP.const

-- TidyPlates Neon nameplate skeleton/chrome widget.
-- Uses Neon's exact frame overlays, selection border, mouseover highlight, and aggro glow
-- while keeping DragonUI's own statusbar fill textures and color logic intact.

-- Reference bar dimensions in TidyPlates Neon (in 128x32 UI units; source TGA is 256x64):
-- Neon_HealthOverlay's inner cutout is 100x6 (outer black border 103x9); using 100.5x6.5 tucks
-- the StatusBar fill 0.5px inside the 3px-thick black stroke so zero color bleeds at edges/corners.
-- Neon_CastOverlay has a 99x6 inner cast cutout (center offset -11.5, -5.0 from texture center)
-- and a right-hand 17.5x19 spell icon box at (+59.75, +4.75) from cast bar center.
local NEON_REF_BAR_W = 100.5
local NEON_REF_BAR_H = 6.5
local NEON_REF_CAST_W = 99
local NEON_REF_CAST_H = 6.5
local NEON_CAST_OV_OFFX = 11.5
local NEON_CAST_OV_OFFY = 5.0
local NEON_TEX_W = 128
local NEON_TEX_H = 32
local NEON_AGGRO_W = 256
local NEON_AGGRO_H = 64
-- Neon_Select / Neon_Highlight have a 1px transparent gap around Neon_HealthOverlay's outer
-- black border in the 256x64 TGA (inner cutout 208x20 vs black outer 206x18); tightening them
-- eliminates the visible gap when the bar is scaled up.
local NEON_SELECT_SCALE_X = 0.985
local NEON_SELECT_SCALE_Y = 0.87

local TEX_HEALTH_OVERLAY = C.TIDYPLATES_TEX .. "Neon_HealthOverlay"
local TEX_CAST_OVERLAY   = C.TIDYPLATES_TEX .. "Neon_CastOverlay"
local TEX_SELECT         = C.TIDYPLATES_TEX .. "Neon_Select"
local TEX_HIGHLIGHT      = C.TIDYPLATES_TEX .. "Neon_Highlight"
local TEX_AGGRO          = C.TIDYPLATES_TEX .. "Neon_AggroOverlayWhite"

local hoverDriver
local hoveredPlate
local mouseoverLit

local function FindHoveredPlate()
    local best, bestDepth
    local anyShown = false
    local overWorld = GetMouseFocus() == WorldFrame
    for _, plateData in pairs(NP.module.plates) do
        local plate = plateData.plate
        if plate and plate:IsShown() then
            anyShown = true
            local highlight = plateData.highlight
            if highlight and highlight:IsShown() then
                if plate:IsMouseOver() then
                    local depth = plate:GetEffectiveDepth() or 0
                    if overWorld and (not best or depth < bestDepth) then
                        best, bestDepth = plateData, depth
                    end
                else
                    highlight:Hide()
                end
            end
        end
    end
    return best, anyShown
end

local function EnsureHoverDriver()
    if hoverDriver then
        return
    end
    hoverDriver = CreateFrame("Frame", nil, UIParent)
    hoverDriver:SetScript("OnUpdate", function(self)
        if not NP.config.IsTidyPlatesSkin() then
            self:Hide()
            return
        end
        local hovered, anyShown = FindHoveredPlate()
        if hovered ~= hoveredPlate then
            local prev = hoveredPlate
            hoveredPlate = hovered
            if prev then
                NP.tidyplates_chrome.SyncMouseover(prev)
            end
            if hovered then
                NP.tidyplates_chrome.SyncMouseover(hovered)
            end
        end
        if not anyShown then
            self:Hide()
        end
    end)
end

local function SetLegacyBorderShown(bar, shown)
    if not bar or not bar.minaBr then
        return
    end
    if shown then
        bar.minaBr:Show()
    else
        bar.minaBr:Hide()
    end
end

local function EnsureChrome(plateData)
    local hp = plateData and plateData.minaHp
    if not hp then
        return false
    end
    if not plateData._tidyHpOverlay then
        local aggro = hp:CreateTexture(nil, "BACKGROUND")
        aggro:SetTexture(TEX_AGGRO)
        aggro:SetPoint("CENTER", hp, "CENTER", 0, 0)
        aggro:Hide()
        plateData._tidyAggro = aggro

        local overlay = hp:CreateTexture(nil, "OVERLAY")
        overlay:SetTexture(TEX_HEALTH_OVERLAY)
        overlay:SetDrawLayer("OVERLAY", 6)
        overlay:SetPoint("CENTER", hp, "CENTER", 0, 0)
        overlay:Hide()
        plateData._tidyHpOverlay = overlay

        local sel = hp:CreateTexture(nil, "OVERLAY")
        sel:SetTexture(TEX_SELECT)
        sel:SetDrawLayer("OVERLAY", 7)
        sel:SetPoint("CENTER", hp, "CENTER", 0, 0)
        sel:Hide()
        plateData._tidySelect = sel

        local hl = hp:CreateTexture(nil, "OVERLAY")
        hl:SetTexture(TEX_HIGHLIGHT)
        hl:SetDrawLayer("OVERLAY", 7)
        hl:SetBlendMode("ADD")
        hl:SetAlpha(0.55)
        hl:SetPoint("CENTER", hp, "CENTER", 0, 0)
        hl:Hide()
        plateData._tidyHighlight = hl

        EnsureHoverDriver()
        hoverDriver:Show()
    end

    local po = plateData.minaPo
    if po and not plateData._tidyPoOverlay then
        local poOv = po:CreateTexture(nil, "OVERLAY")
        poOv:SetTexture(TEX_HEALTH_OVERLAY)
        poOv:SetDrawLayer("OVERLAY", 6)
        poOv:SetPoint("CENTER", po, "CENTER", 0, 0)
        poOv:Hide()
        plateData._tidyPoOverlay = poOv
        plateData._tidyChromeSig = nil
    end

    local cast = plateData.minaCast
    if cast and not plateData._tidyCastOverlay then
        local castOv = cast:CreateTexture(nil, "OVERLAY")
        castOv:SetTexture(TEX_CAST_OVERLAY)
        castOv:SetDrawLayer("OVERLAY", 6)
        castOv:Hide()
        plateData._tidyCastOverlay = castOv
        plateData._tidyChromeSig = nil
    end

    local partyCast = plateData.minaPartyCast
    if partyCast and not plateData._tidyPartyCastOverlay then
        local partyOv = partyCast:CreateTexture(nil, "OVERLAY")
        partyOv:SetTexture(TEX_CAST_OVERLAY)
        partyOv:SetDrawLayer("OVERLAY", 6)
        partyOv:Hide()
        plateData._tidyPartyCastOverlay = partyOv
        plateData._tidyChromeSig = nil
    end

    return true
end

local function LayoutCastOverlay(bar, ov, w, castH)
    local sx = w / NEON_REF_CAST_W
    local sy = castH / NEON_REF_CAST_H
    ov:ClearAllPoints()
    ov:SetSize(NEON_TEX_W * sx, NEON_TEX_H * sy)
    ov:SetPoint("CENTER", bar, "CENTER", NEON_CAST_OV_OFFX * sx, NEON_CAST_OV_OFFY * sy)
end

local function LayoutChrome(plateData)
    local hp = plateData and plateData.minaHp
    if not hp then
        return false
    end
    local w, h = NP.config.GetBarRefSize()
    local castH = select(1, NP.config.GetCastBarMetrics())
    local sig = w .. ":" .. h .. ":" .. castH
    if plateData._tidyChromeSig == sig then
        return true
    end
    plateData._tidyChromeSig = sig

    -- Scale Neon's 128x32 frame proportionally to the current modular bar width & height.
    local ovW = w * (NEON_TEX_W / NEON_REF_BAR_W)
    local ovH = h * (NEON_TEX_H / NEON_REF_BAR_H)
    local selW = ovW * NEON_SELECT_SCALE_X
    local selH = ovH * NEON_SELECT_SCALE_Y
    local aggroW = w * (NEON_AGGRO_W / NEON_REF_BAR_W)
    local aggroH = h * (NEON_AGGRO_H / NEON_REF_BAR_H)

    if plateData._tidyHpOverlay then
        plateData._tidyHpOverlay:SetSize(ovW, ovH)
    end
    if plateData._tidySelect then
        plateData._tidySelect:SetSize(selW, selH)
    end
    if plateData._tidyHighlight then
        plateData._tidyHighlight:SetSize(selW, selH)
    end
    if plateData._tidyAggro then
        plateData._tidyAggro:SetSize(aggroW, aggroH)
    end

    local po = plateData.minaPo
    if po and plateData._tidyPoOverlay then
        SetLegacyBorderShown(po, false)
        plateData._tidyPoOverlay:SetSize(ovW, ovH)
    end

    local cast = plateData.minaCast
    if cast and plateData._tidyCastOverlay then
        SetLegacyBorderShown(cast, false)
        LayoutCastOverlay(cast, plateData._tidyCastOverlay, w, castH)
        plateData._tidyCastOverlay:Show()
    end

    local partyCast = plateData.minaPartyCast
    if partyCast and plateData._tidyPartyCastOverlay then
        SetLegacyBorderShown(partyCast, false)
        LayoutCastOverlay(partyCast, plateData._tidyPartyCastOverlay, w, castH)
        plateData._tidyPartyCastOverlay:Show()
    end

    return true
end

local function HideChrome(plateData, restoreLegacy)
    if not plateData then
        return
    end
    if plateData._tidyHpOverlay then plateData._tidyHpOverlay:Hide() end
    if plateData._tidySelect then plateData._tidySelect:Hide() end
    if plateData._tidyHighlight then
        plateData._tidyHighlight:Hide()
        if mouseoverLit == plateData then
            mouseoverLit = nil
        end
    end
    if plateData._tidyAggro then plateData._tidyAggro:Hide() end
    if plateData._tidyPoOverlay then plateData._tidyPoOverlay:Hide() end
    if plateData._tidyCastOverlay then plateData._tidyCastOverlay:Hide() end
    if plateData._tidyPartyCastOverlay then plateData._tidyPartyCastOverlay:Hide() end
    if restoreLegacy then
        plateData._tidyChromeHeadline = nil
    end
    if restoreLegacy and plateData._tidyChromeOn then
        plateData._tidyChromeOn = nil
        plateData._tidyChromeSig = nil
        SetLegacyBorderShown(plateData.minaHp, true)
        SetLegacyBorderShown(plateData.minaPo, true)
        SetLegacyBorderShown(plateData.minaCast, true)
        SetLegacyBorderShown(plateData.minaPartyCast, true)
    end
end

function NP.tidyplates_chrome.SyncAggro(plateData)
    local aggro = plateData and plateData._tidyAggro
    if not aggro then
        return
    end
    if not NP.config.IsTidyPlatesSkin() or NP.gather.IsHeadlineActive(plateData) then
        aggro:Hide()
        return
    end
    local cfg = NP.config.GetCfg()
    if cfg.threatGlow == false or not cfg.tidyPlatesThreatSpikes then
        aggro:Hide()
        return
    end
    local r, g, b = NP.threat.GetAggroBarTint(plateData)
    if r then
        aggro:SetVertexColor(r, g, b, 0.9)
        aggro:Show()
    else
        aggro:Hide()
    end
end

function NP.tidyplates_chrome.SyncMouseover(plateData)
    local hl = plateData and plateData._tidyHighlight
    if not hl then
        return
    end
    local cfg = NP.config.GetCfg()
    local want = NP.config.IsTidyPlatesSkin()
        and cfg.retailMouseoverHighlight ~= false
        and not NP.gather.IsHeadlineActive(plateData)
        and plateData == hoveredPlate

    if want then
        if mouseoverLit and mouseoverLit ~= plateData then
            local prev = mouseoverLit._tidyHighlight
            if prev then prev:Hide() end
        end
        mouseoverLit = plateData
        hl:Show()
    else
        if mouseoverLit == plateData then
            mouseoverLit = nil
        end
        hl:Hide()
    end
end

local function SyncChrome(plateData, isTarget)
    local cfg = NP.config.GetCfg()
    if NP.gather.IsHeadlineActive(plateData) then
        HideChrome(plateData, false)
        plateData._tidyChromeHeadline = true
        return
    end
    plateData._tidyChromeHeadline = nil

    if not plateData._tidyChromeOn then
        plateData._tidyChromeOn = true
        SetLegacyBorderShown(plateData.minaHp, false)
        SetLegacyBorderShown(plateData.minaPo, false)
        SetLegacyBorderShown(plateData.minaCast, false)
        SetLegacyBorderShown(plateData.minaPartyCast, false)
    end

    if plateData._tidyHpOverlay then
        plateData._tidyHpOverlay:Show()
    end
    if plateData._tidyPoOverlay then
        if plateData.minaPo and plateData.minaPo:IsShown() then
            plateData._tidyPoOverlay:Show()
        else
            plateData._tidyPoOverlay:Hide()
        end
    end
    if plateData._tidyCastOverlay then
        plateData._tidyCastOverlay:Show()
    end
    if plateData._tidyPartyCastOverlay then
        plateData._tidyPartyCastOverlay:Show()
    end

    if hoverDriver and cfg.retailMouseoverHighlight ~= false then
        hoverDriver:Show()
    end

    NP.tidyplates_chrome.SyncAggro(plateData)

    if isTarget == nil then
        isTarget = NP.identity.IsTargetPlateVisual(plateData)
    end
    if plateData._tidySelect then
        if isTarget and cfg.showTargetHighlight ~= false then
            plateData._tidySelect:Show()
        else
            plateData._tidySelect:Hide()
        end
    end

    NP.tidyplates_chrome.SyncMouseover(plateData)
end

NP.widgets.Register("TidyPlatesChrome", {
    ShouldShow = function()
        return NP.config.IsTidyPlatesSkin()
    end,
    Ensure = function(plateData)
        return EnsureChrome(plateData)
    end,
    Layout = function(plateData)
        return LayoutChrome(plateData)
    end,
    Sync = function(plateData, _context, state)
        local visible = state and state.showTargetHighlight
        SyncChrome(plateData, visible)
    end,
    Hide = function(plateData)
        HideChrome(plateData, true)
    end,
})
