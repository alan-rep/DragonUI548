-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local WM = addon.WorldMap

-- AreaTable.dbc carries one exploration level and no range, so this list is kept by hand.
-- Keyed by GetMapInfo()'s map file, like fogdata and graveyarddata. Cities are left out on purpose.
-- Updated for Mists of Pandaria (5.4.8) zone level ranges.
WM.ZoneLevels = {
    -- Starter zones
    ["Elwynn"] = { 1, 10 }, ["DunMorogh"] = { 1, 10 }, ["Tirisfal"] = { 1, 10 },
    ["Durotar"] = { 1, 10 }, ["Mulgore"] = { 1, 10 }, ["Teldrassil"] = { 1, 10 },
    ["EversongWoods"] = { 1, 10 }, ["AzuremystIsle"] = { 1, 10 },
    ["Gilneas"] = { 1, 12 }, ["Kezan"] = { 1, 5 }, ["TheLostIsles"] = { 5, 12 },
    ["TheWanderingIsle"] = { 1, 12 },
    -- Kalimdor & Eastern Kingdoms (Cataclysm / MoP 5.4.8 rework)
    ["Westfall"] = { 10, 15 }, ["LochModan"] = { 10, 20 }, ["Silverpine"] = { 10, 20 },
    ["Darkshore"] = { 10, 20 }, ["Ghostlands"] = { 10, 20 }, ["BloodmystIsle"] = { 10, 20 },
    ["Aszhara"] = { 10, 20 }, ["Barrens"] = { 10, 20 },
    ["Redridge"] = { 15, 20 }, ["Duskwood"] = { 20, 25 },
    ["HillsbradFoothills"] = { 20, 25 }, ["Hilsbrad"] = { 20, 25 },
    ["Wetlands"] = { 20, 25 }, ["Ashenvale"] = { 20, 25 },
    ["StonetalonMountains"] = { 25, 30 }, ["Arathi"] = { 25, 30 },
    ["StranglethornJungle"] = { 25, 30 }, ["Stranglethorn"] = { 25, 35 },
    ["TheCapeOfStranglethorn"] = { 30, 35 },
    ["SouthernBarrens"] = { 30, 35 }, ["Hinterlands"] = { 30, 35 },
    ["Desolace"] = { 30, 35 }, ["Dustwallow"] = { 35, 40 },
    ["Feralas"] = { 35, 40 }, ["WesternPlaguelands"] = { 35, 40 },
    ["EasternPlaguelands"] = { 40, 45 }, ["ThousandNeedles"] = { 40, 45 },
    ["Badlands"] = { 44, 48 }, ["Felwood"] = { 45, 50 }, ["Tanaris"] = { 45, 50 },
    ["SearingGorge"] = { 47, 51 }, ["BurningSteppes"] = { 49, 52 },
    ["UngoroCrater"] = { 50, 55 }, ["Winterspring"] = { 50, 55 },
    ["SwampOfSorrows"] = { 52, 54 }, ["BlastedLands"] = { 54, 58 },
    ["Silithus"] = { 55, 60 }, ["DeadwindPass"] = { 55, 60 },
    ["ScarletEnclave"] = { 55, 58 }, ["Moonglade"] = { 55, 60 },
    ["Alterac"] = { 20, 25 }, ["AhnQirajTheFallenKingdom"] = { 55, 60 },
    -- Outland
    ["Hellfire"] = { 58, 63 }, ["Zangarmarsh"] = { 60, 64 }, ["TerokkarForest"] = { 62, 65 },
    ["Nagrand"] = { 64, 67 }, ["BladesEdgeMountains"] = { 65, 68 },
    ["Netherstorm"] = { 67, 70 }, ["ShadowmoonValley"] = { 67, 70 }, ["Sunwell"] = { 70, 70 },
    -- Northrend
    ["BoreanTundra"] = { 68, 72 }, ["HowlingFjord"] = { 68, 72 },
    ["Dragonblight"] = { 71, 75 }, ["GrizzlyHills"] = { 73, 75 }, ["ZulDrak"] = { 74, 77 },
    ["SholazarBasin"] = { 76, 78 }, ["CrystalsongForest"] = { 77, 80 },
    ["TheStormPeaks"] = { 77, 80 }, ["IcecrownGlacier"] = { 77, 80 },
    ["HrothgarsLanding"] = { 77, 80 }, ["LakeWintergrasp"] = { 77, 80 },
    -- Cataclysm
    ["Hyjal"] = { 80, 82 }, ["Vashjir"] = { 80, 82 },
    ["VashjirKelpForest"] = { 80, 82 }, ["VashjirRuins"] = { 80, 82 }, ["VashjirDepths"] = { 80, 82 },
    ["Deepholm"] = { 82, 83 }, ["Uldum"] = { 83, 84 },
    ["TwilightHighlands"] = { 84, 85 }, ["TolBarad"] = { 85, 85 }, ["TolBaradDailyArea"] = { 85, 85 },
    -- Pandaria (5.4.8)
    ["TheJadeForest"] = { 85, 86 }, ["ValleyoftheFourWinds"] = { 86, 87 },
    ["Krasarang"] = { 86, 87 }, ["TheHiddenPass"] = { 87, 88 },
    ["KunLaiSummit"] = { 87, 88 }, ["TownlongWastes"] = { 88, 89 },
    ["DreadWastes"] = { 89, 90 }, ["ValeofEternalBlossoms"] = { 90, 90 },
    ["IsleOfThunder"] = { 90, 90 }, ["IsleofThunder"] = { 90, 90 },
    ["IsleOfGiants"] = { 90, 90 }, ["IsleofGiants"] = { 90, 90 },
    ["TimelessIsle"] = { 90, 90 },
}

