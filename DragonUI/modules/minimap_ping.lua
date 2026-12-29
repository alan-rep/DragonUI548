-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)

local label
local fallbackFrame
local fadeStart, fadeEnd

local HOLD_DURATION = 2.5
local FADE_DURATION = 0.75

local function enabled()
    local settings = addon.db and addon.db.profile.minimap
    return settings and settings.ping_sender ~= false and addon:IsModuleEnabled("minimap")
end

local function onFallbackUpdate(self)
    local now = GetTime()
    if now < fadeStart then
        return
    end
    if now >= fadeEnd then
        self:SetScript("OnUpdate", nil)
        self:Hide()
        if label then label:SetText("") end
        return
    end
    local remaining = (fadeEnd - now) / FADE_DURATION
    self:SetAlpha(remaining > 0 and remaining or 0)
end

local function ensureLabel()
    if label then
        return label
    end
    if MinimapPing then
        -- 3.3.5a: attach directly to MinimapPing so it fades and hides along with it.
        label = MinimapPing:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("TOP", MinimapPing, "CENTER", 0, -12)
        return label
    end
    -- MoP 5.4.8+: MinimapPing frame was removed from globals; host our own fading label on Minimap.
    if not Minimap then
        return nil
    end
    fallbackFrame = CreateFrame("Frame", nil, Minimap)
    fallbackFrame:SetFrameStrata("HIGH")
    fallbackFrame:SetSize(140, 16)
    fallbackFrame:SetPoint("BOTTOM", Minimap, "BOTTOM", 0, 8)
    fallbackFrame:Hide()
    label = fallbackFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", fallbackFrame, "CENTER", 0, 0)
    return label
end

local function onPing(_, _, unit)
    if not (unit and enabled()) or UnitIsUnit(unit, "player") then
        if label then label:SetText("") end
        if fallbackFrame then
            fallbackFrame:SetScript("OnUpdate", nil)
            fallbackFrame:Hide()
        end
        return
    end
    local fs = ensureLabel()
    if not fs then return end
    local _, class = UnitClass(unit)
    local color = class and RAID_CLASS_COLORS[class] or NORMAL_FONT_COLOR
    fs:SetText(UnitName(unit))
    fs:SetTextColor(color.r, color.g, color.b)
    if fallbackFrame then
        local now = GetTime()
        fadeStart = now + HOLD_DURATION
        fadeEnd = fadeStart + FADE_DURATION
        fallbackFrame:SetAlpha(1)
        fallbackFrame:Show()
        fallbackFrame:SetScript("OnUpdate", onFallbackUpdate)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("MINIMAP_PING")
events:SetScript("OnEvent", onPing)
