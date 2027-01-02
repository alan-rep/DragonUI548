-- Copyright (c) 2026 DragonUI548. Retail-styled Encounter Warnings (Critical / Medium / Minor) for MoP 5.4.8.

local addon = select(2, ...)
local BM = addon.BossMods
if not BM then return end

local L        = addon.L
local setShown = BM.SetShown
local setAtlas = BM.SetAtlas
local cropIcon = BM.CropIcon

local FONT = (addon.Fonts and addon.Fonts.FRIZ) or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local DEFAULT_DURATION = 3.2

local TIERS = {
    { key = "Critical", widget = "bossmods_warn_critical", w = 600, h = 48, fontH = 24, y = -90,
      label = L["Boss Warning - Critical"] or "Boss Warning - Critical" },
    { key = "Medium",   widget = "bossmods_warn_medium",   w = 550, h = 36, fontH = 20, y = -142,
      label = L["Boss Warning - Medium"] or "Boss Warning - Medium" },
    { key = "Minor",    widget = "bossmods_warn_minor",    w = 500, h = 36, fontH = 18, y = -184,
      label = L["Boss Warning - Minor"] or "Boss Warning - Minor" },
}
BM.WARNING_TIERS = TIERS

local GOLD = { 1, 0.82, 0 }
local COLORS = {
    red    = { 1, 0.2, 0.2 },
    orange = { 1, 0.55, 0 },
    yellow = { 1, 1, 0.1 },
    green  = { 0.3, 1, 0.3 },
    blue   = { 0.3, 0.7, 1 },
    cyan   = { 0.3, 1, 1 },
    purple = { 0.7, 0.4, 1 },
    white  = { 1, 1, 1 },
    gold   = GOLD,
}

local function rgb(c)
    if type(c) == "string" then
        local t = COLORS[c] or GOLD
        return t[1], t[2], t[3]
    end
    return GOLD[1], GOLD[2], GOLD[3]
end

local frames = {}

local function getWarnCfg()
    local m = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.bossmods
    return m or {}
end

local function makeIcon(view)
    local ic = CreateFrame("Frame", nil, view)
    ic:SetSize(30, 30)
    local tex = ic:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(ic)
    cropIcon(tex)
    ic.tex = tex

    local ov = ic:CreateTexture(nil, "OVERLAY")
    setAtlas(ov, "UI-HUD-CoolDownManager-IconOverlay")
    ov:SetPoint("TOPLEFT", tex, "TOPLEFT", -6, 6)
    ov:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 6, -7)
    ic:Hide()
    return ic
end

local function onUpdate(self)
    if not self._expires then
        if not (self._editing or (self.HideAnim and self.HideAnim:IsPlaying())) then
            self.View.LeftIcon:Hide()
            self.View.RightIcon:Hide()
            self:Hide()
        end
        return
    end
    local view = self.View
    if BM.NeedsAlphaRestore(view) and not ((self.ShowAnim and self.ShowAnim:IsPlaying()) or (self.HideAnim and self.HideAnim:IsPlaying())) then
        BM.ApplyAlpha(view, 1)
    end
    if GetTime() < self._expires then return end
    self._expires = nil
    if self.HideAnim then
        BM.StopAnim(self.HideAnim)
        self.HideAnim:Play()
    else
        self:Hide()
    end
end

local function applyPosition(f, t)
    if addon.EditorMode and addon.EditorMode:IsActive() and f._anchor:GetNumPoints() > 0 then
        return
    end
    local widgets = addon.db and addon.db.profile and addon.db.profile.widgets
    local cfg = widgets and widgets[t.widget]
    local anchor = (cfg and cfg.anchor) or "TOP"
    local posX = (cfg and cfg.posX) or 0
    local posY = (cfg and cfg.posY) or t.y
    f._anchor:ClearAllPoints()
    f._anchor:SetPoint(anchor, UIParent, anchor, posX, posY)
end

