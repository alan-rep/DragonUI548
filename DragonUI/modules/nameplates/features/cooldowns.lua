-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates
local C = NP.const

local floor = math.floor
local ceil = math.ceil
local min = math.min
local max = math.max
local wipe = wipe
local tsort = table.sort
local bit_band = bit.band
local strsplit = strsplit

-- Native Bottom-Row Enemy Cooldown Tracker (NameplateCooldowns MoP 5.4.8 integration).
-- Tracks hostile enemy cooldowns via CLEU (GUID + name fallback), renders a toggleable
-- bottom row beneath each hostile nameplate, and shares DragonUI + NameplateCooldowns
-- styling (borders, fonts, timer colors, swipe, cropped icons, alpha behavior).

NP.cooldowns = NP.cooldowns or {}
local CD = NP.cooldowns

local POLL_INTERVAL = 0.2
local WIDE_RATIO = 26.5 / 14.5
local WIDE_TEXCOORD = { 0.07, 0.93, 0.23, 0.77 }
local COMBATLOG_HOSTILE = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x00000040

-- ============================================================================
-- MoP 5.4.8 SPELL COOLDOWN DATABASE (from NameplateCooldowns)
-- ============================================================================

CD.CLASS_ORDER = {
    "WARRIOR", "DRUID", "PRIEST", "MAGE", "MONK", "HUNTER",
    "PALADIN", "ROGUE", "DEATHKNIGHT", "WARLOCK", "SHAMAN", "MISC",
}

