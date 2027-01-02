-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- Makes standard Blizzard & DragonUI windows freely draggable without tainting UIPanelWindows.
-- Positions are preserved for the session across UpdateUIPanelPositions and window reopens.

local addon = select(2, ...)
if not addon then return end

local _G = _G
local ipairs = ipairs
local pairs = pairs
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsAddOnLoaded = IsAddOnLoaded
local UIParent = UIParent
local hooksecurefunc = hooksecurefunc

local savedPositions = {}   -- [frame] = { left, top }
local trackedFrames = {}    -- [frame] = true
local pendingCombat = {}    -- [frameName] = handleNames or false
local panelHooked = false

local function canMove(frame)
    if not frame then return false end
    if InCombatLockdown() and frame.IsProtected and frame:IsProtected() then
        return false
    end
    return true
end

local function restorePosition(frame)
    local pos = savedPositions[frame]
    if not pos or not frame or not frame:IsShown() or frame._duiMovableDragging then return end
    if not canMove(frame) then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
end

local function restoreAllShown()
    for frame in pairs(trackedFrames) do
        if savedPositions[frame] and frame:IsShown() then
            restorePosition(frame)
        end
    end
end

local function hookScriptSafe(obj, script, fn)
    if obj:GetScript(script) then
        obj:HookScript(script, fn)
    else
        obj:SetScript(script, fn)
    end
end

local function stopMove(frame)
    if not frame or not frame._duiMovableDragging then return end
    frame._duiMovableDragging = false
    frame:StopMovingOrSizing()
    if frame.SetUserPlaced and canMove(frame) then
        frame:SetUserPlaced(false)
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
        savedPositions[frame] = { left, top }
    end
end

local function startMove(frame)
    if not canMove(frame) then return end
    if not frame:IsMovable() then
        frame:SetMovable(true)
    end
    frame._duiMovableDragging = true
    frame:StartMoving()
end

local function attachHandle(handle, target)
    if not handle or handle._duiDragHandleFor == target then return end
    if not (handle.RegisterForDrag and handle.EnableMouse) then return end
    handle._duiDragHandleFor = target
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    hookScriptSafe(handle, "OnDragStart", function()
        startMove(target)
    end)
    hookScriptSafe(handle, "OnDragStop", function()
        stopMove(target)
    end)
end

local function makeMovable(frameName, handleNames)
    local frame = type(frameName) == "string" and _G[frameName] or frameName
    if not frame or trackedFrames[frame] then return end
    if not (frame.SetMovable and frame.RegisterForDrag and frame.EnableMouse) then return end
    if not canMove(frame) then
        if type(frameName) == "string" then
            pendingCombat[frameName] = handleNames or false
        end
        return
    end

    trackedFrames[frame] = true

    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    if frame.SetToplevel then
        frame:SetToplevel(true)
    end
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")

    hookScriptSafe(frame, "OnDragStart", function(self)
        startMove(self)
    end)
    hookScriptSafe(frame, "OnDragStop", function(self)
        stopMove(self)
    end)
    frame:HookScript("OnHide", function(self)
        stopMove(self)
    end)
    frame:HookScript("OnShow", function(self)
        restorePosition(self)
    end)

    if handleNames then
        for _, hName in ipairs(handleNames) do
            attachHandle(_G[hName], frame)
        end
    end

    if not panelHooked and _G.UpdateUIPanelPositions then
        panelHooked = true
        hooksecurefunc("UpdateUIPanelPositions", restoreAllShown)
    end
end

