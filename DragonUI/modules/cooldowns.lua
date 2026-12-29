-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

-- ============================================================================
-- DragonUI - Cooldown Text Module (OmniCC-style)
-- Displays scaled, color-tiered countdown timers on action buttons with
-- optional finish effects (Pulse, Shine, Alert, Activate) via metatable hook.
-- ============================================================================

local addon = select(2, ...)
local L = addon.L
local floor = math.floor
local max = math.max
local format = string.format
local GetTime = GetTime
local hooksecurefunc = hooksecurefunc

local function round(x)
    return floor(x + 0.5)
end

local CooldownsModule = {
    initialized = false,
    applied = false,
    hooks = {},
}
addon.CooldownsModule = CooldownsModule

if addon.RegisterModule then
    addon:RegisterModule("cooldowns", CooldownsModule,
        L["Cooldown Text"],
        L["Cooldown text on action buttons"])
end

addon.CooldownText = {}

-- OmniCC constants
local ICON_SIZE = 36
local DAY, HOUR, MINUTE = 86400, 3600, 60
local DAYISH, HOURISH, MINUTEISH, SOONISH = 3600 * 23.5, 60 * 59.5, 59.5, 5.5
local TICK_FAST, TICK_SLOW = 0.05, 0.10

local DEFAULT_TEXT_ANCHOR = { 'CENTER', 0, 0 }
local DEFAULT_FONT_FACE = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- Exact OmniCC tier styles (color + scale multiplier)
local OMNICC_STYLES = {
    soon     = { r = 1,   g = 0.1,  b = 0.1, a = 1,   scale = 1.50 },
    seconds  = { r = 1,   g = 1,    b = 0.1, a = 1,   scale = 1.00 },
    minutes  = { r = 1,   g = 1,    b = 1,   a = 1,   scale = 1.00 },
    hours    = { r = 0.7, g = 0.7,  b = 0.7, a = 1,   scale = 0.75 },
    charging = { r = 1,   g = 0.98, b = 0.4, a = 0.8, scale = 0.65 },
}

-- ============================================================================
-- FINISH EFFECTS (OmniCC: Pulse, Shine, Alert, Activate)
-- ============================================================================

local function GetButtonIcon(button)
    if not button then return nil end
    if button.icon then return button.icon end
    local name = button.GetName and button:GetName()
    return name and _G[name .. 'Icon'] or nil
end

-- 1. Pulse: additive icon copy scales up to 2.5x and bounces back in 0.6s
local PULSE_SCALE = 2.5
local PULSE_DURATION = 0.6
local pulseFrames = setmetatable({}, { __mode = "k" })

local function PulseAnim_OnFinished(self)
    local frame = self:GetParent()
    if frame and frame:IsShown() then
        frame:Hide()
    end
end

local function PulseScale_OnFinished(self)
    if self.reverse then
        self.reverse = nil
        self:GetParent():Finish()
    else
        self.reverse = true
    end
end

local function RunPulseEffect(cooldown)
    local button = cooldown:GetParent()
    local srcIcon = GetButtonIcon(button)
    if not button or not srcIcon then return end

    local pulse = pulseFrames[cooldown]
    if not pulse then
        pulse = CreateFrame('Frame', nil, button)
        pulse:Hide()
        pulse:SetAllPoints(button)
        pulse:SetToplevel(true)
        pulse:SetScript('OnHide', function(self)
            if self.animation and self.animation:IsPlaying() then
                self.animation:Stop()
            end
            self:Hide()
        end)

        local icon = pulse:CreateTexture(nil, 'OVERLAY')
        icon:SetBlendMode('ADD')
        icon:SetAllPoints()
        pulse.icon = icon

        local g = pulse:CreateAnimationGroup()
        g:SetLooping('BOUNCE')
        g:SetScript('OnFinished', PulseAnim_OnFinished)

        local grow = g:CreateAnimation('Scale')
        grow:SetScale(PULSE_SCALE, PULSE_SCALE)
        grow:SetOrigin('CENTER', 0, 0)
        grow:SetDuration(PULSE_DURATION / 2)
        grow:SetOrder(0)
        grow:SetScript('OnFinished', PulseScale_OnFinished)

        pulse.animation = g
        pulse.grow = grow
        pulseFrames[cooldown] = pulse
    end

    if pulse.animation:IsPlaying() then
        pulse.animation:Stop()
    end
    pulse.grow.reverse = nil

    local r, g, b = srcIcon:GetVertexColor()
    pulse.icon:SetTexture(srcIcon:GetTexture())
    pulse.icon:SetVertexColor(r, g, b, 0.7)
    pulse:Show()
    pulse.animation:Play()
