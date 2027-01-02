-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const
local AC = NP.aura_categories

local floor = math.floor
local ceil = math.ceil
local sin = math.sin
local min = math.min
local max = math.max
local wipe = wipe
local tsort = table.sort
local format = string.format

-- Advanced Multi-Row Nameplate Aura Engine (SkomsPlateBuffs-style)
-- Supports Left, Right, Top 1..6 rows, Friendly single-row collapse,
-- modular borders & TidyPlates cropped wide icons, 12 PvP categories + MoP 5.4.8,
-- CLEU interrupt tracking, dispel/category glows, dual timers, swipes, blink/fade,
-- test mode, and a Glow Showcase preview popup.

NP.aura_advanced = NP.aura_advanced or {}
local ADV = NP.aura_advanced

local POLL_INTERVAL = 0.05
local SWIPE_SQUARE_TEX = "Interface\\AddOns\\DragonUI\\Textures\\Nameplates\\cooldown-square-swirl-edge"
local SWIPE_GRID = 15
local SWIPE_FRAMES = SWIPE_GRID * SWIPE_GRID
local SWIPE_CELL = 34 / 512
local SWIPE_BORDER = 1 / 512
local SWIPE_SPAN = 32 / 512

local WIDE_RATIO = 26.5 / 14.5
local WIDE_TEXCOORD = { 0.07, 0.93, 0.23, 0.77 }

local ROW_KEYS = { "left", "right", "top1", "top2", "top3", "top4", "top5", "top6" }
local TOP_ROW_KEYS = { "top1", "top2", "top3", "top4", "top5", "top6" }

-- Active simulated interrupt debuffs: [destGUID] = { ... }
local activeInterrupts = {}
ADV._activeInterrupts = activeInterrupts

-- Test mode flag
ADV._testMode = false

-- ============================================================================
-- HELPERS
-- ============================================================================

local function GetAdvCfg(cfg)
    cfg = cfg or NP.config.GetCfg()
    return cfg and cfg.auraAdv
end

local function ResolveFontPath(fontKey)
    if fontKey == "roboto" then
        return C.TIDYPLATES_FONT
    elseif fontKey == "teen_bold" then
        return C.NC_FONT
    end
    local fonts = addon.Fonts
    if fonts then
        local map = C.NAMEPLATE_FONT_MAP
        if map and fontKey and map[fontKey] and fonts[map[fontKey]] then
            return fonts[map[fontKey]]
        end
        if fonts.PRIMARY then
            return fonts.PRIMARY
        end
    end
    return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

local function SafeSetFont(fs, path, size, flags)
    if not fs then return end
    size = max(6, floor((size or 10) + 0.5))
    flags = flags or "OUTLINE"
    if fs._advFontPath == path and fs._advFontSize == size and fs._advFontFlags == flags then
        return
    end
    if not fs:SetFont(path, size, flags) then
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags)
    end
    fs._advFontPath = path
    fs._advFontSize = size
    fs._advFontFlags = flags
end

local function FormatDuration(remaining, decimalThreshold, decimalPrecision, maxDuration)
    if not remaining or remaining <= 0 then
        return ""
    end
    if maxDuration and maxDuration > 0 and remaining > maxDuration then
        return ""
    end
    if remaining >= 3600 then
        return format("%dh", floor(remaining / 3600 + 0.5))
    elseif remaining >= 60 then
        return format("%dm", ceil(remaining / 60))
    end
    if decimalThreshold and decimalThreshold > 0 and remaining < decimalThreshold then
        if decimalPrecision == 2 then
            return format("%.2f", remaining)
        elseif decimalPrecision == 1 then
            return format("%.1f", remaining)
        end
    end
    return tostring(ceil(remaining))
end

local function GetRedToGreenColor(remaining, duration)
    if not duration or duration <= 0 then
        return 1, 1, 1
    end
    local ratio = min(1, max(0, remaining / duration))
    if ratio <= 0.5 then
        return 1, ratio * 2, 0.1
    else
        return (1 - ratio) * 2, 1, 0.1
    end
end

local function ResolveAdvTimerColor(adv, remaining, duration)
    local mode = adv and adv.timerColorMode
    if mode == "nc_green" then
        return 0.7, 1, 0
    elseif mode == "redToGreen" or (mode == nil and adv and adv.timerRedToGreen) then
        return GetRedToGreenColor(remaining, duration)
    end
    return 1, 1, 1
end

local function GetBorderSpec(borderStyle, isCropped, hasColor)
    if borderStyle == "none" then
        return nil
    elseif borderStyle == "nameplatecooldowns" then
        return C.NC_BORDER_TEX, 0, 1, 0, 1, 1
    elseif borderStyle == "thin" then
        return C.AURA_BORDER_TEX .. "ThinBorder", 4/64, 60/64, 4/64, 60/64, 1
    elseif borderStyle == "square" then
        return C.AURA_BORDER_TEX .. "SquareBorder", 4/64, 60/64, 4/64, 60/64, 1
    elseif borderStyle == "thinsquare" then
        return C.AURA_BORDER_TEX .. "ThinSquareBorder", 5/64, 59/64, 5/64, 59/64, 1
    elseif borderStyle == "tidyplates" then
        if hasColor then
            if isCropped then
                return C.TIDYPLATES_TEX .. "AuraFrameHighlightWide", 0/32, 30/32, 5/32, 23/32, 2
            end
            return C.TIDYPLATES_TEX .. "AuraFrameHighlightSquare", 6/32, 26/32, 5/32, 23/32, 2
        else
            if isCropped then
                return C.TIDYPLATES_TEX .. "AuraFrameWide", 1/32, 29/32, 6/32, 22/32, 1
            end
            return C.TIDYPLATES_TEX .. "AuraFrameSquare", 7/32, 25/32, 6/32, 22/32, 1
        end
    end
    return C.AURA_BORDER_TEX .. "DefaultBorder", 0.06, 0.94, 0.06, 0.94, 1
end

local function GetDispelTypeColor(aura, cfg)
    local colors = cfg and cfg.auraColors
    if not colors then
        return 0.8, 0.1, 0.1
    end
    if aura.isBuff then
        local c = colors.Buff
        if c then return c.r, c.g, c.b end
        return 0.35, 0.70, 1.00
    end
    local key = aura.debuffType
    if not key or key == "" or not colors[key] then
        key = "none"
    end
    local c = colors[key] or colors.none
    if c then return c.r, c.g, c.b end
    return 0.8, 0, 0
end

local function GetCategoryColor(category, adv)
    local catCfg = adv and adv.categories and adv.categories[category]
    if catCfg and catCfg.color then
        return catCfg.color.r, catCfg.color.g, catCfg.color.b
    end
    local def = AC and AC.DEFAULT_COLORS and AC.DEFAULT_COLORS[category]
    if def then
        return def.r, def.g, def.b
    end
    return 0.85, 0.85, 0.85
end

local function ResolveBorderColor(aura, cfg, adv)
    local mode = (cfg and cfg.debuffBorderColorMode) or "type"
    if mode == "off" then
        return 0.35, 0.35, 0.35, 0.9
    elseif mode == "custom" then
        local cc = cfg.debuffBorderCustomColor
        if cc then return cc.r, cc.g, cc.b, 1 end
        return 0.25, 0.25, 0.25, 1
    elseif mode == "category" then
        if aura.isInterrupt and adv and adv.interruptColor then
            local ic = adv.interruptColor
            return ic.r, ic.g, ic.b, 1
        end
        local r, g, b = GetCategoryColor(aura.category, adv)
        return r, g, b, 1
    end
    -- "type"
    local r, g, b = GetDispelTypeColor(aura, cfg)
    return r, g, b, 1
end

local function ResolveGlowColor(aura, cfg, adv, isDispel)
    if isDispel then
        local dc = adv and adv.dispelGlowColor
        if dc then return dc.r, dc.g, dc.b end
        return 0.2, 0.85, 1.0
    end
    local mode = (adv and adv.glowColorMode) or "category"
    if mode == "type" then
        return GetDispelTypeColor(aura, cfg)
    elseif mode == "category" then
        if aura.isInterrupt and adv and adv.interruptColor then
            local ic = adv.interruptColor
            return ic.r, ic.g, ic.b
        end
        return GetCategoryColor(aura.category, adv)
    end
    -- "default"
    local gc = adv and adv.glowCustomColor
    if gc then return gc.r, gc.g, gc.b end
    return 1.0, 0.82, 0.0
end

-- ============================================================================
-- NATIVE MoP 5.4.8 GLOW ENGINE (Zero external library dependencies)
-- Supports: border, pixel, shine (star4), button (IconAlert+Ants), proc
-- ============================================================================

local GLOW_ALERT_TEX  = "Interface\\SpellActivationOverlay\\IconAlert"
local GLOW_ANTS_TEX   = "Interface\\SpellActivationOverlay\\IconAlertAnts"
local GLOW_STAR_TEX   = "Interface\\Cooldown\\star4"
local GLOW_BORDER_TEX = "Interface\\Buttons\\UI-ActionButton-Border"