-- MapAreaID -> canonical mapFile key for reliable lookup on WoW 5.4.8 regardless of GetMapInfo() casing.
WM.MapFileByID = {
    [4] = "Durotar", [9] = "Mulgore", [11] = "Barrens", [16] = "Arathi",
    [17] = "Badlands", [19] = "BlastedLands", [20] = "Tirisfal", [21] = "Silverpine",
    [22] = "WesternPlaguelands", [23] = "EasternPlaguelands", [24] = "HillsbradFoothills",
    [26] = "Hinterlands", [27] = "DunMorogh", [28] = "SearingGorge", [29] = "BurningSteppes",
    [30] = "Elwynn", [32] = "DeadwindPass", [34] = "Duskwood", [35] = "LochModan",
    [36] = "Redridge", [37] = "StranglethornJungle", [38] = "SwampOfSorrows",
    [39] = "Westfall", [40] = "Wetlands", [41] = "Teldrassil", [42] = "Darkshore",
    [43] = "Ashenvale", [61] = "ThousandNeedles", [81] = "StonetalonMountains",
    [101] = "Desolace", [121] = "Feralas", [141] = "Dustwallow", [161] = "Tanaris",
    [181] = "Aszhara", [182] = "Felwood", [201] = "UngoroCrater", [241] = "Moonglade",
    [261] = "Silithus", [281] = "Winterspring", [301] = "Stormwind", [321] = "Ogrimmar",
    [341] = "Ironforge", [362] = "ThunderBluff", [381] = "Darnassus", [382] = "Undercity",
    [462] = "EversongWoods", [463] = "Ghostlands", [464] = "AzuremystIsle",
    [465] = "Hellfire", [467] = "Zangarmarsh", [471] = "TheExodar",
    [473] = "ShadowmoonValley", [475] = "BladesEdgeMountains", [476] = "BloodmystIsle",
    [477] = "Nagrand", [478] = "TerokkarForest", [479] = "Netherstorm",
    [480] = "SilvermoonCity", [481] = "ShattrathCity", [486] = "BoreanTundra",
    [488] = "Dragonblight", [490] = "GrizzlyHills", [491] = "HowlingFjord",
    [492] = "IcecrownGlacier", [493] = "SholazarBasin", [495] = "TheStormPeaks",
    [496] = "ZulDrak", [499] = "Sunwell", [501] = "LakeWintergrasp",
    [504] = "Dalaran", [510] = "CrystalsongForest",
    [606] = "Hyjal", [607] = "SouthernBarrens", [610] = "VashjirKelpForest",
    [614] = "VashjirDepths", [615] = "VashjirRuins", [640] = "Deepholm",
    [673] = "TheCapeOfStranglethorn", [683] = "Hyjal", [700] = "TwilightHighlands",
    [708] = "TolBarad", [709] = "TolBaradDailyArea", [720] = "Uldum", [748] = "Uldum",
    [770] = "TwilightHighlands", [772] = "AhnQirajTheFallenKingdom",
    [806] = "TheJadeForest", [807] = "ValleyoftheFourWinds", [809] = "KunLaiSummit",
    [810] = "TownlongWastes", [811] = "ValeofEternalBlossoms", [857] = "Krasarang",
    [858] = "DreadWastes", [873] = "TheHiddenPass", [928] = "IsleOfThunder",
    [929] = "IsleOfGiants", [951] = "TimelessIsle",
}

local function difficultyHex(level)
    local color = GetQuestDifficultyColor(level)
    return string.format("|cff%02x%02x%02x", math.floor(color.r * 255 + 0.5),
        math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5))
end

local function rangeText(minLevel, maxLevel)
    if maxLevel and maxLevel > minLevel then
        return string.format(LFD_LEVEL_FORMAT_RANGE, minLevel, maxLevel)
    end
    return string.format(LFD_LEVEL_FORMAT_SINGLE, minLevel)
end

function WM.ZoneLevelSuffix(mapFile)
    if WM:Config().zoneLevels == false then return "" end
    local range = mapFile and WM.ZoneLevels[mapFile]
    if not range then return "" end
    return " " .. difficultyHex(range[2]) .. rangeText(range[1], range[2]) .. "|r"
end

-- Not minLevel/maxLevel: those are the gate to enter, so every level-cap raid reads "70 - 83". The
-- recommended band is what the instance was built for, capped because its top runs past the cap too.
function WM.DungeonLevelText(lfgID, fallbackMin, fallbackMax)
    if WM:Config().zoneLevels == false then return end
    if lfgID then
        local _, _, _, _, recLevel, minLevel, maxLevel = GetLFGDungeonInfo(lfgID)
        if minLevel and minLevel > 0 then
            local cap = (MAX_PLAYER_LEVEL or 0) > 0 and MAX_PLAYER_LEVEL or nil
            if cap and maxLevel and maxLevel > cap then maxLevel = cap end
            if maxLevel and maxLevel < minLevel then maxLevel = minLevel end
            return rangeText(minLevel, maxLevel)
        elseif recLevel and recLevel > 0 then
            return rangeText(recLevel, recLevel)
        end
    end
    if fallbackMin and fallbackMin > 0 then
        return rangeText(fallbackMin, fallbackMax or fallbackMin)
    end
end