end

-- 2. Shine: star4 starburst scales to 5x and fades out in 0.75s
local SHINE_TEXTURE = "Interface\\Cooldown\\star4"
local SHINE_DURATION = 0.75
local SHINE_SCALE = 5
local shineFrames = setmetatable({}, { __mode = "k" })

local function ShineAnim_OnFinished(self)
    local frame = self:GetParent()
    if frame and frame:IsShown() then
        frame:Hide()
    end
end

local function RunShineEffect(cooldown)
    local button = cooldown:GetParent()
    if not button then return end

    local shine = shineFrames[cooldown]
    if not shine then
        shine = CreateFrame('Frame', nil, button)
        shine:Hide()
        shine:SetAllPoints(button)
        shine:SetToplevel(true)
        shine:SetScript('OnHide', function(self)
            if self.animation and self.animation:IsPlaying() then
                self.animation:Finish()
            end
            self:Hide()
        end)

        local icon = shine:CreateTexture(nil, 'OVERLAY')
        icon:SetPoint('CENTER')
        icon:SetBlendMode('ADD')
        icon:SetAllPoints(shine)
        icon:SetTexture(SHINE_TEXTURE)

        local group = shine:CreateAnimationGroup()
        group:SetScript('OnFinished', ShineAnim_OnFinished)
        group:SetLooping('NONE')

        local startTrans = group:CreateAnimation('Alpha')
        startTrans:SetChange(-1)
        startTrans:SetDuration(0)
        startTrans:SetOrder(0)

        local grow = group:CreateAnimation('Scale')
        grow:SetOrigin('CENTER', 0, 0)
        grow:SetScale(SHINE_SCALE, SHINE_SCALE)
        grow:SetDuration(SHINE_DURATION / 2)
        grow:SetOrder(1)

        local brighten = group:CreateAnimation('Alpha')
        brighten:SetChange(1)
        brighten:SetDuration(SHINE_DURATION / 2)
        brighten:SetOrder(1)

        local shrink = group:CreateAnimation('Scale')
        shrink:SetOrigin('CENTER', 0, 0)
        shrink:SetScale(-SHINE_SCALE, -SHINE_SCALE)
        shrink:SetDuration(SHINE_DURATION / 2)
        shrink:SetOrder(2)

        local fade = group:CreateAnimation('Alpha')
        fade:SetChange(-1)
        fade:SetDuration(SHINE_DURATION / 2)
        fade:SetOrder(2)

        shine.animation = group
        shineFrames[cooldown] = shine
    end

    if shine.animation:IsPlaying() then
        shine.animation:Finish()
    end
    shine:Show()
    shine.animation:Play()
end

-- 3. Alert: flashes the spell icon at the center of the screen
local alertFrame, alertIcon, alertAnims

local function EnsureAlertEffect()
    if alertFrame then return end
    alertFrame = CreateFrame('Frame', nil, UIParent)
    alertFrame:SetPoint('CENTER')
    alertFrame:SetSize(50, 50)
    alertFrame:SetAlpha(0)
    alertFrame:Hide()

    alertIcon = alertFrame:CreateTexture(nil, 'OVERLAY')
    alertIcon:SetAllPoints()

    alertAnims = alertFrame:CreateAnimationGroup()
    alertAnims:SetLooping('NONE')
    alertAnims:SetScript('OnFinished', function()
        alertFrame:Hide()
    end)

    local function AddAnim(animType, change, order)
        local anim = alertAnims:CreateAnimation(animType)
        anim:SetDuration(0.3)
        anim:SetOrder(order)
        if animType == 'Scale' then
            anim:SetOrigin('CENTER', 0, 0)
            anim:SetScale(change, change)
        else
            anim:SetChange(change)
        end
    end

    AddAnim('Scale', 2.5, 1)
    AddAnim('Alpha', 0.7, 1)
    AddAnim('Scale', -2.5, 2)
    AddAnim('Alpha', -0.7, 2)
