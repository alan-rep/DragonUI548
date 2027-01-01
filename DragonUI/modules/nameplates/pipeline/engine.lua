-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const

-- Nameplates engine: OnUpdate driver, queues, events.
-- OnUpdate queue order: reset > fn > mass > budgeted full-refresh > per-plate.
-- Identity uses fresh alpha each frame. Plate root alpha harvested then forced to 1;
-- visual alpha and frame levels have single owners (engine / layout).

NP.engine = NP.engine or {}
local E = NP.engine

local DRIFT_INTERVAL = 0.2

-- 3.3.5a CLEU: OnEvent(_, event, timestamp, subevent, sourceGUID, ...) — no hideCaster slot.

-- Queues (weak keys)

local weakKey = { __mode = "k" }
E.massQueue = E.massQueue or setmetatable({}, weakKey)
E.functionQueue = E.functionQueue or setmetatable({}, weakKey)
E.targetQueue = E.targetQueue or setmetatable({}, weakKey)
-- Swapped in while the per-plate queue drains, so callbacks that queue again land next tick.
local drainingTargetQueue = setmetatable({}, weakKey)
local callbackSetPool = {}
-- Pending full refreshes; weak-keyed, budgeted in ProcessQueues.
E.pendingFullRefresh = E.pendingFullRefresh or setmetatable({}, weakKey)

local function ForEachVisiblePlate(func)
    for _, plateData in pairs(NP.module.plates) do
        local plate = plateData and plateData.plate
        if plate and plate.IsShown and plate:IsShown() then
            func(plateData)
        end
    end
end

local function MarkPendingFullRefresh(plateData)
    E.pendingFullRefresh[plateData] = true
end

