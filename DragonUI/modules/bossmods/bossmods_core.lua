-- Copyright (c) 2026 DragonUI548. Retail-styled Boss Timers (Encounter Timeline & Bars) for MoP 5.4.8.

local addon = select(2, ...)
local BM = addon.BossMods
if not BM then return end

local L = addon.L

BM.initialized = false
BM.applied = false

if addon.RegisterModule then
    addon:RegisterModule("bossmods", BM,
        L["Boss Timers"] or "Boss Timers",
        L["Retail-style encounter timeline and boss warnings powered by DBM."],
        { lifecyclePrefix = "BossMods" })
end

local setShown    = BM.SetShown
local setAtlas    = BM.SetAtlas
local setRailAtlas = BM.SetRailAtlas
local colorTexture = BM.ColorTexture
local cropIcon    = BM.CropIcon
local stopAnim    = BM.StopAnim
local fmtTime     = BM.FormatTime

-- Bars view geometry
local ROW_W, ROW_H = 240, 28
local ICON_SZ      = 28
local SB_H         = 22
local ROW_GAP      = 3
local TIMER_COLOR  = { 0.80, 0.10, 0.10 }
local MAX_BARS     = 12

-- Timeline (rail) view geometry
local RAIL_H       = 426
local TL_ICON      = 35
local TL_WINDOW    = 12
local TL_HIGHLIGHT = 5
local TL_GROW      = 1.35
local TL_URGENT    = 1
local FLASH_HZ     = 4
local TICK_SECONDS = { 1, 3, 5, 7, 9, 11 }
local TICK_W, TICK_H = 10, 2
local TICK_COLOR   = { 0.30, 0.28, 0.25, 1.0 }
local QUEUE_MAX    = 5
local QUEUE_SLOT   = 38
local QUEUE_GAP    = 18
local FINISH_TIMEOUT = 1.0

BM.viewMode = "timeline"

local DEFAULTS = {
    viewType         = "timeline",
    orientation      = "vertical",
    iconDirection    = "right",
    flipHorizontal   = false,
    tooltipAnchor    = "cursor",
    iconSize         = 100,
    opacity          = 100,
    background       = 0,
    padding          = 2,
    barWidth         = 100,
    visibility       = "incombat",
    showTimer        = true,
    showSpellName    = false,
    showGlow         = true,
    scale            = 100,
    length           = 426,
    showWarnings     = true,
    warningScale     = 100,
    warningShowIcons = true,
    suppressDBM      = true,
}

local function cfg(key)
    local m = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.bossmods
    if m and m[key] ~= nil then return m[key] end
    return DEFAULTS[key]
end
BM.GetOpt = cfg

local function iconScale() return (tonumber(cfg("iconSize")) or 100) / 100 end
local function railLen() return tonumber(cfg("length")) or RAIL_H end
local function railWidth() return math.max(TL_ICON * iconScale(), 14) end
local function isVertical() return cfg("orientation") ~= "horizontal" end

local function nowEdge()
    local toward = (cfg("iconDirection") == "left") and "left" or "right"
    if isVertical() then return (toward == "right") and "BOTTOM" or "TOP" end
    return (toward == "right") and "RIGHT" or "LEFT"
end

local function along(dist)
    local edge = nowEdge()
    if edge == "BOTTOM" then return 0, dist
    elseif edge == "TOP" then return 0, -dist
    elseif edge == "LEFT" then return dist, 0
    else return -dist, 0 end
end

-- Forward declarations
local sizeBar, updateAnchorSize, layoutTrail

local editAnchor, anchor, rail
local activeCount = 0
local active, list, pool, finishing = {}, {}, {}, {}

local function applyAnchorPosition()
    if not editAnchor then return end
    if addon.EditorMode and addon.EditorMode:IsActive() and editAnchor:GetNumPoints() > 0 then
        return
    end
    local widgets = addon.db and addon.db.profile and addon.db.profile.widgets
    local w = widgets and widgets.bossmods
    local point = (w and w.anchor) or "RIGHT"
    local posX  = (w and w.posX) or -240
    local posY  = (w and w.posY) or 40
    editAnchor:ClearAllPoints()
    editAnchor:SetPoint(point, UIParent, point, posX, posY)
end

local function ensureAnchor()
    if anchor then return anchor end

    editAnchor = addon.CreateUIFrame(railWidth(), railLen(), "BossModsTimeline")
    applyAnchorPosition()

    anchor = CreateFrame("Frame", "DragonUI_BossModsAnchor", UIParent)
    anchor:SetPoint("CENTER", editAnchor, "CENTER", 0, 0)
    anchor:SetSize(railWidth(), railLen())
    anchor:SetFrameStrata("MEDIUM")

    anchor.barsPlate = anchor:CreateTexture(nil, "BACKGROUND")
    setAtlas(anchor.barsPlate, "damagemeters-background")
    anchor.barsPlate:Hide()

    anchor:SetScript("OnUpdate", function() BM._OnUpdate() end)
    updateAnchorSize()
    anchor:Hide()

    if addon.RegisterEditableFrame then
        addon:RegisterEditableFrame({
            name = "bossmods",
            frame = editAnchor,
            configPath = { "widgets", "bossmods" },
            editorVisible = function()
                return addon:IsModuleEnabled("bossmods")
            end,
            showTest = function() BM.SetEditActive(true) end,
            hideTest = function() BM.SetEditActive(false) end,
            onHide = function()
                applyAnchorPosition()
                BM.ApplyConfig()
            end,
            module = BM,
        })
    end

    return anchor
