-- Copyright (c) 2026 DragonUI548. Native DBM 5.4.10 (MoP 5.4.8) adapter for BossMods.
--
-- Verified against Whitemane's DBM-Core (5.4.10 r11061) & DBM-StatusBarTimers (DBT.lua):
--   * DBM.Bars = DBT:New() with .mainAnchor and .secAnchor directly on DBM.Bars.
--   * fireEvent("DBM_TimerStart", id, msg, timer..DBM_CORE_SEC) -> 3rd arg is a STRING; numeric
--     duration and icon texture are read directly from DBM.Bars:GetBar(id) (created right before).
--   * fireEvent("DBM_TimerStop", id)
--   * fireEvent("DBM_Announce", message)
--   * fireEvent("DBM_SpecWarn", message) -> special warnings use a distinct event in 5.4.10!
--   * fireEvent("wipe", mod) / fireEvent("kill", mod) -> lowercase in 5.4.10!
--   * Orphan timers (/dbm timer, /dbm pull, /dbm break, pizza timers) go through DBM.Bars:CreateBar.
--   * Hidden DBT bar frames stop running OnUpdate, so a lightweight reaper ticks bar.timer down
--     and cancels expired hidden bars so DBT never hits its 15-bar cap.

local addon = select(2, ...)
local BM = addon.BossMods
if not BM then return end

local OWNER = {}
local hookedCallbacks = false
local hookedDBT = false
local suppressionActive = false
local reaperFrame
local reaperAccum = 0

function BM.DBMPresent()
    local d = _G.DBM
    return (d and type(d.RegisterCallback) == "function") and true or false
end

local function parseDuration(val)
    if type(val) == "number" then return val end
    if type(val) == "string" then
        local num = tonumber(val:match("[%d%.]+"))
        if num then return num end
    end
    return nil
end

local function extractSpellID(id)
    if type(id) ~= "string" then return nil end
    local sid = id:match("^Timer(%d+)") or id:match("(%d%d%d%d+)")
    return sid and tonumber(sid) or nil
end

local function readDBTBar(id)
    local d = _G.DBM
    local bars = d and d.Bars
    if not (bars and bars.GetBar) then return nil end
    local ok, bar = pcall(bars.GetBar, bars, id)
    if not (ok and bar) then return nil end

    local dur = tonumber(bar.timer) or tonumber(bar.totalTime)
    local maxT = tonumber(bar.totalTime) or dur
    local icon, label
    if bar.frame and bar.frame.GetName then
        local fname = bar.frame:GetName()
        if fname then
            local iconTex = _G[fname .. "BarIcon1"]
            if iconTex and iconTex.GetTexture then
                icon = iconTex:GetTexture()
            end
            local nameFS = _G[fname .. "BarName"]
            if nameFS and nameFS.GetText then
                label = nameFS:GetText()
            end
        end
    end
    return dur, maxT, icon, label
end

-- ============================ DBM Callbacks =================================

local function onTimerStart(_, id, msg, timerStr)
    if not BM.applied then return end
    if id == nil then return end

    local dur, maxT, icon, barLabel = readDBTBar(id)
    dur = dur or parseDuration(timerStr)
    if not dur or dur <= 0 then return end

    local label = (msg and msg ~= "" and msg) or barLabel or tostring(id)
    local spellID = extractSpellID(id)
    if not icon and spellID and GetSpellInfo then
        icon = select(3, GetSpellInfo(spellID))
    end
    BM.BusStartBar(OWNER, id, label, dur, icon, false, maxT or dur, spellID)
end

local function onTimerStop(_, id)
    if id == nil then return end
    BM.BusStopBar(OWNER, id)
end

local function onAnnounce(_, message, icon, announceType)
    if not BM.applied then return end
    if not message or message == "" then return end
    if BM.ShowWarningFromDBM then
        BM.ShowWarningFromDBM(false, message, icon, announceType)
    end
end

local function onSpecWarn(_, message, icon)
    if not BM.applied then return end
    if not message or message == "" then return end
    if BM.ShowWarningFromDBM then
        BM.ShowWarningFromDBM(true, message, icon, nil)
    end
end

local function onEncounterEnd()
    BM.BusStopAll(OWNER)
end

-- ============================ DBT Suppression & Reaper ======================

local function hookAnchorHide(frame)
    if not frame or frame._duiBossModsHooked then return end
    frame._duiBossModsHooked = true
    frame:HookScript("OnShow", function(self)
        if suppressionActive then
            self:Hide()
        end
    end)
end

