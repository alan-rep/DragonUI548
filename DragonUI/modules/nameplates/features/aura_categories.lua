-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local NP = addon.Nameplates

-- PvP aura categories (SkomsPlateBuffs-style) extended for WoW 5.4.8 (Mists of Pandaria).
-- Provides spellId -> category classification, MoP interrupt lockout durations,
-- and player dispel/purge capability checks.

NP.aura_categories = NP.aura_categories or {}
local AC = NP.aura_categories

-- Ordered list of category keys for UI & deterministic iteration.
AC.CATEGORY_ORDER = {
    "cc",
    "interrupt",
    "immunity",
    "spellimmunity",
    "defensive",
    "offensive",
    "disarm",
    "root",
    "shield",
    "healreduce",
    "speed",
    "snare",
    "mydebuffs",
    "otherbuff",
}

-- Default category colors (fallback if user DB lacks a color table).
AC.DEFAULT_COLORS = {
    cc            = { r = 1.00, g = 0.15, b = 0.15 },
    interrupt     = { r = 0.85, g = 0.10, b = 0.85 },
    immunity      = { r = 1.00, g = 0.85, b = 0.10 },
    spellimmunity = { r = 0.30, g = 0.75, b = 1.00 },
    defensive     = { r = 0.25, g = 0.85, b = 0.45 },
    offensive     = { r = 1.00, g = 0.45, b = 0.10 },
    disarm        = { r = 0.90, g = 0.45, b = 0.20 },
    root          = { r = 0.65, g = 0.40, b = 0.15 },
    shield        = { r = 0.85, g = 0.85, b = 0.95 },
    healreduce    = { r = 0.70, g = 0.15, b = 0.30 },
    speed         = { r = 0.35, g = 0.90, b = 0.90 },
    snare         = { r = 0.45, g = 0.65, b = 0.95 },
    mydebuffs     = { r = 0.90, g = 0.30, b = 0.30 },
    otherbuff     = { r = 0.40, g = 0.75, b = 1.00 },
}

-- Spell ID -> category lookup table (WotLK + Cataclysm + MoP 5.4.8 PvP spells).
local SPELLS = {}
AC.SPELLS = SPELLS

local function RegisterList(category, ids)
    for i = 1, #ids do
        SPELLS[ids[i]] = category
    end
end