end

local PLATE_INSET = 6
local function layoutBarsPlate()
    local plate = anchor and anchor.barsPlate
    if not plate then return end
    if BM.viewMode ~= "bars" or #list == 0 then
        plate:Hide()
        return
    end
    local gap = tonumber(cfg("padding")) or ROW_GAP
    local w, h = 0, 0
    for i, bar in ipairs(list) do
        w = math.max(w, bar:GetWidth() or ROW_W)
        h = h + (bar:GetHeight() or ROW_H) + (i > 1 and gap or 0)
    end
    plate:ClearAllPoints()
    plate:SetPoint("TOPLEFT", anchor, "TOPLEFT", -PLATE_INSET, PLATE_INSET)
    plate:SetSize(w + PLATE_INSET * 2, h + PLATE_INSET * 2)
    plate:SetAlpha((tonumber(cfg("background")) or 0) / 100)
    plate:Show()
end

function updateAnchorSize()
    if not anchor then return end
    local w, h
    if BM.viewMode == "timeline" then
        if isVertical() then
            w, h = railWidth(), railLen()
        else
            w, h = railLen(), railWidth()
        end
    else
        local sc = iconScale()
        local ip = ICON_SZ * sc
        local bw = (tonumber(cfg("barWidth")) or 100) / 100
        w = ip + 4 + (ROW_W - ICON_SZ - 4) * bw
        h = math.max(ROW_H, ip)
    end
    anchor:SetSize(w, h)
    local sc = (tonumber(cfg("scale")) or 100) / 100
    anchor:SetScale(sc)
    if editAnchor then
        editAnchor:SetSize(w * sc, h * sc)
    end
end

local function refreshDriver()
    if not anchor then return end
    if not BM.applied then
        anchor:Hide()
        if rail then rail:Hide() end
        return
    end
    local always = cfg("visibility") == "always"
    local work = activeCount > 0 or #finishing > 0 or BM._editing or always
    setShown(anchor, work)
    if rail then
        setShown(rail, work and BM.viewMode == "timeline")
    end
end
BM.RefreshDriver = refreshDriver

-- ============================ Bars view =====================================

local function makeBar()
    local bar = CreateFrame("Frame", nil, anchor)
    bar:SetSize(ROW_W, ROW_H)

    bar.icon = bar:CreateTexture(nil, "ARTWORK")
    bar.icon:SetSize(ICON_SZ, ICON_SZ)
    bar.icon:SetPoint("LEFT", bar, "LEFT", 0, 0)
    cropIcon(bar.icon)

    bar.iconOverlay = bar:CreateTexture(nil, "OVERLAY")
    setAtlas(bar.iconOverlay, "UI-HUD-CoolDownManager-IconOverlay")
    bar.iconOverlay:SetPoint("TOPLEFT", bar.icon, "TOPLEFT", -6, 6)
    bar.iconOverlay:SetPoint("BOTTOMRIGHT", bar.icon, "BOTTOMRIGHT", 6, -7)

    local sb = CreateFrame("StatusBar", nil, bar)
    sb:SetHeight(SB_H)
    sb:SetMinMaxValues(0, 1)
    if not sb.SetReverseFill then sb.SetReverseFill = function() end end
    bar.sb = sb

    bar.barBG = sb:CreateTexture(nil, "BACKGROUND")
    setAtlas(bar.barBG, "UI-HUD-CoolDownManager-Bar-BG")
    bar.barBG:SetPoint("TOPLEFT", sb, "TOPLEFT", -2, 6)
    bar.barBG:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 6, -6)

    BM.SetAtlasOnStatusBar(sb, "UI-HUD-CoolDownManager-Bar")
    sb:SetStatusBarColor(TIMER_COLOR[1], TIMER_COLOR[2], TIMER_COLOR[3])

    bar.spark = sb:CreateTexture(nil, "OVERLAY")
    setAtlas(bar.spark, "UI-HUD-CoolDownManager-Bar-Pip")
    bar.spark:SetBlendMode("ADD")
    bar.spark:SetSize(10, SB_H + 16)
    local fillTex = sb:GetStatusBarTexture()
    if fillTex then bar.spark:SetPoint("CENTER", fillTex, "RIGHT", 0, 0) end

    bar.timeText = sb:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    bar.timeText:SetJustifyH("LEFT")
    bar.timeText:SetWordWrap(false)
    bar.timeText:SetShadowColor(0, 0, 0, 1)
    bar.timeText:SetShadowOffset(1, -1)
    bar.timeText:SetPoint("RIGHT", sb, "RIGHT", -5, 2)

    bar.label = sb:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    bar.label:SetJustifyH("LEFT")
    bar.label:SetJustifyV("MIDDLE")
    bar.label:SetWordWrap(false)
    bar.label:SetShadowColor(0, 0, 0, 1)
    bar.label:SetShadowOffset(1, -1)
    bar.label:SetPoint("LEFT", sb, "LEFT", 5, 0)
    bar.label:SetPoint("RIGHT", bar.timeText, "LEFT", -10, 0)

    bar.FinishAnim = bar:CreateAnimationGroup()
    if bar.FinishAnim.SetToFinalAlpha then bar.FinishAnim:SetToFinalAlpha(true) end
    BM.AlphaAnim(bar.FinishAnim, 1, 0, 0.30, nil, "IN")
    local slide = bar.FinishAnim:CreateAnimation("Translation")
    slide:SetOffset(-40, 0)
    slide:SetDuration(0.30)
    if slide.SetSmoothing then slide:SetSmoothing("IN") end
    BM.OnFinished(bar.FinishAnim, function(self) if self._done then self._done() end end)

    bar.CancelAnim = bar:CreateAnimationGroup()
    if bar.CancelAnim.SetToFinalAlpha then bar.CancelAnim:SetToFinalAlpha(true) end
    BM.AlphaAnim(bar.CancelAnim, 1, 0, 0.20, nil, "IN")
    BM.OnFinished(bar.CancelAnim, function(self) if self._done then self._done() end end)

    bar:EnableMouse(true)
    bar:SetScript("OnEnter", function(self) BM.ShowBarTooltip(self, self._bar) end)
    bar:SetScript("OnLeave", function() BM.HideBarTooltip() end)

    sizeBar(bar)
    return bar
