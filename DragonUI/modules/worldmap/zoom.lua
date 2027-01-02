-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)
local WM = addon.WorldMap

-- Zone maps, out of combat: only while zoomed does the canvas leave Blizzard's own hierarchy.

local LEVELS = { 1, 1.5, 2, 2.5, 3 }
-- The blob, button and POI frames are anchored to the detail frame, so moving it pans them all.
local CANVAS = { WorldMapDetailFrame, WorldMapBlobFrame, WorldMapButton, WorldMapPOIFrame,
    -- Scrolled frames draw in child order, ignoring levels, so these go last to stay on top.
    WorldMapCorpse, WorldMapDeathRelease }

-- In WoW 5.4.8, moving the player arrow or ping frames inside a ScrollFrame freezes them and leaves
-- a ghost render artifact after closing the map. Lift them onto WorldMapFrame while zoomed.
local OVERLAY_NAMES = {
    "WorldMapPlayer", "WorldMapPlayerLower", "WorldMapPlayerUpper",
    "WorldMapPing", "PlayerArrowFrame", "PlayerArrowEffectFrame",
}

WM.zoom = 1

local clip, content
local level = 1
-- The view's top-left corner, as a fraction of the whole map.
local viewX, viewY = 0, 0
local mapKey
local homes = {}
local lifted = {}
local overlayHomes = {}
local overlayScales = {}
local overlayLevels = {}
local overlayAlphas = {}
local zygOverlayHome, zygOverlayScale, zygOverlayLevel
local zygClippedAlphas = {}
local zygClippedMouse = {}
local panning, moved, panX, panY, panViewX, panViewY, panScale
local cursorInside = true
local muted = {}

local STRATA_ORDER = {
    BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4,
    DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}

local function currentMapKey()
    return (GetCurrentMapAreaID() or 0) .. ":" .. (GetCurrentMapDungeonLevel() or 0)
end

-- SetParent re-levels the frame, which would reshuffle the map's layers.
local function moveTo(frame, parent)
    local frameLevel = frame:GetFrameLevel()
    frame:SetParent(parent)
    frame:SetFrameLevel(frameLevel)
end

local function isInCanvas(frame)
    for _, c in ipairs(CANVAS) do
        if c == frame then return true end
    end
    return false
end

local function liftOverlay(overlay)
    if not overlay or lifted[overlay] then return end
    local parent = overlay:GetParent()
    if not parent or not isInCanvas(parent) then return end
    lifted[overlay] = true
    overlayHomes[overlay] = parent
    overlayScales[overlay] = overlay:GetScale() or 1
    overlayLevels[overlay] = overlay:GetFrameLevel() or 1
    overlayAlphas[overlay] = overlay:GetAlpha() or 1
    overlay:SetParent(WorldMapFrame)
    overlay:SetFrameStrata(WM.IsWindowed() and "MEDIUM" or WorldMapFrame:GetFrameStrata())
    local poiLevel = WORLDMAP_POI_FRAMELEVEL or 100
    overlay:SetFrameLevel(math.min(math.max(overlayLevels[overlay], poiLevel + 5), poiLevel + 8))
end

-- In WoW 5.4.8, moving Zygor's overlay (whose markers force explicit FrameStrata) into a
-- ScrollFrame leaves stuck ghost markers on screen after closing the map. Lift it onto
-- WorldMapFrame while zoomed and clip individual markers against the viewport.
local function liftZygorOverlay()
    local overlay = _G.ZygorGuidesViewerPointerOverlay
    if not overlay or zygOverlayHome then return end
    local parent = overlay:GetParent()
    if parent ~= WorldMapButton then return end
    zygOverlayHome = parent
    zygOverlayScale = overlay:GetScale() or 1
    zygOverlayLevel = overlay:GetFrameLevel() or 1
    overlay:SetParent(WorldMapFrame)
    overlay:ClearAllPoints()
    overlay:SetAllPoints(WorldMapButton)
    overlay:SetFrameLevel(math.max(zygOverlayLevel, WorldMapButton:GetFrameLevel() + 1))
end

local function syncZygorOverlay(canvasScale)
    if not zygOverlayHome then return end
    local overlay = _G.ZygorGuidesViewerPointerOverlay
    if overlay then
        overlay:SetScale((zygOverlayScale or 1) * canvasScale)
    end
end

local function restoreZygorOverlay()
    if not zygOverlayHome then return end
    local overlay = _G.ZygorGuidesViewerPointerOverlay
    if overlay then
        overlay:SetParent(zygOverlayHome)
        overlay:ClearAllPoints()
        overlay:SetAllPoints(true)
        overlay:SetScale(zygOverlayScale or 1)
        overlay:SetFrameLevel(zygOverlayLevel or 1)
    end
    zygOverlayHome = nil
    zygOverlayScale = nil
    zygOverlayLevel = nil