local function makeFrame(t)
    local anchor = addon.CreateUIFrame(t.w, t.h, "BossModsWarn" .. t.key)

    local f = CreateFrame("Frame", "DragonUI_BossWarn_" .. t.key, UIParent)
    f:SetSize(t.w, t.h)
    f:SetPoint("CENTER", anchor, "CENTER", 0, 0)
    f:SetFrameStrata("HIGH")
    f._anchor = anchor
    f._tier = t
    f._key = t.key
    f._label = t.label
    f._baseIcon = 30
    f:Hide()
    f:SetScript("OnUpdate", onUpdate)

    local view = CreateFrame("Frame", nil, f)
    view:SetPoint("CENTER")
    view:SetSize(t.w, t.h)
    f.View = view

    local text = view:CreateFontString(nil, "OVERLAY")
    if not text:SetFont(FONT, t.fontH, "OUTLINE") then
        text:SetFontObject("GameFontNormalLarge")
    end
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    text:SetTextColor(rgb(nil))
    text:SetJustifyH("CENTER")
    text:SetJustifyV("MIDDLE")
    text:SetWordWrap(true)
    text:SetPoint("CENTER")
    view.Text = text

    view.LeftIcon  = makeIcon(view)
    view.RightIcon = makeIcon(view)
    view.LeftIcon:SetPoint("RIGHT", text, "LEFT", -20, 0)
    view.RightIcon:SetPoint("LEFT", text, "RIGHT", 20, 0)

    BM.SetAlphaChildren(view, view.LeftIcon, view.RightIcon)

    local SWING_Y, SPREAD, POP = 36, 10, 1.08
    local function placeRest()
        BM.ApplyAlpha(view, 1)
        view:SetScale(1)
        view:ClearAllPoints()
        view:SetPoint("CENTER", f, "CENTER", 0, 0)
        view.LeftIcon:ClearAllPoints()
        view.LeftIcon:SetPoint("RIGHT", view.Text, "LEFT", -20, 0)
        view.RightIcon:ClearAllPoints()
        view.RightIcon:SetPoint("LEFT", view.Text, "RIGHT", 20, 0)
    end
    local function placeStart()
        BM.ApplyAlpha(view, 0)
        view:SetScale(POP)
        view:ClearAllPoints()
        view:SetPoint("CENTER", f, "CENTER", 0, -SWING_Y)
        view.LeftIcon:ClearAllPoints()
        view.LeftIcon:SetPoint("RIGHT", view.Text, "LEFT", -20 - SPREAD, 0)
        view.RightIcon:ClearAllPoints()
        view.RightIcon:SetPoint("LEFT", view.Text, "RIGHT", 20 + SPREAD, 0)
    end
    f._placeRest = placeRest
    f._placeStart = placeStart

    local sin = view:CreateAnimationGroup()
    if sin.SetToFinalAlpha then sin:SetToFinalAlpha(true) end
    BM.AlphaAnim(sin, 0, 1, 0.20, nil, "OUT")
    BM.ScaleAnim(sin, 1 / POP, 0.20, nil, "OUT")
    local sv = sin:CreateAnimation("Translation")
    sv:SetOffset(0, SWING_Y)
    sv:SetDuration(0.32)
    if sv.SetSmoothing then sv:SetSmoothing("OUT") end
    BM.OnFinished(sin, placeRest)
    f.ShowAnim = sin

    local function iconSwing(icon, dx)
        local ag = icon:CreateAnimationGroup()
        local tr = ag:CreateAnimation("Translation")
        tr:SetOffset(dx, 0)
        tr:SetDuration(0.20)
        if tr.SetStartDelay then tr:SetStartDelay(0.08) end
        if tr.SetSmoothing then tr:SetSmoothing("OUT") end
        return ag
    end
    f.ShowAnimLeft  = iconSwing(view.LeftIcon,   SPREAD)
    f.ShowAnimRight = iconSwing(view.RightIcon, -SPREAD)

    local sout = view:CreateAnimationGroup()
    if sout.SetToFinalAlpha then sout:SetToFinalAlpha(true) end
    BM.AlphaAnim(sout, 1, 0, 0.20, nil, "IN")
    local ov = sout:CreateAnimation("Translation")
    ov:SetOffset(0, -18)
    ov:SetDuration(0.20)
    if ov.SetSmoothing then ov:SetSmoothing("IN") end
    BM.OnFinished(sout, function()
        f:Hide()
        BM.ApplyAlpha(view, 1)
        placeRest()
    end)
    f.HideAnim = sout

    applyPosition(f, t)

    if addon.RegisterEditableFrame then
        addon:RegisterEditableFrame({
            name = t.widget,
            frame = anchor,
            configPath = { "widgets", t.widget },
            editorVisible = function()
                return addon:IsModuleEnabled("bossmods") and getWarnCfg().showWarnings ~= false
            end,
            showTest = function() BM.SetWarningEditActive(t.key, true) end,
            hideTest = function() BM.SetWarningEditActive(t.key, false) end,
            onHide = function()
                applyPosition(f, t)
                BM.ApplyWarningConfig()
            end,
            module = BM,
        })
    end

    return f