-- 1. CROWD CONTROL (Stuns, Fears, Incapacitates, Polymorphs, Cyclones, Silences, Horrors)
RegisterList("cc", {
    -- Death Knight
    47476,  -- Strangulate
    47481,  -- Gnaw (Ghoul)
    91800,  -- Gnaw (MoP)
    91797,  -- Monstrous Blow (Dark Transformation)
    108194, -- Asphyxiate
    115001, -- Remorseless Winter (stun)
    -- Druid
    33786,  -- Cyclone
    2637,   -- Hibernate
    5211,   -- Mighty Bash
    22570,  -- Maim
    9005,   -- Pounce
    102546, -- Pounce (MoP)
    99,     -- Disorienting Roar
    113801, -- Bash (Force of Nature)
    81261,  -- Solar Beam
    -- Hunter
    3355,   -- Freezing Trap
    1499,   -- Freezing Trap
    19386,  -- Wyvern Sting
    19503,  -- Scatter Shot
    24394,  -- Intimidation
    34490,  -- Silencing Shot
    117526, -- Binding Shot (stun)
    50519,  -- Sonic Blast (Bat)
    56626,  -- Sting (Wasp)
    90337,  -- Bad Manner (Monkey)
    -- Mage
    118,    -- Polymorph
    28271,  -- Polymorph: Turtle
    28272,  -- Polymorph: Pig
    61305,  -- Polymorph: Black Cat
    61721,  -- Polymorph: Rabbit
    61780,  -- Polymorph: Turkey
    44572,  -- Deep Freeze
    31661,  -- Dragon's Breath
    82691,  -- Ring of Frost
    55021,  -- Silenced - Improved Counterspell
    102051, -- Frostjaw
    -- Monk (MoP 5.4.8)
    115078, -- Paralysis
    119381, -- Leg Sweep
    113656, -- Fists of Fury
    120086, -- Fists of Fury (stun)
    119392, -- Charging Ox Wave
    116709, -- Spear Hand Strike (silence)
    137460, -- Silenced (Ring of Peace)
    140023, -- Ring of Peace
    123393, -- Breath of Fire (glyphed disorient)
    -- Paladin
    853,    -- Hammer of Justice
    105593, -- Fist of Justice
    20066,  -- Repentance
    10326,  -- Turn Evil
    105421, -- Blinding Light
    115752, -- Blinding Light (stun)
    31935,  -- Avenger's Shield (silence)
    -- Priest
    8122,   -- Psychic Scream
    605,    -- Dominate Mind / Mind Control
    15487,  -- Silence
    64044,  -- Psychic Horror
    88625,  -- Holy Word: Chastise
    113792, -- Psychic Terror (Psyfiend)
    9484,   -- Shackle Undead
    -- Rogue
    6770,   -- Sap
    2094,   -- Blind
    1833,   -- Cheap Shot
    408,    -- Kidney Shot
    1776,   -- Gouge
    1330,   -- Garrote - Silence
    -- Shaman
    51514,  -- Hex
    118905, -- Static Charge (Capacitor Totem)
    77505,  -- Earthquake
    -- Warlock
    5782,   -- Fear
    118699, -- Fear (MoP)
    5484,   -- Howl of Terror
    6789,   -- Mortal Coil / Death Coil
    30283,  -- Shadowfury
    6358,   -- Seduction
    115268, -- Mesmerize (Shivarra)
    89766,  -- Axe Toss (Felguard)
    24259,  -- Spell Lock (Silence)
    115782, -- Optical Blast (Observer)
    137143, -- Blood Horror
    710,    -- Banish
    -- Warrior
    5246,   -- Intimidating Shout
    46968,  -- Shockwave
    107570, -- Storm Bolt
    132169, -- Storm Bolt (stun)
    132168, -- Shockwave (stun)
    7922,   -- Charge Stun
    105771, -- Warbringer
    18498,  -- Silenced - Gag Order
    -- Racial
    20549,  -- War Stomp
    28730,  -- Arcane Torrent
    50613,  -- Arcane Torrent
    80483,  -- Arcane Torrent
    107079, -- Quaking Palm (Pandaren)
})

-- 2. IMMUNITIES (Full immunity / untargetable / invulnerability)
RegisterList("immunity", {
    642,    -- Divine Shield
    1022,   -- Hand of Protection
    45438,  -- Ice Block
    19263,  -- Deterrence
    148467, -- Deterrence (MoP)
    47585,  -- Dispersion
    46924,  -- Bladestorm
    110913, -- Dark Bargain
    115176, -- Zen Meditation (Monk)
    122470, -- Touch of Karma (Monk)
    125174, -- Touch of Karma (buff)
    33786,  -- Cyclone (immune while cycloned)
})

-- 3. SPELL IMMUNITIES / REFLECTS
RegisterList("spellimmunity", {
    48707,  -- Anti-Magic Shell
    31224,  -- Cloak of Shadows
    23920,  -- Spell Reflection
    114028, -- Mass Spell Reflection
    8178,   -- Grounding Totem Effect
    122783, -- Diffuse Magic (Monk)
    31821,  -- Devotion Aura / Aura Mastery
})