-- Exact Blizzard 5.4.8 IconAlertAnts sprite sheet (256x256, 48x48 per cell, 22 active frames)
local function SetAntsFrame(tex, frameIdx)
    local f = frameIdx % 22
    local col = f % 5
    local row = floor(f / 5)
    tex:SetTexCoord(
        (col * 48) / 256,
        ((col + 1) * 48) / 256,
        (row * 48) / 256,
        ((row + 1) * 48) / 256
    )
end

-- Place a single axis-aligned segment [u1, u2] on one side (0=Top, 1=Right, 2=Bottom, 3=Left)
local function PlaceSegmentOnSide(tex, parent, bw, bh, side, u1, u2, thickness)
    local segLen = u2 - u1
    if segLen <= 0.25 then
        tex:Hide()
        return
    end
    local hw, hh = bw * 0.5, bh * 0.5
    local mid = (u1 + u2) * 0.5
    tex:ClearAllPoints()
    if side == 0 then
        tex:SetSize(segLen, thickness)
        tex:SetPoint("CENTER", parent, "CENTER", -hw + mid, hh)
    elseif side == 1 then
        tex:SetSize(thickness, segLen)
        tex:SetPoint("CENTER", parent, "CENTER", hw, hh - mid)
    elseif side == 2 then
        tex:SetSize(segLen, thickness)
        tex:SetPoint("CENTER", parent, "CENTER", hw - mid, -hh)
    else
        tex:SetSize(thickness, segLen)
        tex:SetPoint("CENTER", parent, "CENTER", -hw, -hh + mid)
    end
    tex:Show()
end

-- Place a corner-wrapping pixel dash using a pair of textures (zero corner overshoot)
local function PlaceWrappedDash(segA, segB, parent, bw, bh, frac, dashLen, thickness)
    local perim = 2 * (bw + bh)
    if perim <= 0 then return end
    local maxSeg = min(bw, bh) - 0.5
    if maxSeg < 2 then maxSeg = 2 end
    local L = min(dashLen, maxSeg)
    local d = (frac % 1) * perim

    local side, u1, sideLen
    if d < bw then
        side, u1, sideLen = 0, d, bw
    elseif d < bw + bh then
        side, u1, sideLen = 1, d - bw, bh
    elseif d < 2 * bw + bh then
        side, u1, sideLen = 2, d - bw - bh, bw
    else
        side, u1, sideLen = 3, d - 2 * bw - bh, bh
    end

    local rem = sideLen - u1
    if L <= rem then
        PlaceSegmentOnSide(segA, parent, bw, bh, side, u1, u1 + L, thickness)
        segB:Hide()
    else
        PlaceSegmentOnSide(segA, parent, bw, bh, side, u1, sideLen, thickness)
        local nextSide = (side + 1) % 4
        PlaceSegmentOnSide(segB, parent, bw, bh, nextSide, 0, L - rem, thickness)
    end
end

-- Point (cx, cy) along the perimeter of (bw, bh) for orbiting star4 sparkles
local function PlaceStarOnPerimeter(tex, parent, bw, bh, frac, size)
    local perim = 2 * (bw + bh)
    if perim <= 0 then return end
    local d = (frac % 1) * perim
    local hw, hh = bw * 0.5, bh * 0.5
    local cx, cy
    if d < bw then
        cx, cy = -hw + d, hh
    elseif d < bw + bh then
        cx, cy = hw, hh - (d - bw)
    elseif d < 2 * bw + bh then
        cx, cy = hw - (d - bw - bh), -hh
    else
        cx, cy = -hw, -hh + (d - 2 * bw - bh)
    end
    tex:ClearAllPoints()
    tex:SetSize(size, size)
    tex:SetPoint("CENTER", parent, "CENTER", cx, cy)
end

local function EnsureBuiltinGlow(icon)
    if icon._glowInit then return end
    local gl = icon.glowLayer

    -- 1. Soft Border Glow (Skoms-style UI-ActionButton-Border)
    local borderHalo = gl:CreateTexture(nil, "OVERLAY")
    borderHalo:SetTexture(GLOW_BORDER_TEX)
    borderHalo:SetBlendMode("ADD")
    borderHalo:SetPoint("CENTER", gl, "CENTER", 0, 0)
    borderHalo:Hide()

    -- 2. Pixel Glow: 8 corner-wrapping dashes (2 segments each = 16 textures)
    local pixelSegs = {}
    for i = 1, 16 do
        local t = gl:CreateTexture(nil, "OVERLAY")
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        t:SetBlendMode("ADD")
        t:Hide()
        pixelSegs[i] = t
    end

    -- 3. Autocast Shine: 4 orbiting groups x 4 star4 sparkles = 16 textures
    local sparks = {}
    for i = 1, 16 do
        local s = gl:CreateTexture(nil, "OVERLAY")
        s:SetTexture(GLOW_STAR_TEX)
        s:SetBlendMode("ADD")
        s:Hide()
        sparks[i] = s
    end

    -- 4. Blizzard MoP 5.4.8 ActionBarButtonSpellActivationAlert (IconAlert + IconAlertAnts)
    -- Exact layer stack: spark (BACKGROUND,0) -> innerGlow (ARTWORK,0) -> outerGlow (ARTWORK,1)
    -- -> outerGlowOver (ARTWORK,2) -> ants (OVERLAY,1), all under icon.textLayer.
    local alertSpark = gl:CreateTexture(nil, "BACKGROUND", nil, 0)
    alertSpark:SetTexture(GLOW_ALERT_TEX)
    alertSpark:SetTexCoord(0.00781250, 0.61718750, 0.00390625, 0.26953125)
    alertSpark:SetBlendMode("BLEND")
    alertSpark:SetPoint("CENTER", gl, "CENTER", 0, 0)
    alertSpark:Hide()

    local alertInner = gl:CreateTexture(nil, "ARTWORK", nil, 0)
    alertInner:SetTexture(GLOW_ALERT_TEX)
    alertInner:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
    alertInner:SetBlendMode("BLEND")
    alertInner:SetPoint("CENTER", gl, "CENTER", 0, 0)
    alertInner:Hide()

    local alertOuter = gl:CreateTexture(nil, "ARTWORK", nil, 1)
    alertOuter:SetTexture(GLOW_ALERT_TEX)
    alertOuter:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
    alertOuter:SetBlendMode("BLEND")
    alertOuter:SetPoint("CENTER", gl, "CENTER", 0, 0)
    alertOuter:Hide()

    local alertOuterOver = gl:CreateTexture(nil, "ARTWORK", nil, 2)
    alertOuterOver:SetTexture(GLOW_ALERT_TEX)
    alertOuterOver:SetTexCoord(0.00781250, 0.50781250, 0.53515625, 0.78515625)
    alertOuterOver:SetBlendMode("BLEND")
    alertOuterOver:SetPoint("CENTER", gl, "CENTER", 0, 0)
    alertOuterOver:Hide()

    local alertAnts = gl:CreateTexture(nil, "OVERLAY", nil, 1)
    alertAnts:SetTexture(GLOW_ANTS_TEX)
    alertAnts:SetBlendMode("BLEND")
    alertAnts:SetPoint("CENTER", gl, "CENTER", 0, 0)
    SetAntsFrame(alertAnts, 0)
    alertAnts:Hide()

    icon._glowInit = true
    icon._glowBorderHalo = borderHalo
    icon._glowPixelSegs = pixelSegs
    icon._glowSparks = sparks
    icon._glowAlertInner = alertInner
    icon._glowAlertOuter = alertOuter
    icon._glowAlertOuterOver = alertOuterOver
    icon._glowAlertAnts = alertAnts
    icon._glowAlertSpark = alertSpark
end

local function HideBuiltinGlow(icon)
    if not icon or not icon._glowInit then return end
    if icon._glowBorderHalo then icon._glowBorderHalo:Hide() end
    if icon._glowPixelSegs then
        for i = 1, 16 do icon._glowPixelSegs[i]:Hide() end
    end
    if icon._glowSparks then
        for i = 1, 16 do icon._glowSparks[i]:Hide() end
    end
    if icon._glowAlertInner then icon._glowAlertInner:Hide() end
    if icon._glowAlertOuter then icon._glowAlertOuter:Hide() end
    if icon._glowAlertOuterOver then icon._glowAlertOuterOver:Hide() end
    if icon._glowAlertAnts then icon._glowAlertAnts:Hide() end
    if icon._glowAlertSpark then icon._glowAlertSpark:Hide() end
end