CD.CD_GROUPS = {
    MISC = {
        [28730] = 120,  -- Arcane Torrent
        [50613] = 120,  -- Arcane Torrent
        [80483] = 120,  -- Arcane Torrent
        [25046] = 120,  -- Arcane Torrent
        [69179] = 120,  -- Arcane Torrent
        [20572] = 120,  -- Blood Fury
        [33702] = 120,  -- Blood Fury
        [33697] = 120,  -- Blood Fury
        [59543] = 180,  -- Gift of the Naaru
        [69070] = 120,  -- Rocket Jump
        [26297] = 180,  -- Berserking
        [20594] = 120,  -- Stoneform
        [58984] = 120,  -- Shadowmeld
        [20589] = 90,   -- Escape Artist
        [59752] = 120,  -- Every Man for Himself
        [7744]  = 120,  -- Will of the Forsaken
        [68992] = 120,  -- Darkflight
        [11876] = 120,  -- War Stomp
        [69041] = 120,  -- Rocket Barrage
        [42292] = 120,  -- PvP Trinket
    },
    HUNTER = {
        [19386]  = 45,  -- Wyvern Sting
        [19263]  = 180, -- Deterrence
        [19503]  = 30,  -- Scatter Shot
        [34490]  = 24,  -- Silencing Shot
        [147362] = 24,  -- Counter Shot
        [120697] = 90,  -- Lynx Rush
        [120679] = 30,  -- Dire Beast
        [109248] = 45,  -- Binding Shot
        [1499]   = 30,  -- Freezing Trap
        [82726]  = 30,  -- Fervor
        [3045]   = 180, -- Rapid Fire
        [53351]  = 10,  -- Kill Shot
        [53271]  = 45,  -- Master's Call
        [51753]  = 60,  -- Camouflage
        [19574]  = 60,  -- Bestial Wrath
        [61685]  = 25,  -- Charge
        [50519]  = 60,  -- Sonic Blast
        [50245]  = 40,  -- Pin
        [50433]  = 10,  -- Ankle Crack
        [26090]  = 30,  -- Pummel
        [50541]  = 60,  -- Clench
        [91644]  = 60,  -- Snatch
        [54706]  = 40,  -- Venom Web Spray
        [4167]   = 40,  -- Web
        [50274]  = 12,  -- Spore Cloud
        [90355]  = 360, -- Ancient Hysteria
        [90314]  = 25,  -- Tailspin
        [50318]  = 60,  -- Serenity Dust
        [90361]  = 40,  -- Spirit Mend
        [50285]  = 40,  -- Dust Cloud
        [90327]  = 40,  -- Lock Jaw
        [90337]  = 60,  -- Bad Manner
        [55709]  = 480, -- Heart of the Phoenix
        [53476]  = 30,  -- Intervene
        [53480]  = 60,  -- Roar of Sacrifice
        [53478]  = 360, -- Last Stand
        [53517]  = 180, -- Roar of Recovery
    },
    WARLOCK = {
        [6789]   = 45,  -- Mortal Coil
        [5484]   = 40,  -- Howl of Terror
        [111397] = 30,  -- Blood Horror
        [110913] = 180, -- Dark Bargain
        [108482] = 60,  -- Unbound Will
        [108359] = 120, -- Dark Regeneration
        [108416] = 60,  -- Sacrificial Pact
        [30283]  = 30,  -- Shadowfury
        [6229]   = 30,  -- Twilight Ward
        [48020]  = 30,  -- Demonic Circle: Teleport
        [91711]  = 30,  -- Nether Ward
        [104773] = 120, -- Unending Resolve
        [19647]  = 24,  -- Spell Lock
        [7812]   = 60,  -- Sacrifice
        [89766]  = 30,  -- Axe Toss
        [89751]  = 45,  -- Felstorm
        [115781] = 24,  -- Optical Blast
    },
    MAGE = {
        [2139]   = 22,  -- Counterspell
        [45438]  = 300, -- Ice Block
        [110959] = 90,  -- Greater Invisibility
        [102051] = 20,  -- Frostjaw
        [44572]  = 30,  -- Deep Freeze
        [11958]  = 180, -- Cold Snap
        [12042]  = 90,  -- Arcane Power
        [12051]  = 120, -- Evocation
        [122]    = 25,  -- Frost Nova
        [11426]  = 25,  -- Ice Barrier
        [12472]  = 180, -- Icy Veins
        [55342]  = 180, -- Mirror Image
        [66]     = 300, -- Invisibility
        [113724] = 45,  -- Ring of Frost
        [80353]  = 300, -- Time Warp
        [12043]  = 90,  -- Presence of Mind
        [11129]  = 45,  -- Combustion
        [31661]  = 20,  -- Dragon's Breath
        [1953]   = 15,  -- Blink
        [33395]  = 25,  -- Freeze
    },
    DEATHKNIGHT = {
        [47476]  = 60,  -- Strangulate
        [108194] = 30,  -- Asphyxiate
        [48707]  = 45,  -- Anti-Magic Shell
        [49576]  = 25,  -- Death Grip
        [47528]  = 13,  -- Mind Freeze
        [108200] = 60,  -- Remorseless Winter
        [108201] = 120, -- Desecrated Ground
        [108199] = 60,  -- Gorefiend's Grasp
        [49039]  = 120, -- Lichborne
        [49222]  = 60,  -- Bone Shield
        [51271]  = 60,  -- Pillar of Frost
        [51052]  = 120, -- Anti-Magic Zone
        [49206]  = 180, -- Summon Gargoyle
        [48792]  = 180, -- Icebound Fortitude
        [48743]  = 120, -- Death Pact
    },
    DRUID = {
        [78675]  = 60,  -- Solar Beam
        [5211]   = 50,  -- Mighty Bash
        [80964]  = 15,  -- Skull Bash (Bear)
        [80965]  = 15,  -- Skull Bash (Cat)
        [132469] = 30,  -- Typhoon
        [124974] = 90,  -- Nature's Vigil
        [102359] = 30,  -- Mass Entanglement
        [99]     = 30,  -- Disorienting Roar
        [102280] = 30,  -- Displacer Beast
        [22812]  = 60,  -- Barkskin
        [132158] = 60,  -- Nature's Swiftness
        [33891]  = 180, -- Incarnation: Tree of Life
        [16979]  = 15,  -- Wild Charge (Bear)
        [49376]  = 15,  -- Wild Charge (Cat)
        [61336]  = 180, -- Survival Instincts
        [50334]  = 180, -- Berserk
        [22570]  = 10,  -- Maim
        [18562]  = 15,  -- Swiftmend
        [48505]  = 90,  -- Starfall
        [16689]  = 60,  -- Nature's Grasp
        [740]    = 480, -- Tranquility
        [78674]  = 15,  -- Starsurge
        [29166]  = 180, -- Innervate
    },
    MONK = {
        [116705] = 15,  -- Spear Hand Strike
        [115078] = 15,  -- Paralysis
        [119381] = 45,  -- Leg Sweep
        [123904] = 180, -- Invoke Xuen, the White Tiger
        [101643] = 45,  -- Transcendence
        [119996] = 25,  -- Transcendence: Transfer
        [115176] = 180, -- Zen Meditation
        [115310] = 180, -- Revival
        [122278] = 90,  -- Dampen Harm
        [122783] = 90,  -- Diffuse Magic
        [117368] = 60,  -- Grapple Weapon
        [116844] = 45,  -- Ring of Peace
        [116849] = 120, -- Life Cocoon
        [137562] = 120, -- Nimble Brew
        [122470] = 90,  -- Touch of Karma
        [101545] = 25,  -- Flying Serpent Kick
        [116841] = 30,  -- Tiger's Lust
        [113656] = 25,  -- Fists of Fury
        [122057] = 35,  -- Clash
    },
    PALADIN = {
        [853]    = 60,  -- Hammer of Justice
        [115750] = 120, -- Blinding Light
        [105593] = 30,  -- Fist of Justice
        [96231]  = 15,  -- Rebuke
        [642]    = 300, -- Divine Shield
        [85499]  = 45,  -- Speed of Light
        [1044]   = 25,  -- Hand of Freedom
        [31884]  = 180, -- Avenging Wrath
        [31935]  = 15,  -- Avenger's Shield
        [633]    = 600, -- Lay on Hands
        [1022]   = 300, -- Hand of Protection
        [498]    = 60,  -- Divine Protection
        [54428]  = 120, -- Divine Plea
        [6940]   = 120, -- Hand of Sacrifice
        [86669]  = 180, -- Guardian of Ancient Kings (Holy)
        [31842]  = 180, -- Divine Favor
        [31821]  = 180, -- Devotion Aura
        [20066]  = 15,  -- Repentance
        [31850]  = 180, -- Ardent Defender
    },
    PRIEST = {
        [64044]  = 45,  -- Psychic Horror
        [8122]   = 30,  -- Psychic Scream
        [15487]  = 45,  -- Silence
        [47585]  = 105, -- Dispersion
        [33206]  = 180, -- Pain Suppression
        [108920] = 30,  -- Void Tendrils
        [108921] = 45,  -- Psyfiend
        [112833] = 30,  -- Spectral Guise
        [123040] = 60,  -- Mindbender
        [89485]  = 45,  -- Inner Focus
        [10060]  = 120, -- Power Infusion
        [88625]  = 30,  -- Holy Word: Chastise
        [586]    = 30,  -- Fade
        [6346]   = 120, -- Fear Ward
        [64901]  = 360, -- Hymn of Hope
        [64843]  = 180, -- Divine Hymn
        [73325]  = 90,  -- Leap of Faith
        [19236]  = 120, -- Desperate Prayer
        [724]    = 180, -- Lightwell
        [62618]  = 180, -- Power Word: Barrier
        [142723] = 600, -- Void Shift (Shadow)
        [108968] = 300, -- Void Shift (Holy/Disc)
        [47788]  = 180, -- Guardian Spirit
    },
    ROGUE = {
        [2094]   = 90,  -- Blind
        [1766]   = 13,  -- Kick
        [31224]  = 60,  -- Cloak of Shadows
        [1856]   = 120, -- Vanish
        [121471] = 180, -- Shadow Blades
        [1776]   = 10,  -- Gouge
        [2983]   = 60,  -- Sprint
        [14185]  = 300, -- Preparation
        [36554]  = 20,  -- Shadowstep
        [5277]   = 120, -- Evasion
        [408]    = 20,  -- Kidney Shot
        [51722]  = 60,  -- Dismantle
        [76577]  = 180, -- Smoke Bomb
        [51690]  = 120, -- Killing Spree
        [51713]  = 60,  -- Shadow Dance
        [79140]  = 120, -- Vendetta
    },
    SHAMAN = {
        [8177]   = 25,  -- Grounding Totem
        [57994]  = 12,  -- Wind Shear
        [51490]  = 35,  -- Thunderstorm
        [51485]  = 30,  -- Earthgrab Totem
        [8143]   = 60,  -- Tremor Totem
        [51514]  = 35,  -- Hex
        [108269] = 45,  -- Capacitor Totem
        [108270] = 60,  -- Stone Bulwark Totem
        [108280] = 180, -- Healing Tide Totem
        [98008]  = 180, -- Spirit Link Totem
        [32182]  = 300, -- Heroism
        [2825]   = 300, -- Bloodlust
        [51533]  = 120, -- Feral Spirit
        [16190]  = 180, -- Mana Tide Totem
        [30823]  = 60,  -- Shamanistic Rage
        [2484]   = 30,  -- Earthbind Totem
        [79206]  = 120, -- Spiritwalker's Grace
        [16166]  = 90,  -- Elemental Mastery
        [16188]  = 90,  -- Ancestral Swiftness
        [108273] = 60,  -- Windwalk Totem
        [108285] = 180, -- Call of the Elements
    },
    WARRIOR = {
        [102060] = 40,  -- Disrupting Shout
        [100]    = 12,  -- Charge
        [6552]   = 15,  -- Pummel
        [23920]  = 20,  -- Spell Reflection
        [46924]  = 60,  -- Bladestorm
        [46968]  = 40,  -- Shockwave
        [107574] = 180, -- Avatar
        [12292]  = 60,  -- Bloodbath
        [86346]  = 20,  -- Colossus Smash
        [676]    = 60,  -- Disarm
        [5246]   = 90,  -- Intimidating Shout
        [871]    = 180, -- Shield Wall
        [118038] = 120, -- Die by the Sword
        [1719]   = 180, -- Recklessness
        [3411]   = 30,  -- Intervene
        [64382]  = 300, -- Shattering Throw
        [6544]   = 30,  -- Heroic Leap
        [12975]  = 180, -- Last Stand
        [114028] = 60,  -- Mass Spell Reflection
        [18499]  = 30,  -- Berserker Rage
    },
}

