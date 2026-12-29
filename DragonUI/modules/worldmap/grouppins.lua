-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local L = addon.L
local WM = addon.WorldMap

local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"
local CIRCLE = addon._dir .. "WorldMap\\whitecircle-raidblips"
local DOT_CIRCLE = addon._dir .. "WorldMap\\whitedotcircle-raidblips"
-- Crisp, readable sizes inspired by Mapster's GroupIcons (MoP 5.4.8 PartyRaidBlips has built-in padding).
local WORLD_SIZES = { blizzard = 20, icon = 20, party = 16, raid = 14 }
local BATTLEFIELD_SIZES = { blizzard = 16, icon = 18, party = 14, raid = 12 }
local PVP_INACTIVE = { r = 0.5, g = 0.2, b = 0.8 }
local DEAD_COLOR = { r = 0.45, g = 0.45, b = 0.45 }
local POLL = 0.1
local NAME_HEALTH = "%s |cffb3b3b3%s|r"
local MENU_STYLES = { { "icon", "Class Icons" }, { "color", "Class Colors" }, { "blizzard", "Default (Blizzard)" } }

-- Looks are { texture, left, right, top, bottom, size key }, compared by identity to skip unchanged pins.
-- For "blizzard", texture is nil so MoP 5.4.8's native WorldMapUnit_Update (PartyRaidBlips + combat flash) stays untouched.
local STOCK = { nil, 0, 1, 0, 1, "blizzard" }
-- Retail's circles: in a raid your own subgroup carries the centre dot and the rest draw slightly smaller.
local PARTY = { CIRCLE, 0, 1, 0, 1, "party" }
local SUBGROUP = { DOT_CIRCLE, 0, 1, 0, 1, "party" }
local RAID = { CIRCLE, 0, 1, 0, 1, "raid" }
local ICONS, NAME_COLORS = {}, {}

for class, c in pairs(CLASS_ICON_TCOORDS) do
    ICONS[class] = { CLASS_ICONS, c[1], c[2], c[3], c[4], "icon" }
end
for class, c in pairs(RAID_CLASS_COLORS) do
    NAME_COLORS[class] = format("|cff%02x%02x%02x%%s|r", c.r * 255, c.g * 255, c.b * 255)
end

local pinStyle = "color"
local pins, partyPins, looks, owners, colors, drivers, roster, sets = {}, {}, {}, {}, {}, {}, {}, {}

local function lookFor(pin, who)
    if pinStyle == "blizzard" or not who then return STOCK end
    local _, class = UnitClass(who)
    if pinStyle == "icon" then return ICONS[class] or STOCK end
    local color = RAID_CLASS_COLORS[class]
    if not color then return STOCK end
    if partyPins[pin] then return PARTY, color end
    return pin.unit and UnitInParty(pin.unit) and SUBGROUP or RAID, color
end

local function canvasFactor(set)
    if not set.onCanvas then return 1 end
    return WorldMapFrame:GetEffectiveScale() / WorldMapButton:GetEffectiveScale()
end

-- Size, not scale: Blizzard re-anchors these every frame in the button's own units.
local function resize(pin, set, factor)
    local sizeKey = (pinStyle == "blizzard") and "blizzard" or (looks[pin] or STOCK)[6]
    local size = set.sizes[sizeKey] * factor
    pin:SetSize(size, size)
    if pin._duiCombatRing then
        local ringSize = size * 1.55
        pin._duiCombatRing:SetSize(ringSize, ringSize)
    end
end

local function ensureCombatRing(pin)
    if pin._duiCombatRing then return pin._duiCombatRing end
    local ring = pin:CreateTexture(nil, "BACKGROUND")
    ring:SetPoint("CENTER", pin, "CENTER", 0, 0)
    ring:SetTexture(CIRCLE)
    ring:SetBlendMode("ADD")
    ring:SetVertexColor(1, 0.15, 0.1, 0.9)
    ring:Hide()
    pin._duiCombatRing = ring
    return ring
end