-- 4. DEFENSIVES (Major damage reduction & survival CDs)
RegisterList("defensive", {
    -- Death Knight
    48792,  -- Icebound Fortitude
    55233,  -- Vampiric Blood
    49039,  -- Lichborne
    49222,  -- Bone Shield
    51052,  -- Anti-Magic Zone
    -- Druid
    22812,  -- Barkskin
    61336,  -- Survival Instincts
    102342, -- Ironbark
    106922, -- Might of Ursoc
    -- Hunter
    53480,  -- Roar of Sacrifice
    -- Mage
    110909, -- Alter Time
    113862, -- Greater Invisibility
    -- Monk
    115203, -- Fortifying Brew
    122278, -- Dampen Harm
    116849, -- Life Cocoon
    -- Paladin
    498,    -- Divine Protection
    86659,  -- Guardian of Ancient Kings (Prot)
    6940,   -- Hand of Sacrifice
    31850,  -- Ardent Defender
    -- Priest
    33206,  -- Pain Suppression
    47788,  -- Guardian Spirit
    81782,  -- Power Word: Barrier
    112833, -- Spectral Guise
    -- Rogue
    5277,   -- Evasion
    74001,  -- Combat Readiness
    1966,   -- Feint
    45182,  -- Cheating Death
    88611,  -- Smoke Bomb
    -- Shaman
    30823,  -- Shamanistic Rage
    108271, -- Astral Shift
    98008,  -- Spirit Link Totem
    -- Warlock
    104773, -- Unending Resolve
    108416, -- Sacrificial Pact
    108359, -- Dark Regeneration
    -- Warrior
    871,    -- Shield Wall
    12975,  -- Last Stand
    118038, -- Die by the Sword
    55694,  -- Enraged Regeneration
    114029, -- Safeguard
    114030, -- Vigilance
    97463,  -- Rallying Cry
})

-- 5. OFFENSIVES (Major burst / damage cooldowns)
RegisterList("offensive", {
    -- Death Knight
    51271,  -- Pillar of Frost
    49016,  -- Unholy Frenzy
    63560,  -- Dark Transformation
    -- Druid
    50334,  -- Berserk
    106951, -- Berserk (Cat)
    102560, -- Incarnation: Chosen of Elune
    102543, -- Incarnation: King of the Jungle
    112071, -- Celestial Alignment
    124974, -- Nature's Vigil
    -- Hunter
    19574,  -- Bestial Wrath
    3045,   -- Rapid Fire
    121818, -- Stampede
    -- Mage
    12472,  -- Icy Veins
    12042,  -- Arcane Power
    11129,  -- Combustion
    -- Monk
    116740, -- Tigereye Brew
    123904, -- Invoke Xuen
    -- Paladin
    31884,  -- Avenging Wrath
    105809, -- Holy Avenger
    86698,  -- Guardian of Ancient Kings (Ret)
    -- Priest
    10060,  -- Power Infusion
    -- Rogue
    13750,  -- Adrenaline Rush
    51713,  -- Shadow Dance
    51690,  -- Killing Spree
    121471, -- Shadow Blades
    -- Shaman
    114050, -- Ascendance (Elem)
    114051, -- Ascendance (Enh)
    114052, -- Ascendance (Resto)
    16166,  -- Elemental Mastery
    2825,   -- Bloodlust
    32182,  -- Heroism
    80353,  -- Time Warp
    90355,  -- Ancient Hysteria
    -- Warlock
    113858, -- Dark Soul: Instability
    113860, -- Dark Soul: Misery
    113861, -- Dark Soul: Knowledge
    -- Warrior
    1719,   -- Recklessness
    107574, -- Avatar
    12292,  -- Bloodbath
    114207, -- Skull Banner
})

-- 6. DISARMS
RegisterList("disarm", {
    676,    -- Disarm (Warrior)
    51722,  -- Dismantle (Rogue)
    64058,  -- Psychic Horror (Disarm)
    117368, -- Grapple Weapon (Monk)
    140023, -- Ring of Peace (disarm)
    91644,  -- Snatch (Bird of Prey)
    50541,  -- Clench (Scorpid)
})