end

local function RunAlertEffect(cooldown)
    local button = cooldown:GetParent()
    local srcIcon = GetButtonIcon(button)
    if not srcIcon then return end

    EnsureAlertEffect()
    alertIcon:SetTexture(srcIcon:GetTexture())
    alertIcon:SetVertexColor(srcIcon:GetVertexColor())
    alertFrame:Show()
    if alertAnims:IsPlaying() then
        alertAnims:Finish()
    end
    alertAnims:Play()
end

-- 4. Activate: Blizzard spell activation proc glow overlay
local activateOverlays = setmetatable({}, { __mode = "k" })

local function ActivateAnimIn_OnFinished(self)
    self:Stop()
    local parent = self:GetParent()
    if parent and parent.animOut then
        parent.animOut:Play()
    end
end

local function RunActivateEffect(cooldown)
    local button = cooldown:GetParent()
    if not button then return end

    local overlay = activateOverlays[cooldown]
    if not overlay then
        local ok, frame = pcall(CreateFrame, 'Frame', nil, button, 'ActionBarButtonSpellActivationAlert')
        if not ok or not frame then return end
        local width, height = button:GetSize()
        if not width or width <= 0 then width = ICON_SIZE end
        if not height or height <= 0 then height = ICON_SIZE end
        frame:SetSize(width * 1.4, height * 1.4)
        frame:SetFrameLevel(frame:GetFrameLevel() + 5)
        frame:SetPoint('TOPLEFT', button, 'TOPLEFT', -width * 0.2, height * 0.2)
        frame:SetPoint('BOTTOMRIGHT', button, 'BOTTOMRIGHT', width * 0.2, -height * 0.2)
        if frame.animIn then
            frame.animIn:HookScript('OnFinished', ActivateAnimIn_OnFinished)
        end
        overlay = frame
        activateOverlays[cooldown] = overlay
    end

    if overlay.animOut and overlay.animOut:IsPlaying() then
        overlay.animOut:Stop()
    end
    if overlay.animIn then
        overlay.animIn:Play()
    end
end

local FINISH_EFFECTS = {
    pulse    = RunPulseEffect,
    shine    = RunShineEffect,
    alert    = RunAlertEffect,
    activate = RunActivateEffect,
}

local function TriggerFinishEffect(cooldown, settings)
    if not cooldown or not settings or cooldown._dui_effectFired then return end
    local effectKey = settings.finish_effect
    if not effectKey or effectKey == "none" then return end
    local minDur = tonumber(settings.min_effect_duration) or 30
    local dur = cooldown._dui_cdDur or 0
    if dur < minDur then return end
    if not cooldown:IsVisible() then return end

    local runner = FINISH_EFFECTS[effectKey]
    if runner then
        cooldown._dui_effectFired = true
        runner(cooldown)
    end
end

-- ============================================================================
-- OMNICC TIMER FORMATTING & STYLING
-- ============================================================================

local function GetCooldownAbRatio(cooldown)
    local width = cooldown and cooldown.GetWidth and cooldown:GetWidth() or 0
    if width <= 0 then
        local parent = cooldown and cooldown:GetParent()
        width = parent and parent.GetWidth and parent:GetWidth() or ICON_SIZE
    end
    if width <= 0 then width = ICON_SIZE end
    return round(width) / ICON_SIZE
end

local function GetTextStyleKey(remain, isCharging)
    if isCharging then
        return 'charging'
    elseif remain < SOONISH then
        return 'soon'
    elseif remain < MINUTEISH then
        return 'seconds'
    elseif remain < HOURISH then
        return 'minutes'
    else
        return 'hours'
    end
end

