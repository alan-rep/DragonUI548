-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local WM = addon.WorldMap

-- The minimap's own arrow in place of the client's 3D one. WorldMapButton_OnUpdate re-anchors
-- WorldMapPlayer to the player every frame, so the facing is the only part left for us to drive.

local ARROW = addon._dir .. "Minimap\\poi-player"
local SIZE = 36
local CORPSE_SIZE = 14

local arrow, driver, facing

-- Every frame, like the client turns the minimap's: throttling this reads as a stuttering arrow.
local function tick()
    local now = GetPlayerFacing() or 0
    if now == facing then return end
    facing = now
    arrow:SetRotation(now)
end

local function placeMarker(marker, scale, strata, level)
    if not marker then return end
    -- Zoom hands these to the scroll child, which lacks the scale Blizzard's anchor offsets assume.
    marker:SetScale(WorldMapButton:GetEffectiveScale() / marker:GetParent():GetEffectiveScale())
    marker:SetSize(CORPSE_SIZE / scale, CORPSE_SIZE / scale)
    marker:SetFrameStrata(strata)
    -- Over the pins and the arrow, but below WM.border (WORLDMAP_POI_FRAMELEVEL + 10).
    marker:SetFrameLevel(level)
end

local PLAYER_FRAMES = {
    { name = "WorldMapPlayer", offset = 5 },
    { name = "WorldMapPlayerLower", offset = 5 },
    { name = "WorldMapPlayerUpper", offset = 6 },
    { name = "WorldMapPing", offset = 7 },
    { name = "PlayerArrowFrame", offset = 5 },
    { name = "PlayerArrowEffectFrame", offset = 5 },
}

local hooksInstalled = false

-- WorldMapPlayer (WotLK) and WorldMapPlayerLower/Upper (MoP 5.4.8) hang off WorldMapButton.
-- In MoP 5.4.8, WorldMapPlayerUpper explicitly uses FULLSCREEN_DIALOG strata in FrameXML, so
-- changing WorldMapFrame's strata does not lower it unless we re-assert strata on it directly.
function WM.RefreshPlayerArrow()
    local strata = WM.IsWindowed() and "MEDIUM" or WorldMapFrame:GetFrameStrata()
    local poiLevel = WORLDMAP_POI_FRAMELEVEL or 100

    -- Keep party/raid blips above quest POIs but below the player arrow and WM.border.
    for i = 1, MAX_PARTY_MEMBERS or 4 do
        local pin = _G["WorldMapParty" .. i]
        if pin then
            pin:SetFrameStrata(strata)
            pin:SetFrameLevel(poiLevel + 4)
        end
    end
    for i = 1, MAX_RAID_MEMBERS or 40 do
        local pin = _G["WorldMapRaid" .. i]
        if pin then
            pin:SetFrameStrata(strata)
            pin:SetFrameLevel(poiLevel + 4)
        end
    end

    for _, entry in ipairs(PLAYER_FRAMES) do
        local frame = _G[entry.name]
        if frame then
            frame:SetFrameStrata(strata)
            frame:SetFrameLevel(poiLevel + entry.offset)
        end
    end

    if arrow then
        local scale = WM.canvasScale or 1
        arrow:SetSize(SIZE / scale, SIZE / scale)
        placeMarker(WorldMapCorpse, scale, strata, poiLevel + 7)
        placeMarker(WorldMapDeathRelease, scale, strata, poiLevel + 7)
    else
        for _, marker in ipairs({ WorldMapCorpse, WorldMapDeathRelease }) do
            if marker then
                marker:SetFrameStrata(strata)
                marker:SetFrameLevel(poiLevel + 7)
            end
        end
    end

    -- A carried flag sits on its carrier, you included; under the arrow it would vanish.
    for i = 1, NUM_WORLDMAP_FLAGS or 0 do
        local flag = _G["WorldMapFlag" .. i]
        if flag then
            flag:SetFrameStrata(strata)
            flag:SetFrameLevel(poiLevel + 6)
        end
    end
end

function WM.BuildPlayerArrow()
    if not hooksInstalled then
        hooksInstalled = true
        for _, entry in ipairs(PLAYER_FRAMES) do
            local frame = _G[entry.name]
            if frame and frame.HookScript then
                frame:HookScript("OnShow", function(self)
                    if WM.IsWindowed() and self:GetFrameStrata() ~= "MEDIUM" then
                        self:SetFrameStrata("MEDIUM")
                        self:SetFrameLevel((WORLDMAP_POI_FRAMELEVEL or 100) + entry.offset)
                    end
                end)
            end
        end
    end

    WM.RefreshPlayerArrow()

    -- WotLK 3D arrow replacement; MoP 5.4.8 uses WorldMapPlayerLower/Upper instead.
    local model, effect = _G["PlayerArrowFrame"], _G["PlayerArrowEffectFrame"]
    if not model or not WorldMapPlayer then return end
    -- Alpha rather than Hide: ShowWorldMapArrowFrame(1) runs on every WorldMapButton_OnUpdate.
    model:SetAlpha(0)
    if effect then effect:SetAlpha(0) end

    arrow = WorldMapPlayer:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture(ARROW)
    arrow:SetPoint("CENTER", WorldMapPlayer, "CENTER", 0, 0)

    driver = CreateFrame("Frame", nil, WorldMapPlayer)
    driver:SetAllPoints(WorldMapPlayer)
    driver:SetScript("OnUpdate", tick)
    WM.RefreshPlayerArrow()
end