end

local function liftMapOverlays()
    for _, name in ipairs(OVERLAY_NAMES) do
        liftOverlay(_G[name])
    end
    liftZygorOverlay()
    -- Also lift any 3D Model child of the canvas frames (e.g. ping/arrow models).
    for _, parent in ipairs(CANVAS) do
        if parent and parent.GetChildren then
            for _, child in ipairs({ parent:GetChildren() }) do
                if child and child.IsObjectType and child:IsObjectType("Model") then
                    liftOverlay(child)
                end
            end
        end
    end
end

local function syncLiftedOverlays()
    local canvasScale = WM.canvasScale or 1
    for overlay in pairs(lifted) do
        local home = overlayHomes[overlay]
        local homeScale
        if home == WorldMapDetailFrame or home == WorldMapButton or home == WorldMapBlobFrame then
            homeScale = canvasScale
        else
            homeScale = (home and home:GetScale()) or 1
        end
        overlay:SetScale((overlayScales[overlay] or 1) * homeScale)
    end
    syncZygorOverlay(canvasScale)
end

local function syncZygorMarkerStrata(marker)
    if not marker or not marker.GetFrameStrata then return end
    local targetStrata = WorldMapButton:GetFrameStrata()
    local curOrder = STRATA_ORDER[marker:GetFrameStrata()]
    local minOrder = STRATA_ORDER[targetStrata]
    if curOrder and minOrder and curOrder < minOrder then
        marker:SetFrameStrata(targetStrata)
        marker:SetFrameLevel(math.max(marker:GetFrameLevel() or 1, WorldMapButton:GetFrameLevel() + 2))
    end
end

local function syncAllZygorMarkers()
    local overlay = _G.ZygorGuidesViewerPointerOverlay
    if not overlay or not overlay.GetChildren then return end
    for _, child in ipairs({ overlay:GetChildren() }) do
        syncZygorMarkerStrata(child)
    end
end

local function clipZygorMarkers(cLeft, cRight, cBottom, cTop)
    local overlay = _G.ZygorGuidesViewerPointerOverlay
    if not overlay or not overlay.GetChildren then return end
    for _, child in ipairs({ overlay:GetChildren() }) do
        if child:IsShown() then
            local cx, cy = child:GetCenter()
            if cx and cy then
                local os = child:GetEffectiveScale()
                local x, y = cx * os, cy * os
                local inside = x >= cLeft and x <= cRight and y >= cBottom and y <= cTop
                if inside then
                    if zygClippedAlphas[child] ~= nil then
                        child:SetAlpha(zygClippedAlphas[child])
                        zygClippedAlphas[child] = nil
                    end
                    if zygClippedMouse[child] then
                        if cursorInside then child:EnableMouse(true) end
                        zygClippedMouse[child] = nil
                    end
                else
                    if zygClippedAlphas[child] == nil then
                        local alpha = child:GetAlpha()
                        zygClippedAlphas[child] = alpha > 0 and alpha or 1
                    end
                    if child:GetAlpha() ~= 0 then
                        child:SetAlpha(0)
                    end
                    if child:IsMouseEnabled() then
                        child:EnableMouse(false)
                        zygClippedMouse[child] = true
                    end
                end
            end
        end
    end
end

local function restoreZygorMarkers()
    for child, alpha in pairs(zygClippedAlphas) do
        child:SetAlpha(alpha)
        zygClippedAlphas[child] = nil
    end
    for child in pairs(zygClippedMouse) do
        child:EnableMouse(true)
        zygClippedMouse[child] = nil
    end
end

local function clipLiftedOverlays()
    if not clip or not clip:IsShown() then return end
    local cl, cb, cw, ch = clip:GetRect()
    if not cl then return end
    local cs = clip:GetEffectiveScale()
    local cLeft, cRight = cl * cs, (cl + cw) * cs
    local cBottom, cTop = cb * cs, (cb + ch) * cs
    for overlay in pairs(lifted) do
        local cx, cy = overlay:GetCenter()
        if cx and cy then
            local os = overlay:GetEffectiveScale()
            local x, y = cx * os, cy * os
            local inside = x >= cLeft and x <= cRight and y >= cBottom and y <= cTop
            overlay:SetAlpha(inside and (overlayAlphas[overlay] or 1) or 0)
        end
    end
    clipZygorMarkers(cLeft, cRight, cBottom, cTop)
end