local function FormatOmniCCTime(remain, wholeSeconds, mmSSDuration)
    if not wholeSeconds and remain < 5 then
        return format('%.1f', remain)
    elseif remain < MINUTEISH then
        local seconds = round(remain)
        return seconds ~= 0 and tostring(seconds) or ''
    elseif mmSSDuration and mmSSDuration > 0 and remain < mmSSDuration then
        local seconds = round(remain)
        return format('%d:%02d', floor(seconds / MINUTE), seconds % MINUTE)
    elseif remain < HOURISH then
        return format('%dm', round(remain / MINUTE))
    elseif remain < DAYISH then
        return format('%dh', round(remain / HOUR))
    else
        return format('%dd', round(remain / DAY))
    end
end

local function ApplyTextStyle(cooldown, styleKey, db, force)
    local label = cooldown and cooldown.text
    if not label then return end
    local style = OMNICC_STYLES[styleKey] or OMNICC_STYLES.minutes
    local baseSize = (db and db.font_size) or 18
    local scaleText = (db == nil) or (db.scale_text ~= false)
    local abRatio = cooldown._dui_abRatio or GetCooldownAbRatio(cooldown)
    cooldown._dui_abRatio = abRatio

    local targetSize = max(6, floor(baseSize * style.scale * (scaleText and abRatio or 1) + 0.5))
    local fontFlags = (db and db.font and db.font[3]) or 'OUTLINE'

    if force or cooldown._dui_appliedStyle ~= styleKey or cooldown._dui_appliedSize ~= targetSize then
        if not label:SetFont(DEFAULT_FONT_FACE, targetSize, fontFlags) then
            label:SetFont("Fonts\\FRIZQT__.TTF", targetSize, fontFlags)
        end
        cooldown._dui_appliedStyle = styleKey
        cooldown._dui_appliedSize = targetSize
    end

    -- Apply tier color (minutes/hours honor custom db.color if user changed it from white)
    local dbColor = db and db.color
    if styleKey == 'minutes' and dbColor then
        label:SetTextColor(dbColor[1] or 1, dbColor[2] or 1, dbColor[3] or 1, dbColor[4] or 1)
    elseif styleKey == 'hours' and dbColor then
        label:SetTextColor((dbColor[1] or 1) * 0.7, (dbColor[2] or 1) * 0.7, (dbColor[3] or 1) * 0.7, dbColor[4] or 1)
    else
        label:SetTextColor(style.r, style.g, style.b, style.a)
    end
end

local function StopCountdown(cooldown, blankText)
    cooldown.remain = nil
    cooldown._dui_isCharging = nil
    cooldown._dui_appliedStyle = nil
    if cooldown.textHolder then
        cooldown.textHolder:Hide()
    end
    local label = cooldown.text
    if label then
        label:Hide()
        if blankText then
            label:SetText('')
        end
    end
end

local function SyncTextHolderLevel(cooldown)
    local holder = cooldown and cooldown.textHolder
    if not holder then return end
    local parent = cooldown:GetParent()
    local targetLevel = cooldown:GetFrameLevel() + 5
    if parent and parent.GetFrameLevel then
        targetLevel = max(targetLevel, parent:GetFrameLevel() + 5)
    end
    holder:SetFrameLevel(targetLevel)
end

local function AnchorCooldownText(cooldown, db)
    local holder = cooldown and cooldown.textHolder
    local label = cooldown and cooldown.text
    if not holder or not label then return end

    local parent = cooldown:GetParent() or cooldown
    holder:ClearAllPoints()
    holder:SetAllPoints(parent)

    local pos = (db and db.position) or DEFAULT_TEXT_ANCHOR
    local point = pos[1] or 'CENTER'
    local offsetX = pos[2] or 0
    local offsetY = pos[3] or 0
    if point == 'CENTER' and offsetX == 0 and offsetY == 1 then
        offsetY = 0
    end

    local abRatio = cooldown._dui_abRatio or GetCooldownAbRatio(cooldown)
    label:ClearAllPoints()
    label:SetPoint(point, holder, point, offsetX * abRatio, offsetY * abRatio)
    label:SetJustifyH('CENTER')
    label:SetJustifyV('MIDDLE')
    label:SetWordWrap(false)