-- Flat lookup [spellId] = duration
local ALL_SPELL_CDS = {}
for _, spells in pairs(CD.CD_GROUPS) do
    for spellId, dur in pairs(spells) do
        ALL_SPELL_CDS[spellId] = dur
    end
end
CD.ALL_SPELL_CDS = ALL_SPELL_CDS

CD.INTERRUPTS = {
    [47528]  = true, -- Mind Freeze
    [80964]  = true, -- Skull Bash (Bear)
    [80965]  = true, -- Skull Bash (Cat)
    [34490]  = true, -- Silencing Shot
    [2139]   = true, -- Counterspell
    [96231]  = true, -- Rebuke
    [15487]  = true, -- Silence
    [1766]   = true, -- Kick
    [57994]  = true, -- Wind Shear
    [6552]   = true, -- Pummel
    [102060] = true, -- Disrupting Shout
    [24259]  = true, -- Spell Lock
    [19647]  = true, -- Spell Lock
    [147362] = true, -- Counter Shot
    [116705] = true, -- Spear Hand Strike
    [115781] = true, -- Optical Blast
}

CD.TRINKETS = {
    [42292] = true, -- PvP Trinket
    [59752] = true, -- Every Man for Himself
    [7744]  = true, -- Will of the Forsaken
}

local RESETS = {
    [11958] = { 45438, 122, 120 },                                   -- Cold Snap
    [14185] = { 2983, 1856, 5277, 51722 },                           -- Preparation
    [108285] = { 108269, 8177, 51485, 8143, 108270, 108273 },        -- Call of the Elements
}