local function restoreLiftedOverlays()
    for overlay in pairs(lifted) do
        local home = overlayHomes[overlay]
        if home then
            overlay:SetParent(home)
        end
        if overlayScales[overlay] then
            overlay:SetScale(overlayScales[overlay])
        end
        if overlayLevels[overlay] then
            overlay:SetFrameLevel(overlayLevels[overlay])
        end
        if overlayAlphas[overlay] then
            overlay:SetAlpha(overlayAlphas[overlay])
        end
        lifted[overlay] = nil
        overlayHomes[overlay] = nil
        overlayScales[overlay] = nil
        overlayLevels[overlay] = nil
        overlayAlphas[overlay] = nil
    end
    restoreZygorMarkers()
    restoreZygorOverlay()
end

local function clampView()
    local limit = 1 - 1 / WM.zoom
    viewX = math.max(0, math.min(viewX, limit))
    viewY = math.max(0, math.min(viewY, limit))
end

local function anchorDetail()
    WorldMapDetailFrame:SetPoint("TOPLEFT", content, "TOPLEFT", -viewX * WM.DETAIL_W, viewY * WM.DETAIL_H)
end

local function mute(frame)
    if frame:IsMouseEnabled() then
        frame:EnableMouse(false)
        muted[frame] = true
    end
end

local function muteAll(...)
    for i = 1, select("#", ...) do mute((select(i, ...))) end
end

-- The clip hides pins past the view but they still take the mouse, over the world's own frames.
local function setMapMouse(inside)
    cursorInside = inside
    WorldMapButton:EnableMouseWheel(inside)
    if inside then
        for frame in pairs(muted) do
            if not zygClippedMouse[frame] then
                frame:EnableMouse(true)
            end
            muted[frame] = nil
        end
    else
        mute(WorldMapButton)
        muteAll(WorldMapButton:GetChildren())
        muteAll(WorldMapPOIFrame:GetChildren())
        local zygOverlay = _G.ZygorGuidesViewerPointerOverlay
        if zygOverlay and zygOverlay.GetChildren then
            muteAll(zygOverlay:GetChildren())
        end
    end
end

function WM.CursorInView()
    return WM.zoom == 1 or cursorInside
end

-- ============================================================================
-- ZOOM
-- ============================================================================

-- Called by layoutCanvas, which has already scaled the canvas by WM.zoom.
function WM.LayoutZoom()
    if WM.zoom == 1 then return false end
    clip:SetSize(WM.canvasW, WM.canvasH)
    content:SetSize(WM.canvasW, WM.canvasH)
    clampView()
    anchorDetail()
    syncLiftedOverlays()
    clipLiftedOverlays()
    return true
end

local function adopt()
    mapKey = currentMapKey()
    -- Lift arrow/ping/model overlays out BEFORE moving canvas frames into the ScrollFrame.
    liftMapOverlays()
    clip:Show()
    for _, frame in ipairs(CANVAS) do
        homes[frame] = frame:GetParent()
        moveTo(frame, content)
    end
    -- Pinned to the view, outside the scroll child: in it, each change of its text nudged the pins.
    moveTo(WorldMapFrameAreaFrame, WorldMapFrame)
    WorldMapFrameAreaFrame:ClearAllPoints()
    WorldMapFrameAreaFrame:SetPoint("TOP", clip, "TOP", 0, -10)
    clip:RegisterEvent("WORLD_MAP_UPDATE")
    clip:RegisterEvent("PLAYER_REGEN_DISABLED")
end

local function hideMapOverlays()
    if type(ShowWorldMapArrowFrame) == "function" then
        ShowWorldMapArrowFrame(0)
    end
    for _, name in ipairs(OVERLAY_NAMES) do
        local f = _G[name]
        if f then
            if name == "WorldMapPing" then
                f.timer = 0
                if f.fadeOut and f.fadeOut.Stop then f.fadeOut:Stop() end
                if f.loop and f.loop.Stop then f.loop:Stop() end
            end
            if f.Hide then
                f:Hide()
            end
        end
    end
end

local function unzoom()
    if WM.zoom == 1 then return end
    panning = nil
    setMapMouse(true)
    WM.zoom, level, viewX, viewY = 1, 1, 0, 0
    clip:UnregisterAllEvents()
    for _, frame in ipairs(CANVAS) do
        local home = homes[frame]
        if home then
            -- Only restore if still inside our scroll child (e.g. Zygor detaches WorldMapBlobFrame in combat).
            if frame:GetParent() == content then
                moveTo(frame, home)
            end
            homes[frame] = nil
        end
    end
    restoreLiftedOverlays()
    moveTo(WorldMapFrameAreaFrame, WorldMapButton)
    WorldMapFrameAreaFrame:ClearAllPoints()
    WorldMapFrameAreaFrame:SetPoint("TOP", WorldMapButton, "TOP", 0, -10)
    clip:Hide()
    WM.Layout(true)
    if not WorldMapFrame:IsShown() then
        hideMapOverlays()
    end