function E.ResetQueues()
    for fn in pairs(E.massQueue) do
        E.massQueue[fn] = nil
    end
    for fn in pairs(E.functionQueue) do
        E.functionQueue[fn] = nil
    end
    for plate, pending in pairs(E.targetQueue) do
        E.targetQueue[plate] = nil
        wipe(pending)
        callbackSetPool[#callbackSetPool + 1] = pending
    end
    for plate in pairs(E.pendingFullRefresh) do
        E.pendingFullRefresh[plate] = nil
    end
end

function E.QueueMass(func)
    if func then
        E.massQueue[func] = true
    end
end

function E.QueueFunction(func)
    if func then
        E.functionQueue[func] = true
    end
end

-- A set per plate: with one slot, a same-frame UNIT_MANA or UNIT_AURA erased a queued cast start.
function E.QueuePlate(plateData, func)
    if plateData and func then
        local pending = E.targetQueue[plateData]
        if not pending then
            pending = table.remove(callbackSetPool) or {}
            E.targetQueue[plateData] = pending
        end
        pending[func] = true
    end
end

E.Callbacks = E.Callbacks or {}
local CB = E.Callbacks

function CB.OnUpdateNameplate(plateData)
    NP.gather.RefreshPlateFull(plateData, "queue_update")
end

function CB.OnUpdateThreatSituation(plateData)
    NP.widgets.Sync("ThreatGlow", plateData, nil, { reason = "queue_threat" })
end

function CB.OnUpdateRaidMarker(plateData)
    NP.widgets.Sync("RaidMarker", plateData)
end

function CB.OnUpdateCombo(plateData)
    NP.widgets.Sync("Combo", plateData)
end

function CB.OnUpdateQuest(plateData)
    -- Elite after Quest: the elite dragon must reappear when a quest elite completes.
    NP.widgets.Sync("Quest", plateData)
    NP.widgets.Sync("Elite", plateData)
end

function CB.OnUpdateAuras(plateData)
    NP.gather.RefreshPlateAuras(plateData, nil, "queue_auras")
end

function CB.OnUpdateCastbar(plateData)
    NP.gather.RefreshPlateCastbar(plateData, "queue_castbar")
end

function CB.OnUpdateHealth(plateData)
    NP.gather.RefreshPlateHealth(plateData, nil, "queue_health")
end

function CB.OnUpdatePower(plateData)
    NP.gather.RefreshPlatePower(plateData, "queue_power")
end

-- Drain: functions > mass-full (budgeted) > mass-partial > per-plate.
function E.ProcessQueues()
    for queuedFunction in pairs(E.functionQueue) do
        E.functionQueue[queuedFunction] = nil
        queuedFunction()
    end

    if E.massQueue[CB.OnUpdateNameplate] then
        for queuedFunction in pairs(E.massQueue) do
            E.massQueue[queuedFunction] = nil
        end
        -- Defer full refresh to budgeted pendingFullRefresh drain.
        ForEachVisiblePlate(MarkPendingFullRefresh)
    else
        for queuedFunction in pairs(E.massQueue) do
            E.massQueue[queuedFunction] = nil
            ForEachVisiblePlate(queuedFunction)
        end
    end

    -- Budget full refreshes per tick to avoid mass-event spikes; light refreshes unaffected.
    if next(E.pendingFullRefresh) then
        local budget = C.FULL_REFRESH_PLATES_PER_TICK or 8
        for plateData in pairs(E.pendingFullRefresh) do
            E.pendingFullRefresh[plateData] = nil
            if plateData and plateData.plate and plateData.plate.IsShown and plateData.plate:IsShown() then
                CB.OnUpdateNameplate(plateData)
            end
            budget = budget - 1
            if budget <= 0 then
                break
            end
        end
    end

    local queue = E.targetQueue
    E.targetQueue, drainingTargetQueue = drainingTargetQueue, queue
    for plateData, pending in pairs(queue) do
        queue[plateData] = nil
        if plateData and plateData.plate and plateData.plate.IsShown and plateData.plate:IsShown() then
            for queuedFunction in pairs(pending) do
                queuedFunction(plateData)
            end
        end
        wipe(pending)
        callbackSetPool[#callbackSetPool + 1] = pending
    end
end

-- Instance / group context

function E.UpdateInstanceContext()
    local inInstance, instanceType = IsInInstance()
    NP.module.inPvEInstance = inInstance
        and (instanceType == "party" or instanceType == "raid")
        or false
    NP.module.inArena = inInstance and instanceType == "arena" or false
end

local function StripRealmName(name)
    if not name or name == "" then
        return nil
    end
    return NP.native_style.StripRealm(name)
end

function E.UpdatePartyArenaTokenMaps()
    NP.module.partyTokenByName = NP.module.partyTokenByName or {}
    NP.module.arenaTokenByName = NP.module.arenaTokenByName or {}
    local partyMap = NP.module.partyTokenByName
    local arenaMap = NP.module.arenaTokenByName

    for key in pairs(partyMap) do
        partyMap[key] = nil
    end
    for key in pairs(arenaMap) do
        arenaMap[key] = nil
    end

    local numParty = GetNumSubgroupMembers and GetNumSubgroupMembers() or (GetNumPartyMembers and GetNumPartyMembers() or 0)
    for i = 1, numParty do
        local token = "party" .. i
        local name = StripRealmName(UnitName(token))
        if name then
            partyMap[name] = token
        end
    end

    for i = 1, GetNumArenaOpponents() do
        local token = "arena" .. i
        local name = StripRealmName(UnitName(token))
        if name then
            arenaMap[name] = token
        end
        local petToken = "arenapet" .. i
        if UnitExists(petToken) then
            local petName = StripRealmName(UnitName(petToken))
            if petName then
                arenaMap[petName] = petToken
            end
        end
    end

    NP.identity.UpdateGroupCache()
    NP.module._arenaMapLastUpdate = GetTime()
end

-- CVars and config snapshot

function E.SyncThreatCVar()
    if not GetCVar or not SetCVar then return end
    -- Shared with unitframes threat-%; forced for whole session, not just nameplate glow.
    if not NP.module.threatCVarApplied then
        NP.module.savedThreatWarning = GetCVar("threatWarning")
        NP.module.threatCVarApplied = true
    end
    -- Skip SetCVar when already at target value.
    if GetCVar("threatWarning") ~= "3" then
        SetCVar("threatWarning", "3")
    end
end

function E.SyncEnemyClassColorCVar()
    if not GetCVar or not SetCVar then return end
    local cfg = NP.config.GetCfg()
    if not NP.module.classColorCVarApplied then
        NP.module.savedShowClassColorInNameplate = GetCVar("ShowClassColorInNameplate")
        NP.module.classColorCVarApplied = true
    end
    local want = (cfg.enemyPlayerClassColors ~= false) and "1" or "0"
    if GetCVar("ShowClassColorInNameplate") ~= want then
        SetCVar("ShowClassColorInNameplate", want)
    end
end

-- Force off a native plate-stacking engine (some servers have one) while DragonUI clamps/stacks itself; no-op on stock 3.3.5a.
function E.SyncRetailStackingCVars()
    local cfg = NP.config.GetCfg()
    if not GetCVar or not SetCVar then return end

    -- Only SetCVar if the name already resolves (unrecognized names error unlike GetCVar).
    local currentSmoothStacking = GetCVar("nameplateSmoothStacking")
    if currentSmoothStacking ~= nil then
        local wantExclusive = NP.module._clampTargetEnabled or NP.module._clampBossEnabled
            or NP.layout.ShouldRunRetailStacking()
        if wantExclusive then
            if NP.module.savedNameplateSmoothStacking == nil then
                NP.module.savedNameplateSmoothStacking = currentSmoothStacking
            end
            if currentSmoothStacking ~= "0" then
                pcall(SetCVar, "nameplateSmoothStacking", "0")
            end
        elseif NP.module.savedNameplateSmoothStacking ~= nil then
            pcall(SetCVar, "nameplateSmoothStacking", NP.module.savedNameplateSmoothStacking)
            NP.module.savedNameplateSmoothStacking = nil
        end
    end

    local currentMotion = GetCVar("nameplateMotion")
    if currentMotion ~= nil then
        -- MoP 5.4.8+: nameplateMotion (0 = Overlapping, 1 = Stacking, 2 = Spreading) replaced nameplateAllowOverlap.
        -- Force Overlapping (0) while DragonUI's custom Retail-like Stacking runs so Blizzard's native motion
        -- engine does not fight DragonUI's clamp-based stacking.
        if NP.config.IsRetailBehavior() and cfg.retailStackingEnabled == true then
            if NP.module.savedNameplateMotion == nil then
                NP.module.savedNameplateMotion = currentMotion
            end
            if currentMotion ~= "0" then
                pcall(SetCVar, "nameplateMotion", "0")
            end
        elseif NP.module.savedNameplateMotion ~= nil then
            pcall(SetCVar, "nameplateMotion", NP.module.savedNameplateMotion)
            NP.module.savedNameplateMotion = nil
        end
    elseif NP.config.IsRetailBehavior() and cfg.retailStackingEnabled == true then
        if NP.module.savedNameplateAllowOverlap == nil then
            NP.module.savedNameplateAllowOverlap = GetCVar("nameplateAllowOverlap")
        end
        pcall(SetCVar, "nameplateAllowOverlap", "1")
    elseif NP.module.savedNameplateAllowOverlap ~= nil then
        pcall(SetCVar, "nameplateAllowOverlap", NP.module.savedNameplateAllowOverlap)
        NP.module.savedNameplateAllowOverlap = nil
    end
end

function E.SyncShowVKeyCastbarCVar()
    if not GetCVar or not SetCVar then return end
    local cfg = NP.config.GetCfg()
    local cvar = "showVKeyCastbar"

    local function EnsureSaved()
        if NP.module.savedShowVKeyCastbar == nil then
            NP.module.savedShowVKeyCastbar = GetCVar(cvar)
        end
    end

    -- Data source only (target shield; every plate on a patched exe); DragonUI hides its art.
    local shouldForceOn = (cfg.showCastBar ~= false)

    if shouldForceOn then
        EnsureSaved()
        NP.module.showVKeyCVarManaged = true
        if GetCVar(cvar) ~= "1" then
            SetCVar(cvar, "1")
        end
        return
    end

    -- Restore saved value when auto-forcing no longer applies.
    if NP.module.showVKeyCVarManaged and NP.module.savedShowVKeyCastbar ~= nil then
        SetCVar(cvar, NP.module.savedShowVKeyCastbar)
        NP.module.showVKeyCVarManaged = nil
        NP.module.savedShowVKeyCastbar = nil
    end
end

-- skipStackingCVar: true from the periodic scan tick, since only config-apply and zone-load need to re-run it.
function E.SyncConfigSnapshot(skipStackingCVar)
    local cfg = NP.config.GetCfg()
    NP.castbar.SyncOffTargetMonitorFromConfig(cfg)
    -- Snapshot CLEU flags; avoid per-event cfg resolution.
    NP.module._cleuCastbarEnabled = (cfg.showCastBar ~= false)
    NP.module._cleuCastMonitorActive = NP.module._cleuCastbarEnabled
        and NP.config.IsOffTargetCastMonitorActive(cfg) or false
    NP.module._opacityEnabled = (cfg.disableNonTargetFade ~= true)
    NP.module._opacityValue = cfg.opacityNonTarget or 0.5
    NP.module._opacityFullNoTarget = (cfg.opacityFullNoTarget ~= false)
    NP.module._opacityFullParty = (cfg.opacityFullParty == true)
    NP.module._fadeInEnabled = (cfg.fadeInOnShow ~= false)
    NP.module._fadeInDuration = cfg.fadeInDuration or 0.2
    NP.module._fadeOutEnabled = (cfg.fadeOutOnHide ~= false)
    NP.module._fadeOutDuration = cfg.fadeOutDuration or 0.2
    NP.module._onlyTargetPlates = (cfg.onlyTargetPlates == true)
    NP.module._retailBehavior = NP.config.IsRetailBehavior()
    NP.module._healthTextFormat = NP.config.GetHealthTextFormat()
    NP.module._healthTextPlacement = NP.config.GetHealthTextPlacement()
    NP.module._plateAlphaCompat = cfg.nameplateAlphaCompat == true
    NP.module._barAlphaCompat = cfg.nameplateBarAlphaCompat == true
    NP.module._clampTargetEnabled = cfg.clampTarget == true
    NP.module._clampBossEnabled = cfg.clampBoss == true
    NP.module._clampTopInset = cfg.clampTopInset or 0
    NP.unitcache.SyncConfig(cfg)

    -- Re-verify WorldFrame height each sync; external resets can invalidate the cached flag.
    local wantExtended = (NP.module._clampTargetEnabled or NP.module._clampBossEnabled) and true or false
    NP.layout.UpdateWorldFrameHeight(wantExtended)

    E.SyncEnemyClassColorCVar()
    if not skipStackingCVar then
        E.SyncRetailStackingCVars()
    end
    E.SyncShowVKeyCastbarCVar()
    E.SyncThreatCVar()
    if not NP.module._retailBehavior then
        NP.layout.ResetRetailStacking()
    end
end

-- Single OnUpdate driver

local targetVisualState = { showTargetHighlight = false }

-- Target alpha can settle late and the mass refresh is budgeted: redraw the highlight when it flips.
local function SyncTargetVisual(pd, isTarget)
    local prev = pd._targetVisual
    pd._targetVisual = isTarget
    if prev ~= nil and prev ~= isTarget then
        targetVisualState.showTargetHighlight = isTarget
        NP.widgets.Sync("TargetHighlight", pd, nil, targetVisualState)
        NP.widgets.Sync("RetailChrome", pd, nil, targetVisualState)
        NP.widgets.Sync("TidyPlatesChrome", pd, nil, targetVisualState)
        -- Trigger immediate depth/strata pass on target switch (no 50ms lag).
        NP.module._depthSortElapsed = 1
    end
end

local function ApplyRevealFade(pd, targetAlpha, now, dur)
    if pd._fadeInDone or targetAlpha <= 0 then
        return targetAlpha
    end
    local shownAt = pd._shownAt
    if not shownAt then
        pd._fadeInDone = true
        return targetAlpha
    end
    local age = now - shownAt
    if age >= dur then
        pd._fadeInDone = true
        return targetAlpha
    end
    if age <= 0 then
        return 0
    end
    local t = age / dur
    local factor = 1 - (1 - t) * (1 - t)
    return targetAlpha * factor
end

-- Pooled WorldFrame ghosts for smooth fade-out when Blizzard hides a plate on range/death.
local fadeOutPool = {}
local activeFadeOutGhosts = {}
local MAX_FADE_OUT_GHOSTS = 24

local function AcquireFadeOutGhost()
    local ghost = table.remove(fadeOutPool)
    if ghost then
        return ghost
    end
    ghost = CreateFrame("Frame", nil, WorldFrame)
    ghost:EnableMouse(false)
    ghost:SetFrameStrata("BACKGROUND")
    ghost:SetFrameLevel(1)

    local bar = CreateFrame("StatusBar", nil, ghost)
    bar:EnableMouse(false)
    bar:SetAllPoints(ghost)
    bar:SetStatusBarTexture(C.MINA_TEX .. "bar-fill")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetTexture(C.MINA_TEX .. "bar-bg-health")
    bar.bg = bg
    local br = CreateFrame("Frame", nil, bar)
    br:EnableMouse(false)
    br:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    br:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    local brTex = br:CreateTexture(nil, "OVERLAY")
    brTex:SetAllPoints(br)
    brTex:SetTexture(C.MINA_TEX .. "bar-border")
    brTex:SetVertexColor(0.5, 0.5, 0.5)
    bar.br = br
    ghost.bar = bar

    -- Modern retail capsule slices so fade-out matches Modern nameplates pixel-for-pixel.
    if NP.atlas and NP.atlas.CreateSlice then
        ghost.retailBg = NP.atlas.CreateSlice(bar, "BACKGROUND")
        ghost.retailFill = NP.atlas.CreateSlice(bar, "BORDER")
        ghost.retailDeselected = NP.atlas.CreateSlice(bar, "OVERLAY")
        ghost.retailSelected = NP.atlas.CreateSlice(bar, "OVERLAY")
    end

    local nameRow = CreateFrame("Frame", nil, ghost)
    nameRow:EnableMouse(false)
    nameRow:SetFrameLevel(bar:GetFrameLevel() + 3)
    ghost.nameRow = nameRow

    local nameFS = nameRow:CreateFontString(nil, "OVERLAY")
    nameFS:SetNonSpaceWrap(false)
    nameFS:SetWordWrap(false)
    ghost.nameFS = nameFS

    local hpPctFS = nameRow:CreateFontString(nil, "OVERLAY")
    hpPctFS:SetJustifyH("RIGHT")
    hpPctFS:SetNonSpaceWrap(false)
    hpPctFS:SetWordWrap(false)
    ghost.hpPctFS = hpPctFS

    ghost:Hide()
    return ghost
end

local function ReleaseFadeOutGhost(ghost)
    if not ghost then return end
    ghost:Hide()
    ghost:ClearAllPoints()
    fadeOutPool[#fadeOutPool + 1] = ghost
end

function E.ClearFadeOutGhosts()
    for i = #activeFadeOutGhosts, 1, -1 do
        local ghost = activeFadeOutGhosts[i]
        activeFadeOutGhosts[i] = nil
        ReleaseFadeOutGhost(ghost)
    end
end

local function CopyFontStringStyle(dst, src)
    if not dst or not src then return end
    local font, size, flags = src:GetFont()
    if font and size then
        dst:SetFont(font, size, flags or "")
    end
    local r, g, b, a = src:GetTextColor()
    if r then
        dst:SetTextColor(r, g, b, a or 1)
    end
    local sr, sg, sb, sa = src:GetShadowColor()
    if sr then
        dst:SetShadowColor(sr, sg, sb, sa or 1)
    end
    local sx, sy = src:GetShadowOffset()
    if sx then
        dst:SetShadowOffset(sx, sy)
    end
    if src.GetJustifyH then
        dst:SetJustifyH(src:GetJustifyH() or "LEFT")
    end
end

local function SnapshotFadeOutPos(pd, visualAlpha, now, fadeOutActive)
    if not fadeOutActive or visualAlpha <= 0.03 then
        pd._fadeOutX = nil
        return
    end
    local hp = pd.minaHp
    local headline = not (hp and hp.IsShown and hp:IsShown())
    local anchor = headline and pd.minaNameRow or hp
    if anchor and anchor.IsShown and anchor:IsShown() and anchor.GetCenter then
        local cx, cy = anchor:GetCenter()
        if cx and cy then
            pd._fadeOutX = cx
            pd._fadeOutY = cy
            pd._fadeOutScale = anchor:GetEffectiveScale() or 1
            pd._fadeOutAlpha = visualAlpha
            pd._fadeOutAt = now
            pd._fadeOutHeadline = headline
            return
        end
    end
    pd._fadeOutX = nil
end

function E.SpawnFadeOutGhost(plateData)
    if not plateData or plateData._onlyTargetHidden then return end
    local cx, cy = plateData._fadeOutX, plateData._fadeOutY
    local srcScale = plateData._fadeOutScale
    local startAlpha = plateData._fadeOutAlpha
    local now = GetTime and GetTime() or 0
    if not cx or not cy or not srcScale or srcScale <= 0 then return end
    if not startAlpha or startAlpha <= 0.03 then return end
    if (now - (plateData._fadeOutAt or 0)) > 0.15 then return end

    -- Skip plates already clipped at the viewport edge (camera turn) so ghosts don't linger on screen borders.
    local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
    local screenW = ((UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1024) * uiScale
    local screenH = ((UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 768) * uiScale
    local px, py = cx * srcScale, cy * srcScale
    local margin = 12
    if px < margin or px > (screenW - margin) or py < margin or py > (screenH - margin) then
        return
    end

    local dur = NP.module._fadeOutDuration or 0.2
    if dur <= 0 then return end

    if #activeFadeOutGhosts >= MAX_FADE_OUT_GHOSTS then
        local oldest = table.remove(activeFadeOutGhosts, 1)
        ReleaseFadeOutGhost(oldest)
    end

    local ghost = AcquireFadeOutGhost()
    local wfScale = (WorldFrame and WorldFrame.GetEffectiveScale and WorldFrame:GetEffectiveScale()) or 1
    if wfScale <= 0 then wfScale = 1 end
    ghost:SetScale(srcScale / wfScale)

    local headline = plateData._fadeOutHeadline == true
    local hp = plateData.minaHp
    local nameRow = plateData.minaNameRow
    local w, h = 148, 16
    if not headline and hp and hp.GetSize then
        local hw, hh = hp:GetSize()
        if hw and hw > 1 and hh and hh > 1 then
            w, h = hw, hh
        end
    elseif nameRow and nameRow.GetSize then
        local nw, nh = nameRow:GetSize()
        if nw and nw > 1 and nh and nh > 1 then
            w, h = nw, nh
        end
    end

    ghost:SetSize(w, h)
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", WorldFrame, "BOTTOMLEFT", cx, cy)

    local A = NP.atlas
    if headline then
        ghost.bar:Hide()
        if A then
            A.HideSlice(ghost.retailBg)
            A.HideSlice(ghost.retailFill)
            A.HideSlice(ghost.retailDeselected)
            A.HideSlice(ghost.retailSelected)
        end
        ghost.nameRow:ClearAllPoints()
        ghost.nameRow:SetAllPoints(ghost)
    else
        ghost.bar:Show()
        local minV, maxV = 0, 1
        local val = 1
        if hp and hp.GetMinMaxValues and hp.GetValue then
            minV, maxV = hp:GetMinMaxValues()
            val = hp:GetValue()
        end
        local pct = (maxV and maxV > minV) and ((val - minV) / (maxV - minV)) or 1
        if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
        local r = (hp and hp._colorR) or 1
        local g = (hp and hp._colorG) or 0.1
        local b = (hp and hp._colorB) or 0.1

        local cfg = NP.config and NP.config.GetCfg and NP.config.GetCfg() or {}
        local useRetail = NP.config and NP.config.IsRetailSkin and NP.config.IsRetailSkin() and A and ghost.retailBg
        if useRetail then
            if ghost.bar.bg then ghost.bar.bg:Hide() end
            if ghost.bar.br then ghost.bar.br:Hide() end
            ghost.bar:SetStatusBarColor(r, g, b, 0)

            local m = (h / 10)
            if m > 1 then m = 1 end
            A.LayoutSlice(ghost.retailBg, "barBg", ghost.bar, w, h, 2 * m, 3 * m, 6 * m, 6 * m)
            A.ShowSlice(ghost.retailBg)

            if pct > 0.001 and A.LayoutSlice(ghost.retailFill, "barFill", ghost.bar, w * pct, h, 0, 0, 0, 0) then
                A.SetSliceVertexColor(ghost.retailFill, r, g, b, 1)
                A.ShowSlice(ghost.retailFill)
            else
                A.HideSlice(ghost.retailFill)
            end

            local wasTarget = plateData._targetVisual == true
            if wasTarget and cfg.retailSelectionBorder ~= false and cfg.showTargetHighlight ~= false then
                local sel = 4 * m
                A.LayoutSlice(ghost.retailSelected, "selected", ghost.bar, w, h, sel, sel, sel, sel)
                A.ShowSlice(ghost.retailSelected)
            else
                A.HideSlice(ghost.retailSelected)
            end
            if (not wasTarget) and cfg.retailDeselectedOverlay ~= false then
                local des = 1 * m
                A.LayoutSlice(ghost.retailDeselected, "deselected", ghost.bar, w, h, des, des, des, des)
                A.ShowSlice(ghost.retailDeselected)
            else
                A.HideSlice(ghost.retailDeselected)
            end
        else
            if A then
                A.HideSlice(ghost.retailBg)
                A.HideSlice(ghost.retailFill)
                A.HideSlice(ghost.retailDeselected)
                A.HideSlice(ghost.retailSelected)
            end
            if ghost.bar.bg then ghost.bar.bg:Show() end
            if ghost.bar.br then ghost.bar.br:Show() end
            ghost.bar:SetMinMaxValues(0, 1)
            ghost.bar:SetValue(pct)
            local tex = ghost.bar:GetStatusBarTexture()
            if tex and tex.SetTexCoord then
                tex:SetTexCoord(0, pct, 0, 1)
            end
            ghost.bar:SetStatusBarColor(r, g, b, 1)
        end

        local namePos = NP.config and NP.config.GetNamePosition and NP.config.GetNamePosition() or "inside"
        local nameOverlayY = cfg.nameOverlayOffsetY or 0
        local padX = (cfg.nameRowPaddingX or 0) + ((namePos == "inside") and (C.BAR_TEXT_INSET or 4) or 0)
        ghost.nameRow:ClearAllPoints()
        ghost.nameRow:SetHeight(math.max(10, h + 2))
        if namePos == "inside" then
            ghost.nameRow:SetPoint("LEFT", ghost.bar, "LEFT", padX, nameOverlayY)
            ghost.nameRow:SetPoint("RIGHT", ghost.bar, "RIGHT", -padX, nameOverlayY)
        elseif namePos == "below" then
            ghost.nameRow:SetPoint("TOPLEFT", ghost.bar, "BOTTOMLEFT", padX, nameOverlayY)
            ghost.nameRow:SetPoint("TOPRIGHT", ghost.bar, "BOTTOMRIGHT", -padX, nameOverlayY)
        else
            ghost.nameRow:SetPoint("BOTTOMLEFT", ghost.bar, "TOPLEFT", padX, 3 + nameOverlayY)
            ghost.nameRow:SetPoint("BOTTOMRIGHT", ghost.bar, "TOPRIGHT", -padX, 3 + nameOverlayY)
        end
    end

    local srcName = plateData.minaName
    local srcPct = plateData.minaHpPct
    local showPct = (not headline) and srcPct and srcPct.IsShown and srcPct:IsShown()
        and (srcPct:GetText() or "") ~= ""
    if showPct then
        CopyFontStringStyle(ghost.hpPctFS, srcPct)
        ghost.hpPctFS:SetText(srcPct:GetText() or "")
        ghost.hpPctFS:ClearAllPoints()
        ghost.hpPctFS:SetPoint("RIGHT", ghost.nameRow, "RIGHT", 0, 0)
        ghost.hpPctFS:Show()
    else
        ghost.hpPctFS:Hide()
    end

    if srcName and srcName.GetText and (srcName:GetText() or "") ~= "" then
        CopyFontStringStyle(ghost.nameFS, srcName)
        ghost.nameFS:SetText(srcName:GetText() or "")
        ghost.nameFS:ClearAllPoints()
        ghost.nameFS:SetPoint("LEFT", ghost.nameRow, "LEFT", 0, 0)
        if showPct then
            ghost.nameFS:SetPoint("RIGHT", ghost.hpPctFS, "LEFT", -(C.NAME_TEXT_GAP or 4), 0)
        else
            ghost.nameFS:SetPoint("RIGHT", ghost.nameRow, "RIGHT", 0, 0)
        end
        ghost.nameFS:Show()
    else
        ghost.nameFS:Hide()
    end

    ghost._startAt = now
    ghost._dur = dur
    ghost._startAlpha = startAlpha
    ghost:SetAlpha(startAlpha)
    ghost:Show()
    activeFadeOutGhosts[#activeFadeOutGhosts + 1] = ghost
end

local function TickFadeOutGhosts(now)
    local count = #activeFadeOutGhosts
    if count == 0 then return end
    for i = count, 1, -1 do
        local ghost = activeFadeOutGhosts[i]
        local age = now - (ghost._startAt or now)
        local dur = ghost._dur or 0.2
        if age >= dur or dur <= 0 then
            table.remove(activeFadeOutGhosts, i)
            ReleaseFadeOutGhost(ghost)
        else
            local rem = 1 - (age / dur)
            ghost:SetAlpha((ghost._startAlpha or 1) * rem * rem)
        end
    end
end

local function EngineOnUpdate(_, elapsed)
    if not NP.config.IsModuleEnabled() or not NP.module.applied then return end

    -- Engine tick counter for per-frame memoization.
    NP.module._engineFrame = (NP.module._engineFrame or 0) + 1

    if NP.quest and NP.quest.TickDeferredRebuild then
        NP.quest.TickDeferredRebuild(NP.module._engineFrame)
    end

    -- 0. Castbar progress on active plates.
    NP.castbar.TickAllPlateCastBars()

    local hasTarget = UnitExists("target") and true or false

    -- 1. Harvest native alpha, then force plate root to 1 when target exists.
    -- retailCfg hoisted out of per-plate path (was 40 GetCfg/frame).
    -- awesome_wotlk: skip forcing alpha to 1 (stock dims non-target plates; awesome manages alpha/LoS).
    -- nameplateAlphaCompat: skip forcing alpha to 1 for addons that read native plate alpha as target identity.
    local skipAlphaForce = C_NamePlate ~= nil or NP.module._plateAlphaCompat
    local retailBehavior = NP.module._retailBehavior
    local retailCfg = retailBehavior and NP.config.GetCfg() or nil
    local levelSettleNow = GetTime and GetTime() or 0
    -- Single roster pass (was three pairs() sweeps).
    for _, pd in pairs(NP.module.plates) do
        local pl = pd.plate
        if not pl or not pl.IsShown or not pl:IsShown() then
        elseif pl.GetAlpha then
            local nativeAlpha = pl:GetAlpha() or 1.0
            pd._tokenNativeAlpha = nativeAlpha
            if hasTarget and pl.SetAlpha and not skipAlphaForce then
                -- Blizzard dims non-target plates; only re-assert 1 when it
                -- actually dimmed (skip the no-op SetAlpha on plates already at 1).
                if nativeAlpha < 0.9999 then
                    pl:SetAlpha(1)
                end
                pd._nativeAlpha = 1.0
            else
                pd._nativeAlpha = nativeAlpha
            end
        end
        if retailBehavior then
            NP.layout.ApplyRetailPlateScale(pd, NP.identity.IsTargetPlateVisual(pd, hasTarget), retailCfg)
        elseif pd._retailScale or pd._pendingRetailScale then
            NP.layout.SetRetailPlateScale(pd, 1)
        end
        if pd._levelSettleAt and levelSettleNow >= pd._levelSettleAt then
            pd._levelSettleAt = nil
            NP.gather.RefreshPlateName(pd, "level_settle")
        end
    end

    -- 2. Deferred queues. Roster map first: it queues plates, so it cannot run inside a drain.
    NP.unitcache.Flush()
    NP.identity.TickGroupTargetMatches()
    E.ProcessQueues()

    if NP.module._deferredTargetResolveFrames and NP.module._deferredTargetResolveFrames > 0 then
        NP.module._deferredTargetResolveFrames = NP.module._deferredTargetResolveFrames - 1
        if NP.module._deferredTargetResolveFrames == 0 then
            NP.identity.UpdateTargetContext()
            E.QueueMass(CB.OnUpdateNameplate)
        end
    end

    -- 3. Identity transitions (target / mouseover / focus / threat).
    NP.identity.ProcessContextTransitions()

    -- Client re-reveals native chrome on hover/target; name+level+bar fill on any plate.
    if NP.module.targetPlate then
        NP.discovery.ReassertHotChrome(NP.module.targetPlate)
    end
    if NP.module.mouseoverPlate and NP.module.mouseoverPlate ~= NP.module.targetPlate then
        NP.discovery.ReassertHotChrome(NP.module.mouseoverPlate)
    end
    for _, pd in pairs(NP.module.plates) do
        local pl = pd.plate
        if pl and pl.IsShown and pl:IsShown() then
            NP.discovery.ReassertNativeFontChrome(pd)
            -- Reassert native health-bar hide (cheap SetAlpha or texture-only if bar-compat on).
            NP.native_style.NeutralizeStatusBarVisual(pd.healthBar)
            if NP.discovery.ReassertMoPChrome then
                NP.discovery.ReassertMoPChrome(pd)
            end
        end
    end

    local threatBuckets = (C and C.THREAT_BUDGET_BUCKETS) or 4
    NP.module._budgetFrame = ((NP.module._budgetFrame or 0) + 1) % threatBuckets
    NP.gather.ProcessThreatTransitions()
    NP.widgets.UpdateComboTargetPlate()
    -- Re-show combo/class resources if target plate returned without a pointer change.
    if UnitExists("target") and NP.module.comboTargetPlate then
        local host = NP.module.comboTargetPlate._comboHost
        -- With both options off the host stays hidden, and re-syncing it would reflow the plate every frame.
        if NP.widgets.ShouldShowComboWidget() and NP.widgets.ShouldDisplayComboOnTarget()
            and (not host or (host.IsShown and not host:IsShown())) then
            NP.widgets.SyncComboPoints(NP.module.comboTargetPlate)
        end
    end

    -- 4. Reaction drift safety net (200ms).
    NP.module._driftElapsed = (NP.module._driftElapsed or 0) + elapsed
    if NP.module._driftElapsed >= DRIFT_INTERVAL then
        NP.module._driftElapsed = 0
        NP.gather.ProcessReactionDrift()
    end

    if NP.clickbox and NP.clickbox.TickPreview then
        NP.clickbox.TickPreview()
        NP.clickbox.TickSecureResize()
    end
    if NP.auras and NP.auras.TickPreview then
        NP.auras.TickPreview()
    end

    if NP.module._layoutPending and not InCombatLockdown() then
        NP.layout.FlushPendingPlateLayout()
    end

    -- 5. Stacking and clamping.
    NP.layout.UpdateStacking()

    -- 6. Depth sort (50ms throttle).
    NP.layout.UpdateDepthOrdering(elapsed)

    -- 7. Visual alpha on shown plates only; hidden re-apply on first tick after show.
    local onlyTarget = NP.module._onlyTargetPlates
    local canResize = not InCombatLockdown()
    local fadeInDur = NP.module._fadeInDuration or 0.2
    local fadeInActive = NP.module._fadeInEnabled and fadeInDur > 0
    local fadeOutActive = NP.module._fadeOutEnabled and (NP.module._fadeOutDuration or 0) > 0
    if NP.module._opacityEnabled or onlyTarget then
        local opacityEnabled = NP.module._opacityEnabled
        local fullParty = NP.module._opacityFullParty
        for _, pd in pairs(NP.module.plates) do
            local pl = pd.plate
            if pl and pl.IsShown and pl:IsShown() then
                local isTarget = NP.identity.IsTargetPlateVisual(pd, hasTarget)
                SyncTargetVisual(pd, isTarget)
                local hidden = onlyTarget and not NP.gather.IsOnlyTargetPlateAllowed(pd, isTarget) or false
                pd._onlyTargetHidden = hidden or nil
                if canResize then
                    NP.layout.SetPlateShrunk(pd, hidden)
                end
                local visualAlpha = 1.0
                if hidden then
                    visualAlpha = 0
                elseif opacityEnabled and not (isTarget
                    or ((not hasTarget) and NP.module._opacityFullNoTarget)
                    or (fullParty and NP.gather.IsGroupMemberPlate(pd))) then
                    visualAlpha = NP.module._opacityValue
                end
                if fadeInActive and visualAlpha > 0 then
                    visualAlpha = ApplyRevealFade(pd, visualAlpha, levelSettleNow, fadeInDur)
                end
                NP.layout.SetPlateVisualAlpha(pd, visualAlpha)
                SnapshotFadeOutPos(pd, visualAlpha, levelSettleNow, fadeOutActive)
            end
        end
    else
        for _, pd in pairs(NP.module.plates) do
            local pl = pd.plate
            if pl and pl.IsShown and pl:IsShown() then
                SyncTargetVisual(pd, NP.identity.IsTargetPlateVisual(pd, hasTarget))
                local visualAlpha = 1.0
                if fadeInActive then
                    visualAlpha = ApplyRevealFade(pd, visualAlpha, levelSettleNow, fadeInDur)
                end
                NP.layout.SetPlateVisualAlpha(pd, visualAlpha)
                SnapshotFadeOutPos(pd, visualAlpha, levelSettleNow, fadeOutActive)
                pd._onlyTargetHidden = nil
                if canResize and pl._duiOnlyTargetShrunk then
                    NP.layout.SetPlateShrunk(pd, false)
                end
            end
        end
    end
    TickFadeOutGhosts(levelSettleNow)

    -- 8. Rescan when WorldFrame child count changes.
    local n = NP.WorldGetNumChildren(WorldFrame)
    if n ~= NP.module.lastChildCount then
        NP.module.lastChildCount = n
        E.QueueFunction(NP.lifecycle.ScanNameplates)
    end

    -- 9. Periodic resync (CVars, caches).
    NP.module.scanElapsed = NP.module.scanElapsed + elapsed
    if NP.module.scanElapsed >= C.SCAN_INTERVAL then
        NP.module.scanElapsed = 0
        E.UpdateInstanceContext()
        E.SyncConfigSnapshot(true)
        local expiredGUIDs = NP.auras.CleanExpiredAuras()
        E.QueueFunction(NP.lifecycle.ScanNameplates)
        NP.gather.RefreshExpiredAuraPlates(expiredGUIDs, "scan_interval")
    end
end

-- Event handling

local function FindPlateDataByNameplateFrame(frame)
    if not frame then
        return nil
    end
    for _, plateData in pairs(NP.module.plates) do
        if plateData and (plateData.plate == frame or plateData.widgetHost == frame) then
            return plateData
        end
    end
    return nil
end

local function EngineOnEvent(_, event, unit, ...)
    if not NP.module.applied or not NP.config.IsModuleEnabled() then return end

    if event == "PLAYER_TARGET_CHANGED" then
        -- Target alpha stale at event time; resolved on next engine tick.
        NP.module.targetGUID = UnitGUID("target")
        NP.module._deferredTargetResolveFrames = 1
        NP.unitcache.LearnUnit("target")
        return
    end
    if event == "PLAYER_FOCUS_CHANGED" then
        NP.module.focusGUID = UnitGUID("focus")
        E.QueueMass(CB.OnUpdateCastbar)
        NP.unitcache.LearnUnit("focus")
        return
    end
    if event == "UPDATE_MOUSEOVER_UNIT" then
        NP.module.mouseoverGUID = UnitGUID("mouseover")
        if NP.quest and NP.quest.OnMouseover then
            NP.quest.OnMouseover()
        end
        NP.unitcache.LearnUnit("mouseover")
        return
    end
    if event == "UNIT_TARGET" and unit then
        if unit:match("^party%d+$") or unit:match("^raid%d+$") then
            -- A raid fires this many times a second; the engine tick runs one pass before the queues drain.
            NP.identity.RequestGroupTargetRefresh()
            E.QueueMass(CB.OnUpdateCastbar)
            return
        end
    end
    if event == "RAID_TARGET_UPDATE" then
        E.QueueMass(CB.OnUpdateRaidMarker)
        if NP.config.GetCfg().raidMarkHealthColor then
            E.QueueMass(CB.OnUpdateHealth)
        end
        return
    end
    if event == "UNIT_COMBO_POINTS"
        or event == "UPDATE_SHAPESHIFT_FORM"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "ACTIVE_TALENT_GROUP_CHANGED"
        or event == "PLAYER_TALENT_UPDATE" then
        E.QueueMass(CB.OnUpdateCombo)
        return
    end
    if event == "QUEST_LOG_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" then
        if NP.quest and NP.quest.OnQuestLogChanged then
            NP.quest.OnQuestLogChanged()
        end
        return
    end
    if event == "LOOT_OPENED" then
        if NP.quest and NP.quest.OnLootOpened then
            NP.quest.OnLootOpened()
        end
        return
    end
    if event == "PLAYER_TOTEM_UPDATE" then
        NP.widgets.OnTotemUpdate(unit)
        E.QueueMass(CB.OnUpdateNameplate)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        E.UpdateInstanceContext()
        E.SyncRetailStackingCVars()
        E.UpdatePartyArenaTokenMaps()
        NP.widgets.RefreshAllOwnTotems()
        if NP.module.inArena and NP.identity.UpdateArenaCastBindings then
            NP.identity.UpdateArenaCastBindings()
        end
        NP.identity.RefreshGroupTargetMatches()
        NP.auras.PruneCaches()
        if NP.cooldowns and NP.cooldowns.ResetAll then
            NP.cooldowns.ResetAll()
        end
        if NP.tap then
            NP.tap.PruneCache()
        end
        if NP.module._clampBossEnabled then
            E.QueueMass(CB.OnUpdateNameplate)
        end
        E.QueueMass(CB.OnUpdateCastbar)
        if NP.quest_coexist and NP.quest_coexist.Check then
            NP.quest_coexist.Check()
        end
        NP.unitcache.MarkGroupDirty()
        return
    end
    if event == "GROUP_ROSTER_UPDATE" or event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        E.UpdatePartyArenaTokenMaps()
        NP.identity.RefreshGroupTargetMatches()
        E.QueueMass(CB.OnUpdateCastbar)
        NP.unitcache.MarkGroupDirty()
        return
    end
    if event == "ARENA_OPPONENT_UPDATE" then
        -- Refresh arena maps on every ARENA_OPPONENT_UPDATE reason.
        E.UpdatePartyArenaTokenMaps()
        if NP.identity.UpdateArenaCastBindings then
            NP.identity.UpdateArenaCastBindings()
        end
        NP.identity.RefreshGroupTargetMatches()
        E.QueueMass(CB.OnUpdateCastbar)
        return
    end
    -- awesome_wotlk only; no-op on stock 3.3.5a (4 Hz poll remains).
    -- NAME_PLATE_CREATED: unitless frame with wrong bar color — register only, do not style.
    if event == "NAME_PLATE_CREATED" and C_NamePlate then
        local namePlateFrame = unit
        if namePlateFrame and not FindPlateDataByNameplateFrame(namePlateFrame) then
            local plateData = NP.lifecycle.RegisterPlate(namePlateFrame)
            if addon.debugMode then
                local bar = plateData and plateData.healthBar
                local r, g, b = bar and bar.GetStatusBarColor and bar:GetStatusBarColor()
                print(string.format("|cFFFFFF00[DUI nameplate debug]|r NAME_PLATE_CREATED t=%.3f registered=%s barColor=%s,%s,%s",
                    GetTime(), tostring(plateData ~= nil), tostring(r), tostring(g), tostring(b)))
            end
        end
        return
    end
    -- NAME_PLATE_UNIT_ADDED: valid reaction color; style here instead of next poll.
    if event == "NAME_PLATE_UNIT_ADDED" and C_NamePlate and unit then
        local nameplate = C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
        if nameplate then
            nameplate.namePlateUnitToken = unit
        end
        local plateData = FindPlateDataByNameplateFrame(nameplate)
        if not plateData and nameplate then
            -- Fallback in case NAME_PLATE_CREATED didn't fire for this frame.
            plateData = NP.lifecycle.RegisterPlate(nameplate)
        end
        local isNewSetup = plateData and not plateData.setupDone
        if addon.debugMode then
            local bar = plateData and plateData.healthBar
            local r, g, b
            if bar and bar.GetStatusBarColor then
                r, g, b = bar:GetStatusBarColor()
            end
            print(string.format("|cFFFFFF00[DUI nameplate debug]|r NAME_PLATE_UNIT_ADDED t=%.3f unit=%s hadPlateData=%s setupDone=%s barColor=%s,%s,%s",
                GetTime(), tostring(unit), tostring(plateData ~= nil), tostring(plateData and plateData.setupDone),
                tostring(r), tostring(g), tostring(b)))
        end
        if isNewSetup then
            NP.lifecycle.SetupPlate(plateData)
            -- Style immediately (no OnShow re-entrancy); avoids 1-frame native chrome flash.
            if plateData.plate and plateData.plate.IsShown and plateData.plate:IsShown() then
                NP.gather.RefreshPlateFull(plateData, "awesome_wotlk_unit_added")
            end
        end
        if plateData then
            plateData.namePlateUnitToken = unit
            if plateData.plate then
                plateData.plate.namePlateUnitToken = unit
            end
        end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        NP.module.playerInCombat = true
        -- Last moment before the lockdown: shrunk plates need their size back to be clickable in combat.
        for _, pd in pairs(NP.module.plates) do
            if pd.plate and pd.plate._duiOnlyTargetShrunk then
                NP.layout.SetPlateShrunk(pd, false)
            end
        end
        if NP.clickbox and NP.clickbox.OnCombatStart then
            NP.clickbox.OnCombatStart()
        end
        E.QueueMass(CB.OnUpdateThreatSituation)
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        NP.module.playerInCombat = false
        -- Let ProcessThreatTransitions run one flush pass to revert glow/tint.
        NP.module._threatNeedsFlush = true
        E.QueueMass(CB.OnUpdateThreatSituation)
        NP.module._deferredTargetResolveFrames = 1
        NP.auras.PruneCaches()
        if NP.tap then
            NP.tap.PruneCache()
        end
        NP.layout.FlushPendingPlateLayout()
        if NP.config.IsOffTargetCastMonitorActive(NP.config.GetCfg())
            and NP.castbar.PruneCastMonitorStaleState then
            NP.castbar.PruneCastMonitorStaleState()
        end
        return
    end
    if event == "UNIT_THREAT_SITUATION_UPDATE" then
        -- The glow is player-relative, and ProcessThreatTransitions already polls every plate in combat.
        if unit == "player" then
            E.QueueMass(CB.OnUpdateThreatSituation)
        end
        return
    end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- CLEU: `unit` is timestamp; normalize 5.4.8 (hideCaster + raidFlags) to 3.3.5a arg layout.
        local timestamp = unit
        local subevent = ...
        local isMoP = (type(select(2, ...)) == "boolean")
        if isMoP then
            local _, _, srcGUID, srcName, srcFlags, _, dstGUID, dstName, dstFlags = ...
            if NP.module._unitCacheCLEU then
                NP.unitcache.OnCombatLog(srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags)
            end
            if NP.auras.AURA_COMBATLOG_EVENTS[subevent] then
                NP.auras.HandleCombatLog(timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, select(11, ...))
            end
            if subevent == "SPELL_INTERRUPT" and NP.aura_advanced and NP.aura_advanced.HandleInterrupt then
                local spellId, _, _, extraSpellId, extraSpellName = select(11, ...)
                NP.aura_advanced.HandleInterrupt(dstGUID, spellId, extraSpellId, extraSpellName)
            end
            if NP.cooldowns and NP.cooldowns.TRACKED_SUBEVENTS and NP.cooldowns.TRACKED_SUBEVENTS[subevent] then
                local spellId = select(11, ...)
                NP.cooldowns.HandleCombatLog(subevent, srcGUID, srcName, srcFlags, spellId)
            end
            if NP.module._cleuCastbarEnabled then
                if NP.castbar.CAST_BREAK_EVENTS[subevent] then
                    NP.castbar.HandleCombatLogCastBreak(timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, select(11, ...))
                end
                if NP.module._cleuCastMonitorActive
                    and (NP.castbar.CAST_MONITOR_CLEU_EVENTS[subevent]
                        or NP.castbar.CLEU_WARMUP_EVENTS[subevent]) then
                    NP.castbar.CastMonitorOnCombatLog(timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags, select(11, ...))
                end
            end
        else
            if NP.module._unitCacheCLEU then
                local _, srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags = ...
                NP.unitcache.OnCombatLog(srcGUID, srcName, srcFlags, dstGUID, dstName, dstFlags)
            end
            if NP.auras.AURA_COMBATLOG_EVENTS[subevent] then
                NP.auras.HandleCombatLog(timestamp, ...)
            end
            if subevent == "SPELL_INTERRUPT" and NP.aura_advanced and NP.aura_advanced.HandleInterrupt then
                local dstGUID = select(5, ...)
                local spellId, _, _, extraSpellId, extraSpellName = select(8, ...)
                NP.aura_advanced.HandleInterrupt(dstGUID, spellId, extraSpellId, extraSpellName)
            end
            if NP.cooldowns and NP.cooldowns.TRACKED_SUBEVENTS and NP.cooldowns.TRACKED_SUBEVENTS[subevent] then
                local _, srcGUID, srcName, srcFlags = ...
                local spellId = select(8, ...)
                NP.cooldowns.HandleCombatLog(subevent, srcGUID, srcName, srcFlags, spellId)
            end
            if NP.module._cleuCastbarEnabled then
                if NP.castbar.CAST_BREAK_EVENTS[subevent] then
                    NP.castbar.HandleCombatLogCastBreak(timestamp, ...)
                end
                if NP.module._cleuCastMonitorActive
                    and (NP.castbar.CAST_MONITOR_CLEU_EVENTS[subevent]
                        or NP.castbar.CLEU_WARMUP_EVENTS[subevent]) then
                    NP.castbar.CastMonitorOnCombatLog(timestamp, ...)
                end
            end
        end
        return
    end

    if not unit then return end

    if event == "UNIT_AURA" then
        if unit == "player" then
            if NP.config.GetCfg().showClassResources == true then
                E.QueueMass(CB.OnUpdateCombo)
            end
            return
        end
        if unit == "target" or unit == "mouseover" or unit == "focus" then
            local refreshedGUID = NP.auras.DebuffRuntime.UpdateAuraCacheFromUnit(unit)
            local owner
            if unit == "target" or unit == "mouseover" then
                owner = NP.identity.FindUniquePlateForUnit(unit)
                if owner and refreshedGUID and not NP.state.GetPlateGUID(owner) then
                    NP.state.SetPlateGUID(owner, refreshedGUID, {
                        source = "AURA_HINT",
                        confidence = C.GUID_CONFIDENCE.AURA_HINT,
                    })
                end
            end
            if refreshedGUID then
                owner = owner or NP.state.GUIDToPlate[refreshedGUID]
                    or NP.auras.FindFallbackPlateForGUID(refreshedGUID)
            end
            if owner then
                E.QueuePlate(owner, CB.OnUpdateAuras)
            end
        elseif unit then
            -- Any token mapping to a visible plate: nameplateN with awesome_wotlk, or a group member.
            local guid = UnitGUID(unit)
            local owner = guid and NP.state.GUIDToPlate[guid]
            if not owner and guid and NP.identity.GetGroupUnitByGUID(guid) then
                owner = NP.identity.FindPlateForGroupGUID(guid, UnitName(unit))
            end
            if owner then
                NP.auras.DebuffRuntime.UpdateAuraCacheFromUnit(unit)
                E.QueuePlate(owner, CB.OnUpdateAuras)
            end
        end
        return
    end

    if event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" or event == "UNIT_SPELLCAST_INTERRUPTIBLE" then
        NP.castbar.OnInterruptibleChanged(unit, event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE")
        return
    end
    if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_FAILED_QUIET"
        or event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        NP.castbar.OnCastStopEvent(event, unit, ...)
        return
    end
    if event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
        NP.castbar.OnCastDelayedEvent(event, unit, ...)
        return
    end
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        NP.castbar.OnCastStartEvent(event, unit, ...)
        return
    end

    if event == "UNIT_POWER_FREQUENT" then
        if unit == "player" and NP.config.GetCfg().showClassResources == true then
            E.QueueMass(CB.OnUpdateCombo)
        end
        return
    end

    -- Health / power: prefer GUID map over full scan.
    if event == "UNIT_HEALTH" or event == "UNIT_POWER" or event == "UNIT_MAXPOWER" or event == "UNIT_MANA" or event == "UNIT_MAXMANA" then
        if unit == "player" and (event == "UNIT_POWER" or event == "UNIT_MAXPOWER")
            and NP.config.GetCfg().showClassResources == true then
            E.QueueMass(CB.OnUpdateCombo)
        end
        local unitGUID = UnitGUID(unit)
        local plateData = unitGUID and NP.state.GUIDToPlate[unitGUID]
        -- ResolvePlateUnit only covers target/focus/mouseover; skip O(n) scan for other units.
        if not plateData and (unit == "target" or unit == "focus" or unit == "mouseover") then
            for _, candidate in pairs(NP.module.plates) do
                if NP.identity.ResolvePlateUnit(candidate) == unit then
                    plateData = candidate
                    break
                end
            end
        end
        if plateData then
            if event == "UNIT_HEALTH" then
                E.QueuePlate(plateData, CB.OnUpdateHealth)
            else
                E.QueuePlate(plateData, CB.OnUpdatePower)
            end
        end
    end
end

-- Apply / Restore / Refresh

-- Re-run on every apply: RegisterEvent is idempotent, and restore unregisters the whole set.
local function RegisterEngineEvents(f)
    f:RegisterEvent("PLAYER_TARGET_CHANGED")
    f:RegisterEvent("PLAYER_FOCUS_CHANGED")
    f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
    f:RegisterEvent("UNIT_TARGET")
    f:RegisterEvent("UNIT_HEALTH")
    f:RegisterEvent("UNIT_POWER")
    f:RegisterEvent("UNIT_MAXPOWER")
    f:RegisterEvent("UNIT_AURA")
    f:RegisterEvent("UNIT_SPELLCAST_START")
    f:RegisterEvent("UNIT_SPELLCAST_STOP")
    f:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
    f:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    f:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
    f:RegisterEvent("UNIT_SPELLCAST_FAILED")
    f:RegisterEvent("UNIT_SPELLCAST_FAILED_QUIET")
    f:RegisterEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE")
    f:RegisterEvent("UNIT_SPELLCAST_INTERRUPTIBLE")
    f:RegisterEvent("UNIT_SPELLCAST_DELAYED")
    f:RegisterEvent("UNIT_SPELLCAST_CHANNEL_UPDATE")
    f:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    f:RegisterEvent("RAID_TARGET_UPDATE")
    f:RegisterEvent("UNIT_COMBO_POINTS")
    f:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    pcall(f.RegisterEvent, f, "UNIT_POWER_FREQUENT")
    pcall(f.RegisterEvent, f, "PLAYER_SPECIALIZATION_CHANGED")
    pcall(f.RegisterEvent, f, "ACTIVE_TALENT_GROUP_CHANGED")
    pcall(f.RegisterEvent, f, "PLAYER_TALENT_UPDATE")
    f:RegisterEvent("QUEST_LOG_UPDATE")
    f:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
    f:RegisterEvent("LOOT_OPENED")
    f:RegisterEvent("UNIT_THREAT_SITUATION_UPDATE")
    f:RegisterEvent("PLAYER_TOTEM_UPDATE")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("ARENA_OPPONENT_UPDATE")
    if C_NamePlate then
        f:RegisterEvent("NAME_PLATE_CREATED")
        f:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    end
end

local function RunNameplatesRefresh()
    if not NP.config.IsModuleEnabled() then
        addon:RestoreNameplatesSystem()
        return
    end
    if NP.module.applied then
        NP.module._cfgRev = (NP.module._cfgRev or 0) + 1
        E.SyncConfigSnapshot()
        NP.lifecycle.ScanNameplates()
        E.QueueMass(CB.OnUpdateNameplate)
    else
        addon:ApplyNameplatesSystem()
    end
end

local function RunNameplatesApply()
    if NP.module.applied then
        NP.lifecycle.ScanNameplates()
        E.SyncConfigSnapshot()
        return
    end
    if not NP.config.IsModuleEnabled() then return end

    NP.module.playerInCombat = UnitAffectingCombat and UnitAffectingCombat("player") and true or false
    NP.module._cfgRev = (NP.module._cfgRev or 0) + 1
    E.UpdateInstanceContext()
    E.UpdatePartyArenaTokenMaps()
    if NP.module.inArena and NP.identity.UpdateArenaCastBindings then
        NP.identity.UpdateArenaCastBindings()
    end
    E.SyncConfigSnapshot()

    NP.module.lastChildCount = NP.WorldGetNumChildren(WorldFrame)
    NP.module.scanElapsed = 0
    NP.module._depthSortElapsed = 0
    NP.module._driftElapsed = 0
    NP.module._castTickElapsed = 0

    if not NP.module.scannerFrame then
        NP.module.scannerFrame = CreateFrame("Frame", nil, WorldFrame)
        -- Late strata so native target alpha has settled.
        NP.module.scannerFrame:SetFrameStrata("TOOLTIP")
        NP.module.scannerFrame:SetFrameLevel(1)
    end
    NP.module.scannerFrame:SetScript("OnUpdate", EngineOnUpdate)
    NP.module.scannerFrame:Show()

    if not NP.module.eventFrame then
        local f = CreateFrame("Frame")
        f:SetScript("OnEvent", EngineOnEvent)
        NP.module.eventFrame = f
    end
    RegisterEngineEvents(NP.module.eventFrame)
    NP.module.eventFrame:Show()

    if NP.clickbox and NP.clickbox.InitSecureSystem then
        NP.clickbox.InitSecureSystem()
    end
    if NP.module.playerInCombat and NP.clickbox and NP.clickbox.OnCombatStart then
        NP.clickbox.OnCombatStart()
    end

    NP.module.applied = true
    NP.module.initialized = true
    NP.state.BindPersistentAuraDurations()
    NP.widgets.RefreshAllOwnTotems()
    NP.lifecycle.ScanNameplates()
    E.QueueMass(CB.OnUpdateNameplate)
end

local function RunNameplatesRestore()
    -- Disable hook dispatch before restore (HookScript callbacks are permanent).
    NP.module.applied = false
    if NP.module.scannerFrame then
        NP.module.scannerFrame:SetScript("OnUpdate", nil)
        NP.module.scannerFrame:Hide()
    end
    if NP.module.eventFrame then
        -- Hidden frames still fire OnEvent; unregister so CLEU stops dispatching while disabled.
        NP.module.eventFrame:UnregisterAllEvents()
        NP.module.eventFrame:Hide()
    end
    E.ResetQueues()
    E.ClearFadeOutGhosts()

    if NP.castbar and NP.castbar.Shutdown then
        NP.castbar.Shutdown()
    end

    if NP.module.threatCVarApplied and NP.module.savedThreatWarning and SetCVar then
        SetCVar("threatWarning", NP.module.savedThreatWarning)
    end
    if NP.module.classColorCVarApplied and NP.module.savedShowClassColorInNameplate ~= nil and SetCVar then
        SetCVar("ShowClassColorInNameplate", NP.module.savedShowClassColorInNameplate)
    end
    if NP.module.showVKeyCVarManaged and NP.module.savedShowVKeyCastbar ~= nil and SetCVar then
        SetCVar("showVKeyCastbar", NP.module.savedShowVKeyCastbar)
    end
    if NP.module.savedNameplateMotion ~= nil and SetCVar then
        pcall(SetCVar, "nameplateMotion", NP.module.savedNameplateMotion)
    end
    if NP.module.savedNameplateAllowOverlap ~= nil and SetCVar then
        pcall(SetCVar, "nameplateAllowOverlap", NP.module.savedNameplateAllowOverlap)
    end
    if NP.module.savedNameplateSmoothStacking ~= nil and SetCVar then
        pcall(SetCVar, "nameplateSmoothStacking", NP.module.savedNameplateSmoothStacking)
    end
    NP.module.threatCVarApplied = nil
    NP.module.savedThreatWarning = nil
    NP.module.classColorCVarApplied = nil
    NP.module.savedShowClassColorInNameplate = nil
    NP.module.showVKeyCVarManaged = nil
    NP.module.savedShowVKeyCastbar = nil
    NP.module.savedNameplateMotion = nil
    NP.module.savedNameplateAllowOverlap = nil
    NP.module.savedNameplateSmoothStacking = nil

    NP.layout.UpdateWorldFrameHeight(false)
    NP.layout.ResetRetailStacking()
    if NP.layout.RestoreDepthOrdering then
        NP.layout.RestoreDepthOrdering()
    end
    NP.module._clampTargetEnabled = nil
    NP.module._clampBossEnabled = nil
    NP.module._clampTopInset = nil
    NP.module.inPvEInstance = nil
    NP.module._layoutPending = nil
    NP.module._depthSortElapsed = nil
    NP.module._castTickElapsed = nil
    if not NP.module._pendingWorldFrameExtend then
        NP.module._worldFrameExtended = nil
    end

    for guid in pairs(NP.state.GUIDToPlate) do
        NP.state.GUIDToPlate[guid] = nil
    end
    for guid in pairs(NP.state.PlateAuraCache) do
        NP.state.PlateAuraCache[guid] = nil
    end
    if NP.state.PlateTapCache then
        for guid in pairs(NP.state.PlateTapCache) do
            NP.state.PlateTapCache[guid] = nil
        end
    end
    for guid in pairs(NP.auras.DRState or {}) do
        NP.auras.DRState[guid] = nil
    end
    if NP.cooldowns and NP.cooldowns.ResetAll then
        NP.cooldowns.ResetAll()
    end
    for name in pairs(NP.state.AuraGUIDByName) do
        NP.state.AuraGUIDByName[name] = nil
    end
    if NP.quest and NP.quest.ClearIndex then
        NP.quest.ClearIndex()
    end
    for icon in pairs(NP.state.AuraGUIDByRaidIcon) do
        NP.state.AuraGUIDByRaidIcon[icon] = nil
    end
    NP.unitcache.Stop()

    for _, plateData in pairs(NP.module.plates) do
        -- Hide module visuals and restore native chrome.
        NP.lifecycle.InvalidatePlateVisuals(plateData, true)
        NP.layout.HideMinaStack(plateData)
        NP.layout.SetPlateVisualAlpha(plateData, 1.0)
        NP.discovery.RestoreNativeChrome(plateData)

        local plate = plateData.plate
        if plate then
            if not InCombatLockdown() then
                if NP.clickbox and NP.clickbox.RestorePlate then
                    NP.clickbox.RestorePlate(plateData)
                elseif plate.SetHitRectInsets then
                    plate:SetHitRectInsets(0, 0, 0, 0)
                end
                if plate.SetScale then plate:SetScale(1) end
                if plate.SetClampedToScreen then
                    plate:SetClampedToScreen(false)
                    plate:SetClampRectInsets(0, 0, 0, 0)
                end
            end
            if plate.BGHframe and plate.BGHframe.ModifyIcon then
                plate.BGHframe:ModifyIcon()
            end
            plate.shouldModifyBGH = nil
        end
        plateData._clamped = nil
        plateData._clickAreaPending = nil
        plateData._retailScale = nil
        plateData._retailStackingApplied = nil
        plateData._bghCompatApplied = nil
        plateData._layoutSig = nil
        if NP.clickbox and NP.clickbox.ResetPlate then
            NP.clickbox.ResetPlate(plateData)
        end
        if plate and plate._dragonUINameplateHookState
            and plate._dragonUINameplateHookState.plateData == plateData then
            plate._dragonUINameplateHookState.plateData = nil
        end
        plateData.plateLevel = nil
    end

    NP.module.plates = {}
    NP.module.targetPlate = nil
    NP.module.targetGUID = nil
    NP.module.focusPlate = nil
    NP.module.focusGUID = nil
    NP.module.mouseoverPlate = nil
    NP.module.mouseoverGUID = nil
    NP.module.comboTargetPlate = nil
    NP.module.playerInCombat = nil
    NP.module._castMonitorEnabled = nil
    NP.module._castMonitorSignature = nil
    NP.module._clickboxSliderAutoShow = nil
    NP.module._clickboxSliderIdleUntil = nil
    NP.module._clickboxNativeW = nil
    NP.module._clickboxNativeH = nil
    NP.module._clickboxSecurePending = nil
    NP.module.applied = false
end

function addon:RefreshNameplates()
    if InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("nameplates_refresh", RunNameplatesRefresh)
        return
    end
    RunNameplatesRefresh()
end

function addon:ApplyNameplatesSystem()
    if InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("nameplates_apply", RunNameplatesApply)
        return
    end
    RunNameplatesApply()
end

function addon:RestoreNameplatesSystem()
    if InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("nameplates_restore", RunNameplatesRestore)
        return
    end
    RunNameplatesRestore()
end

-- Profile change bootstrap

local function OnProfileChanged()
    if NP.config.IsModuleEnabled() then
        addon:ApplyNameplatesSystem()
    elseif addon:ShouldDeferModuleDisable("nameplates", NP.module) then
        return
    else
        addon:RestoreNameplatesSystem()
    end
end

local function BootstrapNameplates()
    if NP.module._bootstrapped then
        return
    end
    NP.module._bootstrapped = true
    if NP.config.IsModuleEnabled() then
        addon:ApplyNameplatesSystem()
    end
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "DragonUI" then
        addon:After(0.5, function()
            if addon.db and addon.db.RegisterCallback then
                addon.db.RegisterCallback(NP, "OnProfileChanged", OnProfileChanged)
                addon.db.RegisterCallback(NP, "OnProfileCopied", OnProfileChanged)
                addon.db.RegisterCallback(NP, "OnProfileReset", OnProfileChanged)
            end
        end)
    end
end)

if addon.core and addon.core.RegisterMessage then
    addon.core.RegisterMessage(NP, "DRAGONUI_READY", BootstrapNameplates)
end