local TRACKED_SUBEVENTS = {
    SPELL_CAST_SUCCESS = true,
    SPELL_AURA_APPLIED = true,
    SPELL_MISSED       = true,
    SPELL_SUMMON       = true,
}
CD.TRACKED_SUBEVENTS = TRACKED_SUBEVENTS

-- Active cooldown records:
-- trackedByGUID[guid][spellId] = { started = t, duration = d }
-- trackedByName[name][spellId] = { started = t, duration = d }
local trackedByGUID = {}
local trackedByName = {}
local textureCache = {}
CD._testMode = false

-- ============================================================================
-- HELPERS
-- ============================================================================

local function GetCDCfg(cfg)
    cfg = cfg or (NP.config and NP.config.GetCfg and NP.config.GetCfg())
    return cfg and cfg.cooldowns
end

function CD.IsSpellEnabled(spellId, cdCfg)
    if not spellId or not ALL_SPELL_CDS[spellId] then
        return false
    end
    cdCfg = cdCfg or GetCDCfg()
    local disabled = cdCfg and cdCfg.disabledSpells
    if disabled and (disabled[spellId] == true or disabled[tostring(spellId)] == true) then
        return false
    end
    return true
end

local function GetSpellTextureCached(spellId)
    local tex = textureCache[spellId]
    if tex then return tex end
    if spellId == 42292 then
        if UnitFactionGroup and UnitFactionGroup("player") == "Alliance" then
            tex = "Interface\\Icons\\INV_Jewelry_TrinketPVP_01"
        else
            tex = "Interface\\Icons\\INV_Jewelry_TrinketPVP_02"
        end
    else
        tex = select(3, GetSpellInfo(spellId)) or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    textureCache[spellId] = tex
    return tex
end

local function ResolveFontPath(fontKey)
    if fontKey == "teen_bold" then
        return C.NC_FONT
    elseif fontKey == "roboto" then
        return C.TIDYPLATES_FONT
    elseif fontKey == "system" then
        return STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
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
    size = max(6, floor((size or 12) + 0.5))
    flags = flags or "OUTLINE"
    if fs._cdFontPath == path and fs._cdFontSize == size and fs._cdFontFlags == flags then
        return
    end
    if not fs:SetFont(path, size, flags) then
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags)
    end
    fs._cdFontPath = path
    fs._cdFontSize = size
    fs._cdFontFlags = flags
end

local function FormatCooldownTime(remaining)
    if not remaining or remaining <= 0 then
        return ""
    end
    if remaining >= 60 then
        return tostring(ceil(remaining / 60)) .. "m"
    end
    return tostring(ceil(remaining))
end

local function ResolveTimerColor(colorMode, remaining, duration)
    if colorMode == "nc_green" then
        return 0.7, 1, 0
    elseif colorMode == "redToGreen" and duration and duration > 0 then
        local ratio = min(1, max(0, remaining / duration))
        if ratio <= 0.5 then
            return 1, ratio * 2, 0.1
        end
        return (1 - ratio) * 2, 1, 0.1
    end
    return 1, 1, 1
end

local function GetBorderSpec(borderStyle, isCropped, hasHighlight)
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
        if hasHighlight then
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

local function StripUnitName(name)
    if not name or name == "" then return nil end
    local bare = strsplit("-", name)
    if bare then
        bare = bare:gsub("%s%(%*%)$", "")
    end
    return bare
