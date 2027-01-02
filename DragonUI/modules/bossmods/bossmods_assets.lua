-- Copyright (c) 2026 DragonUI548. Retail-styled Boss Timers & Encounter Warnings for MoP 5.4.8.
-- Atlas definitions and widget helpers for BossMods (adapted for WoW 5.4.8).

local addon = select(2, ...)
addon.BossMods = addon.BossMods or {}
local BM = addon.BossMods

local PATH = "Interface\\AddOns\\DragonUI\\Textures\\BossMods\\"

local FILES = {
    TIMELINE = PATH .. "7389803-combattimeline.blp",
    PLATE    = PATH .. "7499559-damagemeters-background.blp",
    CDM      = PATH .. "6704514-ui-hud-cooldownmanager-iconoverlay.blp",
}

local ATLASES = {
    -- Rail & timeline FX (7389803-combattimeline.blp)
    ["combattimeline-line-left"]             = { file = FILES.TIMELINE, left = 0.694336, right = 0.882812, top = 0.000977, bottom = 0.014648 },
    ["combattimeline-line-right"]            = { file = FILES.TIMELINE, left = 0.694336, right = 0.882812, top = 0.016602, bottom = 0.030273 },
    ["combattimeline-line-shadow-vertical"]  = { file = FILES.TIMELINE, left = 0.000977, right = 0.056641, top = 0.058594, bottom = 0.750000 },
    ["combattimeline-line-shadow"]           = { file = FILES.TIMELINE, left = 0.000977, right = 0.692383, top = 0.000977, bottom = 0.056641 },
    ["combattimeline-line-icontrail"]        = { file = FILES.TIMELINE, left = 0.884766, right = 0.916016, top = 0.000977, bottom = 0.002930 },
    ["combattimeline-pip"]                   = { file = FILES.TIMELINE, left = 0.712891, right = 0.728516, top = 0.032227, bottom = 0.047852 },
    ["combattimeline-cooldown-divider"]      = { file = FILES.TIMELINE, left = 0.000977, right = 0.055664, top = 0.751953, bottom = 0.796875 },
    ["combattimeline-fx-deadlyglow-base"]    = { file = FILES.TIMELINE, left = 0.166016, right = 0.250000, top = 0.058594, bottom = 0.142578 },
    ["combattimeline-fx-deadlyglow-overlay"] = { file = FILES.TIMELINE, left = 0.251953, right = 0.335938, top = 0.058594, bottom = 0.142578 },
    ["combattimeline-fx-pause"]              = { file = FILES.TIMELINE, left = 0.423828, right = 0.507812, top = 0.058594, bottom = 0.142578 },
    ["combattimeline-fx-pause-icon"]         = { file = FILES.TIMELINE, left = 0.000977, right = 0.024414, top = 0.798828, bottom = 0.824219 },
    ["combattimeline-fx-queued"]             = { file = FILES.TIMELINE, left = 0.509766, right = 0.593750, top = 0.058594, bottom = 0.142578 },
    ["combattimeline-fx-queued-icon"]        = { file = FILES.TIMELINE, left = 0.694336, right = 0.710938, top = 0.032227, bottom = 0.048828 },
    ["combattimeline-fx-highlight"]          = { file = FILES.TIMELINE, left = 0.337891, right = 0.421875, top = 0.058594, bottom = 0.142578 },

    -- Bars-view background plate (7499559-damagemeters-background.blp)
    ["damagemeters-background"]              = { file = FILES.PLATE,    left = 0.001953, right = 0.302734, top = 0.003906, bottom = 0.582031 },

    -- Cooldown Manager shared icon/bar pieces (6704514-ui-hud-cooldownmanager-iconoverlay.blp)
    ["UI-HUD-CoolDownManager-IconOverlay"]   = { file = FILES.CDM,      left = 0.003906, right = 0.339844, top = 0.007812, bottom = 0.679688 },
    ["UI-HUD-CoolDownManager-Bar"]           = { file = FILES.CDM,      left = 0.347656, right = 0.832031, top = 0.171875, bottom = 0.250000 },
    ["UI-HUD-CoolDownManager-Bar-BG"]        = { file = FILES.CDM,      left = 0.347656, right = 0.863281, top = 0.007812, bottom = 0.156250 },
    ["UI-HUD-CoolDownManager-Bar-Pip"]       = { file = FILES.CDM,      left = 0.347656, right = 0.386719, top = 0.265625, bottom = 0.625000 },
}

function BM.SetShown(region, on)
    if not region then return end
    if on then region:Show() else region:Hide() end
end