local function AnimateBuiltinGlow(icon, now)
    if not icon or not icon._glowBuiltin or not icon.glowLayer then return end
    local style = icon._glowActiveStyle
    local gl = icon.glowLayer
    local w = icon:GetWidth() or 24
    local h = icon:GetHeight() or 24

    if style == "border" or style == "button" then
        gl:SetAlpha(1)
        local wave = icon._glowPulse and (0.5 + 0.5 * sin(now * 4.5)) or 1
        if icon._glowAlertOuter then
            icon._glowAlertOuter:SetAlpha(icon._glowPulse and (0.55 + 0.45 * wave) or 0.90)
        end
        if icon._glowAlertOuterOver then
            icon._glowAlertOuterOver:SetAlpha(icon._glowPulse and (0.15 + 0.70 * wave) or 0.45)
        end
    elseif style == "pixel" then
        gl:SetAlpha(1)
        local segs = icon._glowPixelSegs
        if segs then
            local bw, bh = w + 2, h + 2
            local perim = 2 * (bw + bh)
            local dashLen = max(4, min(min(bw, bh) - 2, floor(perim / 16 + 0.5)))
            local base = (now * 0.25) % 1
            for i = 1, 8 do
                PlaceWrappedDash(segs[i * 2 - 1], segs[i * 2], gl, bw, bh, base + (i - 1) / 8, dashLen, 2)
            end
        end
    elseif style == "shine" then
        gl:SetAlpha(1)
        local sparks = icon._glowSparks
        if sparks then
            local bw, bh = w + 2, h + 2
            local base = (now * 0.28) % 1
            local baseStar = max(7, floor(min(w, h) * 0.48 + 0.5))
            local s1 = baseStar
            local s2 = max(5, floor(baseStar * 0.74 + 0.5))
            local s3 = max(4, floor(baseStar * 0.52 + 0.5))
            local s4 = max(3, floor(baseStar * 0.34 + 0.5))
            for gIdx = 0, 3 do
                local head = base + gIdx * 0.25
                PlaceStarOnPerimeter(sparks[gIdx * 4 + 1], gl, bw, bh, head, s1)
                PlaceStarOnPerimeter(sparks[gIdx * 4 + 2], gl, bw, bh, head - 0.028, s2)
                PlaceStarOnPerimeter(sparks[gIdx * 4 + 3], gl, bw, bh, head - 0.056, s3)
                PlaceStarOnPerimeter(sparks[gIdx * 4 + 4], gl, bw, bh, head - 0.084, s4)
            end
        end
    elseif style == "proc" then
        gl:SetAlpha(1)
        local fw, fh = w * 1.4, h * 1.4
        local aw, ah = fw * 0.85, fh * 0.85
        local dt = now - (icon._procStartTime or 0)
        local spark = icon._glowAlertSpark
        local inner = icon._glowAlertInner
        local outer = icon._glowAlertOuter
        local over = icon._glowAlertOuterOver
        local ants = icon._glowAlertAnts

        if dt < 0.5 then
            -- Blizzard ActionBarButtonSpellActivationAlert intro animation (0.0s..0.5s)
            if spark then
                if dt < 0.2 then
                    local p = dt / 0.2
                    local s = 1.0 + 0.5 * p
                    spark:SetSize(fw * s, fh * s)
                    spark:SetAlpha(0.3 + 0.7 * p)
                    spark:Show()
                elseif dt < 0.4 then
                    local p = (dt - 0.2) / 0.2
                    local s = 1.5 - 0.5 * p
                    spark:SetSize(fw * s, fh * s)
                    spark:SetAlpha(1.0 - p)
                    spark:Show()
                else
                    spark:Hide()
                end
            end
            if inner then
                if dt < 0.3 then
                    local p = dt / 0.3
                    local s = 0.5 + 0.5 * p
                    inner:SetSize(fw * s, fh * s)
                    inner:SetAlpha(1)
                    inner:Show()
                else
                    local p = (dt - 0.3) / 0.2
                    inner:SetSize(fw, fh)
                    inner:SetAlpha(max(0, 1.0 - p))
                    inner:Show()
                end
            end
            if outer then
                if dt < 0.3 then
                    local p = dt / 0.3
                    local s = 2.0 - p
                    outer:SetSize(fw * s, fh * s)
                else
                    outer:SetSize(fw, fh)
                end
                outer:SetAlpha(1)
                outer:Show()
            end
            if over then
                if dt < 0.3 then
                    local p = dt / 0.3
                    local s = 2.0 - p
                    over:SetSize(fw * s, fh * s)
                    over:SetAlpha(1.0 - p)
                    over:Show()
                else
                    over:Hide()
                end
            end
            if ants then
                if dt < 0.3 then
                    ants:Hide()
                else
                    local p = (dt - 0.3) / 0.2
                    ants:SetSize(aw, ah)
                    ants:SetAlpha(min(1, p))
                    ants:Show()
                end
            end
        else
            -- Steady Blizzard action bar proc state: 1.4x outerGlow + 1.19x marching ants
            if spark then spark:Hide() end
            if inner then inner:Hide() end
            if over then over:Hide() end
            if outer then
                outer:SetSize(fw, fh)
                outer:SetAlpha(1)
                outer:Show()
            end
            if ants then
                ants:SetSize(aw, ah)
                ants:SetAlpha(1)
                ants:Show()
            end
        end

        -- Animate 22-frame IconAlertAnts loop at Blizzard's steady 30fps
        if ants and ants:IsShown() then
            local frame = floor(now * 30) % 22
            if icon._lastAntsFrame ~= frame then
                icon._lastAntsFrame = frame
                SetAntsFrame(ants, frame)
            end
        end
    end
end

local function ApplyIconGlow(icon, style, r, g, b, pulse)
    if not icon or not icon.glowLayer then return end
    if not style or style == "none" then
        HideBuiltinGlow(icon)
        icon._glowActiveStyle = nil
        icon._glowBuiltin = nil
        icon._glowPulse = nil
        icon._glowKey = nil
        icon._procStartTime = nil
        icon._lastAntsFrame = nil
        icon.glowLayer:SetAlpha(1)
        return
    end

    if style == "button" then
        style = "border"
    end

    local w = icon:GetWidth() or 24
    local h = icon:GetHeight() or 24
    local glowKey = format("%s:%d:%d:%.2f:%.2f:%.2f:%s", style, floor(w + 0.5), floor(h + 0.5), r, g, b, tostring(pulse == true))
    if icon._glowKey == glowKey then
        return
    end
    local prevStyle = icon._glowActiveStyle
    icon._glowKey = glowKey

    EnsureBuiltinGlow(icon)
    HideBuiltinGlow(icon)

    if style == "border" or style == "button" then
        -- Flashing outer border halo only: no inner washout, no rotating ants
        local outer = icon._glowAlertOuter
        local over = icon._glowAlertOuterOver
        outer:SetBlendMode("ADD")
        outer:SetDesaturated(false)
        outer:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
        outer:SetSize(w * 1.62, h * 1.62)
        outer:SetVertexColor(r, g, b, 0.95)
        outer:Show()
        over:SetBlendMode("ADD")
        over:SetDesaturated(false)
        over:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
        over:SetSize(w * 1.62, h * 1.62)
        over:SetVertexColor(min(1, r + 0.25), min(1, g + 0.25), min(1, b + 0.25), 0.70)
        over:Show()
    elseif style == "pixel" then
        local segs = icon._glowPixelSegs
        for i = 1, 16 do
            segs[i]:SetVertexColor(r, g, b, 1)
        end
    elseif style == "shine" then
        local sparks = icon._glowSparks
        for gIdx = 0, 3 do
            sparks[gIdx * 4 + 1]:SetVertexColor(min(1, r + 0.35), min(1, g + 0.35), min(1, b + 0.35), 1.0)
            sparks[gIdx * 4 + 2]:SetVertexColor(r, g, b, 0.85)
            sparks[gIdx * 4 + 3]:SetVertexColor(r, g, b, 0.60)
            sparks[gIdx * 4 + 4]:SetVertexColor(r, g, b, 0.35)
            sparks[gIdx * 4 + 1]:Show()
            sparks[gIdx * 4 + 2]:Show()
            sparks[gIdx * 4 + 3]:Show()
            sparks[gIdx * 4 + 4]:Show()
        end
    else
        -- proc: exact Blizzard MoP 5.4.8 ActionBarButtonSpellActivationAlert
        -- (1.4x outerGlow + 1.19x 22-frame IconAlertAnts marching dashes + 0.5s intro burst)
        local isBlizzGold = (r >= 0.90 and g >= 0.72 and g <= 0.92 and b <= 0.20)
        local spark = icon._glowAlertSpark
        local inner = icon._glowAlertInner
        local outer = icon._glowAlertOuter
        local over = icon._glowAlertOuterOver
        local ants = icon._glowAlertAnts

        spark:SetBlendMode("BLEND")
        inner:SetBlendMode("BLEND")
        outer:SetBlendMode("BLEND")
        over:SetBlendMode("BLEND")
        ants:SetBlendMode("BLEND")
        over:SetTexCoord(0.00781250, 0.50781250, 0.53515625, 0.78515625)

        if isBlizzGold then
            -- Untouched native Blizzard golden IconAlert + IconAlertAnts
            spark:SetDesaturated(false)
            spark:SetVertexColor(1, 1, 1, 1)
            inner:SetDesaturated(false)
            inner:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
            inner:SetVertexColor(1, 1, 1, 1)
            outer:SetDesaturated(false)
            outer:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
            outer:SetVertexColor(1, 1, 1, 1)
            over:SetDesaturated(false)
            over:SetVertexColor(1, 1, 1, 1)
            ants:SetDesaturated(false)
            ants:SetVertexColor(1, 1, 1, 1)
        else
            -- Custom/category/dispel color: white IconAlert slice + desaturated ants
            spark:SetDesaturated(true)
            spark:SetVertexColor(r, g, b, 1)
            inner:SetDesaturated(false)
            inner:SetTexCoord(0.00781250, 0.50781250, 0.53515625, 0.78515625)
            inner:SetVertexColor(r, g, b, 1)
            outer:SetDesaturated(false)
            outer:SetTexCoord(0.00781250, 0.50781250, 0.53515625, 0.78515625)
            outer:SetVertexColor(r, g, b, 1)
            over:SetDesaturated(false)
            over:SetVertexColor(r, g, b, 1)
            ants:SetDesaturated(true)
            ants:SetVertexColor(r, g, b, 1)
        end

        if prevStyle ~= "proc" or not icon._procStartTime then
            icon._procStartTime = GetTime()
        end
    end

    icon._glowActiveStyle = style
    icon._glowBuiltin = true
    icon._glowPulse = (pulse == true)
    icon._glowR, icon._glowG, icon._glowB = r, g, b
    icon._lastAntsFrame = nil
    AnimateBuiltinGlow(icon, GetTime())