end

-- ============================================================================
-- HOST & ICON POOL
-- ============================================================================

local function EnsureHost(plateData)
    if plateData.minaCooldownHost then
        return plateData.minaCooldownHost
    end
    local parent = plateData.visualRoot or plateData.plate
    if not parent then return nil end
    local host = CreateFrame("Frame", nil, parent)
    host:SetSize(1, 1)
    host:EnableMouse(false)
    host.icons = {}
    host._plateData = plateData
    plateData.minaCooldownHost = host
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

    icon._swipeFill = icon:CreateTexture(nil, "OVERLAY")
    icon._swipeFill:SetTexture("Interface\\Buttons\\WHITE8x8")
    icon._swipeFill:SetVertexColor(0, 0, 0, 0.55)
    icon._swipeFill:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    icon._swipeFill:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, 0)
    icon._swipeFill:Hide()

    icon.borderLayer = CreateFrame("Frame", nil, icon)
    icon.borderLayer:SetAllPoints(icon)
    icon.borderTex = icon.borderLayer:CreateTexture(nil, "OVERLAY")
    icon.borderTex:SetAllPoints(icon.borderLayer)

    icon.textLayer = CreateFrame("Frame", nil, icon)
    icon.textLayer:SetAllPoints(icon)

    icon.timerText = icon.textLayer:CreateFontString(nil, "OVERLAY")
    SafeSetFont(icon.timerText, C.NC_FONT, 12, "OUTLINE")
    icon.timerText:SetPoint("CENTER", icon, "CENTER", 0, 0)
    icon.timerText:SetJustifyH("CENTER")
    icon.timerText:SetJustifyV("MIDDLE")

    host.icons[index] = icon
    return icon
end

function CD.ApplyFrameLevels(plateData, baseLevel, flat)
    local host = plateData and plateData.minaCooldownHost
    if not host then return end
    if flat == nil then
        flat = plateData._depthFlat == true
    end
    local base = baseLevel or (host.GetFrameLevel and host:GetFrameLevel()) or 0
    local iconLvl = flat and base or (base + 1)
    local borderLvl = flat and base or (base + 2)
    local textLvl = flat and base or (base + 3)
    for i = 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            if icon:GetFrameLevel() ~= iconLvl then
                icon:SetFrameLevel(iconLvl)
            end
            if icon.borderLayer and icon.borderLayer:GetFrameLevel() ~= borderLvl then
                icon.borderLayer:SetFrameLevel(borderLvl)
            end
            if icon.textLayer and icon.textLayer:GetFrameLevel() ~= textLvl then
                icon.textLayer:SetFrameLevel(textLvl)
            end
        end
    end
end

-- ============================================================================
-- ANCHORING BELOW NAMEPLATE / CASTBAR
-- ============================================================================

local function GetBottomAnchor(plateData, cdCfg)
    local cast = plateData and plateData.minaCast
    local castShown = (cdCfg and cdCfg.anchorBelowCastbar ~= false)
        and cast and cast.IsShown and cast:IsShown() or false
    if castShown then
        local extraY = 0
        -- TidyPlates Neon draws the cast spell name beneath the castbar.
        if NP.config and NP.config.IsTidyPlatesSkin and NP.config.IsTidyPlatesSkin()
            and cast.minaCastSpellName and cast.minaCastSpellName:IsShown() then
            extraY = -10
        end
        return cast, true, extraY
    end
    local baseAnchor = (NP.layout and NP.layout.GetCastStackAnchor and NP.layout.GetCastStackAnchor(plateData))
        or (plateData and (plateData.minaHp or plateData.plate))
    return baseAnchor, false, 0
end

local function AnchorHost(host, plateData, cdCfg)
    local anchor, castShown, extraY = GetBottomAnchor(plateData, cdCfg)
    if not anchor then return end
    local ox = tonumber(cdCfg.offsetX) or 0
    local oy = (tonumber(cdCfg.offsetY) or -4) + extraY
    if host._anchorFrame == anchor and host._anchorOx == ox and host._anchorOy == oy then
        return
    end
    host._anchorFrame = anchor
    host._anchorCastShown = castShown
    host._anchorOx = ox
    host._anchorOy = oy
    host:ClearAllPoints()
    host:SetPoint("TOP", anchor, "BOTTOM", ox, oy)
end

-- ============================================================================
-- POLLER
-- ============================================================================