end

local function OnHolderUpdate(holder, elapsed)
    local cooldown = holder.cooldown
    if cooldown then
        addon.CooldownText.UpdateText(cooldown, elapsed)
    end
end

function addon.CooldownText:UpdateText(elapsed)
    local parent = self:GetParent()
    if not parent or not parent.action or not self.remain then
        StopCountdown(self, true)
        return
    end

    local wait = (self.duiNextTick or 0) - (elapsed or 0)
    if wait > 0 then
        self.duiNextTick = wait
        return
    end

    local profile = addon.db and addon.db.profile
    local settings = profile and profile.buttons and profile.buttons.cooldown
    if settings == nil then
        return
    end

    local wholeSeconds = settings.whole_seconds ~= false
    local secondsLeft = self.remain - GetTime()

    if secondsLeft <= 0 then
        TriggerFinishEffect(self, settings)
        StopCountdown(self, true)
        return
    end

    self.duiNextTick = (secondsLeft < SOONISH and not wholeSeconds) and TICK_FAST or TICK_SLOW

    local styleKey = GetTextStyleKey(secondsLeft, self._dui_isCharging)
    if styleKey ~= self._dui_appliedStyle then
        ApplyTextStyle(self, styleKey, settings, false)
    end

    local txt = FormatOmniCCTime(secondsLeft, wholeSeconds, settings.mm_ss_duration)
    if self._dui_lastText ~= txt then
        self.text:SetText(txt)
        self._dui_lastText = txt
    end
end

function addon.CooldownText:CreateText()
    -- Sibling overlay frame parented to the action button (above the Cooldown swipe and labels).
    -- Avoids MoP 5.4.8 Cooldown widget OnUpdate/clipping quirks while still hiding with the button.
    local parent = self:GetParent() or self
    local holder = CreateFrame('Frame', nil, parent)
    holder:SetAllPoints(parent)
    holder.cooldown = self
    holder:SetScript('OnUpdate', OnHolderUpdate)
    self.textHolder = holder
    SyncTextHolderLevel(self)

    local label = holder:CreateFontString(nil, 'OVERLAY', 'GameFontNormalLarge')
    label:SetFont(DEFAULT_FONT_FACE, 18, 'OUTLINE')
    label:SetShadowOffset(0, 0)
    self.text = label
    self._dui_abRatio = GetCooldownAbRatio(self)
    AnchorCooldownText(self)

    if not self._duiOnHideHooked then
        self._duiOnHideHooked = true
        self:HookScript('OnHide', function(cd)
            cd._dui_cdStart = nil
            cd._dui_cdDur = nil
            cd._dui_lastText = nil
            StopCountdown(cd, true)
        end)
    end

    if not self._duiOnSizeHooked then
        self._duiOnSizeHooked = true
        self:HookScript('OnSizeChanged', function(cd, width)
            if width and width > 0 then
                local newRatio = round(width) / ICON_SIZE
                if cd._dui_abRatio ~= newRatio then
                    cd._dui_abRatio = newRatio
                    local p = addon.db and addon.db.profile
                    local db = p and p.buttons and p.buttons.cooldown
                    AnchorCooldownText(cd, db)
                    if cd.remain and cd._dui_appliedStyle then
                        ApplyTextStyle(cd, cd._dui_appliedStyle, db, true)
                    end
                end
            end
        end)
    end

    return label
end