end

-- ============================================================================
-- SWIPE HELPERS
-- ============================================================================

local function UpdateIconSwipe(icon, remaining, duration, style, alpha)
    if not icon._swipeFill then return end
    if not duration or duration <= 0 or not remaining or remaining <= 0 then
        icon._swipeFill:Hide()
        if icon._swipeEdge then icon._swipeEdge:Hide() end
        if icon._swipeRadial then icon._swipeRadial:Hide() end
        return
    end
    local progress = 1 - (remaining / duration)
    if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end

    if style == "radial" or style == "radial_clean" then
        icon._swipeFill:Hide()
        if icon._swipeEdge then icon._swipeEdge:Hide() end
        if icon._swipeRadial then
            local frame = floor(min(progress, 0.999999) * SWIPE_FRAMES)
            if icon._swipeRadialFrame ~= frame then
                icon._swipeRadialFrame = frame
                local left = (frame % SWIPE_GRID) * SWIPE_CELL + SWIPE_BORDER
                local top = floor(frame / SWIPE_GRID) * SWIPE_CELL + SWIPE_BORDER
                icon._swipeRadial:SetTexCoord(left, left + SWIPE_SPAN, top, top + SWIPE_SPAN)
            end
            if style == "radial_clean" then
                icon._swipeRadial:SetVertexColor(0, 0, 0, 1)
                icon._swipeRadial:SetAlpha(min(1, (alpha or 0.80) / (230 / 255)))
            else
                icon._swipeRadial:SetVertexColor(1, 1, 1, 1)
                icon._swipeRadial:SetAlpha(alpha or 0.80)
            end
            icon._swipeRadial:Show()
        end
    else
        -- "vertical" or "edge"
        if icon._swipeRadial then icon._swipeRadial:Hide() end
        local h = (icon:GetHeight() or 16) * progress
        icon._swipeFill:SetHeight(max(0.0001, h))
        icon._swipeFill:SetVertexColor(0, 0, 0, alpha or 0.80)
        icon._swipeFill:Show()
        if style == "edge" and icon._swipeEdge then
            icon._swipeEdge:ClearAllPoints()
            icon._swipeEdge:SetPoint("BOTTOMLEFT", icon._swipeFill, "BOTTOMLEFT", 0, -1)
            icon._swipeEdge:SetPoint("BOTTOMRIGHT", icon._swipeFill, "BOTTOMRIGHT", 0, -1)
            icon._swipeEdge:Show()
        elseif icon._swipeEdge then
            icon._swipeEdge:Hide()
        end
    end
end

-- ============================================================================
-- HOST & ICON POOL
-- ============================================================================

local function EnsureHost(plateData)
    if plateData.minaAdvAuraHost then
        return plateData.minaAdvAuraHost
    end
    local parent = plateData.visualRoot or plateData.plate
    if not parent then return nil end
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(1, 1)
    host:SetPoint("CENTER", parent, "CENTER", 0, 0)
    host:EnableMouse(false)
    host.icons = {}
    host._plateData = plateData
    plateData.minaAdvAuraHost = host
    plateData._depthDirty = true
    return host
end

local function AcquireIcon(host, index)
    local icon = host.icons[index]
    if icon then return icon end

    icon = CreateFrame("Frame", nil, host)
    icon:EnableMouse(false)

    icon.bg = icon:CreateTexture(nil, "BACKGROUND")
    icon.bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    icon.bg:SetVertexColor(0, 0, 0, 0.85)
    icon.bg:SetAllPoints(icon)

    icon.tex = icon:CreateTexture(nil, "ARTWORK")
    icon.tex:SetAllPoints(icon)

    -- Swipe overlay
    icon._swipeFill = icon:CreateTexture(nil, "OVERLAY")
    icon._swipeFill:SetTexture("Interface\\Buttons\\WHITE8x8")
    icon._swipeFill:SetVertexColor(0, 0, 0, 0.55)
    icon._swipeFill:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    icon._swipeFill:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, 0)
    icon._swipeFill:Hide()

    icon._swipeEdge = icon:CreateTexture(nil, "OVERLAY")
    icon._swipeEdge:SetTexture(C.AURA_BORDER_TEX .. "SwipeEdge")
    icon._swipeEdge:SetHeight(3)
    icon._swipeEdge:Hide()

    icon._swipeRadial = icon:CreateTexture(nil, "OVERLAY")
    icon._swipeRadial:SetAllPoints(icon)
    icon._swipeRadial:SetTexture(SWIPE_SQUARE_TEX)
    icon._swipeRadial:Hide()

    -- Border layer (+1)
    icon.borderLayer = CreateFrame("Frame", nil, icon)
    icon.borderLayer:SetAllPoints(icon)
    icon.borderTex = icon.borderLayer:CreateTexture(nil, "OVERLAY")
    icon.borderTex:SetAllPoints(icon.borderLayer)

    -- Glow layer (+2)
    icon.glowLayer = CreateFrame("Frame", nil, icon)
    icon.glowLayer:SetAllPoints(icon)

    -- Text layer (+3)
    icon.textLayer = CreateFrame("Frame", nil, icon)
    icon.textLayer:SetAllPoints(icon)

    local defaultFont = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

    icon.timerText = icon.textLayer:CreateFontString(nil, "OVERLAY")
    SafeSetFont(icon.timerText, defaultFont, 10, "OUTLINE")
    icon.timerText:SetJustifyH("CENTER")
    icon.timerText:SetJustifyV("MIDDLE")

    icon.stackText = icon.textLayer:CreateFontString(nil, "OVERLAY")
    SafeSetFont(icon.stackText, defaultFont, 10, "OUTLINE")
    icon.stackText:SetJustifyH("RIGHT")

    -- Alt timer below icon with dark backdrop
    icon.altTimerFrame = CreateFrame("Frame", nil, icon.textLayer)
    icon.altTimerFrame:SetPoint("TOP", icon, "BOTTOM", 0, -1)
    icon.altTimerBg = icon.altTimerFrame:CreateTexture(nil, "BACKGROUND")
    icon.altTimerBg:SetTexture("Interface\\Buttons\\WHITE8x8")
    icon.altTimerBg:SetAllPoints(icon.altTimerFrame)
    icon.altTimerText = icon.altTimerFrame:CreateFontString(nil, "OVERLAY")
    SafeSetFont(icon.altTimerText, defaultFont, 9, "OUTLINE")
    icon.altTimerText:SetPoint("CENTER", icon.altTimerFrame, "CENTER", 0, 0)
    icon.altTimerFrame:Hide()

    host.icons[index] = icon
    return icon
end

function ADV.ApplyFrameLevels(plateData, baseLevel, flat)
    local host = plateData and plateData.minaAdvAuraHost
    if not host then return end
    if flat == nil then
        flat = plateData._depthFlat == true
    end
    local base = baseLevel or (host.GetFrameLevel and host:GetFrameLevel()) or 0
    local iconLvl = flat and base or (base + 1)
    local borderLvl = flat and base or (base + 2)
    local glowLvl = flat and base or (base + 3)
    local textLvl = flat and base or (base + 4)
    for i = 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            if icon:GetFrameLevel() ~= iconLvl then
                icon:SetFrameLevel(iconLvl)
            end
            if icon.borderLayer and icon.borderLayer:GetFrameLevel() ~= borderLvl then
                icon.borderLayer:SetFrameLevel(borderLvl)
            end
            if icon.glowLayer and icon.glowLayer:GetFrameLevel() ~= glowLvl then
                icon.glowLayer:SetFrameLevel(glowLvl)
            end
            if icon.textLayer and icon.textLayer:GetFrameLevel() ~= textLvl then
                icon.textLayer:SetFrameLevel(textLvl)
            end
        end
    end