function BM.ColorTexture(tex, r, g, b, a)
    if not tex then return end
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a)
    else
        tex:SetTexture(r, g, b, a)
    end
end

function BM.CropIcon(tex)
    if tex and tex.SetTexCoord then
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
end

function BM.GetAtlasRect(name)
    local a = ATLASES[name]
    if not a then return 0, 1, 0, 1 end
    return a.left, a.right, a.top, a.bottom
end

function BM.SetAtlas(tex, name)
    local a = tex and ATLASES[name]
    if not a then return false end
    tex:SetTexture(a.file)
    tex:SetTexCoord(a.left, a.right, a.top, a.bottom)
    return true
end

function BM.SetRailAtlas(tex, name, vertical)
    local a = tex and ATLASES[name]
    if not a then return false end
    tex:SetTexture(a.file)
    if vertical then
        tex:SetTexCoord(a.left, a.top, a.right, a.top, a.left, a.bottom, a.right, a.bottom)
    else
        tex:SetTexCoord(a.left, a.right, a.top, a.bottom)
    end
    return true
end

function BM.SetAtlasOnStatusBar(sb, name)
    local a = sb and ATLASES[name]
    if not a then
        sb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        return false
    end
    sb:SetStatusBarTexture(a.file)
    local fill = sb:GetStatusBarTexture()
    if fill then
        fill:SetTexCoord(a.left, a.right, a.top, a.bottom)
    end
    return true
end

-- Safe animation helpers for WoW 5.4.8 (avoiding SetTarget / self-Stop re-entry).
function BM.AlphaAnim(ag, from, to, dur, order, smoothing, startDelay)
    local a = ag:CreateAnimation("Alpha")
    a:SetDuration(dur)
    if order then a:SetOrder(order) end
    if startDelay and a.SetStartDelay then a:SetStartDelay(startDelay) end
    if smoothing and a.SetSmoothing then a:SetSmoothing(smoothing) end
    if a.SetFromAlpha and a.SetToAlpha then
        a:SetFromAlpha(from)
        a:SetToAlpha(to)
    elseif a.SetChange then
        a:SetChange(to - from)
    end
    return a
end

function BM.ScaleAnim(ag, to, dur, order, smoothing, endDelay)
    local a = ag:CreateAnimation("Scale")
    a:SetOrigin("CENTER", 0, 0)
    a:SetDuration(dur)
    if order then a:SetOrder(order) end
    if smoothing and a.SetSmoothing then a:SetSmoothing(smoothing) end
    if endDelay and a.SetEndDelay then a:SetEndDelay(endDelay) end
    a:SetScale(to, to)
    return a
end

function BM.StopAnim(ag)
    if not ag then return end
    if ag._duiFinishing then return end
    if ag.IsPlaying and not ag:IsPlaying() then return end
    ag:Stop()
end

function BM.OnFinished(ag, fn)
    ag:SetScript("OnFinished", function(self)
        self._duiFinishing = true
        pcall(fn, self)
        self._duiFinishing = nil
    end)
    return ag
end

function BM.SetAlphaChildren(frame, ...)
    frame._duiAlphaKids = { ... }
end

function BM.ApplyAlpha(region, a)
    if not region then return end
    region:SetAlpha(a)
    local kids = region._duiAlphaKids
    if kids then
        for _, kid in ipairs(kids) do
            if kid then kid:SetAlpha(a) end
        end
    end
end

function BM.NeedsAlphaRestore(region)
    if not region then return false end
    if (region:GetAlpha() or 1) < 1 then return true end
    local kids = region._duiAlphaKids
    if kids then
        for _, kid in ipairs(kids) do
            if kid and (kid:GetAlpha() or 1) < 1 then return true end
        end
    end
    return false
end

function BM.FadeIn(region, ag, alsoOnFinished)
    if ag.SetToFinalAlpha then ag:SetToFinalAlpha(true) end
    BM.OnFinished(ag, function()
        if alsoOnFinished then alsoOnFinished() end
        BM.ApplyAlpha(region, 1)
    end)
    return ag
end

function BM.PlayFadeIn(region, ag)
    BM.ApplyAlpha(region, 0)
    BM.StopAnim(ag)
    ag:Play()
end

function BM.FormatTime(t)
    if not t or t < 0 then t = 0 end
    if t < 1 then return string.format("%.1f", t) end
    if t < 60 then return string.format("%ds", math.floor(t + 0.5)) end
    local m = math.floor(t / 60)
    local s = math.floor(t % 60)
    if s > 0 then
        return string.format("%dm%ds", m, s)
    end
    return string.format("%dm", m)
end