local function ensureReaper()
    if reaperFrame then return reaperFrame end
    reaperFrame = CreateFrame("Frame")
    reaperFrame:Hide()
    reaperFrame:SetScript("OnUpdate", function(_, elapsed)
        if not suppressionActive then return end
        reaperAccum = reaperAccum + elapsed
        if reaperAccum < 0.25 then return end
        local dt = reaperAccum
        reaperAccum = 0

        local d = _G.DBM
        local bars = d and d.Bars
        if not (bars and bars.GetBarIterator) then return end

        local expired
        for bar in bars:GetBarIterator() do
            if bar and not bar.dead and type(bar.timer) == "number" then
                bar.timer = bar.timer - dt
                if bar.timer <= 0 then
                    expired = expired or {}
                    expired[#expired + 1] = bar
                end
            end
        end
        if expired then
            for _, bar in ipairs(expired) do
                if bar.Cancel and not bar.dead then
                    pcall(bar.Cancel, bar)
                end
            end
        end
    end)
    return reaperFrame
end

function BM.UpdateDBMSuppression()
    local d = _G.DBM
    local bars = d and d.Bars
    local want = BM.applied and BM.DBMPresent() and (BM.GetOpt("suppressDBM") ~= false)
    suppressionActive = want and true or false

    if bars then
        local mainA = bars.mainAnchor
        local secA  = bars.secAnchor
        if suppressionActive then
            if mainA then hookAnchorHide(mainA); mainA:Hide() end
            if secA  then hookAnchorHide(secA);  secA:Hide()  end
        else
            if mainA then mainA:Show() end
            if secA  then secA:Show()  end
        end
    end

    local rf = ensureReaper()
    if suppressionActive then
        reaperAccum = 0
        rf:Show()
    else
        rf:Hide()
    end
end

-- ============================ Hook DBT.Bars directly ========================
-- Captures orphan timers (/dbm timer, /dbm pull, /dbm break, LFG/pizza timers)
-- that go through DBM.Bars:CreateBar without firing DBM_TimerStart, and handles
-- timer updates (DBM 5.4.10 has no DBM_TimerUpdate callback).

local function hookDBT()
    if hookedDBT then return end
    local d = _G.DBM
    local bars = d and d.Bars
    if not bars then return end
    hookedDBT = true

    if type(bars.CreateBar) == "function" then
        hooksecurefunc(bars, "CreateBar", function(_, timer, id, icon, _, _, _, isDummy)
            if not BM.applied or isDummy or id == nil then return end
            if BM.BusHasBar(OWNER, id) then return end
            local dur = tonumber(timer)
            if not dur or dur <= 0 then return end
            -- Defer one tick so DBM_TimerStart (if fired right after CreateBar) wins with its clean msg.
            addon:After(0.02, function()
                if not BM.applied or BM.BusHasBar(OWNER, id) then return end
                local liveDur, maxT, liveIcon, liveLabel = readDBTBar(id)
                local finalDur = liveDur or dur
                if finalDur and finalDur > 0 then
                    BM.BusStartBar(OWNER, id, liveLabel or tostring(id), finalDur,
                        liveIcon or icon, false, maxT or finalDur, extractSpellID(id))
                end
            end)
        end)
    end

    if type(bars.CancelBar) == "function" then
        hooksecurefunc(bars, "CancelBar", function(_, id)
            if id ~= nil then
                BM.BusStopBar(OWNER, id)
            end
        end)
    end

    if type(bars.UpdateBar) == "function" then
        hooksecurefunc(bars, "UpdateBar", function(_, id, elapsed, totalTime)
            if not BM.applied or id == nil then return end
            if BM.BusHasBar(OWNER, id) then
                BM.BusUpdateBar(OWNER, id, tonumber(elapsed) or 0, tonumber(totalTime) or 0)
            end
        end)
    end
end

-- ============================ Adapter Init ==================================

function BM.InitDBMAdapter()
    if not BM.DBMPresent() then return false end
    local d = _G.DBM

    if not hookedCallbacks then
        hookedCallbacks = true
        d:RegisterCallback("DBM_TimerStart", onTimerStart)
        d:RegisterCallback("DBM_TimerStop",  onTimerStop)
        d:RegisterCallback("DBM_Announce",   onAnnounce)
        d:RegisterCallback("DBM_SpecWarn",   onSpecWarn)
        d:RegisterCallback("wipe",           onEncounterEnd)
        d:RegisterCallback("kill",           onEncounterEnd)
    end

    hookDBT()
    BM.UpdateDBMSuppression()
    return true
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
loader:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "DBM-Core" and name ~= "DBM-StatusBarTimers" then
        return
    end
    if BM.applied then
        BM.InitDBMAdapter()
    end
end)