end

-- ============================================================================
-- PER-HOST POLLER (TIMERS, SWIPES, BLINK/FADE, PULSE GLOW)
-- ============================================================================

local function PollAdvHost(host, elapsed)
    local now = GetTime()
    local activeCount = host._activeCount or 0

    -- Animate built-in glow styles smoothly at full framerate
    for i = 1, activeCount do
        local icon = host.icons[i]
        if icon and icon:IsShown() and icon._glowBuiltin then
            AnimateBuiltinGlow(icon, now)
        end
    end

    host._pollElapsed = (host._pollElapsed or 0) + elapsed
    if host._pollElapsed < POLL_INTERVAL then return end
    host._pollElapsed = 0

    local cfg = NP.config.GetCfg()
    local adv = cfg and cfg.auraAdv
    if not adv then return end

    local anyExpired = false
    local isTarget = host._isTarget

    for i = 1, activeCount do
        local icon = host.icons[i]
        if icon and icon:IsShown() then
            local exp = icon._expiration
            local dur = icon._duration
            if exp and exp > 0 then
                local rem = exp - now
                if rem <= 0 then
                    anyExpired = true
                else
                    -- Primary timer
                    if adv.showTimer ~= false then
                        local txt = FormatDuration(rem, adv.timerDecimalThreshold, adv.timerDecimalPrecision, adv.timerMaxDuration)
                        if icon._lastTimerTxt ~= txt then
                            icon.timerText:SetText(txt)
                            icon._lastTimerTxt = txt
                        end
                        local r, g, b = ResolveAdvTimerColor(adv, rem, dur)
                        icon.timerText:SetTextColor(r, g, b)
                    end

                    -- Alt timer below icon
                    if adv.showAltTimer and icon.altTimerFrame then
                        local txt = FormatDuration(rem, adv.timerDecimalThreshold, adv.timerDecimalPrecision, adv.timerMaxDuration)
                        if txt ~= "" then
                            if icon._lastAltTxt ~= txt then
                                icon.altTimerText:SetText(txt)
                                icon._lastAltTxt = txt
                            end
                            local ar, ag, ab = ResolveAdvTimerColor(adv, rem, dur)
                            icon.altTimerText:SetTextColor(ar, ag, ab)
                            icon.altTimerFrame:Show()
                        else
                            icon.altTimerFrame:Hide()
                        end
                    end

                    -- Swipe
                    if adv.showSwipe ~= false and (not adv.swipeTargetOnly or isTarget) then
                        UpdateIconSwipe(icon, rem, dur, adv.swipeStyle or "vertical", adv.swipeAlpha or 0.80)
                    end

                    -- Blink & Fade expiration animations
                    local alpha = 1
                    if adv.fadeEnabled and adv.fadeThreshold and rem <= adv.fadeThreshold then
                        local frac = rem / max(0.1, adv.fadeThreshold)
                        local minA = adv.fadeMinAlpha or 0.35
                        alpha = minA + (1 - minA) * frac
                    end
                    if adv.blinkEnabled and adv.blinkThreshold and rem <= adv.blinkThreshold then
                        local speed = adv.blinkSpeed or 4.0
                        local wave = 0.5 + 0.5 * sin(now * speed * 3.14159)
                        alpha = alpha * (0.35 + 0.65 * wave)
                    end
                    icon:SetAlpha(alpha)
                end
            else
                icon:SetAlpha(1)
            end
        end
    end

    if anyExpired and host._plateData then
        ADV.SyncPlate(host._plateData, nil, host._renderGUID)
    end
end

-- ============================================================================
-- TEST MODE SAMPLE AURAS
-- ============================================================================

local TEST_SAMPLES = {
    { spellId = 408,    category = "cc",            duration = 6,  stacks = 0, isBuff = false, debuffType = nil },
    { spellId = 2139,   category = "interrupt",     duration = 6,  stacks = 0, isBuff = false, debuffType = nil, isInterrupt = true },
    { spellId = 642,    category = "immunity",      duration = 8,  stacks = 0, isBuff = true,  debuffType = "Magic" },
    { spellId = 48792,  category = "defensive",     duration = 12, stacks = 0, isBuff = true,  debuffType = nil },
    { spellId = 31884,  category = "offensive",     duration = 20, stacks = 0, isBuff = true,  debuffType = "Magic" },
    { spellId = 122,    category = "root",          duration = 8,  stacks = 0, isBuff = false, debuffType = "Magic" },
    { spellId = 17,     category = "shield",        duration = 15, stacks = 0, isBuff = true,  debuffType = "Magic", isTestDispel = true },
    { spellId = 12294,  category = "healreduce",    duration = 10, stacks = 0, isBuff = false, debuffType = nil },
    { spellId = 1715,   category = "snare",         duration = 15, stacks = 0, isBuff = false, debuffType = nil },
    { spellId = 589,    category = "mydebuffs",     duration = 18, stacks = 3, isBuff = false, debuffType = "Magic", isMine = true },
    { spellId = 34914,  category = "mydebuffs",     duration = 14, stacks = 0, isBuff = false, debuffType = "Magic", isMine = true },
    { spellId = 1044,   category = "speed",         duration = 6,  stacks = 0, isBuff = true,  debuffType = "Magic", isTestDispel = true },
}

local function BuildTestAuras(now)
    local list = {}
    for i = 1, #TEST_SAMPLES do
        local s = TEST_SAMPLES[i]
        local name, _, tex = GetSpellInfo(s.spellId)
        local rem = s.duration - ((now % s.duration) * 0.65)
        if rem < 1.2 then rem = s.duration end
        list[#list + 1] = {
            spellId = s.spellId,
            name = name or ("Spell " .. s.spellId),
            texture = tex or "Interface\\Icons\\INV_Misc_QuestionMark",
            count = s.stacks,
            duration = s.duration,
            expiration = now + rem,
            debuffType = s.debuffType,
            isBuff = s.isBuff,
            isMine = s.isMine,
            isInterrupt = s.isInterrupt,
            isTestDispel = s.isTestDispel,
            forcedCategory = s.category,
        }
    end
    return list
end

-- ============================================================================
-- INTERRUPT HANDLER (CLEU SPELL_INTERRUPT)
-- ============================================================================

function ADV.HandleInterrupt(destGUID, spellId, extraSpellId, extraSpellName)
    spellId = type(spellId) == "number" and spellId or nil
    extraSpellId = type(extraSpellId) == "number" and extraSpellId or nil
    if not destGUID or not spellId then return end
    local cfg = NP.config.GetCfg()
    if not cfg or cfg.auraMode ~= "advanced" then return end
    local adv = cfg.auraAdv
    if not adv or adv.interruptsEnabled == false then return end

    local baseDur = (AC and AC.INTERRUPT_DURATIONS and AC.INTERRUPT_DURATIONS[spellId]) or 4
    local red = tonumber(adv.interruptDurationReduction) or 0
    if red < 0 then red = 0 elseif red > 30 then red = 30 end
    local dur = baseDur * (1 - red / 100)
    if dur <= 0.2 then return end

    local name, _, tex = GetSpellInfo(spellId)
    if not tex and extraSpellId then
        tex = select(3, GetSpellInfo(extraSpellId))
    end
    local now = GetTime()
    activeInterrupts[destGUID] = {
        spellId = spellId,
        name = name or extraSpellName or "Interrupt",
        texture = tex or "Interface\\Icons\\Ability_Kick",
        count = 0,
        duration = dur,
        expiration = now + dur,
        debuffType = "",
        isBuff = false,
        isMine = true,
        isInterrupt = true,
        forcedCategory = "interrupt",
    }

    local plateData = (NP.state.GUIDToPlate and NP.state.GUIDToPlate[destGUID])
        or (NP.auras and NP.auras.FindFallbackPlateForGUID and NP.auras.FindFallbackPlateForGUID(destGUID))
    if plateData and NP.gather and NP.gather.RefreshPlateAuras then
        NP.gather.RefreshPlateAuras(plateData, nil, "interrupt")
    end
end

-- ============================================================================
-- CORE SYNC & MULTI-ROW LAYOUT
-- ============================================================================

local function SortAuraEntries(a, b)
    if a.priority ~= b.priority then
        return a.priority > b.priority
    end
    local ea = a.expiration or 0
    local eb = b.expiration or 0
    if ea == 0 and eb ~= 0 then return false end
    if eb == 0 and ea ~= 0 then return true end
    return ea < eb
end