local function updateCombatVisual(pin, who, now)
    if pinStyle == "blizzard" then
        if pin._duiCombatRing then pin._duiCombatRing:Hide() end
        return
    end
    local inCombat = who and UnitExists(who) and UnitAffectingCombat(who) and not UnitIsDeadOrGhost(who)
    if inCombat then
        local ring = ensureCombatRing(pin)
        local w = pin:GetWidth()
        if w and w > 0 then
            local ringSize = w * 1.55
            ring:SetSize(ringSize, ringSize)
        end
        -- Smooth pulsing red/orange combat halo (matches Blizzard's PartyRaidBlips combat flash).
        local pulse = 0.5 + 0.5 * math.sin((now or GetTime()) * 8)
        ring:SetVertexColor(1, 0.1 + 0.35 * pulse, 0.05, 0.35 + 0.65 * pulse)
        ring:Show()
    elseif pin._duiCombatRing then
        pin._duiCombatRing:Hide()
    end
end

-- Each WorldMapUnit_Update resets the colour to white or PvP-AFK purple; ours goes back on after it.
local function tint(pin, who)
    if pinStyle == "blizzard" then return end
    local isDead = who and UnitExists(who) and UnitIsDeadOrGhost(who)
    local c = isDead and DEAD_COLOR
        or (who and PlayerIsPVPInactive(who) and PVP_INACTIVE)
        or colors[pin]
    if c then pin.icon:SetVertexColor(c.r, c.g, c.b) else pin.icon:SetVertexColor(1, 1, 1) end
    if pin.icon.SetDesaturated then
        pin.icon:SetDesaturated(isDead and true or false)
    end
end

-- In a raid Blizzard re-shows a pin every frame, and on MoP 5.4.8 WorldMapUnit_Update
-- overwrites pin.icon's texture/texcoords (PartyRaidBlips) on every update, so we must
-- re-apply our texture and UVs right after Blizzard runs — except in "blizzard" mode,
-- where we leave MoP 5.4.8's native PartyRaidBlips and combat flash completely intact.
local function dress(pin)
    local set = pins[pin]
    if not set then return end
    local who = pin.unit or pin.name

    if pinStyle == "blizzard" then
        if looks[pin] ~= STOCK then
            looks[pin] = STOCK
            colors[pin] = nil
            owners[pin] = who
            if pin.icon and pin.icon.SetDesaturated then
                pin.icon:SetDesaturated(false)
            end
            resize(pin, set, canvasFactor(set))
        end
        if pin._duiCombatRing then pin._duiCombatRing:Hide() end
        return
    end

    local needResolve = owners[pin] ~= who or (looks[pin] == STOCK and who)
    if needResolve then
        owners[pin] = who
        local look, color = lookFor(pin, who)
        colors[pin] = color
        if looks[pin] ~= look then
            looks[pin] = look
            if look[1] then
                pin.icon:SetTexture(look[1])
                pin.icon:SetTexCoord(look[2], look[3], look[4], look[5])
            end
            resize(pin, set, canvasFactor(set))
        end
    end
    local look = looks[pin]
    if look and look[1] then
        pin.icon:SetTexture(look[1])
        pin.icon:SetTexCoord(look[2], look[3], look[4], look[5])
    end
    tint(pin, who)
    updateCombatVisual(pin, who)
end

-- Roster and style changes alter a look behind an unchanged owner, so they start over.
local function dressAll()
    wipe(owners)
    for pin in pairs(pins) do
        dress(pin)
        if pinStyle == "blizzard" and pin:IsShown() and WorldMapUnit_Update then
            WorldMapUnit_Update(pin)
        end
    end
end

-- Poll shown party & raid pins for roster shifts and live combat-pulse updates.
local function watch(map, prefix, sizes, onCanvas)
    local set = { sizes = sizes, onCanvas = onCanvas }
    for i = 1, MAX_PARTY_MEMBERS do
        local pin = _G[prefix .. "Party" .. i]
        if pin then
            partyPins[pin] = true
            set[#set + 1] = pin
        end
    end
    for i = 1, MAX_RAID_MEMBERS do
        local pin = _G[prefix .. "Raid" .. i]
        if pin then
            set[#set + 1] = pin
        end
    end
    for i = 1, #set do pins[set[i]] = set end
    sets[#sets + 1] = set

    local since = 0
    local driver = CreateFrame("Frame", nil, map)
    driver:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < POLL then return end
        since = 0
        if pinStyle == "blizzard" then return end
        local now = GetTime()
        for i = 1, #set do
            local pin = set[i]
            if pin:IsShown() then
                local who = pin.unit or pin.name
                if owners[pin] ~= who then
                    dress(pin)
                else
                    tint(pin, who)
                    updateCombatVisual(pin, who, now)
                end
            elseif pin._duiCombatRing and pin._duiCombatRing:IsShown() then
                pin._duiCombatRing:Hide()
            end
        end
    end)
    drivers[#drivers + 1] = driver
end

-- ============================================================================
-- TOOLTIP
-- ============================================================================

local function fillRoster()
    wipe(roster)
    roster[UnitName("player")] = "player"
    local prefix, count
    if IsInRaid and IsInRaid() then
        prefix, count = "raid", GetNumGroupMembers()
    elseif GetNumSubgroupMembers then
        prefix, count = "party", GetNumSubgroupMembers()
    else
        prefix, count = "raid", GetNumRaidMembers()
        if count == 0 then prefix, count = "party", GetNumPartyMembers() end
    end
    for i = 1, count do
        local unit = prefix .. i
        local name = UnitName(unit)
        if name then roster[name] = unit end
    end
end

local function decorate(line)
    local unit = roster[line]
    if not unit then return end
    local _, class = UnitClass(unit)
    local health = UnitIsDeadOrGhost(unit) and DEAD
        or format("%d%%", 100 * UnitHealth(unit) / math.max(UnitHealthMax(unit), 1))
    return format(NAME_HEALTH, format(NAME_COLORS[class] or "%s", line), health)
end

-- Blizzard writes every hovered name as one line of TextLeft1, so only whole lines are matched.
local function decorateTooltip(tooltip)
    if pinStyle == "blizzard" then return end
    local text = _G[tooltip:GetName() .. "TextLeft1"]:GetText()
    if not text then return end
    fillRoster()
    tooltip:SetText((text:gsub("[^\n]+", decorate)))
    tooltip:Show()
end

-- ============================================================================
-- BUILD
-- ============================================================================

local function attachBattlefieldMap()
    watch(BattlefieldMinimap, "BattlefieldMinimap", BATTLEFIELD_SIZES, false)
    hooksecurefunc("BattlefieldMinimapUnit_OnEnter", function() decorateTooltip(GameTooltip) end)
end

-- The canvas scale carries map size and zoom; pins cancel both to hold one screen size, like retail.
function WM.SizeGroupPins()
    for _, set in ipairs(sets) do
        local factor = canvasFactor(set)
        for i = 1, #set do resize(set[i], set, factor) end
    end
end

function WM.RefreshGroupPins()
    pinStyle = WM:Config().groupPins or "color"
    for i = 1, #drivers do
        if pinStyle == "blizzard" then drivers[i]:Hide() else drivers[i]:Show() end
    end
    WM.SizeGroupPins()
    dressAll()
end

-- The quest log cog's copy of the option; listed solo too, as many only open this menu once.
function WM.AddGroupPinEntries(entries)
    entries[#entries + 1] = { isDivider = true }
    entries[#entries + 1] = { text = L["Group Member Pins"], isTitle = true }
    for _, option in ipairs(MENU_STYLES) do
        local style = option[1]
        entries[#entries + 1] = {
            text = L[option[2]],
            checked = function() return pinStyle == style end,
            keepShown = true,
            func = function()
                WM:Config().groupPins = style
                WM.RefreshGroupPins()
                addon.core:SendMessage("DRAGONUI_WINDOW_SETTING_CHANGED", "worldmap")
            end,
        }
    end
end

function WM.BuildGroupPins()
    watch(WorldMapFrame, "WorldMap", WORLD_SIZES, true)
    hooksecurefunc("WorldMapUnit_Update", dress)
    hooksecurefunc("WorldMapUnit_OnEnter", function() decorateTooltip(WorldMapTooltip) end)

    -- The battlefield map's roster handler refreshes the world map's pins instead of its own.
    local events = CreateFrame("Frame")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    if IsAddOnLoaded("Blizzard_BattlefieldMinimap") then
        attachBattlefieldMap()
    else
        events:RegisterEvent("ADDON_LOADED")
    end
    events:SetScript("OnEvent", function(self, event, name)
        if event ~= "ADDON_LOADED" then return dressAll() end
        if name ~= "Blizzard_BattlefieldMinimap" then return end
        self:UnregisterEvent("ADDON_LOADED")
        attachBattlefieldMap()
        WM.RefreshGroupPins()
    end)

    WM.RefreshGroupPins()
end