local function PollCooldownHost(host, elapsed)
    host._pollElapsed = (host._pollElapsed or 0) + elapsed
    if host._pollElapsed < POLL_INTERVAL then return end
    host._pollElapsed = 0

    local plateData = host._plateData
    local cdCfg = GetCDCfg()
    if not plateData or not cdCfg or cdCfg.enabled ~= true then
        CD.HidePlate(plateData)
        return
    end

    -- Dynamically re-anchor if castbar appeared or disappeared
    local cast = plateData.minaCast
    local castNow = (cdCfg.anchorBelowCastbar ~= false) and cast and cast.IsShown and cast:IsShown() or false
    if castNow ~= host._anchorCastShown then
        AnchorHost(host, plateData, cdCfg)
    end

    local now = GetTime()
    local activeCount = host._activeCount or 0
    local showTimer = cdCfg.showTimer ~= false
    local colorMode = cdCfg.timerColorMode or "nc_green"
    local showSwipe = cdCfg.showSwipe == true
    local swipeAlpha = tonumber(cdCfg.swipeAlpha) or 0.80
    local anyExpired = false

    for i = 1, activeCount do
        local icon = host.icons[i]
        if icon and icon:IsShown() then
            local exp = icon._expiration
            local dur = icon._duration
            if exp and exp > 0 then
                local rem = exp - now
                if rem <= 0 then
                    if CD._testMode then
                        icon._expiration = now + (dur or 30)
                        rem = dur or 30
                    else
                        anyExpired = true
                    end
                end
                if rem > 0 then
                    if showTimer then
                        local txt = FormatCooldownTime(rem)
                        if icon._lastTxt ~= txt then
                            icon.timerText:SetText(txt)
                            icon._lastTxt = txt
                        end
                        local r, g, b = ResolveTimerColor(colorMode, rem, dur)
                        icon.timerText:SetTextColor(r, g, b)
                    end
                    if showSwipe and icon._swipeFill and dur and dur > 0 then
                        local progress = 1 - (rem / dur)
                        if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end
                        icon._swipeFill:SetHeight(max(0.0001, (icon:GetHeight() or 24) * progress))
                        icon._swipeFill:SetVertexColor(0, 0, 0, swipeAlpha)
                        icon._swipeFill:Show()
                    end
                end
            end
        end
    end

    if anyExpired then
        CD.SyncPlate(plateData, nil, host._renderGUID)
    end
end

-- ============================================================================
-- SYNC & RENDER
-- ============================================================================

local TEST_ENTRIES = {
    { spellId = 42292,  duration = 120 }, -- PvP Trinket (gold border)
    { spellId = 2139,   duration = 22  }, -- Counterspell (orange-red interrupt border)
    { spellId = 108194, duration = 30  }, -- Asphyxiate (normal)
}

local activeEntriesScratch = {}

local function SortCooldownEntries(a, b)
    if a.started ~= b.started then
        return a.started < b.started
    end
    return a.spellId < b.spellId
end

function CD.HidePlate(plateData)
    local host = plateData and plateData.minaCooldownHost
    if not host then return end
    host:SetScript("OnUpdate", nil)
    host._activeCount = 0
    host._renderGUID = nil
    for i = 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            icon:Hide()
        end
    end
    host:Hide()
end

