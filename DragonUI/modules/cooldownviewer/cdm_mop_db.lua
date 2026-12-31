-- Copyright (c) 2026 DragonUI548.
-- Native MoP 5.4.8 Cooldown Manager spell & aura database (all 11 classes / 34 specializations).

local addon = select(2, ...)
if not addon then return end

addon.CooldownViewer = addon.CooldownViewer or {}
local CDM = addon.CooldownViewer

-- Format per MoP specialization ID (GetSpecializationInfo(GetSpecialization())):
--   essential = { spellId, ... } -- core rotational / short-CD abilities
--   utility   = { spellId, ... } -- major offensive/defensive CDs, interrupts, mobility
--   buffs     = { { id = spellId, target = false|true }, ... } -- tracked player buffs or player-cast target debuffs
-- Only spells known by the player (IsPlayerSpell / IsSpellKnown) are shown on Essential/Utility bars.

CDM.SPEC_DB = {
    -- ========================================================================
    -- WARRIOR (71 Arms, 72 Fury, 73 Protection)
    -- ========================================================================
    [71] = {
        essential = { 12294, 86346, 7384, 5308, 46924, 118000, 107570 },
        utility   = { 1719, 114207, 107574, 12292, 6552, 100, 6544, 118038, 871, 97462 },
        buffs     = {
            { id = 12880 },               -- Enrage
            { id = 60503 },               -- Taste for Blood
            { id = 86346, target = true },-- Colossus Smash
            { id = 1719 },                -- Recklessness
            { id = 114207 },              -- Skull Banner
            { id = 118038 },              -- Die by the Sword
        },
    },
    [72] = {
        essential = { 23881, 85288, 86346, 5308, 100130, 46924, 118000, 107570 },
        utility   = { 1719, 114207, 107574, 12292, 6552, 100, 6544, 118038, 871, 97462 },
        buffs     = {
            { id = 12880 },               -- Enrage
            { id = 131116 },              -- Raging Blow!
            { id = 46916 },               -- Bloodsurge
            { id = 86346, target = true },-- Colossus Smash
            { id = 1719 },                -- Recklessness
            { id = 118038 },              -- Die by the Sword
        },
    },
    [73] = {
        essential = { 23922, 6572, 6343, 2565, 112048, 46968, 118000 },
        utility   = { 871, 12975, 1160, 114203, 97462, 6552, 100, 6544, 23920, 18499 },
        buffs     = {
            { id = 132404 },              -- Shield Block
            { id = 112048 },              -- Shield Barrier
            { id = 871 },                 -- Shield Wall
            { id = 12975 },               -- Last Stand
            { id = 12880 },               -- Enrage
            { id = 50227 },               -- Sword and Board
        },
    },

    -- ========================================================================
    -- PALADIN (65 Holy, 66 Protection, 70 Retribution)
    -- ========================================================================
    [65] = {
        essential = { 20473, 35395, 20271, 114165, 114158, 114157, 85222 },
        utility   = { 31884, 31842, 86669, 31821, 642, 498, 6940, 1022, 1044, 633 },
        buffs     = {
            { id = 54149 },               -- Infusion of Light
            { id = 31884 },               -- Avenging Wrath
            { id = 31842 },               -- Divine Favor
            { id = 86669 },               -- Guardian of Ancient Kings
            { id = 498 },                 -- Divine Protection
            { id = 642 },                 -- Divine Shield
        },
    },
    [66] = {
        essential = { 31935, 35395, 20271, 53600, 26573, 119072, 114158, 114157 },
        utility   = { 31850, 86659, 498, 642, 31884, 96231, 6940, 1022, 1044, 633 },
        buffs     = {
            { id = 132403 },              -- Shield of the Righteous
            { id = 114637 },              -- Bastion of Glory
            { id = 85416 },               -- Grand Crusader
            { id = 31850 },               -- Ardent Defender
            { id = 86659 },               -- Guardian of Ancient Kings
            { id = 498 },                 -- Divine Protection
        },
    },
    [70] = {
        essential = { 35395, 20271, 879, 24275, 53385, 114158, 114157 },
        utility   = { 31884, 86698, 96231, 853, 105593, 498, 642, 1022, 1044, 633 },
        buffs     = {
            { id = 84963 },               -- Inquisition
            { id = 59578 },               -- The Art of War
            { id = 90174 },               -- Divine Purpose
            { id = 31884 },               -- Avenging Wrath
            { id = 86698 },               -- Guardian of Ancient Kings
            { id = 642 },                 -- Divine Shield
        },
    },

    -- ========================================================================
    -- HUNTER (253 Beast Mastery, 254 Marksmanship, 255 Survival)
    -- ========================================================================
    [253] = {
        essential = { 34026, 53351, 82692, 120679, 131894, 117050, 120360, 109259 },
        utility   = { 19574, 3045, 121818, 147362, 781, 19263, 5384, 34477, 109304 },
        buffs     = {
            { id = 19574 },               -- Bestial Wrath
            { id = 19615 },               -- Frenzy
            { id = 82692 },               -- Focus Fire
            { id = 3045 },                -- Rapid Fire
            { id = 19263 },               -- Deterrence
        },
    },
    [254] = {
        essential = { 53209, 53351, 19434, 131894, 117050, 120360, 109259 },
        utility   = { 3045, 121818, 147362, 34490, 781, 19263, 5384, 34477, 109304 },
        buffs     = {
            { id = 82926 },               -- Fire! (Master Marksman)
            { id = 53220 },               -- Steady Focus
            { id = 3045 },                -- Rapid Fire
            { id = 19263 },               -- Deterrence
        },
    },
    [255] = {
        essential = { 53301, 3674, 53351, 131894, 117050, 120360, 109259 },
        utility   = { 3045, 121818, 147362, 781, 19263, 5384, 34477, 109304 },
        buffs     = {
            { id = 56453 },               -- Lock and Load
            { id = 3674, target = true }, -- Black Arrow
            { id = 3045 },                -- Rapid Fire
            { id = 19263 },               -- Deterrence
        },
    },

    -- ========================================================================
    -- ROGUE (259 Assassination, 260 Combat, 261 Subtlety)
    -- ========================================================================
    [259] = {
        essential = { 79140, 121471, 137619, 1856, 73981 },
        utility   = { 1766, 31224, 5277, 1966, 76577, 2983, 36554, 13750 },
        buffs     = {
            { id = 5171 },                -- Slice and Dice
            { id = 32645 },               -- Envenom
            { id = 121153 },              -- Blindside
            { id = 1943, target = true }, -- Rupture
            { id = 79140, target = true },-- Vendetta
            { id = 121471 },              -- Shadow Blades
            { id = 31224 },               -- Cloak of Shadows
            { id = 5277 },                -- Evasion
        },
    },
    [260] = {
        essential = { 51690, 13750, 121471, 84617, 137619, 1856 },
        utility   = { 1766, 31224, 5277, 1966, 76577, 2983, 13877 },
        buffs     = {
            { id = 5171 },                -- Slice and Dice
            { id = 13750 },               -- Adrenaline Rush
            { id = 121471 },              -- Shadow Blades
            { id = 84745 },               -- Shallow Insight
            { id = 84746 },               -- Moderate Insight
            { id = 84747 },               -- Deep Insight
            { id = 84617, target = true },-- Revealing Strike
            { id = 31224 },               -- Cloak of Shadows
        },
    },
    [261] = {
        essential = { 51713, 121471, 1856, 14185, 137619, 16511 },
        utility   = { 1766, 31224, 5277, 1966, 76577, 2983, 36554 },
        buffs     = {
            { id = 5171 },                -- Slice and Dice
            { id = 51713 },               -- Shadow Dance
            { id = 121471 },              -- Shadow Blades
            { id = 91021, target = true },-- Find Weakness
            { id = 1943, target = true }, -- Rupture
            { id = 31224 },               -- Cloak of Shadows
        },
    },

    -- ========================================================================
    -- PRIEST (256 Discipline, 257 Holy, 258 Shadow)
    -- ========================================================================
    [256] = {
        essential = { 47540, 14914, 129250, 33076, 121135, 110744, 120517, 109964 },
        utility   = { 81700, 33206, 62618, 10060, 34433, 123040, 64901, 586, 19236 },
        buffs     = {
            { id = 81661 },               -- Evangelism
            { id = 81700 },               -- Archangel
            { id = 59889 },               -- Borrowed Time
            { id = 109964 },              -- Spirit Shell
            { id = 10060 },               -- Power Infusion
            { id = 33206 },               -- Pain Suppression
        },
    },
    [257] = {
        essential = { 34861, 33076, 88625, 121135, 110744, 120517 },
        utility   = { 64843, 47788, 10060, 34433, 123040, 64901, 586, 19236 },
        buffs     = {
            { id = 63735 },               -- Serendipity
            { id = 114255 },              -- Surge of Light
            { id = 10060 },               -- Power Infusion
            { id = 47788 },               -- Guardian Spirit
        },
    },
    [258] = {
        essential = { 8092, 32379, 2944, 121135, 110744, 120517, 73510 },
        utility   = { 47585, 15487, 34433, 123040, 15286, 10060, 586, 19236 },
        buffs     = {
            { id = 589, target = true },  -- Shadow Word: Pain
            { id = 34914, target = true },-- Vampiric Touch
            { id = 2944, target = true }, -- Devouring Plague
            { id = 87160 },               -- Surge of Darkness
            { id = 124430 },              -- Divine Insight
            { id = 47585 },               -- Dispersion
        },
    },

    -- ========================================================================
    -- DEATH KNIGHT (250 Blood, 251 Frost, 252 Unholy)
    -- ========================================================================
    [250] = {
        essential = { 49998, 43265, 77575, 49222, 49028, 130736, 108199 },
        utility   = { 55233, 48792, 48707, 48982, 47568, 47528, 49576, 51052 },
        buffs     = {
            { id = 77535 },               -- Blood Shield
            { id = 49222 },               -- Bone Shield
            { id = 81141 },               -- Crimson Scourge
            { id = 55233 },               -- Vampiric Blood
            { id = 48792 },               -- Icebound Fortitude
            { id = 48707 },               -- Anti-Magic Shell
        },
    },
    [251] = {
        essential = { 49020, 49184, 77575, 130735, 115989, 108200 },
        utility   = { 51271, 47568, 42650, 47528, 49576, 48792, 48707, 48743 },
        buffs     = {
            { id = 51124 },               -- Killing Machine
            { id = 59052 },               -- Freezing Fog (Rime)
            { id = 51271 },               -- Pillar of Frost
            { id = 48792 },               -- Icebound Fortitude
            { id = 48707 },               -- Anti-Magic Shell
        },
    },
    [252] = {
        essential = { 55090, 85948, 63560, 77575, 130736, 43265, 115989 },
        utility   = { 49206, 42650, 47568, 47528, 49576, 48792, 48707, 51052 },
        buffs     = {
            { id = 81340 },               -- Sudden Doom
            { id = 91342 },               -- Shadow Infusion
            { id = 63560 },               -- Dark Transformation
            { id = 48792 },               -- Icebound Fortitude
            { id = 48707 },               -- Anti-Magic Shell
        },
    },

    -- ========================================================================
    -- SHAMAN (262 Elemental, 263 Enhancement, 264 Restoration)
    -- ========================================================================
    [262] = {
        essential = { 51505, 8042, 8050, 117014, 51490, 5394 },
        utility   = { 114049, 2894, 120668, 16166, 57994, 108271, 108281, 2825, 32182 },
        buffs     = {
            { id = 8050, target = true }, -- Flame Shock
            { id = 77762 },               -- Lava Surge
            { id = 114050 },              -- Ascendance
            { id = 16166 },               -- Elemental Mastery
            { id = 108271 },              -- Astral Shift
        },
    },
    [263] = {
        essential = { 17364, 60103, 73680, 8050, 8042, 117014, 5394 },
        utility   = { 114049, 51533, 2894, 120668, 57994, 30823, 108271, 108281 },
        buffs     = {
            { id = 53817 },               -- Maelstrom Weapon
            { id = 8050, target = true }, -- Flame Shock
            { id = 114051 },              -- Ascendance
            { id = 30823 },               -- Shamanistic Rage
            { id = 108271 },              -- Astral Shift
        },
    },
    [264] = {
        essential = { 61295, 73920, 5394, 73680, 108280 },
        utility   = { 114049, 98008, 16190, 79206, 57994, 108271, 108281, 2825, 32182 },
        buffs     = {
            { id = 53390 },               -- Tidal Waves
            { id = 73685 },               -- Unleash Life
            { id = 114052 },              -- Ascendance
            { id = 79206 },               -- Spiritwalker's Grace
            { id = 108271 },              -- Astral Shift
        },
    },

    -- ========================================================================
    -- MAGE (62 Arcane, 63 Fire, 64 Frost)
    -- ========================================================================
    [62] = {
        essential = { 44425, 114923, 112948, 44457, 12051 },
        utility   = { 12042, 108978, 12043, 55342, 2139, 45438, 110959, 1953, 80353 },
        buffs     = {
            { id = 36032 },               -- Arcane Charge
            { id = 79683 },               -- Arcane Missiles!
            { id = 12042 },               -- Arcane Power
            { id = 110909 },              -- Alter Time
            { id = 116014 },              -- Rune of Power
            { id = 45438 },               -- Ice Block
        },
    },
    [63] = {
        essential = { 108853, 11129, 44457, 114923, 112948, 31661 },
        utility   = { 108978, 55342, 12043, 2139, 45438, 110959, 1953, 80353 },
        buffs     = {
            { id = 48107 },               -- Heating Up
            { id = 48108 },               -- Pyroblast!
            { id = 110909 },              -- Alter Time
            { id = 44457, target = true },-- Living Bomb
            { id = 45438 },               -- Ice Block
        },
    },
    [64] = {
        essential = { 84714, 112948, 114923, 44457, 12472, 11958 },
        utility   = { 12472, 108978, 55342, 2139, 45438, 110959, 1953, 80353 },
        buffs     = {
            { id = 44544 },               -- Fingers of Frost
            { id = 57761 },               -- Brain Freeze
            { id = 12472 },               -- Icy Veins
            { id = 110909 },              -- Alter Time
            { id = 45438 },               -- Ice Block
        },
    },

    -- ========================================================================
    -- WARLOCK (265 Affliction, 266 Demonology, 267 Destruction)
    -- ========================================================================
    [265] = {
        essential = { 48181, 86121, 74434, 113860, 108508 },
        utility   = { 113860, 18540, 1122, 104773, 110913, 108416, 48020, 111771 },
        buffs     = {
            { id = 980, target = true },   -- Agony
            { id = 172, target = true },   -- Corruption
            { id = 30108, target = true }, -- Unstable Affliction
            { id = 48181, target = true }, -- Haunt
            { id = 113860 },               -- Dark Soul: Misery
            { id = 104773 },               -- Unending Resolve
        },
    },
    [266] = {
        essential = { 105174, 103958, 113861, 108508, 111898 },
        utility   = { 113861, 18540, 1122, 104773, 110913, 108416, 48020, 111771 },
        buffs     = {
            { id = 122355 },               -- Molten Core
            { id = 103958 },               -- Metamorphosis
            { id = 603, target = true },   -- Doom
            { id = 172, target = true },   -- Corruption
            { id = 113861 },               -- Dark Soul: Knowledge
            { id = 104773 },               -- Unending Resolve
        },
    },
    [267] = {
        essential = { 17962, 116858, 17877, 80240, 113858, 108508 },
        utility   = { 113858, 18540, 1122, 104773, 110913, 108416, 48020, 111771 },
        buffs     = {
            { id = 117828 },               -- Backdraft
            { id = 348, target = true },   -- Immolate
            { id = 80240, target = true }, -- Havoc
            { id = 113858 },               -- Dark Soul: Instability
            { id = 104773 },               -- Unending Resolve
        },
    },

    -- ========================================================================
    -- MONK (268 Brewmaster, 269 Windwalker, 270 Mistweaver) — Native MoP 5.4.8!
    -- ========================================================================
    [268] = {
        essential = { 121253, 115295, 119582, 115308, 115098, 124081, 123986, 115080 },
        utility   = { 115203, 122278, 122783, 115176, 116705, 109132, 119996, 123904 },
        buffs     = {
            { id = 115307 },               -- Shuffle
            { id = 115295 },               -- Guard
            { id = 128939 },               -- Elusive Brew (stacks)
            { id = 115308 },               -- Elusive Brew (active)
            { id = 125359 },               -- Tiger Power
            { id = 115203 },               -- Fortifying Brew
        },
    },
    [269] = {
        essential = { 107428, 113656, 116740, 115098, 124081, 123986, 115288, 115080 },
        utility   = { 122470, 115203, 122278, 122783, 116705, 109132, 101545, 123904 },
        buffs     = {
            { id = 125359 },               -- Tiger Power
            { id = 125195 },               -- Tigereye Brew (stacks)
            { id = 116740 },               -- Tigereye Brew (active)
            { id = 118864 },               -- Combo Breaker: Tiger Palm
            { id = 116768 },               -- Combo Breaker: Blackout Kick
            { id = 122470 },               -- Touch of Karma
        },
    },
    [270] = {
        essential = { 115151, 116680, 115294, 115098, 124081, 123986, 107428 },
        utility   = { 115310, 116849, 115203, 122278, 122783, 109132, 119996, 123904 },
        buffs     = {
            { id = 115867 },               -- Mana Tea (stacks)
            { id = 116680 },               -- Thunder Focus Tea
            { id = 127722 },               -- Serpent's Zeal
            { id = 118674 },               -- Vital Mists
            { id = 115203 },               -- Fortifying Brew
        },
    },

    -- ========================================================================
    -- DRUID (102 Balance, 103 Feral, 104 Guardian, 105 Restoration)
    -- ========================================================================
    [102] = {
        essential = { 78674, 48505, 102560, 112071, 106731, 102793 },
        utility   = { 112071, 102560, 29166, 22812, 78675, 77761, 1850, 740, 108288 },
        buffs     = {
            { id = 48517 },                -- Eclipse (Solar)
            { id = 48518 },                -- Eclipse (Lunar)
            { id = 93400 },                -- Shooting Stars
            { id = 112071 },               -- Celestial Alignment
            { id = 8921, target = true },  -- Moonfire
            { id = 93402, target = true }, -- Sunfire
            { id = 22812 },                -- Barkskin
        },
    },
    [103] = {
        essential = { 5217, 106951, 102543, 106785, 52610 },
        utility   = { 106951, 102543, 106839, 61336, 22812, 1850, 77764, 108288 },
        buffs     = {
            { id = 52610 },                -- Savage Roar
            { id = 135700 },               -- Clearcasting
            { id = 69369 },                -- Predatory Swiftness
            { id = 5217 },                 -- Tiger's Fury
            { id = 106951 },               -- Berserk
            { id = 1822, target = true },  -- Rake
            { id = 1079, target = true },  -- Rip
            { id = 61336 },                -- Survival Instincts
        },
    },
    [104] = {
        essential = { 33878, 77758, 62606, 22842, 6807, 102558 },
        utility   = { 61336, 22812, 106922, 106952, 106839, 77761, 108288 },
        buffs     = {
            { id = 132402 },               -- Savage Defense
            { id = 135286 },               -- Tooth and Claw
            { id = 61336 },                -- Survival Instincts
            { id = 22812 },                -- Barkskin
            { id = 106922 },               -- Might of Ursoc
        },
    },
    [105] = {
        essential = { 18562, 48438, 132158, 102793, 102351, 102693 },
        utility   = { 740, 33891, 102342, 29166, 22812, 108288, 1850, 77761 },
        buffs     = {
            { id = 100977 },               -- Harmony
            { id = 16870 },                -- Clearcasting
            { id = 114108 },               -- Soul of the Forest
            { id = 33891 },                -- Incarnation: Tree of Life
            { id = 22812 },                -- Barkskin
        },
    },
}

-- Fallback by class when character is below level 10 (no specialization chosen yet)
CDM.CLASS_FALLBACK = {
    WARRIOR     = 71,
    PALADIN     = 70,
    HUNTER      = 253,
    ROGUE       = 259,
    PRIEST      = 258,
    DEATHKNIGHT = 251,
    SHAMAN      = 262,
    MAGE        = 64,
    WARLOCK     = 267,
    MONK        = 269,
    DRUID       = 102,
}

function CDM.GetCurrentSpecData()
    local specIndex = GetSpecialization and GetSpecialization()
    if specIndex and GetSpecializationInfo then
        local specID = GetSpecializationInfo(specIndex)
        if specID and CDM.SPEC_DB[specID] then
            return CDM.SPEC_DB[specID], specID
        end
    end
    local _, classFile = UnitClass("player")
    local fallbackID = classFile and CDM.CLASS_FALLBACK[classFile]
    return (fallbackID and CDM.SPEC_DB[fallbackID]) or { essential = {}, utility = {}, buffs = {} }, fallbackID
end