-- Top Row 1 (TidyPlates-style): strictly fixed order — never reorders on refresh or by scale.
local function SortTopRowFixed(a, b)
    if a.priority ~= b.priority then
        return a.priority > b.priority
    end
    if a.name ~= b.name then
        return (a.name or "") < (b.name or "")
    end
    return (a.spellId or 0) < (b.spellId or 0)
end

local rowBuckets = {}
for i = 1, #ROW_KEYS do
    rowBuckets[ROW_KEYS[i]] = {}
end

local function ShouldShowOnPlate(plateData, adv, isTarget)
    if ADV._testMode then
        return isTarget or not UnitExists("target")
    end
    if adv.combatOnly and not UnitAffectingCombat("player") then
        return false
    end
    if adv.targetOnly and not isTarget then
        return false
    end
    local reaction, ptype = NP.native_style.GetPlateReaction(plateData)
    if reaction == "FRIENDLY" and not adv.showOnFriendly then
        return false
    elseif reaction == "NEUTRAL" and not adv.showOnNeutral then
        return false
    elseif reaction == "HOSTILE" and not adv.showOnHostile then
        return false
    end
    if ptype == "PLAYER" and adv.showOnPlayers == false then
        return false
    elseif ptype ~= "PLAYER" and adv.showOnNPCs == false then
        return false
    end
    if adv.blacklistTotems and plateData._isTotemPlate then
        return false
    end
    return true
end

function ADV.HidePlate(plateData)
    local host = plateData and plateData.minaAdvAuraHost
    if not host then return end
    host:SetScript("OnUpdate", nil)
    host._activeCount = 0
    host._renderGUID = nil
    for i = 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            HideBuiltinGlow(icon)
            icon._glowKey = nil
            icon._glowBuiltin = nil
            icon._glowActiveStyle = nil
            icon._procStartTime = nil
            icon._lastAntsFrame = nil
            icon:Hide()
        end
    end
    host:Hide()
end