function addon.CooldownText:OnSetCooldown(start, duration, charges, maxCharges)
    -- Only process action button cooldowns, not buff/debuff cooldowns.
    local parent = self:GetParent()
    if not parent or not parent.action then
        return
    end

    if type(start) ~= 'number' or type(duration) ~= 'number' then
        return
    end

    self._dui_cdStart = start
    self._dui_cdDur   = duration

    local profile = addon.db and addon.db.profile
    local moduleDb = profile and profile.modules and profile.modules.cooldowns
    local db = profile and profile.buttons and profile.buttons.cooldown
    if not db then
        return
    end

    -- Defensive normalization: rebase start if clock base diverges from GetTime()
    if start > 0 and duration > 0 then
        local now = GetTime()
        local remaining = (start + duration) - now
        if remaining > (duration + 2) then
            start = now
        end
    end

    local enabled = (moduleDb == nil) or (moduleDb.enabled ~= false)
    local minDur = db.min_duration or 2
    local showText = enabled and start > 0 and duration >= minDur
    if not showText then
        StopCountdown(self, true)
        return
    end

    -- Detect active spell charge recharge (MoP 5.4.8)
    local isCharging = false
    local numCharges = tonumber(charges)
    if numCharges and numCharges > 0 then
        isCharging = true
    elseif GetActionCharges and parent.action then
        local c, maxC = GetActionCharges(parent.action)
        if c and maxC and maxC > 1 and c > 0 and c < maxC then
            isCharging = true
        end
    end

    self._dui_isCharging = isCharging
    self._dui_effectFired = nil
    self._dui_lastText = nil
    self.remain = start + duration
    self.duiNextTick = 0

    local label = self.text or addon.CooldownText.CreateText(self)
    SyncTextHolderLevel(self)
    self._dui_abRatio = GetCooldownAbRatio(self)
    AnchorCooldownText(self, db)

    local initialRemain = max(0.01, self.remain - GetTime())
    ApplyTextStyle(self, GetTextStyleKey(initialRemain, isCharging), db, true)

    if self.textHolder then
        self.textHolder:Show()
    end
    label:Show()
    addon.CooldownText.UpdateText(self, 0)
end

local function SyncActionButtonCooldown(button)
    if not button or not button.action or not button:IsVisible() then
        return
    end
    local cooldown = button.cooldown or (button.GetName and _G[button:GetName() .. 'Cooldown'])
    if not cooldown then
        return
    end

    if not HasAction(button.action) then
        StopCountdown(cooldown, true)
        return
    end

    local start, duration, enable = GetActionCooldown(button.action)
    if start and duration and start > 0 and duration > 0 and enable ~= 0 then
        if cooldown._dui_cdStart ~= start or cooldown._dui_cdDur ~= duration or not cooldown:IsShown() then
            cooldown:SetCooldown(start, duration)
            cooldown:Show()
        else
            addon.CooldownText.OnSetCooldown(cooldown, start, duration)
        end
    else
        local hasChargeCD = false
        if GetActionCharges then
            local charges, maxCharges, chargeStart, chargeDuration = GetActionCharges(button.action)
            if charges and maxCharges and maxCharges > 1 and charges < maxCharges
                and chargeStart and chargeDuration and chargeStart > 0 and chargeDuration > 0 then
                hasChargeCD = true
                if cooldown._dui_cdStart ~= chargeStart or cooldown._dui_cdDur ~= chargeDuration then
                    addon.CooldownText.OnSetCooldown(cooldown, chargeStart, chargeDuration, charges, maxCharges)
                end
            end
        end
        if not hasChargeCD then
            StopCountdown(cooldown, true)
        end
    end
end

local function SyncAllActionButtonCooldowns()
    if addon.buttons_iterator then
        for button in addon.buttons_iterator() do
            SyncActionButtonCooldown(button)
        end
    end
    if _G.ExtraActionButton1 then
        SyncActionButtonCooldown(_G.ExtraActionButton1)
    end
end

function addon.RefreshCooldowns()
    if not addon.buttons_iterator then
        return
    end
    local profile = addon.db and addon.db.profile
    local moduleDb = profile and profile.modules and profile.modules.cooldowns
    local db = profile and profile.buttons and profile.buttons.cooldown
    if not db then
        return
    end
    local enabled = (moduleDb == nil) or (moduleDb.enabled ~= false)

    local function RefreshOneButton(button, syncAction)
        if not button then return end
        local name = button.GetName and button:GetName()
        local cooldown = button.cooldown or (name and _G[name .. 'Cooldown'])
        if not cooldown then return end

        if cooldown.text then
            cooldown._dui_abRatio = GetCooldownAbRatio(cooldown)
            cooldown._dui_lastText = nil
            AnchorCooldownText(cooldown, db)
            if not enabled then
                StopCountdown(cooldown, true)
            elseif cooldown.remain then
                local rem = cooldown.remain - GetTime()
                if rem > 0 then
                    ApplyTextStyle(cooldown, GetTextStyleKey(rem, cooldown._dui_isCharging), db, true)
                    cooldown.duiNextTick = 0
                end
            end
        end

        if enabled and syncAction then
            SyncActionButtonCooldown(button)
        end
    end

    for button in addon.buttons_iterator() do
        RefreshOneButton(button, true)
    end
    RefreshOneButton(_G.ExtraActionButton1, true)
    for i = 1, 12 do
        RefreshOneButton(_G['DragonUI_ExtraBarButton' .. i], false)
    end