end

function sizeBar(bar)
    local sc      = iconScale()
    local ip      = ICON_SZ * sc
    local bw      = (tonumber(cfg("barWidth")) or 100) / 100
    local baseBar = ROW_W - ICON_SZ - 4
    bar.icon:SetSize(ip, ip)
    bar:SetSize(ip + 4 + baseBar * bw, math.max(ROW_H, ip))
    bar.sb:SetHeight(SB_H * sc)
    setShown(bar.timeText, cfg("showTimer") ~= false)

    local flipped = cfg("flipHorizontal") == true
    bar.icon:ClearAllPoints()
    bar.sb:ClearAllPoints()
    bar.timeText:ClearAllPoints()
    bar.label:ClearAllPoints()
    if flipped then
        bar.icon:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
        bar.sb:SetPoint("RIGHT", bar.icon, "LEFT", -4, 0)
        bar.sb:SetPoint("LEFT", bar, "LEFT", 0, 0)
        bar.sb:SetReverseFill(true)
        bar.timeText:SetPoint("LEFT", bar.sb, "LEFT", 5, 2)
        bar.label:SetPoint("RIGHT", bar.sb, "RIGHT", -5, 0)
        bar.label:SetPoint("LEFT", bar.timeText, "RIGHT", 10, 0)
        bar.label:SetJustifyH("RIGHT")
    else
        bar.icon:SetPoint("LEFT", bar, "LEFT", 0, 0)
        bar.sb:SetPoint("LEFT", bar.icon, "RIGHT", 4, 0)
        bar.sb:SetPoint("RIGHT", bar, "RIGHT", 0, 0)
        bar.sb:SetReverseFill(false)
        bar.timeText:SetPoint("RIGHT", bar.sb, "RIGHT", -5, 2)
        bar.label:SetPoint("LEFT", bar.sb, "LEFT", 5, 0)
        bar.label:SetPoint("RIGHT", bar.timeText, "LEFT", -10, 0)
        bar.label:SetJustifyH("LEFT")
    end
end

-- ============================ Imminent / scale helpers ======================

local function flashAlpha(remaining)
    if not remaining or remaining > TL_URGENT then return 1 end
    return ((remaining * FLASH_HZ) % 1) < 0.5 and 1 or 0.15
end

local function setImminent(track, on, remaining)
    local ic = track and track.IconContainer
    if not (ic and ic.SetImminent) then return end
    local want = (on and cfg("showGlow") ~= false) and true or false
    ic:SetImminent(want)
    if ic.SetFlash then ic:SetFlash(want and flashAlpha(remaining) or 1) end
end

local function growthScale(remaining)
    if not remaining or remaining >= TL_HIGHLIGHT then return 1 end
    if remaining <= 0 then return TL_GROW end
    return 1 + (TL_GROW - 1) * (1 - remaining / TL_HIGHLIGHT)
end

local function applyTrackScale(track, remaining)
    if not (track and track.IconContainer) then return end
    track.IconContainer:SetScale(iconScale() * growthScale(remaining))
end

local function applyCountdownFont(track)
    local cd = track and track.cd
    if not cd then return end
    local size = math.max(9, math.min(40, TL_ICON * iconScale() * 0.46))
    local path = _G.NumberFontNormal and _G.NumberFontNormal:GetFont()
    if path then cd:SetFont(path, size, "OUTLINE") end
    if not cd:GetFont() then cd:SetFontObject("NumberFontNormal") end
    cd:SetShadowColor(0, 0, 0, 1)
    cd:SetShadowOffset(1, -1)
end

local function resetTrackScale(track)
    if track and track.IconContainer then
        track.IconContainer:SetScale(iconScale())
    end
end