-- 7. ROOTS
RegisterList("root", {
    339,    -- Entangling Roots
    102359, -- Mass Entanglement
    19975,  -- Nature's Grasp
    45334,  -- Immobilized (Wild Charge)
    122,    -- Frost Nova
    33395,  -- Freeze (Water Elemental)
    111340, -- Ice Ward
    116706, -- Disable (root, Monk)
    64695,  -- Earthgrab
    63685,  -- Freeze (Frozen Power)
    114404, -- Void Tendril's Grasp
    96294,  -- Chains of Ice (Chilblains root)
    19185,  -- Entrapment
    64803,  -- Entrapment
    128405, -- Narrow Escape
    107566, -- Staggering Shout
    50245,  -- Pin (Crab)
    54706,  -- Venom Web Spray (Silithid)
    4167,   -- Web (Spider)
})

-- 8. SHIELDS / ABSORBS
RegisterList("shield", {
    17,     -- Power Word: Shield
    11426,  -- Ice Barrier
    1463,   -- Incanter's Ward
    115610, -- Temporal Shield
    20925,  -- Sacred Shield
    65148,  -- Sacred Shield (proc)
    114908, -- Spirit Shell
    47753,  -- Divine Aegis
    116849, -- Life Cocoon
    77535,  -- Blood Shield
    110913, -- Dark Bargain
    108416, -- Sacrificial Pact
    114893, -- Stone Bulwark
})

-- 9. HEALING REDUCTIONS (Mortal Strike effects)
RegisterList("healreduce", {
    115804, -- Mortal Wounds (Warrior / Hunter / Rogue / Monk)
    12294,  -- Mortal Strike
    8680,   -- Wound Poison
    82654,  -- Widow Venom
    54680,  -- Monstrous Bite (Devilsaur)
    30213,  -- Legion Strike (Felguard)
    73975,  -- Necrotic Strike
})

-- 10. SPEED / FREEDOM
RegisterList("speed", {
    1044,   -- Hand of Freedom
    54216,  -- Master's Call
    116841, -- Tiger's Lust (Monk)
    2983,   -- Sprint
    36554,  -- Shadowstep
    108212, -- Burst of Speed
    1850,   -- Dash
    77761,  -- Stampeding Roar
    77764,  -- Stampeding Roar
    106898, -- Stampeding Roar
    68992,  -- Darkflight
    111400, -- Burning Rush
    79206,  -- Spiritwalker's Grace
    108273, -- Windwalk Totem
    85499,  -- Speed of Light
    121557, -- Angelic Feather
    65081,  -- Body and Soul
    108843, -- Blazing Speed
})

-- 11. SNARES / SLOWS
RegisterList("snare", {
    1715,   -- Hamstring
    12323,  -- Piercing Howl
    45524,  -- Chains of Ice
    50435,  -- Chilblains
    116,    -- Frostbolt
    120,    -- Cone of Cold
    44614,  -- Frostfire Bolt
    7321,   -- Chilled
    3409,   -- Crippling Poison
    26679,  -- Deadly Throw
    5116,   -- Concussive Shot
    13810,  -- Ice Trap
    2974,   -- Wing Clip
    8056,   -- Frost Shock
    3600,   -- Earthbind
    116095, -- Disable (Monk)
    123586, -- Flying Serpent Kick (snare)
    18223,  -- Curse of Exhaustion
    15407,  -- Mind Flay
    58180,  -- Infected Wounds
    61391,  -- Typhoon
    20170,  -- Seal of Justice
    110300, -- Burden of Guilt
})

