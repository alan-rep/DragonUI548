-- Copyright (c) 2026 DragonUI548. Retail-styled Boss Timers Event Icon assembly (MoP 5.4.8).

local addon = select(2, ...)
local BM = addon.BossMods
if not BM then return end

local setShown = BM.SetShown
local setAtlas = BM.SetAtlas
local cropIcon = BM.CropIcon

local LCG = LibStub and LibStub("LibCustomGlow-1.0", true)
local GLOW_FREQUENCY = 0.35

function BM.MakeEventIcon(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(35, 35)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(f)
    cropIcon(icon)
    f.IconTexture = icon

    local function makeBorder(atlas, hidden)
        local t = f:CreateTexture(nil, "OVERLAY", nil, 0)
        setAtlas(t, atlas)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", -7, 6)
        t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 7, -7)
        if hidden then t:Hide() end
        return t
    end

    f.NormalOverlay = makeBorder("UI-HUD-CoolDownManager-IconOverlay", false)
    f.DeadlyOverlay = makeBorder("combattimeline-fx-deadlyglow-base", true)
    f.PausedOverlay = makeBorder("combattimeline-fx-pause", true)
    f.QueuedOverlay = makeBorder("combattimeline-fx-queued", true)

    f.DeadlyGlow = f:CreateTexture(nil, "OVERLAY", nil, 1)
    setAtlas(f.DeadlyGlow, "combattimeline-fx-deadlyglow-overlay")
    f.DeadlyGlow:SetBlendMode("ADD")
    f.DeadlyGlow:SetPoint("TOPLEFT", f, "TOPLEFT", -7, 6)
    f.DeadlyGlow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 7, -7)
    f.DeadlyGlow:Hide()

    f.PausedIcon = f:CreateTexture(nil, "OVERLAY", nil, 1)
    setAtlas(f.PausedIcon, "combattimeline-fx-pause-icon")
    f.PausedIcon:SetSize(16, 16)
    f.PausedIcon:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    f.PausedIcon:Hide()

    -- One-shot entry highlight ring
    f.HighlightGlow = f:CreateTexture(nil, "OVERLAY", nil, 2)
    setAtlas(f.HighlightGlow, "combattimeline-fx-highlight")
    f.HighlightGlow:SetPoint("TOPLEFT", f, "TOPLEFT", -8, 7)
    f.HighlightGlow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 8, -8)
    f.HighlightGlow:SetAlpha(0)

    -- Sustained imminent gold glow (fallback when LibCustomGlow-1.0 is not installed)
    f.ImminentGlow = f:CreateTexture(nil, "OVERLAY", nil, 3)
    setAtlas(f.ImminentGlow, "combattimeline-fx-highlight")
    f.ImminentGlow:SetBlendMode("ADD")
    f.ImminentGlow:SetVertexColor(1, 0.82, 0.15, 1)
    f.ImminentGlow:SetPoint("TOPLEFT", f, "TOPLEFT", -9, 8)
    f.ImminentGlow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 9, -9)
    f.ImminentGlow:Hide()

    local glowAG = f.HighlightGlow:CreateAnimationGroup()
    if glowAG.SetToFinalAlpha then glowAG:SetToFinalAlpha(true) end
    BM.AlphaAnim(glowAG, 0, 0.75, 0.2, 1, "IN")
    BM.AlphaAnim(glowAG, 0.75, 0, 0.2, 2, "OUT")
    BM.OnFinished(glowAG, function() f.HighlightGlow:SetAlpha(0) end)
    f.HighlightGlowAnim = glowAG

    function f:SetEventIcon(iconPath)
        self.IconTexture:SetTexture(iconPath or "Interface\\Icons\\INV_Misc_QuestionMark")
        cropIcon(self.IconTexture)
    end

    function f:SetEventState(state)
        setShown(self.NormalOverlay, state == nil or state == "normal")
        setShown(self.DeadlyOverlay, state == "deadly")
        setShown(self.DeadlyGlow, state == "deadly")
        setShown(self.PausedOverlay, state == "paused")
        setShown(self.PausedIcon, state == "paused")
        setShown(self.QueuedOverlay, state == "queued")
    end

    function f:PlayHighlight()
        BM.StopAnim(self.HighlightGlowAnim)
        self.HighlightGlowAnim:Play()
    end

    function f:SetImminent(on)
        on = on and true or false
        if on == self._imminent then return end
        self._imminent = on
        if LCG and LCG.ButtonGlow_Start and LCG.ButtonGlow_Stop then
            if on then
                LCG.ButtonGlow_Start(self, nil, GLOW_FREQUENCY)
            else
                self:SetFlash(1)
                LCG.ButtonGlow_Stop(self)
            end
        else
            if on then
                self.ImminentGlow:SetAlpha(0.9)
                self.ImminentGlow:Show()
            else
                self.ImminentGlow:Hide()
                self.ImminentGlow:SetAlpha(0.9)
            end
        end
    end

    function f:SetFlash(a)
        if self._ButtonGlow then
            self._ButtonGlow:SetAlpha(a or 1)
        elseif self.ImminentGlow and self.ImminentGlow:IsShown() then
            self.ImminentGlow:SetAlpha((a or 1) * 0.9)
        end
    end

    return f
end