function CD.SyncPlate(plateData, unit, guid)
    if not plateData then return end
    local cfg = NP.config and NP.config.GetCfg and NP.config.GetCfg()
    local cdCfg = cfg and cfg.cooldowns
    if not cdCfg or cdCfg.enabled ~= true then
        CD.HidePlate(plateData)
        return
    end

    local reaction = NP.native_style and NP.native_style.GetPlateReaction
        and NP.native_style.GetPlateReaction(plateData)
    if reaction == "FRIENDLY" and not CD._testMode then
        CD.HidePlate(plateData)
        return
    end

    local now = GetTime()
    local entries = activeEntriesScratch
    wipe(entries)

    if CD._testMode then
        local tBase = floor(now / 30) * 30
        for i = 1, #TEST_ENTRIES do
            local t = TEST_ENTRIES[i]
            entries[#entries + 1] = {
                spellId = t.spellId,
                started = tBase + (i - 1) * 0.1,
                duration = t.duration,
                expiration = now + t.duration - ((now % min(t.duration, 25)) * 0.5),
            }
        end
    else
        local bareName = StripUnitName(plateData.plateName)
        local store = (guid and trackedByGUID[guid]) or (bareName and trackedByName[bareName])
        if store then
            for spellId, rec in pairs(store) do
                local exp = rec.started + rec.duration
                if exp <= now then
                    store[spellId] = nil
                elseif CD.IsSpellEnabled(spellId, cdCfg) then
                    entries[#entries + 1] = {
                        spellId = spellId,
                        started = rec.started,
                        duration = rec.duration,
                        expiration = exp,
                    }
                end
            end
        end
    end

    if #entries == 0 then
        CD.HidePlate(plateData)
        return
    end

    tsort(entries, SortCooldownEntries)

    local host = EnsureHost(plateData)
    if not host then return end

    AnchorHost(host, plateData, cdCfg)

    local baseSize = tonumber(cdCfg.iconSize) or 24
    local scale = tonumber(cdCfg.iconScale) or 1.0
    local isCropped = (cdCfg.cropped == true)
    local iconH = max(10, floor((isCropped and (baseSize * 0.65) or baseSize) * scale + 0.5))
    local iconW = isCropped and floor(iconH * WIDE_RATIO + 0.5) or iconH
    local iconsPerRow = max(1, floor(tonumber(cdCfg.iconsPerRow) or 6))
    local spacingX = tonumber(cdCfg.spacingX) or 2
    local spacingY = tonumber(cdCfg.spacingY) or 2
    local grow = cdCfg.grow or "CENTER"
    local borderStyle = cdCfg.borderStyle or "nameplatecooldowns"
    local highlightInterrupts = cdCfg.highlightInterrupts ~= false
    local highlightTrinkets = cdCfg.highlightTrinkets ~= false
    local showTimer = cdCfg.showTimer ~= false
    local timerFontPath = ResolveFontPath(cdCfg.timerFont or "teen_bold")
    local timerFontSize = max(7, floor((tonumber(cdCfg.timerFontSize) or 12) * scale + 0.5))
    local colorMode = cdCfg.timerColorMode or "nc_green"
    local showSwipe = cdCfg.showSwipe == true
    local swipeAlpha = tonumber(cdCfg.swipeAlpha) or 0.80

    local count = #entries
    local numRows = ceil(count / iconsPerRow)

    for idx = 1, count do
        local e = entries[idx]
        local icon = AcquireIcon(host, idx)
        icon:SetSize(iconW, iconH)

        icon.tex:SetTexture(GetSpellTextureCached(e.spellId))
        if isCropped then
            icon.tex:SetTexCoord(WIDE_TEXCOORD[1], WIDE_TEXCOORD[2], WIDE_TEXCOORD[3], WIDE_TEXCOORD[4])
        else
            icon.tex:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        end

        -- Border & special interrupt / trinket highlight
        local isIntr = highlightInterrupts and CD.INTERRUPTS[e.spellId] == true
        local isTrinket = highlightTrinkets and CD.TRINKETS[e.spellId] == true
        local hasHighlight = isIntr or isTrinket
        local bTex, tcL, tcR, tcT, tcB, overhang = GetBorderSpec(borderStyle, isCropped, hasHighlight)

        if not bTex or (borderStyle == "nameplatecooldowns" and not hasHighlight) then
            icon.borderTex:Hide()
        else
            icon.borderTex:SetTexture(bTex)
            icon.borderTex:SetTexCoord(tcL, tcR, tcT, tcB)
            if isIntr then
                icon.borderTex:SetVertexColor(1, 0.35, 0, 1)
            elseif isTrinket then
                icon.borderTex:SetVertexColor(1, 0.843, 0, 1)
            elseif borderStyle == "tidyplates" then
                icon.borderTex:SetVertexColor(1, 1, 1, 1)
            else
                icon.borderTex:SetVertexColor(0.25, 0.25, 0.25, 1)
            end
            local pad = overhang or 1
            icon.borderTex:ClearAllPoints()
            icon.borderTex:SetPoint("TOPLEFT", icon.borderLayer, "TOPLEFT", -pad, pad)
            icon.borderTex:SetPoint("BOTTOMRIGHT", icon.borderLayer, "BOTTOMRIGHT", pad, -pad)
            icon.borderTex:Show()
        end

        -- Timer text
        icon._expiration = e.expiration
        icon._duration = e.duration
        icon._lastTxt = nil
        if showTimer then
            SafeSetFont(icon.timerText, timerFontPath, timerFontSize, "OUTLINE")
            local rem = e.expiration - now
            local txt = FormatCooldownTime(rem)
            icon.timerText:SetText(txt)
            icon._lastTxt = txt
            local r, g, b = ResolveTimerColor(colorMode, rem, e.duration)
            icon.timerText:SetTextColor(r, g, b)
            icon.timerText:Show()
        else
            icon.timerText:SetText("")
            icon.timerText:Hide()
        end

        -- Swipe
        if showSwipe and e.duration and e.duration > 0 then
            local rem = e.expiration - now
            local progress = 1 - (rem / e.duration)
            if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end
            icon._swipeFill:SetHeight(max(0.0001, iconH * progress))
            icon._swipeFill:SetVertexColor(0, 0, 0, swipeAlpha)
            icon._swipeFill:Show()
        else
            icon._swipeFill:Hide()
        end

        -- Grid placement (grows downward row by row)
        local rowIdx = floor((idx - 1) / iconsPerRow)
        local colIdx = (idx - 1) % iconsPerRow
        local rowStart = rowIdx * iconsPerRow + 1
        local rowCount = min(iconsPerRow, count - rowStart + 1)
        local rowWidth = rowCount * iconW + max(0, rowCount - 1) * spacingX
        local yOff = -rowIdx * (iconH + spacingY)

        icon:ClearAllPoints()
        if grow == "LEFT" then
            icon:SetPoint("TOPRIGHT", host, "TOP", -colIdx * (iconW + spacingX), yOff)
        elseif grow == "RIGHT" then
            icon:SetPoint("TOPLEFT", host, "TOP", colIdx * (iconW + spacingX), yOff)
        else
            local xStart = -rowWidth * 0.5
            icon:SetPoint("TOPLEFT", host, "TOP", xStart + colIdx * (iconW + spacingX), yOff)
        end

        icon:Show()
    end

    for i = count + 1, #host.icons do
        local icon = host.icons[i]
        if icon then
            icon:Hide()
        end
    end

    local totalW = min(count, iconsPerRow) * iconW + max(0, min(count, iconsPerRow) - 1) * spacingX
    local totalH = numRows * iconH + max(0, numRows - 1) * spacingY
    host:SetSize(max(1, totalW), max(1, totalH))
    host._activeCount = count
    host._renderGUID = guid
    host._pollElapsed = 0

    CD.ApplyFrameLevels(plateData)
    host:SetScript("OnUpdate", PollCooldownHost)
    host:Show()