local function releaseBar(bar)
    if not bar then return end
    bar._finishing = nil
    bar._previewFinishing = nil
    stopAnim(bar.FinishAnim)
    stopAnim(bar.CancelAnim)
    bar:Hide()
    bar:SetAlpha(1)
    if bar.track then
        local t = bar.track
        resetTrackScale(t)
        setImminent(t, false)
        t:Hide()
        BM.ApplyAlpha(t, 1)
        stopAnim(t.FinishAnim)
        stopAnim(t.FinishScale)
        stopAnim(t.CancelAnim)
        if t._queued then
            t._queued = false
            if t.IconContainer and t.IconContainer.SetEventState then
                t.IconContainer:SetEventState("normal")
            end
            if t.trail then t.trail:Show() end
        end
        t._highlighted = false
    end
    bar:ClearAllPoints()
    bar._endTime, bar._module, bar._text = nil, nil, nil
    bar._label, bar._paused, bar._pausedRemaining = nil, nil, nil
    bar._preview, bar._previewDur, bar._spellID = nil, nil, nil
    pool[#pool + 1] = bar
end

local function detach(bar)
    local m = active[bar._module]
    if m and m[bar._text] == bar then m[bar._text] = nil end
    for i = #list, 1, -1 do
        if list[i] == bar then
            table.remove(list, i)
            break
        end
    end
    activeCount = #list
end

-- ============================ Timeline (rail) view ==========================

local function layoutRail()
    if not rail then return end
    local len, w = railLen(), railWidth()
    local vert, edge = isVertical(), nowEdge()

    if rail.plate then
        setAtlas(rail.plate, vert and "combattimeline-line-shadow-vertical" or "combattimeline-line-shadow")
    end

    for _, p in ipairs(rail._pieces or {}) do
        local span = (p.topF - p.botF) * len
        setShown(p.tex, span > 0)
        setRailAtlas(p.tex, p.atlas, vert)
        if vert then p.tex:SetSize(14, span) else p.tex:SetSize(span, 14) end
        p.tex:ClearAllPoints()
        p.tex:SetPoint("CENTER", rail, edge, along(((p.topF + p.botF) * 0.5) * len))
    end

    for _, tk in ipairs(rail._ticks or {}) do
        if vert then tk.tex:SetSize(TICK_W, TICK_H) else tk.tex:SetSize(TICK_H, TICK_W) end
        tk.tex:ClearAllPoints()
        tk.tex:SetPoint("CENTER", rail, edge, along(tk.frac * len))
    end

    if rail.pip then
        rail.pip:ClearAllPoints()
        rail.pip:SetPoint("CENTER", rail, edge, along(len * (TL_HIGHLIGHT / TL_WINDOW)))
    end

    if rail.qdivider then
        if vert then rail.qdivider:SetSize(w, 10) else rail.qdivider:SetSize(10, w) end
        rail.qdivider:ClearAllPoints()
        rail.qdivider:SetPoint("CENTER", rail, edge, along(len + QUEUE_GAP * 0.5))
    end
end

local TRAIL_LONG, TRAIL_THIN, TRAIL_INSET = 44, 2, -10
function layoutTrail(track)
    local t = track and track.trail
    if not t then return end
    local edge = nowEdge()
    local behind = (edge == "BOTTOM" and "TOP") or (edge == "TOP" and "BOTTOM")
        or (edge == "LEFT" and "RIGHT") or "LEFT"
    local opposite = (behind == "TOP" and "BOTTOM") or (behind == "BOTTOM" and "TOP")
        or (behind == "LEFT" and "RIGHT") or "LEFT"
    setRailAtlas(t, "combattimeline-line-icontrail", isVertical())
    if isVertical() then
        t:SetSize(TRAIL_THIN, TRAIL_LONG)
    else
        t:SetSize(TRAIL_LONG, TRAIL_THIN)
    end
    t:ClearAllPoints()
    if isVertical() then
        t:SetPoint(opposite, track, behind, 0, behind == "TOP" and TRAIL_INSET or -TRAIL_INSET)
    else
        t:SetPoint(opposite, track, behind, behind == "RIGHT" and TRAIL_INSET or -TRAIL_INSET, 0)
    end
end

local function ensureRail()
    if rail then return rail end
    ensureAnchor()
    rail = CreateFrame("Frame", nil, anchor)
    rail:SetAllPoints(anchor)

    local bg = rail:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(rail)
    bg:SetAlpha((tonumber(cfg("background")) or 0) / 100)
    rail.plate = bg

    local pieces = {}
    local function half(atlasName, topF, botF)
        local t = rail:CreateTexture(nil, "ARTWORK")
        pieces[#pieces + 1] = { tex = t, atlas = atlasName, topF = topF, botF = botF }
        return t
    end
    half("combattimeline-line-right", 0.5, 0.0)
    half("combattimeline-line-left",  1.0, 0.5)
    rail._pieces = pieces

    rail._ticks = {}
    for _, s in ipairs(TICK_SECONDS) do
        local tk = rail:CreateTexture(nil, "OVERLAY")
        colorTexture(tk, TICK_COLOR[1], TICK_COLOR[2], TICK_COLOR[3], TICK_COLOR[4])
        rail._ticks[#rail._ticks + 1] = { tex = tk, frac = s / TL_WINDOW }
    end

    rail.pip = rail:CreateTexture(nil, "OVERLAY")
    setAtlas(rail.pip, "combattimeline-pip")
    rail.pip:SetSize(16, 16)

    rail.qdivider = rail:CreateTexture(nil, "ARTWORK")
    setAtlas(rail.qdivider, "combattimeline-cooldown-divider")
    rail.qdivider:Hide()

    layoutRail()
    rail:Hide()
    return rail
end

local function ensureTrack(bar)
    if bar.track then return bar.track end
    ensureRail()
    local f = CreateFrame("Frame", nil, rail)
    f:SetSize(TL_ICON, TL_ICON)

    f.trail = f:CreateTexture(nil, "OVERLAY", nil, -1)
    f.trail:SetBlendMode("ADD")
    f.trail:SetAlpha(0.72)
    layoutTrail(f)

    f.IconContainer = BM.MakeEventIcon and BM.MakeEventIcon(f)
    if f.IconContainer then
        f.IconContainer:SetPoint("CENTER")
        f.IconContainer:SetScale(iconScale())
    end

    f.cdHost = CreateFrame("Frame", nil, f)
    f.cdHost:SetAllPoints(f)
    f.cdHost:SetFrameLevel((f.IconContainer and f.IconContainer:GetFrameLevel() or f:GetFrameLevel()) + 5)
    f.cd = f.cdHost:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    f.cd:SetPoint("CENTER", f.cdHost, "CENTER", 0, 0)
    applyCountdownFont(f)

    f.name = f.cdHost:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("LEFT", f, "RIGHT", 6, 0)
    f.name:SetJustifyH("LEFT")
    f.name:Hide()

    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self) BM.ShowBarTooltip(self, self._bar) end)
    f:SetScript("OnLeave", function() BM.HideBarTooltip() end)

    BM.SetAlphaChildren(f, f.IconContainer, f.cdHost)
    f.IntroAnim = f:CreateAnimationGroup()
    BM.AlphaAnim(f.IntroAnim, 0, 1, 0.2, nil, "OUT")
    BM.FadeIn(f, f.IntroAnim)

    f.FinishScale = f.IconContainer and f.IconContainer:CreateAnimationGroup() or nil
    if f.FinishScale then BM.ScaleAnim(f.FinishScale, 1.35, 0.2, nil, "OUT") end

    f.FinishAnim = f:CreateAnimationGroup()
    if f.FinishAnim.SetToFinalAlpha then f.FinishAnim:SetToFinalAlpha(true) end
    BM.AlphaAnim(f.FinishAnim, 1, 0, 0.2, nil, "IN")
    BM.OnFinished(f.FinishAnim, function(self)
        stopAnim(f.FinishScale)
        if f.IconContainer then f.IconContainer:SetScale(iconScale()) end
        if self._done then self._done() end
    end)

    f.CancelAnim = f:CreateAnimationGroup()
    if f.CancelAnim.SetToFinalAlpha then f.CancelAnim:SetToFinalAlpha(true) end
    BM.AlphaAnim(f.CancelAnim, 1, 0, 0.2, nil, "IN")
    BM.OnFinished(f.CancelAnim, function(self) if self._done then self._done() end end)

    bar.track = f
    return f
end

local function playTrackFinish(track)
    if track.FinishScale then
        stopAnim(track.FinishScale)
        track.FinishScale:Play()
    end
    stopAnim(track.FinishAnim)
    track.FinishAnim:Play()
end

local function applyView(bar)
    if BM.viewMode == "timeline" then
        bar:Hide()
        local t = ensureTrack(bar)
        t._bar = bar
        if t.IconContainer then
            t.IconContainer:SetEventIcon(bar._icon)
            t.IconContainer:SetEventState("normal")
        end
        setShown(t.cd, cfg("showTimer") ~= false)
        if t.name then
            t.name:SetText(bar._label or bar._text or "")
            setShown(t.name, cfg("showSpellName") == true)
        end
        t._highlighted = false
        setImminent(t, false)
        t:Show()
        if t.IntroAnim then BM.PlayFadeIn(t, t.IntroAnim) end
    else
        if bar.track then
            resetTrackScale(bar.track)
            bar.track:Hide()
        end
        bar:Show()
    end
end

local function relayout()
    if BM.viewMode == "timeline" then
        layoutBarsPlate()
        return
    end
    local gap = tonumber(cfg("padding")) or ROW_GAP
    table.sort(list, function(a, b) return (a._endTime or 0) < (b._endTime or 0) end)
    local y = 0
    for _, bar in ipairs(list) do
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -y)
        y = y + (bar:GetHeight() or ROW_H) + gap
    end
    layoutBarsPlate()