function ADV.SyncPlate(plateData, unit, guid)
    if not plateData then return end
    local cfg = NP.config.GetCfg()
    local adv = GetAdvCfg(cfg)
    if not cfg or not adv or cfg.showDebuffs == false or cfg.auraMode ~= "advanced" then
        ADV.HidePlate(plateData)
        return
    end

    local isTarget = NP.identity and NP.identity.IsTargetPlate and NP.identity.IsTargetPlate(plateData) or false
    if not ShouldShowOnPlate(plateData, adv, isTarget) then
        ADV.HidePlate(plateData)
        return
    end

    local host = EnsureHost(plateData)
    if not host then return end

    local now = GetTime()
    local playerGUID = UnitGUID("player")
    local reaction = NP.native_style.GetPlateReaction(plateData)
    local isFriendlyPlate = (reaction == "FRIENDLY")
    local rawAuras = nil

    if ADV._testMode and (isTarget or not UnitExists("target")) then
        rawAuras = BuildTestAuras(now)
    else
        if not guid then
            ADV.HidePlate(plateData)
            return
        end
        rawAuras = {}
        local cached = NP.state.PlateAuraCache and NP.state.PlateAuraCache[guid]
        if cached then
            for _, data in pairs(cached) do
                local exp = data.expiration
                if exp and (exp == 0 or exp > now) then
                    rawAuras[#rawAuras + 1] = data
                end
            end
        end
        -- Append simulated interrupt if still active
        local intr = activeInterrupts[guid]
        if intr then
            if intr.expiration > now and adv.interruptsEnabled ~= false then
                rawAuras[#rawAuras + 1] = intr
            else
                activeInterrupts[guid] = nil
            end
        end
    end

    if not rawAuras or #rawAuras == 0 then
        ADV.HidePlate(plateData)
        return
    end

    -- Clear row buckets
    for i = 1, #ROW_KEYS do
        wipe(rowBuckets[ROW_KEYS[i]])
    end

    local topRowCount = max(1, min(6, tonumber(adv.topRowCount) or 2))
    local overrides = adv.spellOverrides or {}
    local categories = adv.categories or {}
    local maxAuras = max(1, tonumber(adv.maxAuras) or 20)
    local totalAdded = 0

    for i = 1, #rawAuras do
        local data = rawAuras[i]
        local spellId = data.spellId
        local isBuff = data.isBuff == true
        local isMine = data.isMine == true or (data.casterGUID ~= nil and data.casterGUID == playerGUID)

        local ov = spellId and (overrides[tostring(spellId)] or overrides[spellId])
        local overrideShowMine = (ov and ov.mode == "show_mine")
        local overrideShowAll = (ov and ov.mode == "show")
        local overrideShow = overrideShowAll or (overrideShowMine and isMine)

        local skip = false
        if isBuff and adv.hideNoDurationBuffs and not overrideShow and (not data.expiration or data.expiration == 0) then
            skip = true
        end
        if (ov and ov.mode == "hide") or (overrideShowMine and not isMine) then
            skip = true
        end

        if not skip then
            local canDispel = (adv.dispelGlowEnabled == true)
                and not (ov and ov.glow == "off")
                and (
                    (ADV._testMode and data.isTestDispel == true)
                    or (AC and AC.CanPlayerDispel
                        and AC.CanPlayerDispel(data.debuffType, isBuff, not isFriendlyPlate, data.isStealable))
                )
                or false

            local category = data.forcedCategory
                or (AC and AC.ClassifyAura and AC.ClassifyAura(spellId, isBuff, isMine, data.debuffType, cfg))
                or (isBuff and "otherbuff" or (isMine and "mydebuffs" or nil))

            -- Ensure dispellable auras and explicit "Always Show" per-spell overrides
            -- are never silently dropped when they are not in AC.SPELLS.
            if not category and (canDispel or overrideShow) then
                category = isBuff and "otherbuff" or "mydebuffs"
            end

            if category then
                local catCfg = categories[category]
                local forcedShow = overrideShow or canDispel
                if forcedShow or (catCfg and catCfg.enabled ~= false) then
                    local rowKey = (ov and ov.row and ov.row ~= "inherit") and ov.row
                        or (catCfg and catCfg.row) or "top1"

                    -- Friendly single-row collapse
                    if isFriendlyPlate and adv.friendlySingleRow then
                        rowKey = "top1"
                    end

                    -- Clamp top rows above topRowCount down to topRowCount
                    local topIdx = rowKey:match("^top(%d+)$")
                    if topIdx and tonumber(topIdx) > topRowCount then
                        rowKey = "top" .. topRowCount
                    end

                    local rowCfg = adv.rows and adv.rows[rowKey]
                    if rowCfg and rowCfg.enabled ~= false and (not rowCfg.onlyMyDebuffs or (not isBuff and isMine) or overrideShow) then
                        local bucket = rowBuckets[rowKey]
                        if bucket then

                            local wantGlow = false
                            if ov and ov.glow == "on" then
                                wantGlow = true
                            elseif ov and ov.glow == "off" then
                                wantGlow = false
                            else
                                wantGlow = (catCfg and catCfg.glow == true) or false
                            end

                            local scale = (catCfg and catCfg.scale) or 1.0
                            if data.isInterrupt and adv.interruptScale then
                                scale = adv.interruptScale
                            end
                            if ov and ov.scale and ov.scale > 0 then
                                scale = ov.scale
                            end

                            local ovPriority = ov and tonumber(ov.priority)
                            local entryPriority
                            if ovPriority and ovPriority >= 1 and ovPriority <= 20 then
                                entryPriority = 200 - ovPriority
                            elseif ovPriority and ovPriority > 20 then
                                entryPriority = ovPriority
                            else
                                entryPriority = (catCfg and catCfg.priority) or 50
                            end
                            local spellName, fallbackTex
                            if spellId and GetSpellInfo then
                                spellName, _, fallbackTex = GetSpellInfo(spellId)
                            end
                            bucket[#bucket + 1] = {
                                spellId = spellId,
                                name = data.name or spellName or "",
                                texture = data.texture or fallbackTex,
                                count = data.count or 0,
                                expiration = data.expiration or 0,
                                duration = data.duration or 0,
                                debuffType = data.debuffType,
                                isBuff = isBuff,
                                isInterrupt = data.isInterrupt,
                                category = category,
                                priority = entryPriority,
                                scale = scale,
                                wantGlow = wantGlow,
                                canDispel = canDispel,
                            }
                        end
                    end
                end
            end
        end
    end

    -- Sort each bucket and lay out icons
    local hp = plateData.minaHp or plateData.plate
    local croppedEnabled = (cfg.debuffCroppedStyle == true)
    local croppedRows = adv.croppedRows
    local croppedTimerTidyPlates = adv.croppedTimerTidyPlates
    local sqBaseW = tonumber(adv.iconWidth) or 24
    local sqBaseH = tonumber(adv.iconHeight) or 24
    local wideBaseH = max(10, floor(sqBaseH * 0.65 + 0.5))
    local wideBaseW = floor(wideBaseH * WIDE_RATIO + 0.5)
    local zoom = tonumber(adv.iconZoom) or 0.08
    local defaultBorderStyle = cfg.debuffBorderStyle or "default"
    local borderColorMode = cfg.debuffBorderColorMode or "type"
    local borderHasColor = (borderColorMode ~= "off")
    local borderScale = tonumber(adv.borderScale) or 1.0
    local plateScaleMult = isTarget and (tonumber(adv.targetScale) or 1.0)
        or (isFriendlyPlate and (tonumber(adv.friendlyScale) or 0.9) or 1.0)

    local spacingX = tonumber(adv.rowSpacingX) or 2
    local spacingY = tonumber(adv.rowSpacingY) or 3
    local timerFontPath = ResolveFontPath(adv.timerFont or "primary")
    local timerFontSize = tonumber(adv.timerFontSize) or 11
    local timerAnchor = adv.timerAnchor or "CENTER"
    local timerOffX = tonumber(adv.timerOffsetX) or 0
    local timerOffY = tonumber(adv.timerOffsetY) or 0
    local stackFontSize = tonumber(adv.stackFontSize) or 10
    local stackAnchor = adv.stackAnchor or "BOTTOMRIGHT"
    local stackOffX = tonumber(adv.stackOffsetX) or 1
    local stackOffY = tonumber(adv.stackOffsetY) or -1
    local showAltTimer = (adv.showAltTimer == true)
    local altTimerFontSize = tonumber(adv.altTimerFontSize) or 9
    local altTimerBgAlpha = tonumber(adv.altTimerBgAlpha) or 0.65
    local altExtraH = showAltTimer and (altTimerFontSize + 4) or 0

    local iconIndex = 0
    local function ConfigureAndPlaceIcon(aura, rowScale, rowCropped, rowTidyTimer, rowBorderStyle)
        iconIndex = iconIndex + 1
        local icon = AcquireIcon(host, iconIndex)
        local finalScale = (aura.scale or 1.0) * (rowScale or 1.0) * plateScaleMult
        local baseW = rowCropped and wideBaseW or sqBaseW
        local baseH = rowCropped and wideBaseH or sqBaseH
        local w = max(8, floor(baseW * finalScale + 0.5))
        local h = max(8, floor(baseH * finalScale + 0.5))
        icon:SetSize(w, h)

        icon.tex:SetTexture(aura.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        if rowCropped then
            icon.tex:SetTexCoord(WIDE_TEXCOORD[1], WIDE_TEXCOORD[2], WIDE_TEXCOORD[3], WIDE_TEXCOORD[4])
        else
            icon.tex:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
        end

        -- Border (cropped to exact artwork bounds so it hugs both square and wide/cropped icons cleanly)
        local effectiveBorderStyle = rowBorderStyle or defaultBorderStyle
        local borderTexPath, bTcL, bTcR, bTcT, bTcB, bOverhang = GetBorderSpec(effectiveBorderStyle, rowCropped, borderHasColor)
        if borderTexPath then
            icon.borderTex:SetTexture(borderTexPath)
            icon.borderTex:SetTexCoord(bTcL, bTcR, bTcT, bTcB)
            if effectiveBorderStyle == "tidyplates" and not borderHasColor then
                icon.borderTex:SetVertexColor(1, 1, 1, 1)
            else
                local br, bg, bb, ba = ResolveBorderColor(aura, cfg, adv)
                icon.borderTex:SetVertexColor(br, bg, bb, ba)
            end
            local pad = (bOverhang or 1) + floor((borderScale - 1.0) * min(w, h) * 0.5 + 0.5)
            icon.borderTex:ClearAllPoints()
            icon.borderTex:SetPoint("TOPLEFT", icon.borderLayer, "TOPLEFT", -pad, pad)
            icon.borderTex:SetPoint("BOTTOMRIGHT", icon.borderLayer, "BOTTOMRIGHT", pad, -pad)
            icon.borderTex:Show()
        else
            icon.borderTex:Hide()
        end

        -- Glow (Dispel glow overrides category glow when enabled)
        if aura.canDispel and adv.dispelGlowEnabled then
            local dStyle = adv.dispelGlowStyle
            if not dStyle or dStyle == "same" then
                dStyle = adv.glowStyle
            end
            if dStyle and dStyle ~= "none" then
                local gr, gg, gb = ResolveGlowColor(aura, cfg, adv, true)
                ApplyIconGlow(icon, dStyle, gr, gg, gb, adv.glowPulse)
            else
                ApplyIconGlow(icon, "none")
            end
        elseif aura.wantGlow and adv.glowStyle and adv.glowStyle ~= "none" then
            local gr, gg, gb = ResolveGlowColor(aura, cfg, adv, false)
            ApplyIconGlow(icon, adv.glowStyle, gr, gg, gb, adv.glowPulse)
        else
            ApplyIconGlow(icon, "none")
        end

        -- Timer text
        icon._expiration = aura.expiration
        icon._duration = aura.duration
        icon._lastTimerTxt = nil
        icon._lastAltTxt = nil

        if adv.showTimer ~= false and aura.expiration and aura.expiration > 0 then
            SafeSetFont(icon.timerText, timerFontPath, max(7, floor(timerFontSize * finalScale + 0.5)), "OUTLINE")
            icon.timerText:ClearAllPoints()
            if rowTidyTimer then
                icon.timerText:SetJustifyH("RIGHT")
                icon.timerText:SetShadowOffset(1, -1)
                icon.timerText:SetShadowColor(0, 0, 0, 1)
                icon.timerText:SetPoint("RIGHT", icon, "TOPRIGHT", 0, 1)
            else
                icon.timerText:SetJustifyH("CENTER")
                icon.timerText:SetShadowOffset(0, 0)
                icon.timerText:SetPoint(timerAnchor, icon, timerAnchor, timerOffX, timerOffY)
            end
            local rem = aura.expiration - now
            local txt = FormatDuration(rem, adv.timerDecimalThreshold, adv.timerDecimalPrecision, adv.timerMaxDuration)
            icon.timerText:SetText(txt)
            icon._lastTimerTxt = txt
            local tr, tg, tb = ResolveAdvTimerColor(adv, rem, aura.duration)
            icon.timerText:SetTextColor(tr, tg, tb)
            icon.timerText:Show()
        else
            icon.timerText:SetText("")
            icon.timerText:Hide()
        end

        -- Alt timer below icon
        if showAltTimer and aura.expiration and aura.expiration > 0 then
            SafeSetFont(icon.altTimerText, timerFontPath, altTimerFontSize, "OUTLINE")
            icon.altTimerFrame:SetSize(w, altTimerFontSize + 3)
            icon.altTimerBg:SetVertexColor(0, 0, 0, altTimerBgAlpha)
            local rem = aura.expiration - now
            local txt = FormatDuration(rem, adv.timerDecimalThreshold, adv.timerDecimalPrecision, adv.timerMaxDuration)
            icon.altTimerText:SetText(txt)
            icon._lastAltTxt = txt
            local ar, ag, ab = ResolveAdvTimerColor(adv, rem, aura.duration)
            icon.altTimerText:SetTextColor(ar, ag, ab)
            if txt ~= "" then
                icon.altTimerFrame:Show()
            else
                icon.altTimerFrame:Hide()
            end
        else
            icon.altTimerFrame:Hide()
        end

        -- Stacks
        if adv.showStacks ~= false and aura.count and aura.count > 1 then
            SafeSetFont(icon.stackText, timerFontPath, max(7, floor(stackFontSize * finalScale + 0.5)), "OUTLINE")
            icon.stackText:ClearAllPoints()
            icon.stackText:SetPoint(stackAnchor, icon, stackAnchor, stackOffX, stackOffY)
            icon.stackText:SetText(tostring(aura.count))
            icon.stackText:Show()
        else
            icon.stackText:SetText("")
            icon.stackText:Hide()
        end

        -- Swipe
        if adv.showSwipe ~= false and (not adv.swipeTargetOnly or isTarget) and aura.expiration and aura.expiration > 0 then
            UpdateIconSwipe(icon, aura.expiration - now, aura.duration, adv.swipeStyle or "vertical", adv.swipeAlpha or 0.80)
        else
            icon._swipeFill:Hide()
            icon._swipeEdge:Hide()
            icon._swipeRadial:Hide()
        end

        icon:SetAlpha(1)
        icon:Show()
        return icon, w, h
    end

    -- Helper to lay out a horizontal row of icons
    local function LayoutRow(rowKey, anchorFrame, anchorPt, relPt, baseOffX, baseOffY, defaultGrow)
        local bucket = rowBuckets[rowKey]
        if not bucket or #bucket == 0 then return 0 end
        local rowCfg = adv.rows and adv.rows[rowKey]
        if not rowCfg or rowCfg.enabled == false then return 0 end

        tsort(bucket, (rowKey == "top1") and SortTopRowFixed or SortAuraEntries)
        local limit = min(#bucket, tonumber(rowCfg.iconsPerRow) or 6)
        local rowScale = tonumber(rowCfg.iconScale) or 1.0
        local rowCropped = croppedEnabled and (not croppedRows or croppedRows[rowKey] ~= false)
        local rowTidyTimer = (croppedTimerTidyPlates and croppedTimerTidyPlates[rowKey] == true)
        local rowBorderStyle = (rowCfg and rowCfg.borderStyle) or defaultBorderStyle
        local grow = rowCfg.grow or defaultGrow or "CENTER"
        local ox = (tonumber(rowCfg.offsetX) or 0) + (baseOffX or 0)
        local oy = (tonumber(rowCfg.offsetY) or 0) + (baseOffY or 0)

        local placed = {}
        local totalW = 0
        local maxH = 0

        for j = 1, limit do
            if totalAdded >= maxAuras then break end
            totalAdded = totalAdded + 1
            local icon, w, h = ConfigureAndPlaceIcon(bucket[j], rowScale, rowCropped, rowTidyTimer, rowBorderStyle)
            placed[#placed + 1] = { icon = icon, w = w, h = h }
            totalW = totalW + w + ((#placed > 1) and spacingX or 0)
            if h > maxH then maxH = h end
        end

        if #placed == 0 then return 0 end

        if grow == "LEFT" then
            local cursorX = 0
            for j = 1, #placed do
                local p = placed[j]
                p.icon:ClearAllPoints()
                p.icon:SetPoint("RIGHT", anchorFrame, relPt, ox - cursorX, oy)
                cursorX = cursorX + p.w + spacingX
            end
        elseif grow == "RIGHT" then
            local cursorX = 0
            for j = 1, #placed do
                local p = placed[j]
                p.icon:ClearAllPoints()
                p.icon:SetPoint("LEFT", anchorFrame, relPt, ox + cursorX, oy)
                cursorX = cursorX + p.w + spacingX
            end
        else
            -- CENTER
            local startX = -totalW * 0.5
            local cursorX = 0
            for j = 1, #placed do
                local p = placed[j]
                p.icon:ClearAllPoints()
                p.icon:SetPoint("BOTTOMLEFT", anchorFrame, relPt, ox + startX + cursorX, oy)
                cursorX = cursorX + p.w + spacingX
            end
        end

        return maxH + altExtraH
    end

    -- 1. Left & Right side rows anchored to health bar
    LayoutRow("left",  hp, "RIGHT", "LEFT",  0, 0, "LEFT")
    LayoutRow("right", hp, "LEFT",  "RIGHT", 0, 0, "RIGHT")

    -- 2. Stacked Top rows (top1..topN) above nameplate header / debuff anchor
    local topAnchor = (plateData.minaNameRow and plateData.minaNameRow:IsShown()
        and not NP.config.IsNameOverlayBar() and not NP.config.IsNameBelowBar())
        and plateData.minaNameRow or hp
    local baseDebuffX = tonumber(cfg.debuffOffsetX) or 0
    local baseDebuffY = tonumber(cfg.debuffOffsetY) or 0
    local comboVisible = not cfg.classResourceNoAuraGap
        and (plateData._comboHost and plateData._comboHost.IsShown and plateData._comboHost:IsShown() or false)
    local comboPos = cfg.classResourcePosition or "top"
    local stackedY = baseDebuffY
    if comboVisible then
        if comboPos == "top" then
            local topInset = (topAnchor == hp and NP.retail_chrome and NP.retail_chrome.GetTopInset and NP.config.IsRetailSkin())
                and NP.retail_chrome.GetTopInset() or 0
            stackedY = stackedY + 21 + topInset
        elseif comboPos == "barTop" and topAnchor == hp then
            stackedY = stackedY + 8
        end
    end

    for r = 1, topRowCount do
        local rKey = TOP_ROW_KEYS[r]
        local rowH = LayoutRow(rKey, topAnchor, "BOTTOM", "TOP", baseDebuffX, stackedY, "CENTER")
        if rowH > 0 then
            stackedY = stackedY + rowH + spacingY
        end
    end

    -- Hide unused pooled icons
    for i = iconIndex + 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            HideBuiltinGlow(icon)
            icon._glowKey = nil
            icon._glowBuiltin = nil
            icon._glowActiveStyle = nil
            icon._procStartTime = nil
            icon._lastAntsFrame = nil
            icon:Hide()
        end
    end

    host._activeCount = iconIndex
    host._renderGUID = guid
    host._isTarget = isTarget
    host._comboWasVisible = comboVisible
    host._comboPos = comboPos
    host._pollElapsed = 0

    if iconIndex > 0 then
        ADV.ApplyFrameLevels(plateData)
        host:SetScript("OnUpdate", PollAdvHost)
        host:Show()
    else
        host:SetScript("OnUpdate", nil)
        host:Hide()
    end
end

-- ============================================================================
-- TEST MODE API
-- ============================================================================

function ADV.SetTestMode(enabled)
    ADV._testMode = enabled and true or false
    if NP.engine and NP.engine.QueueMass and NP.engine.Callbacks then
        NP.engine.QueueMass(NP.engine.Callbacks.OnUpdateAuras)
    end
end

function ADV.IsTestMode()
    return ADV._testMode == true
end

-- ============================================================================
-- GLOW SHOWCASE POPUP (Live preview of all glow styles)
-- ============================================================================

local showcaseFrame = nil
local showcaseColorIdx = 1
local SHOWCASE_STYLES = {
    { key = "none",   label = "None",   spellId = 408 },
    { key = "border", label = "Border", spellId = 642 },
    { key = "pixel",  label = "Pixel",  spellId = 45438 },
    { key = "shine",  label = "Shine",  spellId = 31884 },
    { key = "proc",   label = "Proc",   spellId = 115078 },
}
local SHOWCASE_PALETTES = {
    { label = "Gold",   r = 1.00, g = 0.85, b = 0.10 },
    { label = "Red",    r = 1.00, g = 0.20, b = 0.20 },
    { label = "Cyan",   r = 0.25, g = 0.85, b = 1.00 },
    { label = "Green",  r = 0.25, g = 0.95, b = 0.40 },
    { label = "Purple", r = 0.85, g = 0.30, b = 1.00 },
}

local function ApplyShowcaseColors(f)
    local pal = SHOWCASE_PALETTES[showcaseColorIdx] or SHOWCASE_PALETTES[1]
    for i = 1, #f.previewIcons do
        local ic = f.previewIcons[i]
        ic._glowKey = nil
        ApplyIconGlow(ic, SHOWCASE_STYLES[i].key, pal.r, pal.g, pal.b, true)
    end
    if f.colorBtn then
        f.colorBtn:SetText("Color: " .. pal.label)
    end
end

function ADV.ToggleGlowShowcase()
    if showcaseFrame and showcaseFrame:IsShown() then
        showcaseFrame:Hide()
        return
    end
    if not showcaseFrame then
        local f = CreateFrame("Frame", "DragonUIGlowShowcaseFrame", UIParent)
        f:SetSize(368, 154)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        f:SetBackdropColor(0.08, 0.08, 0.10, 0.95)
        f:SetBackdropBorderColor(0.4, 0.4, 0.45, 1)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", f, "TOP", 0, -10)
        title:SetText("DragonUI — Glow Styles Preview (MoP 5.4.8)")

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)

        f.previewIcons = {}
        local startX = 33
        for i = 1, #SHOWCASE_STYLES do
            local st = SHOWCASE_STYLES[i]
            local icon = CreateFrame("Frame", nil, f)
            icon:SetSize(38, 38)
            icon:SetPoint("TOPLEFT", f, "TOPLEFT", startX + (i - 1) * 66, -42)
            icon.tex = icon:CreateTexture(nil, "ARTWORK")
            icon.tex:SetAllPoints(icon)
            icon.tex:SetTexture(select(3, GetSpellInfo(st.spellId)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            icon.glowLayer = CreateFrame("Frame", nil, icon)
            icon.glowLayer:SetAllPoints(icon)
            icon.glowLayer:SetFrameLevel(icon:GetFrameLevel() + 2)

            local lbl = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            lbl:SetPoint("TOP", icon, "BOTTOM", 0, -10)
            lbl:SetText(st.label)

            f.previewIcons[i] = icon
        end

        local colorBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        colorBtn:SetSize(120, 22)
        colorBtn:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
        colorBtn:SetScript("OnClick", function()
            showcaseColorIdx = (showcaseColorIdx % #SHOWCASE_PALETTES) + 1
            ApplyShowcaseColors(f)
        end)
        f.colorBtn = colorBtn

        ApplyShowcaseColors(f)

        f:SetScript("OnUpdate", function(self)
            local now = GetTime()
            for i = 1, #self.previewIcons do
                local ic = self.previewIcons[i]
                if ic._glowBuiltin then
                    AnimateBuiltinGlow(ic, now)
                end
            end
        end)

        showcaseFrame = f
    end
    showcaseFrame:Show()
end