end


-- Called from core.lua to ensure the hook is applied only once at the right time
local isHooked = false
local cooldownEventFrame = nil
function addon.InitializeCooldowns()
    if isHooked then return end

    if not _G.ActionButton1Cooldown then
        return
    end

    -- One hook on the shared widget method table sees every Cooldown's SetCooldown.
    local widgetMeta = getmetatable(_G.ActionButton1Cooldown)
    local cooldownMethods = widgetMeta and widgetMeta.__index
    if type(cooldownMethods) == 'table' and cooldownMethods.SetCooldown then
        hooksecurefunc(cooldownMethods, 'SetCooldown', addon.CooldownText.OnSetCooldown)
        isHooked = true
    end

    -- Direct event sync for MoP 5.4.8 action buttons so cooldown swipes and text
    -- always update immediately on cast without waiting for ActionButton_Update.
    if not cooldownEventFrame then
        cooldownEventFrame = CreateFrame('Frame')
        cooldownEventFrame:RegisterEvent('ACTIONBAR_UPDATE_COOLDOWN')
        cooldownEventFrame:RegisterEvent('SPELL_UPDATE_COOLDOWN')
        cooldownEventFrame:RegisterEvent('BAG_UPDATE_COOLDOWN')
        cooldownEventFrame:RegisterEvent('ACTIONBAR_SLOT_CHANGED')
        cooldownEventFrame:RegisterEvent('ACTIONBAR_PAGE_CHANGED')
        cooldownEventFrame:RegisterEvent('UPDATE_SHAPESHIFT_FORM')
        cooldownEventFrame:RegisterEvent('PLAYER_ENTERING_WORLD')
        cooldownEventFrame:SetScript('OnEvent', SyncAllActionButtonCooldowns)
    end

    -- =========================================================================
    -- BUFF/DEBUFF SWEEP ANIMATION PROTECTION (taint-safe)
    -- =========================================================================
    local MAX_TARGET_BUFFS  = 32
    local MAX_TARGET_DEBUFFS = 16

    local function ProtectCooldownSweep(cd)
        if not cd or cd._dui_sweepProtected then return end
        local origSetCooldown = cd.SetCooldown
        if not origSetCooldown then return end

        cd.SetCooldown = function(self, start, duration, ...)
            if self._dui_cdStart == start and self._dui_cdDur == duration then
                return
            end
            self._dui_cdStart = start
            self._dui_cdDur   = duration
            return origSetCooldown(self, start, duration, ...)
        end
        cd:HookScript("OnHide", function(self)
            self._dui_cdStart = nil
            self._dui_cdDur = nil
        end)
        cd._dui_sweepProtected = true
    end

    local function ProtectAuraCooldownsForFrame(frameName)
        for i = 1, MAX_TARGET_BUFFS do
            ProtectCooldownSweep(_G[frameName .. "Buff" .. i .. "Cooldown"])
        end
        for i = 1, MAX_TARGET_DEBUFFS do
            ProtectCooldownSweep(_G[frameName .. "Debuff" .. i .. "Cooldown"])
        end
    end

    if _G.TargetFrame_UpdateAuras then
        hooksecurefunc("TargetFrame_UpdateAuras", function(self)
            local name = self and self.GetName and self:GetName()
            if name then
                ProtectAuraCooldownsForFrame(name)
            end
        end)
    end

    ProtectAuraCooldownsForFrame("TargetFrame")
    ProtectAuraCooldownsForFrame("FocusFrame")
end