end

local queueBuf = {}
local function layoutQueue(buf)
    table.sort(buf, function(a, b) return (a._endTime or 0) < (b._endTime or 0) end)
    local len, shown = railLen(), 0
    for i, bar in ipairs(buf) do
        local t = bar.track
        if t then
            if i <= QUEUE_MAX then
                shown = shown + 1
                t:ClearAllPoints()
                t:SetPoint("CENTER", rail, nowEdge(),
                    along(len + QUEUE_GAP + (i - 1) * QUEUE_SLOT + QUEUE_SLOT * 0.5))
                t:Show()
            else
                t:Hide()
            end
        end
    end
    if rail and rail.qdivider then setShown(rail.qdivider, shown > 0) end
end

local function endFinish(bar)
    if not bar._finishAt then return end
    for i = #finishing, 1, -1 do
        if finishing[i] == bar then
            table.remove(finishing, i)
            break
        end
    end
    bar._finishAt, bar._finishDone = nil, nil
    releaseBar(bar)
    relayout()
    refreshDriver()
end

local function finishBar(bar, isCancel)
    if not bar or bar._finishing then return end
    bar._finishing = true
    detach(bar)
    if bar._preview then
        releaseBar(bar)
        relayout()
        refreshDriver()
        return
    end
    bar._finishAt = GetTime()
    bar._finishDone = function() endFinish(bar) end
    finishing[#finishing + 1] = bar
    if BM.viewMode == "timeline" and bar.track then
        local t = bar.track
        resetTrackScale(t)
        if isCancel then
            t.CancelAnim._done = bar._finishDone
            stopAnim(t.CancelAnim)
            t.CancelAnim:Play()
        else
            t.FinishAnim._done = bar._finishDone
            playTrackFinish(t)
        end
        return
    end
    local ag = isCancel and bar.CancelAnim or bar.FinishAnim
    if ag then
        ag._done = bar._finishDone
        stopAnim(ag)
        ag:Play()
    else
        bar._finishDone()
    end
end

-- ============================ Driver ========================================

function BM._OnUpdate()
    local now = GetTime()
    local dirty = false
    local timeline = BM.viewMode == "timeline"

    for i = #list, 1, -1 do
        local bar = list[i]
        if bar._paused then bar._endTime = now + (bar._pausedRemaining or 0) end
        local remaining = (bar._endTime or 0) - now

        if remaining <= 0 and bar._preview then
            local t = bar.track
            if timeline and t and t.FinishAnim then
                if not bar._previewFinishing then
                    bar._previewFinishing = true
                    resetTrackScale(t)
                    t.FinishAnim._done = function()
                        bar._previewFinishing = nil
                        if not bar._preview then return end
                        bar._endTime = GetTime() + (bar._previewDur or TL_WINDOW)
                        BM.PlayFadeIn(t, t.IntroAnim)
                    end
                    playTrackFinish(t)
                end
            else
                bar._endTime = now + (bar._previewDur or TL_WINDOW)
                remaining = bar._previewDur or TL_WINDOW
            end
        end

        if bar._previewFinishing then
            -- Frozen at "now" while finish animation plays.
        elseif remaining <= 0 then
            finishBar(bar, false)
            dirty = true
        elseif timeline then
            local t = bar.track
            if t then
                t.cd:SetText((bar._approx and "~" or "") .. fmtTime(remaining))
                if not t.IntroAnim:IsPlaying() and BM.NeedsAlphaRestore(t) then
                    BM.ApplyAlpha(t, 1)
                end
                if remaining > TL_WINDOW then
                    queueBuf[#queueBuf + 1] = bar
                    if not t._queued then
                        t._queued = true
                        if t.IconContainer and t.IconContainer.SetEventState then
                            t.IconContainer:SetEventState("queued")
                        end
                        if t.trail then t.trail:Hide() end
                    end
                    t._highlighted = false
                    resetTrackScale(t)
                    setImminent(t, false)
                else
                    if t._queued then
                        t._queued = false
                        if t.IconContainer and t.IconContainer.SetEventState then
                            t.IconContainer:SetEventState("normal")
                        end
                        if t.trail then t.trail:Show() end
                    end
                    t:Show()
                    local frac = remaining / TL_WINDOW
                    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
                    t:ClearAllPoints()
                    t:SetPoint("CENTER", rail, nowEdge(), along(railLen() * frac))
                    layoutTrail(t)
                    if remaining <= TL_HIGHLIGHT then
                        if not t._highlighted then
                            t._highlighted = true
                            if t.IconContainer and t.IconContainer.PlayHighlight then
                                t.IconContainer:PlayHighlight()
                            end
                        end
                        setImminent(t, true, remaining)
                        applyTrackScale(t, remaining)
                    else
                        t._highlighted = false
                        setImminent(t, false)
                        resetTrackScale(t)
                    end
                end
            end
        else
            bar.sb:SetValue(remaining)
            bar.timeText:SetText((bar._approx and "~" or "") .. fmtTime(remaining))
        end
    end

    if timeline then
        layoutQueue(queueBuf)
        wipe(queueBuf)
    end

    for i = #finishing, 1, -1 do
        local b = finishing[i]
        if b._finishAt and (now - b._finishAt) > FINISH_TIMEOUT and b._finishDone then
            b._finishDone()
        end
    end

    if dirty then relayout() end
    if activeCount == 0 then refreshDriver() end
end

-- ============================ Tooltips (MoP 5.4.8 native SetSpellByID) ======

function BM.HideBarTooltip()
    if GameTooltip then GameTooltip:Hide() end
end

function BM.ShowBarTooltip(owner, bar)
    if not (GameTooltip and owner and bar) then return end
    local anchorMode = cfg("tooltipAnchor") or "cursor"
    if anchorMode == "hidden" then return end

    GameTooltip:SetOwner(owner, anchorMode == "cursor" and "ANCHOR_CURSOR" or "ANCHOR_RIGHT")
    local shown = false
    if bar._spellID then
        if GameTooltip.SetSpellByID then
            shown = pcall(GameTooltip.SetSpellByID, GameTooltip, bar._spellID)
        elseif GameTooltip.SetHyperlink then
            shown = pcall(GameTooltip.SetHyperlink, GameTooltip, "spell:" .. tostring(bar._spellID))
        end
    end
    if not shown then
        GameTooltip:SetText(bar._label or bar._text or "", 1, 0.82, 0)
    end
    GameTooltip:Show()
end

-- ============================ Internal Event Bus ============================

function BM.BusStartBar(owner, key, label, dur, icon, isApprox, maxTime, spellID)
    if not BM.applied then return end
    if not owner or key == nil or not dur or dur <= 0 then return end
    ensureAnchor()
    active[owner] = active[owner] or {}
    local bar = active[owner][key]
    if not bar then
        if activeCount >= MAX_BARS then return end
        bar = table.remove(pool) or makeBar()
        active[owner][key] = bar
        list[#list + 1] = bar
        activeCount = #list
    end
    bar._module, bar._text = owner, key
    bar._label = label or tostring(key)
    bar._paused, bar._pausedRemaining = nil, nil
    bar._endTime = GetTime() + dur
    bar._approx = isApprox and true or false
    bar._icon = icon
    bar._spellID = spellID
    bar.sb:SetMinMaxValues(0, (maxTime and maxTime > dur) and maxTime or dur)
    bar.sb:SetValue(dur)
    if icon then
        bar.icon:SetTexture(icon)
        cropIcon(bar.icon)
        bar.icon:Show()
    else
        bar.icon:Hide()
    end
    bar.label:SetText(bar._label)
    if bar.track then bar.track._bar = bar end
    bar._bar = bar
    applyView(bar)
    relayout()
    refreshDriver()
end

local function findBar(owner, key)
    local m = owner and active[owner]
    return m and key ~= nil and m[key] or nil
end

function BM.BusHasBar(owner, key)
    return findBar(owner, key) ~= nil
end

function BM.BusStopBar(owner, key)
    local bar = findBar(owner, key)
    if not bar then return end
    local remaining = (bar._endTime or 0) - GetTime()
    finishBar(bar, remaining > TL_HIGHLIGHT)
end

function BM.BusStopAll(owner)
    local m = owner and active[owner]
    if not m then return end
    local bars = {}
    for _, bar in pairs(m) do bars[#bars + 1] = bar end
    for _, bar in ipairs(bars) do finishBar(bar, true) end
end

function BM.BusPauseBar(owner, key)
    local bar = findBar(owner, key)
    if not bar or bar._paused then return end
    bar._pausedRemaining = math.max(0, (bar._endTime or 0) - GetTime())
    bar._paused = true
    if bar.track and bar.track.IconContainer and bar.track.IconContainer.SetEventState and not bar.track._queued then
        bar.track.IconContainer:SetEventState("paused")
    end
end

function BM.BusResumeBar(owner, key)
    local bar = findBar(owner, key)
    if not (bar and bar._paused) then return end
    bar._endTime = GetTime() + (bar._pausedRemaining or 0)
    bar._paused, bar._pausedRemaining = nil, nil
    if bar.track and bar.track.IconContainer and bar.track.IconContainer.SetEventState then
        bar.track.IconContainer:SetEventState(bar.track._queued and "queued" or "normal")
    end
end

function BM.BusUpdateBar(owner, key, elapsed, total)
    local bar = findBar(owner, key)
    if not bar then return end
    local remaining = math.max(0, (total or 0) - (elapsed or 0))
    if bar._paused then
        bar._pausedRemaining = remaining
    else
        bar._endTime = GetTime() + remaining
    end
    if total and total > 0 then
        bar.sb:SetMinMaxValues(0, total)
    end
end

-- ============================ Config & Preview ==============================

function BM.ApplyConfig()
    ensureAnchor()
    applyAnchorPosition()
    local newMode = (cfg("viewType") == "bars") and "bars" or "timeline"
    local modeChanged = newMode ~= BM.viewMode
    BM.viewMode = newMode
    updateAnchorSize()
    if rail then layoutRail() end
    anchor:SetAlpha((tonumber(cfg("opacity")) or 100) / 100)
    if rail and rail.plate then
        rail.plate:SetAlpha((tonumber(cfg("background")) or 0) / 100)
    end
    local sc = iconScale()
    for _, bar in ipairs(list) do
        sizeBar(bar)
        if bar.track then
            if bar.track.IconContainer then bar.track.IconContainer:SetScale(sc) end
            applyCountdownFont(bar.track)
            layoutTrail(bar.track)
            setShown(bar.track.cd, cfg("showTimer") ~= false)
            if bar.track.name then
                bar.track.name:SetText(bar._label or bar._text or "")
                setShown(bar.track.name, cfg("showSpellName") == true)
            end
        end
        if modeChanged then applyView(bar) end
    end
    relayout()
    if BM.ApplyWarningConfig then BM.ApplyWarningConfig() end
    if BM.UpdateDBMSuppression then BM.UpdateDBMSuppression() end
    refreshDriver()
end

local EDIT_PREVIEW = {
    { "Annihilate",      42, "Interface\\Icons\\Spell_Shadow_Shadowfury" },
    { "Lightning Storm", 28, "Interface\\Icons\\Spell_Nature_LightningOverload" },
    { "Whirling Corruption", 16, "Interface\\Icons\\Ability_Warrior_Bladestorm" },
    { "Iron Star",       11, "Interface\\Icons\\Spell_Fire_Volcano" },
    { "Desecrate",        6, "Interface\\Icons\\Spell_Shadow_DeathAndDecay" },
}

function BM.SetEditPreview(on)
    local pm = BM._previewModule or {}
    BM._previewModule = pm
    BM.BusStopAll(pm)
    if not on then return end
    for i, e in ipairs(EDIT_PREVIEW) do
        BM.BusStartBar(pm, i, e[1], e[2], e[3], false, nil)
        local bar = active[pm] and active[pm][i]
        if bar then
            bar._preview = true
            bar._previewDur = e[2]
        end
    end
    refreshDriver()
end

function BM.SetEditActive(editing)
    ensureAnchor()
    BM._editing = editing and true or false
    BM.SetEditPreview(BM._editing)
    anchor:SetAlpha((tonumber(cfg("opacity")) or 100) / 100)
    refreshDriver()
end

-- Interactive one-shot test (does not loop infinitely like Edit Mode preview)
function BM.RunTest()
    if not BM.applied then
        addon:Print(L["Enable Boss Timers first in DragonUI Options -> Enhancements."]
            or "Enable Boss Timers first in DragonUI Options -> Enhancements.")
        return
    end
    local tm = BM._testModule or {}
    BM._testModule = tm
    BM.BusStopAll(tm)
    BM.BusStartBar(tm, "t1", "Desecrate",        5,  "Interface\\Icons\\Spell_Shadow_DeathAndDecay", false, 5)
    BM.BusStartBar(tm, "t2", "Iron Star",        10, "Interface\\Icons\\Spell_Fire_Volcano", false, 10)
    BM.BusStartBar(tm, "t3", "Whirling Corruption", 16, "Interface\\Icons\\Ability_Warrior_Bladestorm", false, 16)
    BM.BusStartBar(tm, "t4", "Annihilate",       24, "Interface\\Icons\\Spell_Shadow_Shadowfury", false, 24)
    if BM.ShowWarning then
        BM.ShowWarning("Critical", "Iron Star — Move out!", "gold", "Interface\\Icons\\Spell_Fire_Volcano", 3.5)
        BM.ShowWarning("Medium",   "Desecrate on YOU!",     "gold", "Interface\\Icons\\Spell_Shadow_DeathAndDecay", 3.5)
        BM.ShowWarning("Minor",    "Whirling Corruption soon", "gold", "Interface\\Icons\\Ability_Warrior_Bladestorm", 3.5)
    end
end

-- ============================ Lifecycle =====================================

function addon.ApplyBossModsSystem()
    if not addon:IsModuleEnabled("bossmods") then return end
    BM.initialized = true
    BM.applied = true
    ensureAnchor()
    if BM.EnsureWarningFrames then BM.EnsureWarningFrames() end
    BM.ApplyConfig()
    if BM.InitDBMAdapter then BM.InitDBMAdapter() end
end

function addon.RestoreBossModsSystem()
    BM.applied = false
    BM._editing = false
    for owner in pairs(active) do
        BM.BusStopAll(owner)
    end
    if BM.HideAllWarnings then BM.HideAllWarnings() end
    if BM.UpdateDBMSuppression then BM.UpdateDBMSuppression() end
    refreshDriver()
end

function addon.RefreshBossModsSystem()
    if addon:IsModuleEnabled("bossmods") then
        addon.ApplyBossModsSystem()
    else
        addon.RestoreBossModsSystem()
    end
end

-- Slash command: /duibossmods [test|mode|status]
SLASH_DRAGONUIBOSSMODS1 = "/duibossmods"
SlashCmdList["DRAGONUIBOSSMODS"] = function(msg)
    local cmd = strtrim(strlower(msg or ""))
    if cmd == "test" then
        BM.RunTest()
    elseif cmd == "mode" then
        local m = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.bossmods
        if m then
            m.viewType = (m.viewType == "bars") and "timeline" or "bars"
            BM.ApplyConfig()
            addon:Print("Boss Timers view: " .. m.viewType)
        end
    elseif cmd == "status" then
        local dbmOk = BM.DBMPresent and BM.DBMPresent()
        addon:Print(string.format("Boss Timers: enabled=%s view=%s active=%d DBM=%s",
            tostring(BM.applied), tostring(BM.viewMode), activeCount, dbmOk and "detected" or "not loaded"))
    else
        addon:Print("Usage: /duibossmods test | mode | status")
    end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
    if addon:IsModuleEnabled("bossmods") then
        addon.ApplyBossModsSystem()
    end
end)