end

-- ============================================================================
-- CLEU HANDLER & LIFECYCLE
-- ============================================================================

local function RecordCooldown(srcGUID, bareName, spellId, duration, now)
    if srcGUID then
        local t = trackedByGUID[srcGUID]
        if not t then
            t = {}
            trackedByGUID[srcGUID] = t
        end
        t[spellId] = { started = now, duration = duration }
    end
    if bareName then
        local t = trackedByName[bareName]
        if not t then
            t = {}
            trackedByName[bareName] = t
        end
        t[spellId] = { started = now, duration = duration }
    end
end

local function RefreshMatchingPlates(srcGUID, bareName)
    if not NP.module or not NP.module.plates then return end
    for _, plateData in pairs(NP.module.plates) do
        local plate = plateData and plateData.plate
        if plate and plate.IsShown and plate:IsShown() then
            local pGuid = plateData.guid
            local pName = StripUnitName(plateData.plateName)
            if (srcGUID and pGuid == srcGUID) or (bareName and pName == bareName) then
                CD.SyncPlate(plateData, nil, pGuid)
            end
        end
    end
end

function CD.HandleCombatLog(subevent, srcGUID, srcName, srcFlags, spellId)
    if not TRACKED_SUBEVENTS[subevent] then return end
    local cdCfg = GetCDCfg()
    if not cdCfg or cdCfg.enabled ~= true then return end

    if type(srcFlags) == "string" then
        srcFlags = tonumber(srcFlags) or tonumber(srcFlags, 16)
    end
    if not srcFlags or bit_band(srcFlags, COMBATLOG_HOSTILE) == 0 then
        return
    end

    spellId = tonumber(spellId)
    if not spellId then return end

    local bareName = StripUnitName(srcName)
    local now = GetTime()
    local changed = false

    local dur = ALL_SPELL_CDS[spellId]
    if dur and CD.IsSpellEnabled(spellId, cdCfg) then
        RecordCooldown(srcGUID, bareName, spellId, dur, now)
        changed = true
    end

    -- Resets (Cold Snap, Preparation, Call of the Elements)
    if subevent == "SPELL_CAST_SUCCESS" then
        local resetList = RESETS[spellId]
        if resetList then
            for i = 1, #resetList do
                local resetId = resetList[i]
                if srcGUID and trackedByGUID[srcGUID] then
                    trackedByGUID[srcGUID][resetId] = nil
                end
                if bareName and trackedByName[bareName] then
                    trackedByName[bareName][resetId] = nil
                end
            end
            changed = true
        elseif spellId == 102060 then
            -- Disrupting Shout triggers Pummel shared CD
            local pummelDur = ALL_SPELL_CDS[6552]
            if pummelDur and CD.IsSpellEnabled(6552, cdCfg) then
                RecordCooldown(srcGUID, bareName, 6552, pummelDur, now)
                changed = true
            end
        end
    end

    if changed then
        RefreshMatchingPlates(srcGUID, bareName)
    end
end

function CD.ResetAll()
    wipe(trackedByGUID)
    wipe(trackedByName)
    if NP.module and NP.module.plates then
        for _, plateData in pairs(NP.module.plates) do
            CD.HidePlate(plateData)
        end
    end
end

function CD.RefreshAllPlates()
    if not NP.module or not NP.module.plates then return end
    for _, plateData in pairs(NP.module.plates) do
        local plate = plateData and plateData.plate
        if plate and plate.IsShown and plate:IsShown() then
            CD.SyncPlate(plateData, nil, plateData.guid)
        end
    end
end

function CD.SetTestMode(enabled)
    CD._testMode = enabled and true or false
    CD.RefreshAllPlates()
end

function CD.IsTestMode()
    return CD._testMode == true
end