-- Frames already loaded at PLAYER_LOGIN.
-- Note: TradeSkillFrame (professions), DragonUI_SpellbookFrame, WorldMapFrame,
-- LootFrame, Bagster, and DragonUI_Options already manage their own dragging.
local LOGIN_FRAMES = {
    { "CharacterFrame", { "CharacterNameFrame" } },
    { "FriendsFrame" },
    { "QuestLogFrame" },
    { "QuestLogDetailFrame" },
    { "QuestFrame", { "QuestNpcNameFrame" } },
    { "GossipFrame", { "GossipNpcNameFrame" } },
    { "MerchantFrame" },
    { "MailFrame", { "InboxFrame", "SendMailFrame" } },
    { "OpenMailFrame" },
    { "TaxiFrame" },
    { "DressUpFrame" },
    { "SideDressUpFrame" },
    { "PVEFrame" },
    { "PVPFrame" },
    { "BankFrame" },
    { "TradeFrame" },
    { "GameMenuFrame" },
    { "InterfaceOptionsFrame" },
    { "VideoOptionsFrame" },
    { "AudioOptionsFrame" },
    { "HelpFrame" },
    { "TabardFrame" },
    { "GuildRegistrarFrame" },
    { "PetitionFrame" },
    { "ItemTextFrame" },
    { "ColorPickerFrame" },
    { "ChannelFrame" },
    { "RaidParentFrame" },
    { "RebuffedCollectionsFrame" },
}

-- Load-on-Demand Blizzard UIs hooked on ADDON_LOADED.
local LOD_FRAMES = {
    Blizzard_InspectUI         = { { "InspectFrame", { "InspectNameFrame" } } },
    Blizzard_TalentUI          = { { "PlayerTalentFrame" } },
    Blizzard_GuildUI           = { { "GuildFrame", {
        "GuildLevelFrame",
        "GuildXPFrame", "GuildXPBar",
        "GuildFactionFrame", "GuildFactionBar",
    } } },
    Blizzard_GuildBankUI       = { { "GuildBankFrame" } },
    Blizzard_GuildControlUI    = { { "GuildControlUI" } },
    Blizzard_LookingForGuildUI = { { "LookingForGuildFrame" } },
    Blizzard_PVPUI             = { { "PVPUIFrame" }, { "PVEFrame" } },
    Blizzard_EncounterJournal  = { { "EncounterJournal" } },
    Blizzard_AchievementUI     = { { "AchievementFrame", { "AchievementFrameHeader" } } },
    Blizzard_PetJournal        = { { "PetJournalParent" } },
    Blizzard_Collections       = { { "CollectionsJournal" } },
    Blizzard_TrainerUI         = { { "ClassTrainerFrame" } },
    Blizzard_MacroUI           = { { "MacroFrame" } },
    Blizzard_Calendar          = { { "CalendarFrame" } },
    Blizzard_ReforgingUI       = { { "ReforgingFrame" } },
    Blizzard_ItemAlterationUI  = { { "TransmogrifyFrame" } },
    Blizzard_ItemUpgradeUI     = { { "ItemUpgradeFrame" } },
    Blizzard_VoidStorageUI     = { { "VoidStorageFrame" } },
    Blizzard_BlackMarketUI     = { { "BlackMarketFrame" } },
    Blizzard_ArchaeologyUI     = { { "ArchaeologyFrame" } },
    Blizzard_BindingUI         = { { "KeyBindingFrame" } },
    Blizzard_TimeManager       = { { "TimeManagerFrame" } },
    Blizzard_ItemSocketingUI   = { { "ItemSocketingFrame" } },
    Blizzard_BarberShopUI      = { { "BarberShopFrame" } },
}

local function applyList(list)
    if not list then return end
    for _, entry in ipairs(list) do
        makeMovable(entry[1], entry[2])
    end
end

-- Expose helpers so other DragonUI modules can register custom windows or drag handles.
addon.MakeFrameMovable = makeMovable
addon.AttachFrameDragHandle = attachHandle

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_REGEN_ENABLED")
boot:SetScript("OnEvent", function(_, event, addonName)
    if event == "PLAYER_LOGIN" then
        applyList(LOGIN_FRAMES)
        for lodAddon, list in pairs(LOD_FRAMES) do
            if IsAddOnLoaded(lodAddon) then
                applyList(list)
            end
        end
    elseif event == "ADDON_LOADED" then
        local list = LOD_FRAMES[addonName]
        if list then
            applyList(list)
        end
        if _G.RebuffedCollectionsFrame then
            makeMovable("RebuffedCollectionsFrame")
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        for fName, handles in pairs(pendingCombat) do
            pendingCombat[fName] = nil
            makeMovable(fName, handles or nil)
        end
    end
end)