end

local function frameFor(key)
    if frames[key] then return frames[key] end
    for _, t in ipairs(TIERS) do
        if t.key == key then
            frames[key] = makeFrame(t)
            return frames[key]
        end
    end
end
BM.WarningFrame = frameFor

function BM.EnsureWarningFrames()
    for _, t in ipairs(TIERS) do
        frameFor(t.key)
    end
    return frames
end

function BM.ApplyWarningConfig()
    local c = getWarnCfg()
    local sc = (tonumber(c.warningScale) or 100) / 100
    local op = (tonumber(c.opacity) or 100) / 100
    local showIcons = c.warningShowIcons ~= false

    for _, t in ipairs(TIERS) do
        local f = frames[t.key]
        if f then
            applyPosition(f, t)
            f:SetScale(sc)
            f._anchor:SetSize(t.w * sc, t.h * sc)
            if not showIcons then
                f.View.LeftIcon:Hide()
                f.View.RightIcon:Hide()
            end
            if not (f._editing or (f.ShowAnim and f.ShowAnim:IsPlaying())) then
                f:SetAlpha(op)
            end
        end
    end
end

function BM.HideAllWarnings()
    for _, t in ipairs(TIERS) do
        local f = frames[t.key]
        if f then
            f._expires = nil
            f._editing = false
            BM.StopAnim(f.ShowAnim)
            BM.StopAnim(f.HideAnim)
            f:Hide()
        end
    end
end

function BM.ShowWarning(key, text, color, icon, duration)
    if not BM.applied then return end
    local c = getWarnCfg()
    if c.showWarnings == false then return end

    local f = frameFor(key)
    if not f or not text or text == "" then return end
    if f._editing then return end
    f._expires = nil

    f.View.Text:SetText(text)
    f.View.Text:SetTextColor(rgb(color))
    if icon and c.warningShowIcons ~= false then
        f.View.LeftIcon.tex:SetTexture(icon)
        cropIcon(f.View.LeftIcon.tex)
        f.View.LeftIcon:Show()
        f.View.RightIcon.tex:SetTexture(icon)
        cropIcon(f.View.RightIcon.tex)
        f.View.RightIcon:Show()
    else
        f.View.LeftIcon:Hide()
        f.View.RightIcon:Hide()
    end

    local op = (tonumber(c.opacity) or 100) / 100
    BM.StopAnim(f.HideAnim)
    f:SetAlpha(op)
    BM.ApplyAlpha(f.View, 1)
    f:Show()
    f._placeStart()
    BM.StopAnim(f.ShowAnim)
    f.ShowAnim:Play()
    BM.StopAnim(f.ShowAnimLeft)
    f.ShowAnimLeft:Play()
    BM.StopAnim(f.ShowAnimRight)
    f.ShowAnimRight:Play()
    local d = (duration and duration > 0) and duration or DEFAULT_DURATION
    f._expires = GetTime() + d
end

local DBM_PERSONAL = { you = true, stack = true, bait = true, moveto = true, fades = true }

function BM.ShowWarningFromDBM(isSpecial, text, icon, announceType)
    local tier = isSpecial and "Critical"
        or (type(announceType) == "string" and DBM_PERSONAL[announceType] and "Medium")
        or "Minor"
    BM.ShowWarning(tier, text, nil, icon)
end

function BM.SetWarningEditActive(key, editing)
    local f = frameFor(key)
    if not f then return end
    f._editing = editing and true or false
    if f._editing then
        f._expires = nil
        BM.StopAnim(f.ShowAnim)
        BM.StopAnim(f.HideAnim)
        f._placeRest()
        f.View.Text:SetText(f._label or f._key)
        local ic = "Interface\\Icons\\Spell_Shadow_ShadowBolt"
        local withIcons = getWarnCfg().warningShowIcons ~= false
        f.View.LeftIcon.tex:SetTexture(ic)
        cropIcon(f.View.LeftIcon.tex)
        f.View.RightIcon.tex:SetTexture(ic)
        cropIcon(f.View.RightIcon.tex)
        setShown(f.View.LeftIcon, withIcons)
        setShown(f.View.RightIcon, withIcons)
        f.View.Text:SetTextColor(rgb(nil))
        BM.ApplyAlpha(f.View, 1)
        f:SetAlpha(1)
        f:Show()
    else
        f:Hide()
        local op = (tonumber(getWarnCfg().opacity) or 100) / 100
        f:SetAlpha(op)
    end
end