end

function WM.ResetZoom()
    if WM.zoom ~= 1 then addon:SafeExecute("worldmap", "unzoom", unzoom) end
end

-- Keeps the map point under the cursor where it is.
local function zoomTo(index)
    local mapX, mapY = WM.CursorMapPoint()
    if not mapX then return end
    local old, new = LEVELS[level], LEVELS[index]
    if new == 1 then
        WM.ResetZoom()
        return
    end
    if old == 1 then adopt() end
    viewX = mapX - (mapX - viewX) * old / new
    viewY = mapY - (mapY - viewY) * old / new
    level = index
    WM.zoom = new
    WM.Layout(true)
end

local function onWheel(_, delta)
    if InCombatLockdown() or not WM.IsWindowed() or GetCurrentMapZone() == 0 then return end
    local index = math.max(1, math.min(#LEVELS, level + (delta > 0 and 1 or -1)))
    if index ~= level then zoomTo(index) end
end

-- ============================================================================
-- PAN
-- ============================================================================

-- A left click does nothing on a zone map, so Blizzard's mouse-up after a drag is harmless.
local function onMouseDown(_, button)
    if button ~= "LeftButton" or WM.zoom == 1 or InCombatLockdown() then return end
    panX, panY = GetCursorPosition()
    panViewX, panViewY = viewX, viewY
    panScale = WorldMapDetailFrame:GetEffectiveScale()
    panning, moved = true, false
end

-- Blizzard recomputes the blob hit box when this is nil.
local function resetBlobHitBox()
    WorldMapBlobFrame.xRatio = nil
end

-- Never queued, so no drag outlives the start of combat.
local function stopPan()
    if not panning then return end
    panning = nil
    if moved then addon:SafeExecute("worldmap", "panblobs", resetBlobHitBox) end
end

local function onMouseUp(_, button)
    if button == "LeftButton" then stopPan() end
end

local function updatePan()
    if not IsMouseButtonDown("LeftButton") then
        stopPan()
        return
    end
    local x, y = GetCursorPosition()
    local oldX, oldY = viewX, viewY
    viewX = panViewX - (x - panX) / panScale / WM.DETAIL_W
    viewY = panViewY + (y - panY) / panScale / WM.DETAIL_H
    clampView()
    if viewX == oldX and viewY == oldY then return end
    moved = true
    anchorDetail()
    clipLiftedOverlays()
    -- Blobs are rasterised where they were drawn and would stay behind.
    if WM.RedrawBlobs then WM.RedrawBlobs() end
end

local function onUpdate()
    if InCombatLockdown() then
        stopPan()
        return
    end
    if panning then
        updatePan()
        return
    end
    clipLiftedOverlays()
    local inside = not not clip:IsMouseOver()
    if inside ~= cursorInside then setMapMouse(inside) end
end

local function onEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        stopPan()
        WM.ResetZoom()
    elseif currentMapKey() ~= mapKey then
        WM.ResetZoom()
    end
end

function WM.BuildZoom()
    clip = CreateFrame("ScrollFrame", nil, WorldMapFrame)
    clip:SetFrameLevel(WorldMapFrame:GetFrameLevel())
    clip:SetPoint("TOPLEFT", WorldMapFrame, "TOPLEFT", WM.FRAME_X + WM.INSET_L, -(WM.FRAME_Y + WM.SPACER_H))
    clip:Hide()
    content = CreateFrame("Frame", nil, clip)
    content:SetSize(1, 1)
    clip:SetScrollChild(content)
    clip:SetScript("OnUpdate", onUpdate)
    clip:SetScript("OnEvent", onEvent)
    -- Fires when the map closes too, since the clip is only shown while zoomed.
    clip:SetScript("OnHide", WM.ResetZoom)
    WorldMapFrame:HookScript("OnHide", hideMapOverlays)
    WorldMapFrame:HookScript("OnShow", syncAllZygorMarkers)

    -- Ensure Zygor ant markers do not render behind DragonUI's map strata.
    local ZGV = _G.ZygorGuidesViewer
    if ZGV and ZGV.Pointer and type(ZGV.Pointer.MakeMarkerFrames) == "function" then
        hooksecurefunc(ZGV.Pointer, "MakeMarkerFrames", function(_, marker)
            if marker and marker.worldmapFrame then
                syncZygorMarkerStrata(marker.worldmapFrame)
            end
        end)
    end
    syncAllZygorMarkers()

    WorldMapButton:EnableMouseWheel(true)
    WorldMapButton:HookScript("OnMouseWheel", onWheel)
    WorldMapButton:HookScript("OnMouseDown", onMouseDown)
    WorldMapButton:HookScript("OnMouseUp", onMouseUp)
end