-- Interrupt spellId -> lockout duration in seconds (WotLK + MoP 5.4.8)
AC.INTERRUPT_DURATIONS = {
    [1766]   = 5, -- Kick (Rogue)
    [2139]   = 6, -- Counterspell (Mage)
    [6552]   = 4, -- Pummel (Warrior)
    [72]     = 6, -- Shield Bash (WotLK Warrior)
    [57994]  = 3, -- Wind Shear (Shaman)
    [47528]  = 4, -- Mind Freeze (Death Knight)
    [19647]  = 6, -- Spell Lock (Warlock Felhunter)
    [119911] = 6, -- Optical Blast (Warlock Observer)
    [96231]  = 4, -- Rebuke (Paladin)
    [106839] = 4, -- Skull Bash (Druid)
    [80964]  = 4, -- Skull Bash (Bear)
    [80965]  = 4, -- Skull Bash (Cat)
    [116705] = 4, -- Spear Hand Strike (Monk)
    [147362] = 3, -- Counter Shot (Hunter MoP)
    [34490]  = 3, -- Silencing Shot (Hunter)
    [31935]  = 3, -- Avenger's Shield (Paladin)
    [19244]  = 5, -- Spell Lock (rank 1)
    [16979]  = 4, -- Feral Charge - Bear (WotLK)
}

-- Classify an aura into one of the category keys.
function AC.ClassifyAura(spellId, isHelpful, isMine, dispelType, cfg)
    if spellId and SPELLS[spellId] then
        return SPELLS[spellId]
    end
    if not isHelpful then
        if isMine then
            return "mydebuffs"
        end
        return nil
    end
    return "otherbuff"
end

-- Check whether the current player class can offensively dispel (purge/spellsteal/tranq)
-- or defensively dispel an aura of the given dispelType in MoP 5.4.8.
local _, PLAYER_CLASS = UnitClass("player")

local OFFENSIVE_DISPEL = {
    MAGE    = { Magic = true },
    PRIEST  = { Magic = true },
    SHAMAN  = { Magic = true },
    HUNTER  = { Magic = true, Enrage = true }, -- Tranquilizing Shot
    WARLOCK = { Magic = true },                -- Devour Magic
    DRUID   = { Enrage = true },               -- Soothe
    ROGUE   = { Enrage = true },               -- Shiv (MoP 5.4.8)
    WARRIOR = { Magic = true },                -- Glyph of Shield Slam
}

local DEFENSIVE_DISPEL_BASE = {
    PRIEST  = { Magic = true },                -- Mass Dispel (all specs); Disease via Purify (non-Shadow)
    PALADIN = { Poison = true, Disease = true },
    SHAMAN  = { Curse = true },
    DRUID   = { Curse = true, Poison = true },
    MONK    = { Poison = true, Disease = true },
    MAGE    = { Curse = true },
    WARLOCK = { Magic = true },                -- Singe Magic (Imp)
}

-- Healer specs that unlock defensive Magic dispel in MoP 5.4.8 (GetSpecialization())
local HEALER_MAGIC_SPEC = {
    PALADIN = 1, -- Holy
    SHAMAN  = 3, -- Restoration
    DRUID   = 4, -- Restoration
    MONK    = 2, -- Mistweaver
}

function AC.CanPlayerDispel(dispelType, isHelpful, isEnemyPlate, isStealable)
    if isEnemyPlate and isHelpful then
        if isStealable and PLAYER_CLASS == "MAGE" then
            return true
        end
        -- WoW 5.4.8 UnitBuff returns "" (empty string) for Enrage buffs and nil for undispellable buffs
        if dispelType == "" then
            dispelType = "Enrage"
        end
        if not dispelType then
            return false
        end
        local t = OFFENSIVE_DISPEL[PLAYER_CLASS]
        return t and t[dispelType] == true or false
    end

    if (not isEnemyPlate) and (not isHelpful) then
        if not dispelType or dispelType == "" then
            return false
        end
        local base = DEFENSIVE_DISPEL_BASE[PLAYER_CLASS]
        if base and base[dispelType] then
            return true
        end
        local spec = GetSpecialization and GetSpecialization() or nil
        if PLAYER_CLASS == "PRIEST" and dispelType == "Disease" then
            return spec ~= 3 -- Disc (1) / Holy (2) have Purify; Shadow (3) does not
        end
        if dispelType == "Magic" then
            local reqSpec = HEALER_MAGIC_SPEC[PLAYER_CLASS]
            if reqSpec and spec == reqSpec then
                return true
            end
        end
    end

    return false
end
