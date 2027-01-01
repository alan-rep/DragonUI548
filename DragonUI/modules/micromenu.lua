-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- Portions adapted from DragonflightUI (MIT, (c) 2022 Karl-HeinzSchneider); see THIRD_PARTY_NOTICES.

local addon = select(2, ...)
local config = addon.config
local L = addon.L

-- ============================================================================
-- SERVER DETECTION & MODULE STATE
-- ============================================================================

-- Detect if we are on an Ascension server by checking for one of its custom buttons.
-- This is the most reliable method.
local isAscensionServer = (_G.PathToAscensionMicroButton ~= nil)

local MicromenuModule = {
    initialized = false,
    applied = false,
    originalStates = {}, -- Store original states for restoration
    registeredEvents = {}, -- Track registered events
    hooks = {}, -- Track hooked functions
    stateDrivers = {}, -- Track state drivers
    frames = {}, -- Track created frames
    eventFrames = {} -- Track event handler frames
}

-- Register with ModuleRegistry (if available)
if addon.RegisterModule then
    addon:RegisterModule("micromenu", MicromenuModule,
        addon.L["Micro Menu"],
        addon.L["Micro menu and bags system styling and positioning"])
end

-- ============================================================================
-- CONFIGURATION FUNCTIONS
-- ============================================================================

local function IsModuleEnabled()
    return addon:IsModuleEnabled("micromenu")
end

local function GetLFGTooltipPosition()
    local pos = addon.db and addon.db.profile and addon.db.profile.widgets and addon.db.profile.widgets.lfgframe
        and addon.db.profile.widgets.lfgframe.tooltip_position
    if pos == "TOP" or pos == "BOTTOM" or pos == "LEFT" or pos == "RIGHT" then
        return pos
    end
    return "TOP"
end

local function GetLFDStatusAnchorSpec(position)
    if position == "BOTTOM" then
        return "TOP", "BOTTOM", 0, -30
    elseif position == "LEFT" then
        return "RIGHT", "LEFT", -24, 0
    elseif position == "RIGHT" then
        return "LEFT", "RIGHT", 24, 0
    end

    -- Default/current behavior.
    return "BOTTOM", "TOP", 0, 30
end

-- ============================================================================
-- SECTION 1: LOCALS AND CONSTANTS
-- ============================================================================

local pairs, gsub, hooksecurefunc = pairs, string.gsub, hooksecurefunc
local _G, UIParent = _G, UIParent

-- Performance constants
local PERFORMANCEBAR_LOW_LATENCY = 200;
local PERFORMANCEBAR_MEDIUM_LATENCY = 300;

local MainMenuBarBackpackButton, HelpMicroButton, KeyRingButton =
    _G.MainMenuBarBackpackButton, _G.HelpMicroButton, _G.KeyRingButton

local function SyncKeyRingToKeys()
    if not KeyRingButton then return end
    local wanted = (HasKey and HasKey()) and true or false
    local shown = KeyRingButton:IsShown() and true or false
    if wanted ~= shown then
        if wanted then
            KeyRingButton:Show()
        else
            KeyRingButton:Hide()
        end
    end
end

local function MicroButtonFor(stem)
    return _G[stem .. "MicroButton"]
end

local EIGHTH_STEM, NINTH_STEM = "Collections", "PVP"
if isAscensionServer then
    EIGHTH_STEM, NINTH_STEM = "PathToAscension", "Challenges"
end

-- On 5.4.8, HelpMicroButton exists as a hidden frame while StoreMicroButton is present and MainMenuMicroButton is the '?' menu.
local hasSeparateHelpButton = (HelpMicroButton ~= nil) and (_G.StoreMicroButton == nil)

-- Build a dense array (no nil holes) so #MICRO_BUTTONS reaches every existing button across 3.3.5a and 5.4.8.
local MICRO_BUTTONS = {}
local function AddMicroButton(button)
    if button then
        MICRO_BUTTONS[#MICRO_BUTTONS + 1] = button
    end
end

AddMicroButton(MicroButtonFor("Character"))
AddMicroButton(MicroButtonFor("Profession"))
AddMicroButton(MicroButtonFor("Spellbook"))
AddMicroButton(MicroButtonFor("Talent"))
AddMicroButton(MicroButtonFor("Achievement"))
AddMicroButton(MicroButtonFor("QuestLog"))
AddMicroButton(MicroButtonFor("Socials") or MicroButtonFor("Guild"))
AddMicroButton(MicroButtonFor("LFD"))
AddMicroButton(MicroButtonFor("Companions") or MicroButtonFor(EIGHTH_STEM))
AddMicroButton(MicroButtonFor("EJ"))
AddMicroButton(MicroButtonFor(NINTH_STEM))
AddMicroButton(MicroButtonFor("Store"))
AddMicroButton(MicroButtonFor("MainMenu"))
if hasSeparateHelpButton then
    AddMicroButton(MicroButtonFor("Help"))
end

-- The strip's default anchor allows for an eleventh button, which Pets & Mounts now supplies.
local function HasCollectionsButton()
    return _G.CompanionsMicroButton ~= nil or _G.CollectionsMicroButton ~= nil
end

-- MoP 5.4.8 micro-button alert popups (e.g. unspent talent points) default to y=-8 relative to
-- Blizzard's 28x58 buttons (which have ~21px of transparent top padding). DragonUI resizes
-- micro buttons to 32x40 / 14x19 without top padding, so the alert arrow overlaps the icon
-- unless re-anchored cleanly above the button.
local MICRO_BUTTON_ALERTS = {
    { alert = "TalentMicroButtonAlert", button = "TalentMicroButton" },
    { alert = "CompanionsMicroButtonAlert", button = "CompanionsMicroButton" },
    { alert = "CollectionsMicroButtonAlert", button = "CollectionsMicroButton" },
    { alert = "EJMicroButtonAlert", button = "EJMicroButton" },
    { alert = "LFDMicroButtonAlert", button = "LFDMicroButton" },
    { alert = "StoreMicroButtonAlert", button = "StoreMicroButton" },
}
local MICRO_ALERT_OFFSET_Y = 14

local function PositionMicroButtonAlert(alert, button)
    if not alert or not button then return end
    if InCombatLockdown() and alert:IsProtected() then return end
    alert:SetClampedToScreen(true)
    alert:ClearAllPoints()
    alert:SetPoint("BOTTOM", button, "TOP", 0, MICRO_ALERT_OFFSET_Y)
end

local function RepositionMicroButtonAlerts()
    if not IsModuleEnabled() then return end
    for i = 1, #MICRO_BUTTON_ALERTS do
        local entry = MICRO_BUTTON_ALERTS[i]
        local alert = _G[entry.alert]
        local button = _G[entry.button]
        if alert and button then
            if not alert.dragonUIAlertHooked then
                alert:HookScript("OnShow", function(self)
                    if MicromenuModule.applied and IsModuleEnabled() then
                        PositionMicroButtonAlert(self, _G[entry.button])
                    end
                end)
                alert.dragonUIAlertHooked = true
            end
            PositionMicroButtonAlert(alert, button)
        end
    end
end

local bagslots = {_G.CharacterBag0Slot, _G.CharacterBag1Slot, _G.CharacterBag2Slot, _G.CharacterBag3Slot};
local bagslotLookup = {}
for i = 1, #bagslots do
    if bagslots[i] then
        bagslotLookup[bagslots[i]] = true
    end
end

-- State tracking
local originalBlizzardHandlers = {}
local MainMenuMicroButtonMixin = {};

-- ============================================================================
-- SECTION 2: ATLAS COORDINATES
-- ============================================================================

local MicromenuAtlas = {
    ["UI-HUD-MicroMenu-Achievements-Disabled"] = {0.000976562, 0.0634766, 0.00195312, 0.162109},
    ["UI-HUD-MicroMenu-Achievements-Down"] = {0.000976562, 0.0634766, 0.166016, 0.326172},
    ["UI-HUD-MicroMenu-Achievements-Mouseover"] = {0.000976562, 0.0634766, 0.330078, 0.490234},
    ["UI-HUD-MicroMenu-Achievements-Up"] = {0.000976562, 0.0634766, 0.494141, 0.654297},

    ["UI-HUD-MicroMenu-GameMenu-Disabled"] = {0.129883, 0.192383, 0.330078, 0.490234},
    ["UI-HUD-MicroMenu-GameMenu-Down"] = {0.129883, 0.192383, 0.494141, 0.654297},
    ["UI-HUD-MicroMenu-GameMenu-Mouseover"] = {0.129883, 0.192383, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-GameMenu-Up"] = {0.129883, 0.192383, 0.822266, 0.982422},

    ["UI-HUD-MicroMenu-Groupfinder-Disabled"] = {0.194336, 0.256836, 0.00195312, 0.162109},
    ["UI-HUD-MicroMenu-Groupfinder-Down"] = {0.194336, 0.256836, 0.166016, 0.326172},
    ["UI-HUD-MicroMenu-Groupfinder-Mouseover"] = {0.194336, 0.256836, 0.330078, 0.490234},
    ["UI-HUD-MicroMenu-Groupfinder-Up"] = {0.194336, 0.256836, 0.494141, 0.654297},

    ["UI-HUD-MicroMenu-GuildCommunities-Disabled"] = {0.194336, 0.256836, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-GuildCommunities-Down"] = {0.194336, 0.256836, 0.822266, 0.982422},
    ["UI-HUD-MicroMenu-GuildCommunities-Mouseover"] = {0.258789, 0.321289, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-GuildCommunities-Up"] = {0.258789, 0.321289, 0.822266, 0.982422},

    ["UI-HUD-MicroMenu-Questlog-Disabled"] = {0.323242, 0.385742, 0.494141, 0.654297},
    ["UI-HUD-MicroMenu-Questlog-Down"] = {0.323242, 0.385742, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-Questlog-Mouseover"] = {0.323242, 0.385742, 0.822266, 0.982422},
    ["UI-HUD-MicroMenu-Questlog-Up"] = {0.387695, 0.450195, 0.00195312, 0.162109},

    ["UI-HUD-MicroMenu-SpecTalents-Disabled"] = {0.387695, 0.450195, 0.822266, 0.982422},
    ["UI-HUD-MicroMenu-SpecTalents-Down"] = {0.452148, 0.514648, 0.00195312, 0.162109},
    ["UI-HUD-MicroMenu-SpecTalents-Mouseover"] = {0.452148, 0.514648, 0.166016, 0.326172},
    ["UI-HUD-MicroMenu-SpecTalents-Up"] = {0.452148, 0.514648, 0.330078, 0.490234},

    ["UI-HUD-MicroMenu-SpellbookAbilities-Disabled"] = {0.452148, 0.514648, 0.494141, 0.654297},
    ["UI-HUD-MicroMenu-SpellbookAbilities-Down"] = {0.452148, 0.514648, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-SpellbookAbilities-Mouseover"] = {0.452148, 0.514648, 0.822266, 0.982422},
    ["UI-HUD-MicroMenu-SpellbookAbilities-Up"] = {0.516602, 0.579102, 0.00195312, 0.162109},

    ["UI-HUD-MicroMenu-Shop-Disabled"] = {0.387695, 0.450195, 0.166016, 0.326172},
    ["UI-HUD-MicroMenu-Shop-Down"] = {0.387695, 0.450195, 0.494141, 0.654297},
    ["UI-HUD-MicroMenu-Shop-Mouseover"] = {0.387695, 0.450195, 0.330078, 0.490234},
    ["UI-HUD-MicroMenu-Shop-Up"] = {0.387695, 0.450195, 0.658203, 0.818359},

    ["UI-HUD-MicroMenu-AdventureGuide-Disabled"] = {0.000976562, 0.0634766, 0.658203, 0.818359},
    ["UI-HUD-MicroMenu-AdventureGuide-Down"] = {0.000976562, 0.0634766, 0.822266, 0.982422},
    ["UI-HUD-MicroMenu-AdventureGuide-Mouseover"] = {0.0654297, 0.12793, 0.00195312, 0.162109},
    ["UI-HUD-MicroMenu-AdventureGuide-Up"] = {0.0654297, 0.12793, 0.166016, 0.326172}
}

-- Add server-specific atlas data
if isAscensionServer then
    MicromenuAtlas["UI-HUD-MicroMenu-Challenges-Disabled"] = {0.000976562, 0.0634766, 0.658203, 0.818359}
    MicromenuAtlas["UI-HUD-MicroMenu-Challenges-Down"] = {0.000976562, 0.0634766, 0.822266, 0.982422}
    MicromenuAtlas["UI-HUD-MicroMenu-Challenges-Mouseover"] = {0.0654297, 0.12793, 0.00195312, 0.162109}
    MicromenuAtlas["UI-HUD-MicroMenu-Challenges-Up"] = {0.0654297, 0.12793, 0.166016, 0.326172}
    MicromenuAtlas["UI-HUD-MicroMenu-PathToAscension-Disabled"] = {0.0654297, 0.12793, 0.658203, 0.818359}
    MicromenuAtlas["UI-HUD-MicroMenu-PathToAscension-Down"] = {0.0654297, 0.12793, 0.822266, 0.982422}
    MicromenuAtlas["UI-HUD-MicroMenu-PathToAscension-Mouseover"] = {0.129883, 0.192383, 0.00195312, 0.162109}
    MicromenuAtlas["UI-HUD-MicroMenu-PathToAscension-Up"] = {0.129883, 0.192383, 0.166016, 0.326172}
else
    MicromenuAtlas["UI-HUD-MicroMenu-Collections-Disabled"] = {0.0654297, 0.12793, 0.658203, 0.818359}
    MicromenuAtlas["UI-HUD-MicroMenu-Collections-Down"] = {0.0654297, 0.12793, 0.822266, 0.982422}
    MicromenuAtlas["UI-HUD-MicroMenu-Collections-Mouseover"] = {0.129883, 0.192383, 0.00195312, 0.162109}
    MicromenuAtlas["UI-HUD-MicroMenu-Collections-Up"] = {0.129883, 0.192383, 0.166016, 0.326172}
end

-- The fifth field names the file: DragonUI's colour sheet predates the professions icon.
local PROFESSIONS_MICRO = 'Interface\\AddOns\\DragonUI\\Textures\\Professions\\MicroButton'
MicromenuAtlas["UI-HUD-MicroMenu-Professions-Up"] = {0, 0.25, 0, 0.3203125, PROFESSIONS_MICRO}
MicromenuAtlas["UI-HUD-MicroMenu-Professions-Down"] = {0.25, 0.5, 0, 0.3203125, PROFESSIONS_MICRO}
MicromenuAtlas["UI-HUD-MicroMenu-Professions-Mouseover"] = {0.5, 0.75, 0, 0.3203125, PROFESSIONS_MICRO}
MicromenuAtlas["UI-HUD-MicroMenu-Professions-Disabled"] = {0.75, 1, 0, 0.3203125, PROFESSIONS_MICRO}


-- ============================================================================
-- SECTION 3: UTILITY FUNCTIONS
-- ============================================================================

-- Database persistence helpers
local function GetBagCollapseState()
    if addon.db and addon.db.profile and addon.db.profile.micromenu then
        return addon.db.profile.micromenu.bags_collapsed
    end
    return false
end

local function SetBagCollapseState(collapsed)
    if addon.db and addon.db.profile and addon.db.profile.micromenu then
        addon.db.profile.micromenu.bags_collapsed = collapsed
    end
end

local function ShouldForceCollapsedSecondaryInvisible()
    local actionbars = addon.db and addon.db.profile and addon.db.profile.actionbars
    if not actionbars then
        return false
    end

    local visibilityEnabled = actionbars.bag_show_on_hover or actionbars.bag_show_in_combat
    if not visibilityEnabled then
        return false
    end

    local hiddenAlpha = actionbars.bag_visibility_hidden_alpha
    if hiddenAlpha == nil then
        hiddenAlpha = actionbars.visibility_hidden_alpha
    end

    return (tonumber(hiddenAlpha) or 0) > 0
end

local function GetEquippedBagSlotInfo(inventorySlot)
    if not inventorySlot then return false, nil end
    local bagLink = GetInventoryItemLink("player", inventorySlot)
    local itemID = GetInventoryItemID and GetInventoryItemID("player", inventorySlot) or nil
    local itemTexture = GetInventoryItemTexture("player", inventorySlot)
        or (itemID and GetItemIcon and GetItemIcon(itemID))
        or nil
    local hasBag = (bagLink ~= nil) or (itemID ~= nil) or (itemTexture ~= nil)
    return hasBag, itemTexture
end

-- Bag icon refresh helper.
-- In 3.3.5a/5.4.8, item links/textures can be temporarily unavailable right after
-- reload or auto-equipping a looted bag; check itemID/texture as well as link.
local function RefreshBagSlotIcons()
    local collapsed = GetBagCollapseState()
    local forceHideCollapsed = collapsed and ShouldForceCollapsedSecondaryInvisible()
    for _, bagButton in pairs(bagslots) do
        if bagButton then
            local icon = _G[bagButton:GetName() .. 'IconTexture']
            if icon then
                local hasBag, itemTexture = GetEquippedBagSlotInfo(bagButton:GetID())

                if hasBag then
                    if itemTexture then
                        icon:SetTexture(itemTexture)
                    end

                    icon:Show()
                    icon:SetAlpha(forceHideCollapsed and 0 or 1)
                    pcall(function()
                        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                    end)
                else
                    icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag")
                    icon:Show()
                    icon:SetAlpha(0)
                end
            end
        end
    end
end

local function ScheduleBagSlotIconRefreshes()
    RefreshBagSlotIcons()

    if addon.core and addon.core.ScheduleTimer then
        addon.core:ScheduleTimer(function()
            if IsModuleEnabled() then
                RefreshBagSlotIcons()
            end
        end, 0.2)

        addon.core:ScheduleTimer(function()
            if IsModuleEnabled() then
                RefreshBagSlotIcons()
            end
        end, 1.0)
    end
end

-- Adjusts icon texture and alpha for all bag slots to reflect empty/filled state.
-- On MoP 5.4.8, BAG_UPDATE/ITEM_PUSH can fire before Blizzard's PaperDollItemSlotButton_Update
-- replaces the empty placeholder texture, so sync the icon texture directly here.
local PAPERDOLL_BAG_PLACEHOLDER = "interface\\paperdoll\\ui-paperdoll-slot-bag"
local function UpdateBagSlotAlpha()
    local collapsed = GetBagCollapseState()
    local forceHideCollapsed = collapsed and ShouldForceCollapsedSecondaryInvisible()
    for i = 1, #bagslots do
        local bagButton = bagslots[i]
        if bagButton then
            local normalTexture = bagButton:GetNormalTexture()
            if normalTexture then
                normalTexture:SetAlpha(0)
                normalTexture:Hide()
            end

            local icon = _G[bagButton:GetName() .. 'IconTexture']
            if icon then
                local hasBag, itemTexture = GetEquippedBagSlotInfo(bagButton:GetID())
                if hasBag then
                    if itemTexture then
                        icon:SetTexture(itemTexture)
                        pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
                        icon:Show()
                        icon:SetAlpha(forceHideCollapsed and 0 or 1)
                    else
                        local tex = icon:GetTexture()
                        local texPath = tex and tostring(tex):lower() or nil
                        if texPath and not texPath:find(PAPERDOLL_BAG_PLACEHOLDER, 1, true) then
                            icon:Show()
                            icon:SetAlpha(forceHideCollapsed and 0 or 1)
                        else
                            icon:SetAlpha(0)
                        end
                    end
                else
                    icon:SetAlpha(0)
                end
            end
        end
    end
end

local collapsedSecondaryFadeDriver

local function StopCollapsedSecondaryFade()
    if collapsedSecondaryFadeDriver then
        collapsedSecondaryFadeDriver:SetScript("OnUpdate", nil)
    end
end

local function ApplyCollapsedSecondaryAlpha(alpha)
    alpha = tonumber(alpha) or 0
    if alpha < 0 then
        alpha = 0
    elseif alpha > 1 then
        alpha = 1
    end

    for i = 1, #bagslots do
        local bags = bagslots[i]
        if bags then
            bags:SetAlpha(alpha)

            if bags.customBorder then
                bags.customBorder:SetAlpha(alpha)
            end
            if bags.background then
                bags.background:SetAlpha(alpha)
            end

            local icon = _G[bags:GetName() .. 'IconTexture']
            if icon then
                local hasBag = GetEquippedBagSlotInfo(bags:GetID())
                icon:SetAlpha(hasBag and alpha or 0)
            end
        end
    end
end

function addon.RefreshCollapsedSecondaryBagsVisibility(shouldShow)
    if not IsModuleEnabled() then
        return
    end

    local actionbars = addon.db and addon.db.profile and addon.db.profile.actionbars
    if not actionbars or not GetBagCollapseState() then
        StopCollapsedSecondaryFade()
        return
    end

    local visibilityEnabled = actionbars.bag_show_on_hover or actionbars.bag_show_in_combat
    local hiddenAlpha = actionbars.bag_visibility_hidden_alpha
    if hiddenAlpha == nil then
        hiddenAlpha = actionbars.visibility_hidden_alpha
    end
    hiddenAlpha = tonumber(hiddenAlpha) or 0

    if (not visibilityEnabled) or hiddenAlpha > 0 then
        StopCollapsedSecondaryFade()
        return
    end

    if not shouldShow then
        StopCollapsedSecondaryFade()
        ApplyCollapsedSecondaryAlpha(0)
        return
    end

    local startAlpha = 0
    if bagslots[1] and bagslots[1].GetAlpha then
        startAlpha = bagslots[1]:GetAlpha() or 0
    end
    if startAlpha >= 0.99 then
        StopCollapsedSecondaryFade()
        ApplyCollapsedSecondaryAlpha(1)
        return
    end

    if not collapsedSecondaryFadeDriver then
        collapsedSecondaryFadeDriver = CreateFrame("Frame")
    end

    local elapsed = 0
    local duration = 2
    collapsedSecondaryFadeDriver:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        local progress = elapsed / duration

        if progress >= 1 then
            ApplyCollapsedSecondaryAlpha(1)
            StopCollapsedSecondaryFade()
            return
        end

        local alpha = startAlpha + ((1 - startAlpha) * progress)
        ApplyCollapsedSecondaryAlpha(alpha)
    end)
end

-- Atlas helpers
local function GetAtlasKey(buttonName)
    local buttonMap
    if isAscensionServer then
        buttonMap = {
            character = nil, -- Uses portrait
            profession = "UI-HUD-MicroMenu-Professions",
            spellbook = "UI-HUD-MicroMenu-SpellbookAbilities",
            talent = "UI-HUD-MicroMenu-SpecTalents",
            achievement = "UI-HUD-MicroMenu-Achievements",
            questlog = "UI-HUD-MicroMenu-Questlog",
            socials = "UI-HUD-MicroMenu-GuildCommunities",
            lfd = "UI-HUD-MicroMenu-Groupfinder",
            pathtoascension = "UI-HUD-MicroMenu-PathToAscension",
            challenges = "UI-HUD-MicroMenu-Challenges",
            mainmenu = "UI-HUD-MicroMenu-Shop",
            help = "UI-HUD-MicroMenu-GameMenu"
        }
    else
        buttonMap = {
            character = nil,
            profession = "UI-HUD-MicroMenu-Professions",
            spellbook = "UI-HUD-MicroMenu-SpellbookAbilities",
            talent = "UI-HUD-MicroMenu-SpecTalents",
            achievement = "UI-HUD-MicroMenu-Achievements",
            questlog = "UI-HUD-MicroMenu-Questlog",
            socials = "UI-HUD-MicroMenu-GuildCommunities",
            lfd = "UI-HUD-MicroMenu-Groupfinder",
            collections = "UI-HUD-MicroMenu-Collections",
            companions = "UI-HUD-MicroMenu-Collections",
            ej = "UI-HUD-MicroMenu-AdventureGuide",
            pvp = nil,
            store = "UI-HUD-MicroMenu-Shop",
            mainmenu = hasSeparateHelpButton and "UI-HUD-MicroMenu-Shop" or "UI-HUD-MicroMenu-GameMenu",
            help = "UI-HUD-MicroMenu-GameMenu"
        }
    end
    return buttonMap[buttonName]
end

local function GetColoredTextureCoords(buttonName, textureType)
    local atlasKey = GetAtlasKey(buttonName)
    if not atlasKey then
        return nil
    end

    local coordsKey = atlasKey .. "-" .. textureType
    local coords = MicromenuAtlas[coordsKey]
    if coords and type(coords) == "table" and #coords >= 4 then
        return coords
    end
    return nil
end

-- Handler management
local function CaptureOriginalHandlers(button)
    local buttonName = button:GetName()
    if not originalBlizzardHandlers[buttonName] then
        originalBlizzardHandlers[buttonName] = {
            OnEnter = button:GetScript('OnEnter'),
            OnLeave = button:GetScript('OnLeave')
        }
    end
end

local function RestoreOriginalHandlers(button)
    local buttonName = button:GetName()
    local handlers = originalBlizzardHandlers[buttonName]
    if handlers then
        if handlers.OnEnter then
            button:SetScript('OnEnter', handlers.OnEnter)
        end
        if handlers.OnLeave then
            button:SetScript('OnLeave', handlers.OnLeave)
        end
    end
end

-- Character/PVP: GetButtonState/GetChecked are unreliable; use panel visibility.
local function IsSpecialMicroButtonActive(button, buttonName)
    if not button then return false end

    if buttonName == "Character" then
        return (_G.CharacterFrame and _G.CharacterFrame:IsVisible() and true or false)
            or (_G.PaperDollFrame and _G.PaperDollFrame:IsVisible() and true or false)
    elseif buttonName == "PVP" then
        -- GetChecked is the PvP flag, not panel-open; GetButtonState is also unreliable.
        return (_G.PVPFrame and _G.PVPFrame:IsVisible() and true or false)
            or (_G.PVPParentFrame and _G.PVPParentFrame:IsVisible() and true or false)
            or (_G.BattlefieldFrame and _G.BattlefieldFrame:IsVisible() and true or false)
            or (_G.HonorFrame and _G.HonorFrame:IsVisible() and true or false)
    end

    return button.GetButtonState and button:GetButtonState() == "PUSHED"
end

local function ApplyMicroButtonPushed(button, pushed)
    if not MicromenuModule.applied or not IsModuleEnabled() then
        return
    end
    if not button or not button.dragonUIState or button.dragonUILastState == pushed then
        return
    end

    button.dragonUILastState = pushed
    button.dragonUIState.pushed = pushed
    if button.HandleDragonUIState then
        button.HandleDragonUIState()
    end
end

local function SyncSpecialMicroButtonState(button, buttonName)
    if button and button.dragonUIState then
        ApplyMicroButtonPushed(button, IsSpecialMicroButtonActive(button, buttonName) and true or false)
    end
end

local function UpdateCharacterPortraitVisibility()
    if not MicromenuModule.applied or not IsModuleEnabled() then
        return
    end

    if MicroButtonPortrait then
        if addon and addon.db and addon.db.profile and addon.db.profile.micromenu and
            addon.db.profile.micromenu.grayscale_icons then
            MicroButtonPortrait:Hide()
            MicroButtonPortrait:SetAlpha(0)
        else
            MicroButtonPortrait:Show()
            -- Keep portrait valid with rounded-top 18x24 framing.
            SetPortraitTexture(MicroButtonPortrait, "player")
            MicroButtonPortrait:SetTexCoord(0.16, 0.84, 0.02, 0.90)
            -- Don't set alpha here — the SetPushed/SetNormal hooks and
            -- HandleDragonUIState manage it to avoid race conditions.
        end
    end

    -- Kill Blizzard's native button textures every time UpdateMicroButtons
    -- runs. Blizzard restores them internally; we must re-clear each pass.
    -- Only in colored mode — grayscale uses native textures with atlas.
    local charBtn = _G.CharacterMicroButton
    local useGrayscaleForClear = addon and addon.db and addon.db.profile and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
    if charBtn and not useGrayscaleForClear then
        local nt = charBtn:GetNormalTexture()
        if nt then nt:SetTexture(nil) end
        local pt = charBtn:GetPushedTexture()
        if pt then pt:SetTexture(nil) end
        local ht = charBtn:GetHighlightTexture()
        if ht then ht:SetTexture(nil) end
    end

    -- Refresh character highlight so it stays in sync.
    -- Character button background can be hidden by late startup passes.
    local useGrayscale = addon and addon.db and addon.db.profile and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
    if charBtn and not useGrayscale and charBtn.DragonUICharHighlight then
        SetPortraitTexture(charBtn.DragonUICharHighlight, "player")
        -- Read current portrait TexCoord instead of hardcoding normal coords.
        -- Blizzard shifts the crop for pushed/normal state; we must match it.
        charBtn.DragonUICharHighlight:SetTexCoord(MicroButtonPortrait:GetTexCoord())
        charBtn.DragonUICharHighlight:SetBlendMode('ADD')
        charBtn.DragonUICharHighlight:SetAlpha(0.5)
        charBtn.DragonUICharHighlight:SetAllPoints(MicroButtonPortrait)
    end
    if charBtn and charBtn.DragonUIBackground then
        local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'

        -- Rehydrate texture data in case a late UI pass stripped it.
        charBtn.DragonUIBackground:SetTexture(microTexture)
        charBtn.DragonUIBackground:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        if charBtn.DragonUIBackgroundPushed then
            charBtn.DragonUIBackgroundPushed:SetTexture(microTexture)
            charBtn.DragonUIBackgroundPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
        end

        if useGrayscale then
            charBtn.DragonUIBackground:Hide()
            if charBtn.DragonUIBackgroundPushed then
                charBtn.DragonUIBackgroundPushed:Hide()
            end
        elseif charBtn.HandleDragonUIState then
            charBtn.HandleDragonUIState()
        else
            if charBtn.dragonUIState and charBtn.dragonUIState.pushed and charBtn.DragonUIBackgroundPushed then
                charBtn.DragonUIBackground:Hide()
                charBtn.DragonUIBackgroundPushed:Show()
            else
                charBtn.DragonUIBackground:Show()
                if charBtn.DragonUIBackgroundPushed then
                    charBtn.DragonUIBackgroundPushed:Hide()
                end
            end
        end
    elseif charBtn and not (addon and addon.db and addon.db.profile and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons) then
        -- Late safety net: if background was removed, recreate it for colored mode.
        local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
        local dx, dy = -1, 1
        local offX, offY = charBtn:GetPushedTextOffset()
        local sizeX, sizeY = charBtn:GetSize()

        local bg = charBtn:CreateTexture(nil, 'BACKGROUND')
        bg:SetTexture(microTexture)
        bg:SetSize(sizeX, sizeY + 1)
        bg:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        bg:SetPoint('CENTER', dx, dy)
        charBtn.DragonUIBackground = bg

        local bgPushed = charBtn:CreateTexture(nil, 'BACKGROUND')
        bgPushed:SetTexture(microTexture)
        bgPushed:SetSize(sizeX, sizeY + 1)
        bgPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
        bgPushed:SetPoint('CENTER', dx + offX, dy + offY)
        bgPushed:Hide()
        charBtn.DragonUIBackgroundPushed = bgPushed

        charBtn.DragonUIBackground:Show()
    end
end

-- MoP 5.4.8 replaced WotLK's SocialsMicroButton with GuildMicroButton, which overlays a
-- dynamic GuildMicroButtonTabard child frame and resets button textures inside
-- GuildMicroButton_UpdateTabard / UpdateMicroButtons.
local function ApplyGuildMicroTexture(button, getter, setter, path, coords)
    if not (coords and #coords >= 4) then return end
    local tex = button[getter](button)
    if not tex then
        button[setter](button, path)
        tex = button[getter](button)
        if not tex then return end
    end
    tex:SetTexture(coords[5] or path)
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    tex:SetAlpha(1)
    tex:SetVertexColor(1, 1, 1, 1)
    if tex.SetDesaturated then
        tex:SetDesaturated(false)
    end
    tex:ClearAllPoints()
    tex:SetAllPoints(button)
end

local function UpdateGuildMicroButtonVisuals()
    if not MicromenuModule.applied or not IsModuleEnabled() then
        return
    end

    local guildBtn = _G.GuildMicroButton
    if not guildBtn then
        return
    end

    -- Always hide Blizzard's MoP guild tabard overlay and use DragonUI's native Guild/Communities icon.
    local tabard = _G.GuildMicroButtonTabard
    if tabard then
        tabard:Hide()
        tabard:SetAlpha(0)
    end

    local useGrayscale = addon and addon.db and addon.db.profile and addon.db.profile.micromenu
        and addon.db.profile.micromenu.grayscale_icons

    if useGrayscale then
        local nt = guildBtn:GetNormalTexture()
        local pt = guildBtn:GetPushedTexture()
        local dt = guildBtn:GetDisabledTexture()
        local ht = guildBtn:GetHighlightTexture()
        if nt then nt:SetAtlasTexture('ui-hud-micromenu-socials-up-2x') end
        if pt then pt:SetAtlasTexture('ui-hud-micromenu-socials-down-2x') end
        if dt then dt:SetAtlasTexture('ui-hud-micromenu-socials-disabled-2x') end
        if ht then
            ht:SetAtlasTexture('ui-hud-micromenu-socials-mouseover-2x')
            ht:SetBlendMode('ADD')
            ht:SetAlpha(1)
            ht:ClearAllPoints()
            ht:SetAllPoints(guildBtn)
        end
        if guildBtn.DragonUIBackground then guildBtn.DragonUIBackground:Hide() end
        if guildBtn.DragonUIBackgroundPushed then guildBtn.DragonUIBackgroundPushed:Hide() end
        return
    end

    local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
    local offX, offY = guildBtn:GetPushedTextOffset()
    local enabled = (guildBtn.IsEnabled and guildBtn:IsEnabled()) and true or false
    local pushed = enabled and (
        (guildBtn.dragonUIState and guildBtn.dragonUIState.pushed)
        or (_G.GuildFrame and _G.GuildFrame:IsVisible() and true or false)
        or (guildBtn.GetButtonState and guildBtn:GetButtonState() == "PUSHED")
    ) or false

    if guildBtn.DragonUIBackground and guildBtn.DragonUIBackgroundPushed then
        if pushed then
            guildBtn.DragonUIBackground:Hide()
            guildBtn.DragonUIBackgroundPushed:Show()
        else
            guildBtn.DragonUIBackground:Show()
            guildBtn.DragonUIBackgroundPushed:Hide()
        end
    end

    ApplyGuildMicroTexture(guildBtn, 'GetNormalTexture', 'SetNormalTexture', microTexture, GetColoredTextureCoords('socials', 'Up'))
    ApplyGuildMicroTexture(guildBtn, 'GetPushedTexture', 'SetPushedTexture', microTexture, GetColoredTextureCoords('socials', 'Down'))
    ApplyGuildMicroTexture(guildBtn, 'GetDisabledTexture', 'SetDisabledTexture', microTexture, GetColoredTextureCoords('socials', 'Disabled'))
    ApplyGuildMicroTexture(guildBtn, 'GetHighlightTexture', 'SetHighlightTexture', microTexture, GetColoredTextureCoords('socials', 'Mouseover'))
    local ht = guildBtn:GetHighlightTexture()
    if ht then
        ht:SetBlendMode('ADD')
        ht:SetAlpha(1)
        ht:ClearAllPoints()
        if pushed then
            ht:SetPoint('TOPLEFT', guildBtn, 'TOPLEFT', offX, offY)
            ht:SetPoint('BOTTOMRIGHT', guildBtn, 'BOTTOMRIGHT', offX, offY)
        else
            ht:SetAllPoints(guildBtn)
        end
    end
end

-- ============================================================================
-- APPLY/RESTORE SYSTEM
-- ============================================================================

local function StoreOriginalMicroButtonStates()
    -- Store original positions and parents for all micro buttons
    for _, button in pairs(MICRO_BUTTONS) do
        if button then -- Check if button exists (e.g. PVPMicroButton might not)
            local buttonName = button:GetName()
            if not MicromenuModule.originalStates[buttonName] then
                MicromenuModule.originalStates[buttonName] = {
                    parent = button:GetParent(),
                    points = {},
                    size = {button:GetSize()},
                    shown = button:IsShown(),
                    scripts = {
                        OnEnter = button:GetScript('OnEnter'),
                        OnLeave = button:GetScript('OnLeave'),
                        OnClick = button:GetScript('OnClick'),
                        OnUpdate = button:GetScript('OnUpdate')
                    },
                    textures = {
                        normal = button:GetNormalTexture() and button:GetNormalTexture():GetTexture(),
                        pushed = button:GetPushedTexture() and button:GetPushedTexture():GetTexture(),
                        highlight = button:GetHighlightTexture() and button:GetHighlightTexture():GetTexture(),
                        disabled = button:GetDisabledTexture() and button:GetDisabledTexture():GetTexture()
                    },
                    SetPoint = button.SetPoint
                }
                -- Store all anchor points
                for i = 1, button:GetNumPoints() do
                    local point, relativeTo, relativePoint, x, y = button:GetPoint(i)
                    table.insert(MicromenuModule.originalStates[buttonName].points, {point, relativeTo, relativePoint, x, y})
                end
            end
        end
    end

    -- Store bag button states
    MicromenuModule.originalStates.MainMenuBarBackpackButton = {
        parent = MainMenuBarBackpackButton:GetParent(),
        points = {},
        size = {MainMenuBarBackpackButton:GetSize()},
        SetPoint = MainMenuBarBackpackButton.SetPoint
    }
    for i = 1, MainMenuBarBackpackButton:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = MainMenuBarBackpackButton:GetPoint(i)
        table.insert(MicromenuModule.originalStates.MainMenuBarBackpackButton.points,
            {point, relativeTo, relativePoint, x, y})
    end

    -- Store bag slots states
    for idx, bagSlot in pairs(bagslots) do
        local slotName = bagSlot:GetName()
        MicromenuModule.originalStates[slotName] = {
            parent = bagSlot:GetParent(),
            points = {},
            size = {bagSlot:GetSize()}
        }
        for i = 1, bagSlot:GetNumPoints() do
            local point, relativeTo, relativePoint, x, y = bagSlot:GetPoint(i)
            table.insert(MicromenuModule.originalStates[slotName].points, {point, relativeTo, relativePoint, x, y})
        end
    end

    -- Store KeyRingButton state
    if KeyRingButton then
        MicromenuModule.originalStates.KeyRingButton = {
            parent = KeyRingButton:GetParent(),
            points = {},
            size = {KeyRingButton:GetSize()}
        }
        for i = 1, KeyRingButton:GetNumPoints() do
            local point, relativeTo, relativePoint, x, y = KeyRingButton:GetPoint(i)
            table.insert(MicromenuModule.originalStates.KeyRingButton.points, {point, relativeTo, relativePoint, x, y})
        end
    end

    -- Store LFG frame states
    if MiniMapLFGFrame then
        MicromenuModule.originalStates.MiniMapLFGFrame = {
            points = {},
            scale = MiniMapLFGFrame:GetScale()
        }
        for i = 1, MiniMapLFGFrame:GetNumPoints() do
            local point, relativeTo, relativePoint, x, y = MiniMapLFGFrame:GetPoint(i)
            table.insert(MicromenuModule.originalStates.MiniMapLFGFrame.points, {point, relativeTo, relativePoint, x, y})
        end
    end

    -- Store LFDSearchStatus state
    if LFDSearchStatus then
        MicromenuModule.originalStates.LFDSearchStatus = {
            parent = LFDSearchStatus:GetParent(),
            points = {}
        }
        for i = 1, LFDSearchStatus:GetNumPoints() do
            local point, relativeTo, relativePoint, x, y = LFDSearchStatus:GetPoint(i)
            table.insert(MicromenuModule.originalStates.LFDSearchStatus.points, {point, relativeTo, relativePoint, x, y})
        end
    end

    -- Store micro-button alert states
    for i = 1, #MICRO_BUTTON_ALERTS do
        local alertName = MICRO_BUTTON_ALERTS[i].alert
        local alert = _G[alertName]
        if alert and not MicromenuModule.originalStates[alertName] then
            local pts = {}
            for j = 1, alert:GetNumPoints() do
                local point, relativeTo, relativePoint, x, y = alert:GetPoint(j)
                table.insert(pts, {point, relativeTo, relativePoint, x, y})
            end
            MicromenuModule.originalStates[alertName] = { points = pts }
        end
    end
end

local function RestoreMicromenuSystem()
    if not MicromenuModule.applied then
        return
    end

    -- Unregister all state drivers
    for name, data in pairs(MicromenuModule.stateDrivers) do
        if data.frame then
            if InCombatLockdown() then
                if addon.CombatQueue then
                    addon.CombatQueue:Add("micromenu_restore_state_driver_" .. tostring(name), function()
                        if data.frame and data.state then
                            UnregisterStateDriver(data.frame, data.state)
                        end
                    end)
                end
            else
                UnregisterStateDriver(data.frame, data.state)
            end
        end
    end
    MicromenuModule.stateDrivers = {}

    -- Restore micro buttons to original state
    for _, button in pairs(MICRO_BUTTONS) do
        if button then
            local buttonName = button:GetName()
            local original = MicromenuModule.originalStates[buttonName]

            if original then
                -- Restore SetPoint function if it was nooped
                if original.SetPoint then
                    button.SetPoint = original.SetPoint
                end

                -- Restore parent
                if original.parent then
                    button:SetParent(original.parent)
                end

                -- Clear and restore points
                button:ClearAllPoints()
                for _, pointData in ipairs(original.points) do
                    local point, relativeTo, relativePoint, x, y = unpack(pointData)
                    if relativeTo then
                        button:SetPoint(point, relativeTo, relativePoint, x, y)
                    else
                        button:SetPoint(point, relativePoint, x, y)
                    end
                end

                -- Restore size
                if original.size then
                    button:SetSize(unpack(original.size))
                end

                -- DragonUI's own buttons (Collections, Professions) start hidden and have no stock slot to go back to.
                if not original.shown then
                    button:Hide()
                end

                -- Restore textures
                if original.textures then
                    if original.textures.normal and button:GetNormalTexture() then
                        button:GetNormalTexture():SetTexture(original.textures.normal)
                    end
                    if original.textures.pushed and button:GetPushedTexture() then
                        button:GetPushedTexture():SetTexture(original.textures.pushed)
                    end
                    if original.textures.highlight and button:GetHighlightTexture() then
                        button:GetHighlightTexture():SetTexture(original.textures.highlight)
                    end
                    if original.textures.disabled and button:GetDisabledTexture() then
                        button:GetDisabledTexture():SetTexture(original.textures.disabled)
                    end
                end

                -- Restore scripts
                if original.scripts then
                    for scriptName, scriptFunc in pairs(original.scripts) do
                        button:SetScript(scriptName, scriptFunc)
                    end
                end

                -- Clean up DragonUI custom textures
                if button.DragonUIBackground then
                    button.DragonUIBackground:Hide()
                    button.DragonUIBackground = nil
                end
                if button.DragonUIBackgroundPushed then
                    button.DragonUIBackgroundPushed:Hide()
                    button.DragonUIBackgroundPushed = nil
                end
                if button.DragonUICharHighlight then
                    button.DragonUICharHighlight:Hide()
                    button.DragonUICharHighlight = nil
                end
                if button.DragonUIPVPIcon then
                    button.DragonUIPVPIcon:Hide()
                    button.DragonUIPVPIcon = nil
                end

                if button == _G.CharacterMicroButton and MicroButtonPortrait then
                    MicroButtonPortrait:Show()
                    MicroButtonPortrait:SetVertexColor(1, 1, 1)
                    MicroButtonPortrait:SetAlpha(1)
                end
                if button == _G.GuildMicroButton and _G.GuildMicroButtonTabard then
                    _G.GuildMicroButtonTabard:SetAlpha(1)
                    if _G.GuildMicroButton_UpdateTabard then
                        _G.GuildMicroButton_UpdateTabard(true)
                    end
                end

                button.dragonUIState = nil
                button.dragonUIPanelPushed = nil
                button.dragonUILastState = nil
                button.HandleDragonUIState = nil
            end
        end
    end

    -- Restore MainMenuBarBackpackButton
    if MicromenuModule.originalStates.MainMenuBarBackpackButton then
        local original = MicromenuModule.originalStates.MainMenuBarBackpackButton

        if original.SetPoint then
            MainMenuBarBackpackButton.SetPoint = original.SetPoint
        end

        if original.parent then
            MainMenuBarBackpackButton:SetParent(original.parent)
        end

        MainMenuBarBackpackButton:ClearAllPoints()
        for _, pointData in ipairs(original.points) do
            local point, relativeTo, relativePoint, x, y = unpack(pointData)
            if relativeTo then
                MainMenuBarBackpackButton:SetPoint(point, relativeTo, relativePoint, x, y)
            else
                MainMenuBarBackpackButton:SetPoint(point, relativePoint, x, y)
            end
        end

        if original.size then
            MainMenuBarBackpackButton:SetSize(unpack(original.size))
        end
    end

    -- Restore bag slots
    for idx, bagSlot in pairs(bagslots) do
        local slotName = bagSlot:GetName()
        local original = MicromenuModule.originalStates[slotName]

        if original then
            if original.parent then
                bagSlot:SetParent(original.parent)
            end

            bagSlot:ClearAllPoints()
            for _, pointData in ipairs(original.points) do
                local point, relativeTo, relativePoint, x, y = unpack(pointData)
                if relativeTo then
                    bagSlot:SetPoint(point, relativeTo, relativePoint, x, y)
                else
                    bagSlot:SetPoint(point, relativePoint, x, y)
                end
            end

            if original.size then
                bagSlot:SetSize(unpack(original.size))
            end
        end
    end

    -- Restore KeyRingButton
    if KeyRingButton and MicromenuModule.originalStates.KeyRingButton then
        local original = MicromenuModule.originalStates.KeyRingButton

        if original.parent then
            KeyRingButton:SetParent(original.parent)
        end

        KeyRingButton:ClearAllPoints()
        for _, pointData in ipairs(original.points) do
            local point, relativeTo, relativePoint, x, y = unpack(pointData)
            if relativeTo then
                KeyRingButton:SetPoint(point, relativeTo, relativePoint, x, y)
            else
                KeyRingButton:SetPoint(point, relativePoint, x, y)
            end
        end

        if original.size then
            KeyRingButton:SetSize(unpack(original.size))
        end
    end

    -- Restore LFG frame
    if MiniMapLFGFrame and MicromenuModule.originalStates.MiniMapLFGFrame then
        local original = MicromenuModule.originalStates.MiniMapLFGFrame

        MiniMapLFGFrame:ClearAllPoints()
        for _, pointData in ipairs(original.points) do
            local point, relativeTo, relativePoint, x, y = unpack(pointData)
            if relativeTo then
                MiniMapLFGFrame:SetPoint(point, relativeTo, relativePoint, x, y)
            else
                MiniMapLFGFrame:SetPoint(point, relativePoint, x, y)
            end
        end

        if original.scale then
            MiniMapLFGFrame:SetScale(original.scale)
        end

        -- Restore border
        if MiniMapLFGFrameBorder then
            MiniMapLFGFrameBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
        end
    end

    -- Restore LFDSearchStatus
    if LFDSearchStatus and MicromenuModule.originalStates.LFDSearchStatus then
        local original = MicromenuModule.originalStates.LFDSearchStatus

        if original.parent then
            LFDSearchStatus:SetParent(original.parent)
        end

        LFDSearchStatus:ClearAllPoints()
        for _, pointData in ipairs(original.points) do
            local point, relativeTo, relativePoint, x, y = unpack(pointData)
            if relativeTo then
                LFDSearchStatus:SetPoint(point, relativeTo, relativePoint, x, y)
            else
                LFDSearchStatus:SetPoint(point, relativePoint, x, y)
            end
        end
    end

    -- Restore micro-button alerts
    for i = 1, #MICRO_BUTTON_ALERTS do
        local alertName = MICRO_BUTTON_ALERTS[i].alert
        local alert = _G[alertName]
        local original = MicromenuModule.originalStates[alertName]
        if alert and original and original.points then
            alert:ClearAllPoints()
            for _, pointData in ipairs(original.points) do
                local point, relativeTo, relativePoint, x, y = unpack(pointData)
                if relativeTo then
                    alert:SetPoint(point, relativeTo, relativePoint, x, y)
                else
                    alert:SetPoint(point, relativePoint, x, y)
                end
            end
        end
    end

    -- Hide custom frames
    if _G.DragonUI_MicroButtonBar then
        _G.DragonUI_MicroButtonBar:Hide()
    end
    if _G.DragonUI_BagButtonBar then
        _G.DragonUI_BagButtonBar:Hide()
    end
    if addon.BagsToggle then
        addon.BagsToggle:Hide()
    end

    -- Unregister all event frames
    for _, frame in pairs(MicromenuModule.eventFrames) do
        if frame and frame.UnregisterAllEvents then
            frame:UnregisterAllEvents()
        end
    end
    MicromenuModule.eventFrames = {}

    -- Hide cancels the latency AceTimer via OnHide before we drop the ref.
    local latencyBar = MicromenuModule.frames.latencyIndicator
    if latencyBar then
        latencyBar:Hide()
    end

    MicromenuModule.frames = {}
    MicromenuModule.hooks = {}
    MicromenuModule.applied = false
    addon.ReanchorLFDSearchStatus = nil

    if UpdateMicroButtons then
        UpdateMicroButtons()
    end
end

local LayoutMicroButtons

-- Keep micro-button icon alpha, color, desaturation, and active state texture aligned
-- with Blizzard's enabled/disabled state (e.g. TalentMicroButton unlocking at level 10,
-- LFDMicroButton at level 15, PVPMicroButton at level 10 / faction choice, Achievement,
-- Guild, Companions, EJ, Store). Blizzard's 5.4.8 micro-button code can leave stale
-- dimming/alpha or texture visibility on buttons transitioning from disabled to enabled.
local function SyncSingleMicroButtonEnabledVisual(button)
    if not MicromenuModule.applied or not IsModuleEnabled() then
        return
    end
    if not button or button.dragonUISuppressed then
        return
    end

    local enabled = (button.IsEnabled and button:IsEnabled()) and true or false

    -- VisibilityFade fades the parent DragonUI_MicroButtonBar, never individual buttons.
    if button.GetAlpha and button:GetAlpha() < 0.99 then
        button:SetAlpha(1)
    end

    if button == _G.PVPMicroButton then
        if button.HandleDragonUIState then
            button.HandleDragonUIState()
        elseif button.DragonUIPVPIcon then
            if enabled then
                if button.DragonUIPVPIcon.SetDesaturated then
                    button.DragonUIPVPIcon:SetDesaturated(false)
                end
                button.DragonUIPVPIcon:SetVertexColor(1, 1, 1, 1)
                button.DragonUIPVPIcon:SetAlpha(1.0)
            else
                if button.DragonUIPVPIcon.SetDesaturated then
                    button.DragonUIPVPIcon:SetDesaturated(true)
                end
                button.DragonUIPVPIcon:SetVertexColor(1, 1, 1, 1)
                button.DragonUIPVPIcon:SetAlpha(0.5)
            end
        end
        return
    end

    if button == _G.CharacterMicroButton then
        return
    end

    local nt = button:GetNormalTexture()
    local pt = button:GetPushedTexture()
    local dt = button:GetDisabledTexture()

    if nt then
        nt:SetAlpha(1)
        nt:SetVertexColor(1, 1, 1, 1)
        if nt.SetDesaturated then
            nt:SetDesaturated(false)
        end
    end
    if pt then
        pt:SetAlpha(1)
        pt:SetVertexColor(1, 1, 1, 1)
        if pt.SetDesaturated then
            pt:SetDesaturated(false)
        end
    end
    if dt then
        dt:SetAlpha(1)
        dt:SetVertexColor(1, 1, 1, 1)
    end

    if enabled then
        if dt then dt:Hide() end
        local state = button.GetButtonState and button:GetButtonState() or "NORMAL"
        if state == "PUSHED" then
            if nt then nt:Hide() end
            if pt then pt:Show() end
        else
            if pt then pt:Hide() end
            if nt then nt:Show() end
        end
    else
        if nt then nt:Hide() end
        if pt then pt:Hide() end
        if dt then dt:Show() end
    end

    local useGrayscale = addon and addon.db and addon.db.profile and addon.db.profile.micromenu
        and addon.db.profile.micromenu.grayscale_icons
    if not useGrayscale and button.DragonUIBackground and button.DragonUIBackgroundPushed then
        if not enabled then
            button.DragonUIBackground:Show()
            button.DragonUIBackgroundPushed:Hide()
        elseif button.HandleDragonUIState and button ~= _G.GuildMicroButton then
            button.HandleDragonUIState()
        end
    end
end

local function SyncMicroButtonEnabledVisuals()
    if not MicromenuModule.applied or not IsModuleEnabled() then
        return
    end
    for i = 1, #MICRO_BUTTONS do
        SyncSingleMicroButtonEnabledVisual(MICRO_BUTTONS[i])
    end
end

-- WeakAuras/PlayerModel init can invalidate MicroButtonPortrait; re-apply on Blizzard refresh.
-- Also re-apply layout via secure post-hooks instead of overriding button.SetPoint (which taints
-- UpdateMicroButtons -> GameMenuFrame_OnShow -> VoiceChat_Toggle in combat).
if UpdateMicroButtons then
    hooksecurefunc("UpdateMicroButtons", function()
        if MicromenuModule.applied and IsModuleEnabled() and LayoutMicroButtons then
            LayoutMicroButtons()
        end
        SyncSpecialMicroButtonState(_G.CharacterMicroButton, "Character")
        SyncSpecialMicroButtonState(_G.PVPMicroButton, "PVP")
        UpdateCharacterPortraitVisibility()
        UpdateGuildMicroButtonVisuals()
        SyncMicroButtonEnabledVisuals()
    end)
end

if _G.MoveMicroButtons then
    hooksecurefunc("MoveMicroButtons", function()
        if MicromenuModule.applied and IsModuleEnabled() and LayoutMicroButtons then
            LayoutMicroButtons()
        end
    end)
end

if _G.GuildMicroButton_UpdateTabard then
    hooksecurefunc("GuildMicroButton_UpdateTabard", UpdateGuildMicroButtonVisuals)
end



-- ============================================================================
-- MICRO MENU INTERNALS
-- ============================================================================
-- Frames and per-login state are created by ApplyMicromenuSystem(); they are declared
-- here so the functions below close over them at file scope.

local hidePendingTime = nil
local charPushHooksRegistered = false
local MICRO_LAYOUT_BASE_Y = 55
local hideFramesScheduler, bagsBar

local function HideUnwantedBagFrames()
    -- Process all secondary bag slots
    for i, bags in pairs(bagslots) do
        local bagName = bags:GetName()

        local possibleFrames = {bagName .. "Background", bagName .. "Border", bagName .. "Frame",
                                bagName .. "Texture", bagName .. "NormalTexture", bagName .. "Highlight", bagName .. "Glow", bagName .. "Green",
                                bagName .. "NormalTexture2", bagName .. "IconBorder", bagName .. "Flash",
                                bagName .. "NewItemTexture", bagName .. "Shine", bagName .. "NewItemGlow"}

        for _, frameName in pairs(possibleFrames) do
            local frame = _G[frameName]
            if frame and frame.Hide then
                frame:Hide()
                if frame.SetAlpha then
                    frame:SetAlpha(0)
                end
            end
        end

        local normalTexture = bags:GetNormalTexture()
        if normalTexture then
            normalTexture:SetAlpha(0)
            normalTexture:Hide()
        end

        -- Hide problematic texture regions
        local bagIcon = _G[bagName .. "IconTexture"]
        local numRegions = bags:GetNumRegions()
        for j = 1, numRegions do
            local region = select(j, bags:GetRegions())
            if region and region:GetObjectType() == "Texture" then
                -- Keep DragonUI managed textures and the bag item icon visible;
                -- only suppress Blizzard default layers.
                if region == bagIcon then
                    -- Managed by RefreshBagSlotIcons / UpdateBagSlotAlpha
                elseif region == bags.customBorder or region == bags.background then
                    region:Show()
                    if region.SetAlpha then
                        region:SetAlpha(1)
                    end
                else
                local texture = region:GetTexture()
                if texture then
                    local textureLower = tostring(texture):lower()
                    
                    -- Skip item icons - don't hide them
                    if textureLower:find("interface\\icons\\") then
                        -- This is an item icon - don't hide it
                    else
                        -- Hide only UI elements, not icons
                        if textureLower:find("background") or textureLower:find("border") or textureLower:find("frame") or
                            textureLower:find("highlight") or textureLower:find("green") or textureLower:find("glow") or
                            textureLower:find("flash") or textureLower:find("shine") then
                            region:Hide()
                            if region.SetAlpha then
                                region:SetAlpha(0)
                            end
                        end
                    end
                end
                end
            end
        end
    end

    -- Handle KeyRing with same approach
    if KeyRingButton then
        local keyRingName = KeyRingButton:GetName()
        local possibleFrames = {keyRingName .. "Background", keyRingName .. "Border", keyRingName .. "Frame",
                                keyRingName .. "Texture", keyRingName .. "Highlight", keyRingName .. "Glow",
                                keyRingName .. "Green", keyRingName .. "NormalTexture2",
                                keyRingName .. "IconBorder", keyRingName .. "Flash", keyRingName .. "Shine",
                                keyRingName .. "NewItemGlow"}

        for _, frameName in pairs(possibleFrames) do
            local frame = _G[frameName]
            if frame and frame.Hide then
                frame:Hide()
                if frame.SetAlpha then
                    frame:SetAlpha(0)
                end
            end
        end
    end
end

local function ScheduleHideFrames(delay)
    local target = GetTime() + (delay or 0)
    if hidePendingTime and hidePendingTime <= target then
        return -- an earlier execution is already pending
    end
    hidePendingTime = target

    if not hideFramesScheduler:GetScript("OnUpdate") then
        hideFramesScheduler:SetScript("OnUpdate", function(self)
            if hidePendingTime and GetTime() >= hidePendingTime then
                HideUnwantedBagFrames()
                hidePendingTime = nil
                self:SetScript("OnUpdate", nil)
            end
        end)
    end
end

local function SetupPVPButton(button)
    -- Mirror the Character button pattern:
    -- Instead of fighting WoW's internal NormalTexture alpha management,
    -- we create our own ARTWORK texture (DragonUIPVPIcon) that we control
    -- exclusively, just like Character uses MicroButtonPortrait.
    local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\micropvp'
    local englishFaction = UnitFactionGroup('player')
    local backgroundTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
    local buttonWidth, buttonHeight = button:GetSize()
    local dx, dy = -1, 1
    local offX, offY = button:GetPushedTextOffset()
    local sizeX, sizeY = buttonWidth, buttonHeight

    -- ---- Icon layer: our own ARTWORK texture, never touched by WoW's button system ----
    if not button.DragonUIPVPIcon then
        local icon = button:CreateTexture(nil, 'ARTWORK')
        button.DragonUIPVPIcon = icon
    end

    local icon = button.DragonUIPVPIcon
    if englishFaction == 'Alliance' then
        icon:SetTexture(microTexture)
        icon:SetTexCoord(0, 118 / 256, 0, 151 / 256)
    elseif englishFaction == 'Horde' then
        icon:SetTexture(microTexture)
        icon:SetTexCoord(118 / 256, 236 / 256, 0, 151 / 256)
    else
        -- Faction unknown: use atlas grayscale fallback
        icon:SetAtlasTexture('ui-hud-micromenu-pvp-up-2x')
    end
    icon:ClearAllPoints()
    icon:SetPoint('CENTER', button, 'CENTER', 0, 0)
    icon:SetSize(buttonWidth, buttonHeight)
    icon:SetAlpha(1.0)
    icon:Show()

    -- ---- Hover highlight: reuse GetHighlightTexture() with faction texture + BlendMode ADD
    -- WoW shows/hides this automatically on mouse enter/leave.
    local highlightTexture = button:GetHighlightTexture()
    if highlightTexture then
        if englishFaction == 'Alliance' then
            highlightTexture:SetTexture(microTexture)
            highlightTexture:SetTexCoord(0, 118 / 256, 0, 151 / 256)
        elseif englishFaction == 'Horde' then
            highlightTexture:SetTexture(microTexture)
            highlightTexture:SetTexCoord(118 / 256, 236 / 256, 0, 151 / 256)
        else
            highlightTexture:SetAtlasTexture('ui-hud-micromenu-pvp-mouseover-2x')
        end
        highlightTexture:ClearAllPoints()
        highlightTexture:SetAllPoints(button)
        highlightTexture:SetBlendMode('ADD')
        highlightTexture:SetAlpha(0.5)
    end

    -- ---- Background slot texture ----
    if not button.DragonUIBackground then
        local bg = button:CreateTexture(nil, 'BACKGROUND')
        bg:SetTexture(backgroundTexture)
        bg:SetSize(sizeX, sizeY + 1)
        bg:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        bg:SetPoint('CENTER', dx, dy)
        button.DragonUIBackground = bg

        local bgPushed = button:CreateTexture(nil, 'BACKGROUND')
        bgPushed:SetTexture(backgroundTexture)
        bgPushed:SetSize(sizeX, sizeY + 1)
        bgPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
        bgPushed:SetPoint('CENTER', dx + offX, dy + offY)
        bgPushed:Hide()
        button.DragonUIBackgroundPushed = bgPushed
    else
        button.DragonUIBackground:SetTexture(backgroundTexture)
        button.DragonUIBackground:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        button.DragonUIBackground:ClearAllPoints()
        button.DragonUIBackground:SetPoint('CENTER', dx, dy)
        button.DragonUIBackground:SetSize(sizeX, sizeY + 1)

        if button.DragonUIBackgroundPushed then
            button.DragonUIBackgroundPushed:SetTexture(backgroundTexture)
            button.DragonUIBackgroundPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
            button.DragonUIBackgroundPushed:ClearAllPoints()
            button.DragonUIBackgroundPushed:SetPoint('CENTER', dx + offX, dy + offY)
            button.DragonUIBackgroundPushed:SetSize(sizeX, sizeY + 1)
        end
    end

    -- ---- State tracking ----
    button.dragonUIState = button.dragonUIState or {}
    button.dragonUIState.pushed = IsSpecialMicroButtonActive(button, "PVP")
    button.dragonUILastState = button.dragonUIState.pushed

    -- ---- State handler: only manipulates DragonUIPVPIcon ----
    button.HandleDragonUIState = function()
        local pvpIcon = button.DragonUIPVPIcon
        local state = button.dragonUIState
        local hlTex = button:GetHighlightTexture()
        local enabled = (button.IsEnabled and button:IsEnabled()) and true or false
        if not enabled then
            if pvpIcon then
                pvpIcon:ClearAllPoints()
                pvpIcon:SetPoint('CENTER', button, 'CENTER', 0, 0)
                if pvpIcon.SetDesaturated then
                    pvpIcon:SetDesaturated(true)
                end
                pvpIcon:SetVertexColor(1, 1, 1, 1)
                pvpIcon:SetAlpha(0.5)
            end
            if button.DragonUIBackground then
                button.DragonUIBackground:Show()
            end
            if button.DragonUIBackgroundPushed then
                button.DragonUIBackgroundPushed:Hide()
            end
            if hlTex then
                hlTex:ClearAllPoints()
                hlTex:SetAllPoints(button)
            end
        elseif state and state.pushed then
            if pvpIcon then
                pvpIcon:ClearAllPoints()
                pvpIcon:SetPoint('CENTER', button, 'CENTER', offX, offY)
                if pvpIcon.SetDesaturated then
                    pvpIcon:SetDesaturated(false)
                end
                pvpIcon:SetVertexColor(1, 1, 1, 1)
                pvpIcon:SetAlpha(0.7)
            end
            if button.DragonUIBackground then
                button.DragonUIBackground:Hide()
            end
            if button.DragonUIBackgroundPushed then
                button.DragonUIBackgroundPushed:Show()
            end
            -- Shift highlight to match icon pushed displacement
            if hlTex then
                hlTex:ClearAllPoints()
                hlTex:SetPoint('TOPLEFT', button, 'TOPLEFT', offX, offY)
                hlTex:SetPoint('BOTTOMRIGHT', button, 'BOTTOMRIGHT', offX, offY)
            end
        else
            if pvpIcon then
                pvpIcon:ClearAllPoints()
                pvpIcon:SetPoint('CENTER', button, 'CENTER', 0, 0)
                if pvpIcon.SetDesaturated then
                    pvpIcon:SetDesaturated(false)
                end
                pvpIcon:SetVertexColor(1, 1, 1, 1)
                pvpIcon:SetAlpha(1.0)
            end
            if button.DragonUIBackground then
                button.DragonUIBackground:Show()
            end
            if button.DragonUIBackgroundPushed then
                button.DragonUIBackgroundPushed:Hide()
            end
            if hlTex then
                hlTex:ClearAllPoints()
                hlTex:SetAllPoints(button)
            end
        end
    end

    -- ---- Mouse feedback (immediate response on click) ----
    if not button.DragonUIStateHooks then
        button:HookScript('OnMouseDown', function(self)
            if not (self.IsEnabled and self:IsEnabled()) then
                return
            end
            if self.dragonUIState then
                self.dragonUIState.pushed = true
            end
            if self.HandleDragonUIState then
                self.HandleDragonUIState()
            end
        end)
        button:HookScript('OnMouseUp', function(self)
            local currentState = IsSpecialMicroButtonActive(self, "PVP")
            self.dragonUILastState = currentState
            if self.dragonUIState then
                self.dragonUIState.pushed = currentState
            end
            if self.HandleDragonUIState then
                self.HandleDragonUIState()
            end
        end)
        button.DragonUIStateHooks = true
    end

    -- Apply initial state
    button.HandleDragonUIState()
end

local function SetupCharacterButton(button)
    -- STEP 1: Use Blizzard's native portrait
    local portraitTexture = MicroButtonPortrait
    if not portraitTexture then
        return
    end
    portraitTexture:ClearAllPoints()
    portraitTexture:SetPoint('CENTER', button, 'CENTER', 0, -0.5)
    portraitTexture:SetSize(18, 24)
    portraitTexture:SetTexCoord(0.16, 0.84, 0.02, 0.90)
    portraitTexture:SetAlpha(1)

    -- Hide Blizzard's native normal/pushed/highlight textures so they
    -- don't bleed through as a background after /reload.  We use our
    -- own DragonUIBackground/BackgroundPushed instead.
    local nt = button:GetNormalTexture()
    if nt then nt:SetTexture(nil) end
    local pt = button:GetPushedTexture()
    if pt then pt:SetTexture(nil) end
    local ht = button:GetHighlightTexture()
    if ht then ht:SetTexture(nil) end
    local dt = button:GetDisabledTexture()
    if dt then dt:SetTexture(nil) end

    -- STEP 2: Hover highlight — OVERLAY with ADD blend.
    -- Uses SetPortraitTexture directly (not GetTexture clone, which returns
    -- nil for 3D portrait renders). SetAllPoints(portraitTexture) guarantees
    -- identical position/size — same technique as DragonUIPortraitDim.
    local function RefreshCharHighlight(btn)
        local hl = btn.DragonUICharHighlight
        if not hl then return end
        SetPortraitTexture(hl, "player")
        hl:SetTexCoord(MicroButtonPortrait:GetTexCoord())
        hl:SetBlendMode('ADD')
        hl:SetAlpha(1)
        hl:SetAllPoints(MicroButtonPortrait)
    end

    if not button.DragonUICharHighlight then
        local hl = button:CreateTexture(nil, 'OVERLAY')
        hl:SetAllPoints(portraitTexture)
        hl:Hide()
        button.DragonUICharHighlight = hl

        button:HookScript('OnEnter', function(self)
            if self.DragonUICharHighlight then
                RefreshCharHighlight(self)
                self.DragonUICharHighlight:Show()
            end
        end)
        button:HookScript('OnLeave', function(self)
            if self.DragonUICharHighlight then
                self.DragonUICharHighlight:Hide()
            end
        end)
    end

    local offX, offY = button:GetPushedTextOffset()
    local shiftX = (offX ~= 0 or offY ~= 0) and offX or 1
    local shiftY = (offX ~= 0 or offY ~= 0) and offY or -1

    -- Global function hooks: must re-register every reload (Lua state resets).
    -- Keep portrait framing, pushed shift/darkening, and background synced.
    if not charPushHooksRegistered then
        hooksecurefunc('CharacterMicroButton_SetPushed', function()
            if not MicromenuModule.applied or not IsModuleEnabled() then
                return
            end

            local isGS = addon and addon.db and addon.db.profile
                and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
            if isGS then return end
            local charBtn = _G.CharacterMicroButton or button
            MicroButtonPortrait:SetTexCoord(0.16, 0.84, 0.02, 0.90)
            local nt = charBtn:GetNormalTexture()
            if nt then nt:SetTexture(nil) end
            local pt = charBtn:GetPushedTexture()
            if pt then pt:SetTexture(nil) end
            if charBtn.dragonUIState then
                charBtn.dragonUIState.pushed = true
                charBtn.dragonUILastState = true
            end
            if charBtn.HandleDragonUIState then
                charBtn.HandleDragonUIState()
            end
            local hl = charBtn.DragonUICharHighlight
            if hl and hl:IsShown() then
                hl:SetTexCoord(MicroButtonPortrait:GetTexCoord())
                hl:SetAllPoints(MicroButtonPortrait)
            end
        end)
        hooksecurefunc('CharacterMicroButton_SetNormal', function()
            if not MicromenuModule.applied or not IsModuleEnabled() then
                return
            end

            local isGS = addon and addon.db and addon.db.profile
                and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
            if isGS then return end
            local charBtn = _G.CharacterMicroButton or button
            MicroButtonPortrait:SetTexCoord(0.16, 0.84, 0.02, 0.90)
            local nt = charBtn:GetNormalTexture()
            if nt then nt:SetTexture(nil) end
            local pt = charBtn:GetPushedTexture()
            if pt then pt:SetTexture(nil) end
            if charBtn.dragonUIState then
                charBtn.dragonUIState.pushed = false
                charBtn.dragonUILastState = false
            end
            if charBtn.HandleDragonUIState then
                charBtn.HandleDragonUIState()
            end
            local hl = charBtn.DragonUICharHighlight
            if hl and hl:IsShown() then
                hl:SetTexCoord(MicroButtonPortrait:GetTexCoord())
                hl:SetAllPoints(MicroButtonPortrait)
            end
        end)
        charPushHooksRegistered = true
    end
    RefreshCharHighlight(button)
    button.DragonUICharHighlight:Hide()

    -- Keep highlight in sync when portrait model updates (first login).
    if not button.DragonUIPortraitEventRegistered then
        button:RegisterEvent("UNIT_PORTRAIT_UPDATE")
        button:HookScript("OnEvent", function(self, event, unit)
            if event == "UNIT_PORTRAIT_UPDATE" and unit == "player" then
                local isGrayscale = addon and addon.db and addon.db.profile
                    and addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
                if isGrayscale then return end
                RefreshCharHighlight(self)
            end
        end)
        button.DragonUIPortraitEventRegistered = true
    end

    -- STEP 3: Background only (like other buttons)
    if not button.DragonUIBackground then
        local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
        local dx, dy = -1, 1
        local sizeX, sizeY = button:GetSize()

        local bg = button:CreateTexture(nil, 'BACKGROUND')
        bg:SetTexture(microTexture)
        bg:SetSize(sizeX, sizeY + 1)
        bg:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        bg:SetPoint('CENTER', dx, dy)
        button.DragonUIBackground = bg

        local bgPushed = button:CreateTexture(nil, 'BACKGROUND')
        bgPushed:SetTexture(microTexture)
        bgPushed:SetSize(sizeX, sizeY + 1)
        bgPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
        bgPushed:SetPoint('CENTER', dx + shiftX, dy + shiftY)
        bgPushed:Hide()
        button.DragonUIBackgroundPushed = bgPushed

        -- STEP 3: Initialize state tracking properties
        button.dragonUIState = {
            pushed = IsSpecialMicroButtonActive(button, "Character")
        }
        button.dragonUILastState = button.dragonUIState.pushed

        button.HandleDragonUIState = function()
            local state = button.dragonUIState
            if state and state.pushed then
                MicroButtonPortrait:ClearAllPoints()
                MicroButtonPortrait:SetPoint('CENTER', button, 'CENTER', shiftX, -0.5 + shiftY)
                MicroButtonPortrait:SetVertexColor(0.55, 0.55, 0.55)
                MicroButtonPortrait:SetAlpha(0.9)
                if button.DragonUIBackground then button.DragonUIBackground:Hide() end
                if button.DragonUIBackgroundPushed then button.DragonUIBackgroundPushed:Show() end
            else
                MicroButtonPortrait:ClearAllPoints()
                MicroButtonPortrait:SetPoint('CENTER', button, 'CENTER', 0, -0.5)
                MicroButtonPortrait:SetVertexColor(1, 1, 1)
                MicroButtonPortrait:SetAlpha(1)
                if button.DragonUIBackground then button.DragonUIBackground:Show() end
                if button.DragonUIBackgroundPushed then button.DragonUIBackgroundPushed:Hide() end
            end
            if button.DragonUICharHighlight then
                button.DragonUICharHighlight:SetAllPoints(MicroButtonPortrait)
            end
        end

        button.HandleDragonUIState()
    else
        -- Re-apply geometry/visibility every pass to survive late Blizzard updates.
        local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
        local dx, dy = -1, 1
        local sizeX, sizeY = button:GetSize()

        button.DragonUIBackground:SetTexture(microTexture)
        button.DragonUIBackground:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
        button.DragonUIBackground:ClearAllPoints()
        button.DragonUIBackground:SetPoint('CENTER', dx, dy)
        button.DragonUIBackground:SetSize(sizeX, sizeY + 1)

        if button.DragonUIBackgroundPushed then
            button.DragonUIBackgroundPushed:SetTexture(microTexture)
            button.DragonUIBackgroundPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
            button.DragonUIBackgroundPushed:ClearAllPoints()
            button.DragonUIBackgroundPushed:SetPoint('CENTER', dx + shiftX, dy + shiftY)
            button.DragonUIBackgroundPushed:SetSize(sizeX, sizeY + 1)
        end

        button.dragonUIState = button.dragonUIState or { pushed = IsSpecialMicroButtonActive(button, "Character") }

        -- Delegate to the existing handler for consistent state application
        if button.HandleDragonUIState then
            button.HandleDragonUIState()
        end
    end

    -- Immediate mouse-down / mouse-up feedback matching other micro buttons.
    if not button.DragonUIStateHooks then
        button:HookScript('OnMouseDown', function(self)
            if not (self.IsEnabled and self:IsEnabled()) then
                return
            end
            if self.dragonUIState then
                self.dragonUIState.pushed = true
            end
            if self.HandleDragonUIState then
                self.HandleDragonUIState()
            end
        end)
        button:HookScript('OnMouseUp', function(self)
            local currentState = IsSpecialMicroButtonActive(self, "Character")
            self.dragonUILastState = currentState
            if self.dragonUIState then
                self.dragonUIState.pushed = currentState
            end
            if self.HandleDragonUIState then
                self.HandleDragonUIState()
            end
        end)
        button.DragonUIStateHooks = true
    end
end

function MainMenuMicroButtonMixin:SetupBagButtons()
    MicromenuModule.hooks = MicromenuModule.hooks or {}

    local BORDER_GLOW = "bag-border-highlight-2x"
    local BACKPACK_GLOW = "bag-main-highlight-2x"

    local BUTTON_FACE_ORDER = { "Normal", "Pushed", "Highlight", "Checked" }
    local SLOT_FACE_ORDER = { "Highlight", "Checked", "Pushed", "Normal" }

    -- A face missing from the table is set to nil.
    local function ResetFaces(button, order, faces)
        for _, face in ipairs(order) do
            button["Set" .. face .. "Texture"](button, faces[face])
        end
    end

    local function StretchAdditive(region, owner)
        region:SetAllPoints(owner)
        region:SetBlendMode("ADD")
    end

    local function StyleBorderGlows(button)
        local hover = button:GetHighlightTexture()
        StretchAdditive(hover, button)
        hover:SetAlpha(0.4)
        hover:SetAtlasTexture(BORDER_GLOW, true)

        local pressed = button:GetCheckedTexture()
        StretchAdditive(pressed, button)
        pressed:SetDrawLayer("OVERLAY", 7)
        pressed:SetAtlasTexture(BORDER_GLOW)
    end

    local function DressIconAndCount(button)
        local buttonName = button:GetName()
        local icon = _G[buttonName .. "IconTexture"]
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("TOPRIGHT", button, "TOPRIGHT", -5, -2.9)
            icon:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 2.9, 5)
            pcall(icon.SetTexCoord, icon, 0.08, 0.92, 0.08, 0.92)
        end
        local stackCount = _G[buttonName .. "Count"]
        if stackCount then
            stackCount:SetSinglePoint("CENTER", button, "CENTER", 0, -10)
            stackCount:SetDrawLayer("OVERLAY")
        end
    end

    local backpack = MainMenuBarBackpackButton
    backpack:SetSize(50, 50)
    ResetFaces(backpack, BUTTON_FACE_ORDER, { Highlight = "", Checked = "" })
    StretchAdditive(backpack:GetHighlightTexture(), backpack)
    backpack:GetHighlightTexture():SetAtlasTexture(BACKPACK_GLOW)
    local backpackChecked = backpack:GetCheckedTexture()
    StretchAdditive(backpackChecked, backpack)
    backpackChecked:SetDrawLayer("OVERLAY", 7)
    backpackChecked:SetAtlasTexture(BACKPACK_GLOW)
    _G.MainMenuBarBackpackButtonIconTexture:SetAtlasTexture("bag-main-2x")
    _G.MainMenuBarBackpackButtonCount:SetSinglePoint("CENTER", backpack, "BOTTOM", 0, 14)
    CharacterBag0Slot:SetSinglePoint("RIGHT", backpack, "LEFT", -14, -2)

    if KeyRingButton then
        KeyRingButton:SetSize(34, 34)
        KeyRingButton:SetSinglePoint("RIGHT", CharacterBag3Slot, "LEFT", -4, 0)
        ResetFaces(KeyRingButton, BUTTON_FACE_ORDER, { Normal = "", Highlight = "", Checked = "" })
        KeyRingButton:GetNormalTexture():SetAtlasTexture("bag-reagent-border-2x")
        StyleBorderGlows(KeyRingButton)
    end

    -- Bagster replaces ContainerFrame_OnShow checked sync; highlight backpack/bag slots instead
    local function SyncKeyRingButton()
        if addon.BagsterModule and addon.BagsterModule.BagsterModule
            and addon.BagsterModule.BagsterModule.applied
            and addon.BagsterHighlightMainMenuBags then
            addon.BagsterHighlightMainMenuBags()
            return
        end
        if KeyRingButton then
            KeyRingButton:SetChecked(IsBagOpen(-2) and 1 or nil)
        end
    end

    if not MicromenuModule.hooks.KeyRingSyncHooks then
        if _G.ToggleKeyRing then hooksecurefunc("ToggleKeyRing", SyncKeyRingButton) end
        hooksecurefunc("CloseAllBags", function()
            if addon.BagsterModule and addon.BagsterModule.BagsterModule
                and addon.BagsterModule.BagsterModule.applied
                and addon.BagsterHighlightMainMenuBags then
                addon.BagsterHighlightMainMenuBags()
                return
            end
            if KeyRingButton then
                KeyRingButton:SetChecked(nil)
            end
        end)
        hooksecurefunc("ContainerFrame_OnHide", SyncKeyRingButton)
        MicromenuModule.hooks.KeyRingSyncHooks = true
    end

    if KeyRingButton then
        DressIconAndCount(KeyRingButton)
    end

    for _, slot in ipairs(bagslots) do
        ResetFaces(slot, SLOT_FACE_ORDER, { Normal = "", Highlight = "", Checked = "" })
        slot:SetSize(28, 28)

        local plate = slot:GetNormalTexture()
        if plate then
            plate:SetAlpha(0)
            plate:Hide()
        end
        StyleBorderGlows(slot)
        DressIconAndCount(slot)

        local ring = slot.customBorder
        if not ring then
            ring = slot:CreateTexture(nil, "OVERLAY")
            ring:SetPoint("CENTER", slot, "CENTER")
            ring:SetAtlasTexture("bag-border-2x", true)
            slot.customBorder = ring
        end

        local backdrop = slot.background
        if not backdrop then
            backdrop = slot:CreateTexture(nil, "BACKGROUND")
            backdrop:SetSize(ring:GetWidth(), ring:GetHeight())
            backdrop:SetPoint("CENTER", slot, "CENTER")
            backdrop:SetTexture(addon._dir .. "Bags\\bagslots2x")
            backdrop:SetTexCoord(295 / 512, 356 / 512, 64 / 128, 125 / 128)
            slot.background = backdrop
        end

        for _, layer in ipairs({ ring, backdrop }) do
            layer:Show()
            layer:SetAlpha(1)
        end
    end

    if not bagsBar.registeredInEditor then
        -- Calculate overlay size to exactly match the visible bag elements.
        -- Layout (right to left from backpack right edge):
        --   Backpack(50) + gap(14) + 4xBag(28)+3xgap(4) = 188
        --   + KeyRing gap(4) + KeyRing(34) = 226
        -- Keep the editor frame at max width so gaining the keyring after
        -- a reload does not shift center-anchored saved positions.
        local bagsOverlayWidth = 226
        local bagsOverlayHeight = 54

        -- Create container frame using the standard system
        local bagsFrame = addon.CreateUIFrame(bagsOverlayWidth, bagsOverlayHeight, "BagsBar")

        -- Apply position from database or use default
        local bagsConfig = addon.db and addon.db.profile.widgets and addon.db.profile.widgets.bagsbar
        if bagsConfig and bagsConfig.anchor then
            bagsFrame:SetPoint(bagsConfig.anchor or "BOTTOMRIGHT", UIParent, bagsConfig.anchor or "BOTTOMRIGHT",
                bagsConfig.posX or -3, bagsConfig.posY or 45)
        else
            bagsFrame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -3, 45)
        end

        -- Anchor backpack to the RIGHT edge of the overlay.
        -- The backpack is 50px wide; anchoring its RIGHT to the frame's
        -- RIGHT edge aligns it flush.  All other bags chain LEFT of the
        -- backpack, so the whole row fits perfectly inside the frame.
        MainMenuBarBackpackButton:SetParent(UIParent)
        MainMenuBarBackpackButton:ClearAllPoints()
        MainMenuBarBackpackButton:SetPoint("RIGHT", bagsFrame, "RIGHT", 0, 0)

        -- Hook so bags follow the container when it moves
        bagsFrame:HookScript("OnDragStop", function(self)
            MainMenuBarBackpackButton:ClearAllPoints()
            MainMenuBarBackpackButton:SetPoint("RIGHT", self, "RIGHT", 0, 0)
        end)

        bagsFrame:HookScript("OnShow", function(self)
            MainMenuBarBackpackButton:ClearAllPoints()
            MainMenuBarBackpackButton:SetPoint("RIGHT", self, "RIGHT", 0, 0)
        end)

        -- Defensive maintenance hook. Throttled to avoid per-frame work when the
        -- backpack button is already anchored correctly.
        bagsFrame._duiBackpackCheckElapsed = 0
        bagsFrame:HookScript("OnUpdate", function(self, elapsed)
            self._duiBackpackCheckElapsed = self._duiBackpackCheckElapsed + elapsed
            if self._duiBackpackCheckElapsed < 0.2 then
                return
            end

            self._duiBackpackCheckElapsed = 0
            if not MainMenuBarBackpackButton:GetPoint() then
                MainMenuBarBackpackButton:ClearAllPoints()
                MainMenuBarBackpackButton:SetPoint("RIGHT", self, "RIGHT", 0, 0)
            end
        end)

        addon:RegisterEditableFrame({
            name = "bagsbar",
            frame = bagsFrame,
            blizzardFrame = MainMenuBarBackpackButton,
            configPath = {"widgets", "bagsbar"},
            module = addon.BagsModule or {}
        })

        bagsBar.registeredInEditor = true

    end

    HideUnwantedBagFrames()
    -- A single deferred pass handles any late-created child textures
    -- (e.g. addons styling bag slots after us). The debounced scheduler
    -- collapses any additional calls to a single execution.
    ScheduleHideFrames(1.0)
end

function MainMenuMicroButtonMixin:bagbuttons_reposition()
    local bagScale = addon.db and addon.db.profile and addon.db.profile.bags and addon.db.profile.bags.scale or 1.0
    MainMenuBarBackpackButton:SetScale(bagScale)
    local bagsWidget = addon:GetEditableFrameInfo("bagsbar")
    if bagsWidget then addon.SetEditorBoxScale(bagsWidget.frame, bagScale, "RIGHT") end

    CharacterBag0Slot:SetSinglePoint('RIGHT', MainMenuBarBackpackButton, 'LEFT', -14, -2)

    if not GetBagCollapseState() then
        StopCollapsedSecondaryFade()
        -- Expanded state
        for i, bags in pairs(bagslots) do
            bags:Show()
            bags:SetAlpha(1)
            bags:SetFrameLevel(MainMenuBarBackpackButton:GetFrameLevel())
            bags:SetScale(1.0)
            bags:SetSize(28, 28)

            if i == 1 then
                -- Already positioned above
            elseif i == 2 then
                bags:SetSinglePoint('RIGHT', CharacterBag0Slot, 'LEFT', -4, 0)
            elseif i == 3 then
                bags:SetSinglePoint('RIGHT', CharacterBag1Slot, 'LEFT', -4, 0)
            elseif i == 4 then
                bags:SetSinglePoint('RIGHT', CharacterBag2Slot, 'LEFT', -4, 0)
            end

            if bags.customBorder then
                bags.customBorder:SetAlpha(1)
            end
            if bags.background then
                bags.background:SetAlpha(1)
            end
        end

        if KeyRingButton then
            KeyRingButton:SetSinglePoint('RIGHT', CharacterBag3Slot, 'LEFT', -4, 0)
            KeyRingButton:SetFrameLevel(MainMenuBarBackpackButton:GetFrameLevel())
            KeyRingButton:SetScale(1.0)
            KeyRingButton:SetSize(34, 34)
        end
    else
        -- Collapsed state - bags behind main bag
        local forceHideCollapsed = ShouldForceCollapsedSecondaryInvisible()
        if forceHideCollapsed then
            StopCollapsedSecondaryFade()
        end
        for i, bags in pairs(bagslots) do
            bags:Show()
            bags:SetAlpha(forceHideCollapsed and 0 or 1)
            bags:ClearAllPoints()
            bags:SetPoint('CENTER', MainMenuBarBackpackButton, 'CENTER', 0, 0)
            bags:SetFrameLevel(MainMenuBarBackpackButton:GetFrameLevel() - 1)

            if bags.customBorder then
                bags.customBorder:SetAlpha(forceHideCollapsed and 0 or 1)
            end
            if bags.background then
                bags.background:SetAlpha(forceHideCollapsed and 0 or 1)
            end

            local icon = _G[bags:GetName() .. 'IconTexture']
            if icon then
                icon:SetAlpha(forceHideCollapsed and 0 or 1)
            end
        end

        if KeyRingButton then
            KeyRingButton:ClearAllPoints()
            KeyRingButton:SetPoint('CENTER', MainMenuBarBackpackButton, 'CENTER', 0, 0)
            KeyRingButton:SetFrameLevel(MainMenuBarBackpackButton:GetFrameLevel() - 1)
        end

        if not forceHideCollapsed and addon.RefreshCollapsedSecondaryBagsVisibility and _G.DragonUI_BagButtonBar then
            addon.RefreshCollapsedSecondaryBagsVisibility((_G.DragonUI_BagButtonBar:GetAlpha() or 1) > 0.01)
        end
    end

end

function MainMenuMicroButtonMixin:bagbuttons_refresh()
    if _G.DragonUI_BagButtonBar then
        for _, bags in pairs(bagslots) do
            if bags:GetParent() ~= _G.DragonUI_BagButtonBar then
                bags:SetParent(_G.DragonUI_BagButtonBar);
            end
        end
    end

    self:SetupBagButtons();

    SyncKeyRingToKeys()

    -- Update bag slot icons with delayed stabilization for reload timing.
    ScheduleBagSlotIconRefreshes()

    HideUnwantedBagFrames()
end

local function MigrateMicroIconSpacingToPadding()
    local mm = addon.db and addon.db.profile and addon.db.profile.micromenu
    if not mm or mm.spacing_is_padding then
        return
    end
    mm.spacing_is_padding = true
    -- Old values were origin-to-origin stride; convert once to edge padding.
    if mm.grayscale and mm.grayscale.icon_spacing ~= nil then
        mm.grayscale.icon_spacing = mm.grayscale.icon_spacing - 14
    end
    if mm.normal and mm.normal.icon_spacing ~= nil then
        mm.normal.icon_spacing = mm.normal.icon_spacing - 32
    end
end

-- dragonUISuppressed marks a button whose own module has been switched off. Skipping it here as well
-- as in the skin pass is what closes the gap it would otherwise leave in the strip.
local function CollectPresentMicroButtons()
    local list = {}
    for i = 1, #MICRO_BUTTONS do
        if MICRO_BUTTONS[i] and not MICRO_BUTTONS[i].dragonUISuppressed then
            list[#list + 1] = MICRO_BUTTONS[i]
        end
    end
    return list
end

local function GetMicroLayoutMetrics(config, useGrayscale, numButtons)
    local buttonWidth = useGrayscale and 14 or 32
    local buttonHeight = useGrayscale and 19 or 40
    local pad = tonumber(config.icon_spacing)
    if pad == nil then
        pad = useGrayscale and 1 or -6
    end
    local hStep = buttonWidth + pad
    local vStep = buttonHeight + pad
    local columns = math.floor(tonumber(config.columns) or 13)
    if columns < 1 then
        columns = 1
    end
    if numButtons < 1 then
        return buttonWidth, buttonHeight, hStep, vStep, 1, 1, buttonWidth, buttonHeight
    end
    if columns > numButtons then
        columns = numButtons
    end
    local rows = math.ceil(numButtons / columns)
    local totalWidth = columns * buttonWidth + (columns - 1) * pad
    local totalHeight = rows * buttonHeight + (rows - 1) * pad
    return buttonWidth, buttonHeight, hStep, vStep, columns, rows, totalWidth, totalHeight
end

LayoutMicroButtons = function()
    local menu = _G.DragonUI_MicroButtonBar
    if not menu or not addon.db or not addon.db.profile or not addon.db.profile.micromenu then
        return
    end

    MigrateMicroIconSpacingToPadding()

    local useGrayscale = addon.db.profile.micromenu.grayscale_icons
    local config = addon.db.profile.micromenu[useGrayscale and "grayscale" or "normal"]
    if not config then
        return
    end

    local buttons = CollectPresentMicroButtons()
    local numButtons = #buttons
    if config.invert_order and numButtons > 1 then
        local reversed = {}
        for i = numButtons, 1, -1 do
            reversed[#reversed + 1] = buttons[i]
        end
        buttons = reversed
    end

    local _, _, hStep, vStep, columns, _, totalWidth, totalHeight =
        GetMicroLayoutMetrics(config, useGrayscale, numButtons)

    local inCombat = InCombatLockdown()
    for i = 1, numButtons do
        local button = buttons[i]
        local idx = i - 1
        local x = (idx % columns) * hStep
        local y = MICRO_LAYOUT_BASE_Y + math.floor(idx / columns) * vStep

        if not (inCombat and button:IsProtected()) then
            if button:GetParent() ~= menu then
                button:SetParent(menu)
            end
            local pt, relTo, relPt, curX, curY = button:GetPoint(1)
            if button:GetNumPoints() ~= 1 or pt ~= "BOTTOMLEFT" or relTo ~= menu or relPt ~= "BOTTOMRIGHT"
                or math.abs((curX or 0) - x) > 0.01 or math.abs((curY or 0) - y) > 0.01 then
                button:ClearAllPoints()
                button:SetPoint("BOTTOMLEFT", menu, "BOTTOMRIGHT", x, y)
            end
        end
    end

    local menuScale = config.scale_menu or 1
    local overlayWidth = (totalWidth + 10) * menuScale
    local overlayHeight = (totalHeight + 10) * menuScale
    local menuOffX = -(totalWidth / 2)
    local menuOffY = -(MICRO_LAYOUT_BASE_Y + totalHeight / 2)

    menu.editorOffX = menuOffX
    menu.editorOffY = menuOffY

    if menu.editorFrame and not InCombatLockdown() then
        menu.editorFrame:SetSize(overlayWidth, overlayHeight)
        menu:ClearAllPoints()
        menu:SetPoint("BOTTOMRIGHT", menu.editorFrame, "CENTER", menuOffX, menuOffY)
    end

    RepositionMicroButtonAlerts()
end

-- A client shipping its own micro button can be short a state texture (#473: Whitemane's
-- CollectionsMicroButton has no disabled one), and the getter then returns nil.
local function SetMicroStateTexture(button, getter, setter, path, coords)
    if not (coords and #coords >= 4) then return end
    local tex = button[getter](button)
    if not tex then
        button[setter](button, path)
        tex = button[getter](button)
        if not tex then return end
    end
    tex:SetTexture(coords[5] or path)
    tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    tex:SetAlpha(1)
    tex:SetVertexColor(1, 1, 1, 1)
    if tex.SetDesaturated then
        tex:SetDesaturated(false)
    end
    tex:ClearAllPoints()
    tex:SetAllPoints(button)
end

local function layoutMicroButtons(xOffset)
    MigrateMicroIconSpacingToPadding()

    local useGrayscale = addon.db.profile.micromenu.grayscale_icons
    local configMode = useGrayscale and "grayscale" or "normal"
    local config = addon.db.profile.micromenu[configMode]

    local menuScale = config.scale_menu

    local menu = _G.DragonUI_MicroButtonBar
    if not menu then
        menu = CreateFrame('Frame', 'DragonUI_MicroButtonBar', UIParent)
    end
    menu:SetScale(menuScale)
    menu:SetSize(10, 10)

    local presentButtons = CollectPresentMicroButtons()
    local numButtons = #presentButtons
    local _, _, _, _, _, _, totalWidth, totalHeight =
        GetMicroLayoutMetrics(config, useGrayscale, numButtons)

    local overlayWidth = (totalWidth + 10) * menuScale
    local overlayHeight = (totalHeight + 10) * menuScale

    -- Offsets must stay unscaled: WoW multiplies SetPoint by the frame's own scale.
    local menuOffX = -(totalWidth / 2)
    local menuOffY = -(MICRO_LAYOUT_BASE_Y + totalHeight / 2)

    if not menu.registeredInEditor then
        -- PATTERN: Overlay = position anchor, real UI anchored TO overlay
        -- Same as PlayerFrame, TargetFrame, CastBar, etc.
        local microMenuFrame = addon.CreateUIFrame(overlayWidth, overlayHeight, "MicroMenu")

        -- Position the OVERLAY from saved config or defaults
        local microMenuConfig = addon.db and addon.db.profile.widgets and addon.db.profile.widgets.micromenu
        if microMenuConfig and microMenuConfig.posX and microMenuConfig.posY then
            microMenuFrame:SetPoint(microMenuConfig.anchor or "BOTTOMRIGHT", UIParent,
                microMenuConfig.anchor or "BOTTOMRIGHT",
                microMenuConfig.posX, microMenuConfig.posY)
        else
            microMenuFrame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT",
                xOffset + config.x_position, config.y_position)
        end

        -- Anchor the REAL menu TO the overlay (fixed offset based on button geometry)
        menu:SetParent(UIParent)
        menu:ClearAllPoints()
        menu:SetPoint("BOTTOMRIGHT", microMenuFrame, "CENTER", menuOffX, menuOffY)

        -- Store reference and offsets for re-anchoring
        menu.editorFrame = microMenuFrame
        menu.editorOffX = menuOffX
        menu.editorOffY = menuOffY

        addon:RegisterEditableFrame({
            name = "micromenu",
            frame = microMenuFrame,
            blizzardFrame = menu,
            configPath = {"widgets", "micromenu"},
            module = addon.MicroMenuModule or {},
            onHide = function()
                -- Re-anchor menu when leaving editor mode (overlay may have been dragged)
                menu:ClearAllPoints()
                menu:SetPoint("BOTTOMRIGHT", microMenuFrame, "CENTER",
                    menu.editorOffX or menuOffX, menu.editorOffY or menuOffY)
            end
        })

        menu.registeredInEditor = true
    else
        -- Subsequent calls: re-anchor to existing overlay
        if menu.editorFrame then
            menu:ClearAllPoints()
            menu:SetPoint("BOTTOMRIGHT", menu.editorFrame, "CENTER", menuOffX, menuOffY)
            menu.editorFrame:SetSize(overlayWidth, overlayHeight)
            menu.editorOffX = menuOffX
            menu.editorOffY = menuOffY
        end
    end

    -- Above MainMenuBarArtFrame and main bar background art so micro buttons stay clickable/hoverable.
    menu:EnableMouse(false)
    menu:SetFrameLevel(math.max(MainMenuBar:GetFrameLevel() + 2, 20))

    for i = 1, #MICRO_BUTTONS do
        local button = MICRO_BUTTONS[i]
        if button and not button.dragonUISuppressed then
            local buttonName = button:GetName():gsub('MicroButton', '')
            local name = string.lower(buttonName);
            if name == 'guild' then name = 'socials' end

            CaptureOriginalHandlers(button)

            button:StripOwnTextures()
            CharacterMicroButton:SetDisabledTexture ''

            button:SetParent(menu)

            if useGrayscale then
                button:SetSize(14, 19)
            else
                button:SetSize(32, 40)
            end

            button:SetHitRectInsets(0, 0, 0, 0)

            button:SetFrameLevel(menu:GetFrameLevel() + 2)
            button:EnableMouse(true)
            button:Show()

            local isCharacterButton = (buttonName == "Character")
            local isPVPButton = (buttonName == "PVP")

            local upCoords = not isCharacterButton and not isPVPButton and GetColoredTextureCoords(name, "Up") or nil
            local shouldUseGrayscale = useGrayscale or (not isPVPButton and not upCoords and not isCharacterButton)

            if shouldUseGrayscale then
                -- Grayscale icons
                local normalTexture = button:GetNormalTexture()
                local pushedTexture = button:GetPushedTexture()
                local disabledTexture = button:GetDisabledTexture()
                local highlightTexture = button:GetHighlightTexture()

                -- Ensure colored-only backgrounds do not bleed into grayscale mode.
                if button.DragonUIBackground then
                    button.DragonUIBackground:Hide()
                end
                if button.DragonUIBackgroundPushed then
                    button.DragonUIBackgroundPushed:Hide()
                end
                if button.DragonUIHover then
                    button.DragonUIHover:Hide()
                end

                local grayscaleName = name
                if grayscaleName == 'companions' then
                    grayscaleName = 'collections'
                elseif grayscaleName == 'ej' then
                    grayscaleName = 'questlog'
                elseif grayscaleName == 'store' then
                    grayscaleName = 'mainmenu'
                elseif grayscaleName == 'mainmenu' and not hasSeparateHelpButton then
                    grayscaleName = 'help'
                end

                if normalTexture then
                    normalTexture:SetAtlasTexture('ui-hud-micromenu-' .. grayscaleName .. '-up-2x')
                end
                if pushedTexture then
                    pushedTexture:SetAtlasTexture('ui-hud-micromenu-' .. grayscaleName .. '-down-2x')
                end
                if disabledTexture then
                    disabledTexture:SetAtlasTexture('ui-hud-micromenu-' .. grayscaleName .. '-disabled-2x')
                end
                if highlightTexture then
                    highlightTexture:SetAtlasTexture('ui-hud-micromenu-' .. grayscaleName .. '-mouseover-2x')
                end
            elseif isPVPButton then
                SetupPVPButton(button)
            elseif isCharacterButton then
                SetupCharacterButton(button)
            else
                -- Colored icons
                local microTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'

                local downCoords = GetColoredTextureCoords(name, "Down")
                local disabledCoords = GetColoredTextureCoords(name, "Disabled")
                local mouseoverCoords = GetColoredTextureCoords(name, "Mouseover")

                SetMicroStateTexture(button, 'GetNormalTexture', 'SetNormalTexture', microTexture, upCoords)
                SetMicroStateTexture(button, 'GetPushedTexture', 'SetPushedTexture', microTexture, downCoords)
                SetMicroStateTexture(button, 'GetDisabledTexture', 'SetDisabledTexture', microTexture, disabledCoords)
                SetMicroStateTexture(button, 'GetHighlightTexture', 'SetHighlightTexture', microTexture, mouseoverCoords)

                -- Add/update background (colored mode only)
                if not button.DragonUIBackground then
                    local backgroundTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
                    local dx, dy = -1, 1
                    local offX, offY = button:GetPushedTextOffset()
                    local sizeX, sizeY = button:GetSize()

                    -- Use anonymous textures; named globals collide across buttons.
                    local bg = button:CreateTexture(nil, 'BACKGROUND')
                    bg:SetTexture(backgroundTexture)
                    bg:SetSize(sizeX, sizeY + 1)
                    bg:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
                    bg:SetPoint('CENTER', dx, dy)
                    button.DragonUIBackground = bg

                    local bgPushed = button:CreateTexture(nil, 'BACKGROUND')
                    bgPushed:SetTexture(backgroundTexture)
                    bgPushed:SetSize(sizeX, sizeY + 1)
                    bgPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
                    bgPushed:SetPoint('CENTER', dx + offX, dy + offY)
                    bgPushed:Hide()
                    button.DragonUIBackgroundPushed = bgPushed

                    local pushedNow = button:GetButtonState() == "PUSHED"
                    button.dragonUIState = {
                        pushed = pushedNow
                    }
                    button.dragonUILastState = pushedNow
                    -- Panel-open state from SetButtonState; mouse-hold is transient on the C side.
                    button.dragonUIPanelPushed = pushedNow

                    button.HandleDragonUIState = function()
                        if button == _G.GuildMicroButton then
                            UpdateGuildMicroButtonVisuals()
                            return
                        end
                        local state = button.dragonUIState
                        local hlTex = button:GetHighlightTexture()
                        if state and state.pushed then
                            button.DragonUIBackground:Hide()
                            button.DragonUIBackgroundPushed:Show()
                            if hlTex then
                                hlTex:ClearAllPoints()
                                hlTex:SetPoint('TOPLEFT', button, 'TOPLEFT', offX, offY)
                                hlTex:SetPoint('BOTTOMRIGHT', button, 'BOTTOMRIGHT', offX, offY)
                            end
                        else
                            button.DragonUIBackground:Show()
                            button.DragonUIBackgroundPushed:Hide()
                            if hlTex then
                                hlTex:ClearAllPoints()
                                hlTex:SetAllPoints(button)
                            end
                        end
                    end
                    button.HandleDragonUIState()

                    -- MainMenu Blizzard OnUpdate must keep running; re-skin only if art drifts.
                    local origOnUpdate = button:GetScript('OnUpdate')
                    if buttonName == "MainMenu" and origOnUpdate then
                        local normalTexture = button:GetNormalTexture()
                        local guardPath = normalTexture and normalTexture:GetTexture()

                        local function ReapplyColoredArt(self)
                            local nt = self:GetNormalTexture()
                            if nt and upCoords then
                                nt:SetTexture(microTexture)
                                nt:SetTexCoord(upCoords[1], upCoords[2], upCoords[3], upCoords[4])
                                guardPath = nt:GetTexture()
                            end
                            local pt = self:GetPushedTexture()
                            if pt and downCoords then
                                pt:SetTexture(microTexture)
                                pt:SetTexCoord(downCoords[1], downCoords[2], downCoords[3], downCoords[4])
                            end
                            local dt = self:GetDisabledTexture()
                            if dt and disabledCoords then
                                dt:SetTexture(microTexture)
                                dt:SetTexCoord(disabledCoords[1], disabledCoords[2], disabledCoords[3], disabledCoords[4])
                            end
                            local ht = self:GetHighlightTexture()
                            if ht and mouseoverCoords then
                                ht:SetTexture(microTexture)
                                ht:SetTexCoord(mouseoverCoords[1], mouseoverCoords[2], mouseoverCoords[3], mouseoverCoords[4])
                            end
                        end

                        button:SetScript('OnUpdate', function(self, elapsed)
                            origOnUpdate(self, elapsed)

                            local nt = self:GetNormalTexture()
                            if not guardPath or not nt or nt:GetTexture() ~= guardPath then
                                ReapplyColoredArt(self)
                            end
                        end)
                    end

                    if not button.DragonUIStateHooks then
                        button:HookScript("OnMouseDown", function(self)
                            if not (self.IsEnabled and self:IsEnabled()) then
                                return
                            end
                            ApplyMicroButtonPushed(self, true)
                        end)
                        button:HookScript("OnMouseUp", function(self)
                            ApplyMicroButtonPushed(self, self.dragonUIPanelPushed and true or false)
                        end)
                        button.DragonUIStateHooks = true
                    end

                    if not button.DragonUISetButtonStateHooked then
                        hooksecurefunc(button, "SetButtonState", function(self, state)
                            self.dragonUIPanelPushed = (state == "PUSHED")
                            ApplyMicroButtonPushed(self, self.dragonUIPanelPushed)
                        end)
                        button.DragonUISetButtonStateHooked = true
                    end
                else
                    -- Re-apply size/position/visibility in case a late Blizzard pass altered regions.
                    local backgroundTexture = 'Interface\\AddOns\\DragonUI\\Textures\\Micromenu\\uimicromenu2x'
                    local dx, dy = -1, 1
                    local offX, offY = button:GetPushedTextOffset()
                    local sizeX, sizeY = button:GetSize()
                    button.DragonUIBackground:SetTexture(backgroundTexture)
                    button.DragonUIBackground:SetTexCoord(0.0654297, 0.12793, 0.330078, 0.490234)
                    button.DragonUIBackground:ClearAllPoints()
                    button.DragonUIBackground:SetPoint('CENTER', dx, dy)
                    button.DragonUIBackground:SetSize(sizeX, sizeY + 1)
                    button.DragonUIBackground:Show()

                    button.DragonUIBackgroundPushed:SetTexture(backgroundTexture)
                    button.DragonUIBackgroundPushed:SetTexCoord(0.0654297, 0.12793, 0.494141, 0.654297)
                    button.DragonUIBackgroundPushed:ClearAllPoints()
                    button.DragonUIBackgroundPushed:SetPoint('CENTER', dx + offX, dy + offY)
                    button.DragonUIBackgroundPushed:SetSize(sizeX, sizeY + 1)
                    if button.dragonUIState and button.dragonUIState.pushed then
                        button.DragonUIBackground:Hide()
                        button.DragonUIBackgroundPushed:Show()
                    else
                        button.DragonUIBackgroundPushed:Hide()
                    end
                end
            end

            local highlightTexture = button:GetHighlightTexture()
            if highlightTexture then
                highlightTexture:SetBlendMode('ADD')
                highlightTexture:SetAlpha(1)
            end

            button:EnableMouse(true)

            if not button.DragonUIEnableHooks then
                hooksecurefunc(button, "Enable", SyncSingleMicroButtonEnabledVisual)
                hooksecurefunc(button, "Disable", SyncSingleMicroButtonEnabledVisual)
                button.DragonUIEnableHooks = true
            end

            if buttonName ~= "Character" then
                RestoreOriginalHandlers(button)
            end
        end
    end
    LayoutMicroButtons()
    UpdateCharacterPortraitVisibility()
    UpdateGuildMicroButtonVisuals()
    SyncMicroButtonEnabledVisuals()

    -- Latency strip on HelpMicroButton (3.3.5a) or MainMenuMicroButton (5.4.8): green / yellow / red from GetNetStats.
    local showLatency = addon.db.profile.micromenu.show_latency_indicator
    local latencyAnchor = hasSeparateHelpButton and HelpMicroButton or _G.MainMenuMicroButton
    if showLatency and latencyAnchor then
        if not MicromenuModule.frames.latencyIndicator then
            local latencyBar = CreateFrame("StatusBar", "DragonUIPerformanceBar", latencyAnchor)

            latencyBar:SetStatusBarTexture(addon._dir .. "Micromenu\\ui-mainmenubar-performancebar")
            latencyBar:SetStatusBarColor(0, 1, 0)
            latencyBar:GetStatusBarTexture():SetBlendMode("ADD")
            latencyBar:GetStatusBarTexture():SetDrawLayer("OVERLAY")

            latencyBar:EnableMouse(true)
            latencyBar:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                local _, _, latencyHome, latencyWorld = GetNetStats()
                local latency = math.max(latencyHome or 0, latencyWorld or 0)
                GameTooltip:AddLine(L and L["Network"] or "Network", 1, 1, 1)
                GameTooltip:AddDoubleLine(L and L["Latency"] or "Latency", latency .. " ms", 1, 1, 1, 1, 1, 0)
                GameTooltip:Show()
            end)
            latencyBar:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)

            local function UpdateLatencyColor(self)
                local _, _, latencyHome, latencyWorld = GetNetStats()
                local latency = math.max(latencyHome or 0, latencyWorld or 0)
                if latency > PERFORMANCEBAR_MEDIUM_LATENCY then
                    self:SetStatusBarColor(1, 0, 0)
                elseif latency > PERFORMANCEBAR_LOW_LATENCY then
                    self:SetStatusBarColor(1, 1, 0)
                else
                    self:SetStatusBarColor(0, 1, 0)
                end
            end

            latencyBar:SetScript("OnShow", function(self)
                UpdateLatencyColor(self)
                if not self.duiLatencyTimer and addon.core then
                    self.duiLatencyTimer = addon.core:ScheduleRepeatingTimer(UpdateLatencyColor,
                        PERFORMANCEBAR_UPDATE_INTERVAL or 10, self)
                end
            end)
            latencyBar:SetScript("OnHide", function(self)
                if self.duiLatencyTimer and addon.core then
                    addon.core:CancelTimer(self.duiLatencyTimer, true)
                    self.duiLatencyTimer = nil
                end
            end)

            -- Created shown; Hide so the Show() below fires OnShow and starts the timer.
            latencyBar:Hide()

            MicromenuModule.frames.latencyIndicator = latencyBar
        end

        local bar = MicromenuModule.frames.latencyIndicator
        bar:SetParent(latencyAnchor)
        bar:SetFrameStrata(latencyAnchor:GetFrameStrata())
        bar:SetFrameLevel(math.max(1, latencyAnchor:GetFrameLevel() - 1))

        local barW, barH, offX, offY
        if useGrayscale then
            barW, barH = 13, 36
            offX, offY = 0, -3
        else
            barW, barH = 22, 60
            offX, offY = 1, -6.5
        end

        bar:ClearAllPoints()
        bar:SetSize(barW, barH)
        bar:SetPoint("BOTTOM", latencyAnchor, "BOTTOM", offX, offY)
        -- Only rows 57-59 (x 4-27) of the 32x64 art are drawn; the rest must not catch hovers.
        bar:SetHitRectInsets(barW * 4 / 32, barW * 4 / 32, barH * 57 / 64, barH * 4 / 64)

        bar:Show()
    elseif MicromenuModule.frames.latencyIndicator then
        MicromenuModule.frames.latencyIndicator:Hide()
    end
end

function addon.RefreshBagsPosition()
    if not _G.DragonUI_BagButtonBar then
        return
    end

    local scale = addon.db and addon.db.profile and addon.db.profile.bags and addon.db.profile.bags.scale
    if scale then
        _G.DragonUI_BagButtonBar:SetScale(scale)
        MainMenuBarBackpackButton:SetScale(scale)
    end

    local frameInfo = addon:GetEditableFrameInfo("bagsbar")
    if frameInfo then addon.SetEditorBoxScale(frameInfo.frame, scale or 1, "RIGHT") end
    if frameInfo and frameInfo.frame then
        -- Apply position from database or use default
        local bagsConfig = addon.db and addon.db.profile.widgets and addon.db.profile.widgets.bagsbar
        if bagsConfig and bagsConfig.anchor then
            frameInfo.frame:ClearAllPoints()
            frameInfo.frame:SetPoint(bagsConfig.anchor or "BOTTOMRIGHT", UIParent,
                bagsConfig.anchor or "BOTTOMRIGHT", bagsConfig.posX or -3, bagsConfig.posY or 45)
        else
            frameInfo.frame:ClearAllPoints()
            frameInfo.frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -3, 45)
        end

        -- Ensure bags follow the container — backpack flush to the
        -- RIGHT edge, all other bags chain leftward from it.
        MainMenuBarBackpackButton:ClearAllPoints()
        MainMenuBarBackpackButton:SetPoint("RIGHT", frameInfo.frame, "RIGHT", 0, 0)
    else
        -- Fallback to previous method if no container
        if not addon.db or not addon.db.profile or not addon.db.profile.bags then
            return
        end

        local bagsConfig = addon.db.profile.bags
        _G.DragonUI_BagButtonBar:SetScale(bagsConfig.scale)

        local originalSetPoint = MainMenuBarBackpackButton.SetPoint
        if MainMenuBarBackpackButton.SetPoint == addon._noop then
            MainMenuBarBackpackButton.SetPoint = UIParent.SetPoint
        end

        MainMenuBarBackpackButton:ClearAllPoints()
        MainMenuBarBackpackButton:SetPoint('BOTTOMRIGHT', UIParent, 'BOTTOMRIGHT', bagsConfig.x_position,
            bagsConfig.y_position)

        if originalSetPoint == addon._noop then
            MainMenuBarBackpackButton.SetPoint = originalSetPoint
        end
    end
end

function addon.RefreshMicromenuVehicle()
    if not _G.DragonUI_MicroButtonBar then
        return
    end

    if InCombatLockdown() then
        if addon.CombatQueue then
            addon.CombatQueue:Add("micromenu_refresh_vehicle", addon.RefreshMicromenuVehicle)
        end
        return
    end

    if addon.db.profile.micromenu.hide_on_vehicle then
        RegisterStateDriver(_G.DragonUI_MicroButtonBar, 'visibility', '[vehicleui] hide;show')
    else
        UnregisterStateDriver(_G.DragonUI_MicroButtonBar, 'visibility')
    end
end

function addon.RefreshBagsVehicle()
    if not _G.DragonUI_BagButtonBar then
        return
    end

    if InCombatLockdown() then
        if addon.CombatQueue then
            addon.CombatQueue:Add("micromenu_refresh_bags_vehicle", addon.RefreshBagsVehicle)
        end
        return
    end

    if addon.db.profile.micromenu.hide_on_vehicle then
        RegisterStateDriver(_G.DragonUI_BagButtonBar, 'visibility', '[vehicleui] hide;show')
    else
        UnregisterStateDriver(_G.DragonUI_BagButtonBar, 'visibility')
    end
end

function addon.RefreshMicromenu()
if not addon.db or not addon.db.profile or not addon.db.profile.micromenu then
    return
end

if not _G.DragonUI_MicroButtonBar then
    return
end

local useGrayscale = addon.db.profile.micromenu.grayscale_icons
local configMode = useGrayscale and "grayscale" or "normal"
local config = addon.db.profile.micromenu[configMode]

-- Scale only: the editor overlay owns the position.
_G.DragonUI_MicroButtonBar:SetScale(config.scale_menu)

LayoutMicroButtons()

addon.RefreshMicromenuVehicle()
UpdateCharacterPortraitVisibility()
UpdateGuildMicroButtonVisuals()
SyncMicroButtonEnabledVisuals()
end

-- For a button switched back on while playing: RefreshMicromenu only re-places, it never skins.
function addon.RefreshMicromenuButtons()
    if not MicromenuModule.applied or not IsModuleEnabled() or not _G.DragonUI_MicroButtonBar then
        return
    end
    layoutMicroButtons(HasCollectionsButton() and -180 or -166)
    addon.RefreshMicromenu()
end

function addon.RefreshBags()
    if not _G.DragonUI_BagButtonBar then
        return
    end

    addon.RefreshBagsPosition();

    if MainMenuMicroButtonMixin.bagbuttons_refresh then
        MainMenuMicroButtonMixin:bagbuttons_refresh();
    end

    local arrow = addon.BagsToggle
    if arrow then
        local folded = GetBagCollapseState()
        arrow:PaintFold(folded)
        arrow:SetChecked(folded and true or nil)
    end

    MainMenuMicroButtonMixin:bagbuttons_reposition()
    addon.RefreshBagsVehicle();
end

local function ApplyLFGFrameStyle()
    if not MiniMapLFGFrame then return end
    if MiniMapLFGFrameIcon then MiniMapLFGFrameIcon:SetScale(1.5) end
    if MiniMapLFGFrameBorder then MiniMapLFGFrameBorder:SetTexture(nil) end
    if MiniMapLFGFrame.eye and MiniMapLFGFrame.eye.texture then
        MiniMapLFGFrame.eye.texture:SetTexture(addon._dir .. 'Micromenu\\uigroupfinderflipbookeye.tga')
    end
end

local function ReanchorLFDStatus()
    if not LFDSearchStatus or not MiniMapLFGFrame then
        return
    end
    local point, relativePoint, xOff, yOff = GetLFDStatusAnchorSpec(GetLFGTooltipPosition())
    LFDSearchStatus:ClearAllPoints()
    LFDSearchStatus:SetPoint(point, MiniMapLFGFrame, relativePoint, xOff, yOff)
end

local function ApplyMicromenuSystem()
    if MicromenuModule.applied or not IsModuleEnabled() then
        return
    end

    -- Store original states first
    StoreOriginalMicroButtonStates()

    -- Debounced: a burst of cleanup requests collapses into one pass at the earliest requested time.
    hideFramesScheduler = CreateFrame("Frame")

    _G.DragonUI_BagButtonBar = CreateFrame('Frame', 'DragonUI_BagButtonBar', UIParent);
    bagsBar = _G.DragonUI_BagButtonBar;
    if KeyRingButton and _G.CharacterBag3Slot then KeyRingButton:SetParent(_G.CharacterBag3Slot) end

    local foldToggle = addon.BagsToggle
        or CreateFrame("CheckButton", "DragonUI_BagsToggle", MainMenuBarBackpackButton)
    addon.BagsToggle = foldToggle
    foldToggle:SetSize(12, 18)
    foldToggle:ClearAllPoints()
    foldToggle:SetPoint("RIGHT", MainMenuBarBackpackButton, "LEFT", 0, -2)
    foldToggle:SetFrameLevel(MainMenuBarBackpackButton:GetFrameLevel() + 2)
    foldToggle:RegisterForClicks("LeftButtonUp")

    -- On 5.4.8, Set*Texture("") clears the texture so Get*Texture() returns nil; create explicit textures.
    local normalTex = foldToggle:GetNormalTexture() or foldToggle:CreateTexture(nil, "ARTWORK")
    normalTex:SetAllPoints(foldToggle)
    foldToggle:SetNormalTexture(normalTex)

    local pushedTex = foldToggle:GetPushedTexture() or foldToggle:CreateTexture(nil, "ARTWORK")
    pushedTex:SetAllPoints(foldToggle)
    foldToggle:SetPushedTexture(pushedTex)

    local highlightTex = foldToggle:GetHighlightTexture() or foldToggle:CreateTexture(nil, "HIGHLIGHT")
    highlightTex:SetAllPoints(foldToggle)
    highlightTex:SetBlendMode("ADD")
    foldToggle:SetHighlightTexture(highlightTex)

    local foldFaces = { normalTex, pushedTex, highlightTex }
    function foldToggle:PaintFold(folded)
        local atlas = folded and "bag-arrow-2x" or "bag-arrow-invert-2x"
        for _, face in ipairs(foldFaces) do
            face:SetAtlasTexture(atlas)
        end
    end

    local initialFolded = GetBagCollapseState() and true or false
    foldToggle:PaintFold(initialFolded)
    foldToggle:SetChecked(initialFolded and true or nil)
    foldToggle:Show()

    -- A CheckButton flips its checked state before OnClick runs, so GetChecked is the new state.
    foldToggle:SetScript("OnClick", function(self)
        local folded = self:GetChecked() and true or false
        self:PaintFold(folded)
        SetBagCollapseState(folded)
        MainMenuMicroButtonMixin:bagbuttons_reposition()
        if not folded then
            UpdateBagSlotAlpha()
            ScheduleBagSlotIconRefreshes()
        end
    end)

    -- LFG Frame customization

    ApplyLFGFrameStyle()

    -- Keep Blizzard's LFD status text/layout ownership intact. We only
    -- re-anchor around the eye and avoid reparenting to prevent text regressions.

    addon.ReanchorLFDSearchStatus = ReanchorLFDStatus

    ReanchorLFDStatus()
    if not MicromenuModule.hooks.LFDSearchStatus_Update and _G.LFDSearchStatus_Update then
        hooksecurefunc("LFDSearchStatus_Update", ReanchorLFDStatus)
        MicromenuModule.hooks.LFDSearchStatus_Update = true
    end

    RepositionMicroButtonAlerts()
    if not MicromenuModule.hooks.MainMenuMicroButton_ShowAlert and _G.MainMenuMicroButton_ShowAlert then
        hooksecurefunc("MainMenuMicroButton_ShowAlert", function(alert)
            if not MicromenuModule.applied or not IsModuleEnabled() then return end
            for i = 1, #MICRO_BUTTON_ALERTS do
                local entry = MICRO_BUTTON_ALERTS[i]
                if _G[entry.alert] == alert and _G[entry.button] then
                    PositionMicroButtonAlert(alert, _G[entry.button])
                    return
                end
            end
        end)
        MicromenuModule.hooks.MainMenuMicroButton_ShowAlert = true
    end

    -- ============================================================================
    -- EVENT HANDLERS
    -- ============================================================================

    local bagRefreshPending = false
    local function QueueBagIconRefresh()
        RefreshBagSlotIcons()
        UpdateBagSlotAlpha()
        if not bagRefreshPending and addon.core and addon.core.ScheduleTimer then
            bagRefreshPending = true
            addon.core:ScheduleTimer(function()
                bagRefreshPending = false
                if IsModuleEnabled() then
                    RefreshBagSlotIcons()
                    UpdateBagSlotAlpha()
                end
            end, 0.15)
        end
    end

    addon.package:Subscribe(function(_, eventName)
        if not IsModuleEnabled() then return end
        if eventName == "BAG_UPDATE" then
            SyncKeyRingToKeys()
            RefreshBagSlotIcons()
            UpdateBagSlotAlpha()
        end
    end, "BAG_UPDATE")

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        RefreshBagSlotIcons()
        UpdateBagSlotAlpha()
    end, "BAG_UPDATE_DELAYED")

    addon.package:Subscribe(function(_, _, unit)
        if not IsModuleEnabled() then return end
        if unit == "player" then
            QueueBagIconRefresh()
        end
    end, "UNIT_INVENTORY_CHANGED")

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        -- Auto-equipping a looted bag into an empty bag slot fires ITEM_PUSH.
        QueueBagIconRefresh()
    end, "ITEM_PUSH")

    addon.package:Subscribe(function(_, _, bagOrSlot, slot)
        if not IsModuleEnabled() then return end
        -- ITEM_LOCK_CHANGED fires with (inventorySlot, nil) when dragging/dropping equipped bags.
        if slot == nil and bagOrSlot and bagOrSlot >= ContainerIDToInventoryID(1) and bagOrSlot <= ContainerIDToInventoryID(4) then
            RefreshBagSlotIcons()
            UpdateBagSlotAlpha()
        end
    end, "ITEM_LOCK_CHANGED")

    -- The Collections button takes the eleventh slot, so the strip starts further left.
    local function ResolveMicroStripOffset()
        if not HasCollectionsButton() then
            return -166
        end
        local collections = _G.CollectionsMicroButton
        if collections then
            collections:UnregisterEvent("UPDATE_BINDINGS")
        end
        return -180
    end

    local microStateSyncPending = false
    local function QueueMicroButtonStateSync(forceBlizzardUpdate)
        SyncMicroButtonEnabledVisuals()
        if not microStateSyncPending and addon.core and addon.core.ScheduleTimer then
            microStateSyncPending = true
            addon.core:ScheduleTimer(function()
                microStateSyncPending = false
                if not MicromenuModule.applied or not IsModuleEnabled() then
                    return
                end
                if forceBlizzardUpdate and UpdateMicroButtons and not InCombatLockdown() then
                    UpdateMicroButtons()
                end
                SyncMicroButtonEnabledVisuals()
            end, forceBlizzardUpdate and 0.15 or 0.05)
        end
    end

    addon.package:Subscribe(function(self, event)
        if not IsModuleEnabled() then return end

        ScheduleBagSlotIconRefreshes()

        if KeyRingButton and HasKey and HasKey() then
            KeyRingButton:Show()
        end

        HideUnwantedBagFrames()
        QueueMicroButtonStateSync(false)
    end, 'PLAYER_ENTERING_WORLD');

    -- On PLAYER_LEVEL_UP, UnitLevel("player") still returns the previous level inside
    -- the event callback, so trigger a short delayed UpdateMicroButtons + visual sync
    -- so newly unlocked buttons (Talent @ 10, PVP @ 10, LFD @ 15) update immediately.
    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        QueueMicroButtonStateSync(true)
    end, 'PLAYER_LEVEL_UP')

    addon.package:Subscribe(function(_, _, unit)
        if not IsModuleEnabled() then return end
        if unit == "player" then
            QueueMicroButtonStateSync(false)
        end
    end, 'UNIT_LEVEL')

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        QueueMicroButtonStateSync(false)
    end, 'PLAYER_TALENT_UPDATE')

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        QueueMicroButtonStateSync(false)
    end, 'PLAYER_SPECIALIZATION_CHANGED')

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        QueueMicroButtonStateSync(false)
    end, 'ACHIEVEMENT_EARNED')

    addon.package:Subscribe(function()
        if not IsModuleEnabled() then return end
        local useGrayscale = addon.db and addon.db.profile and addon.db.profile.micromenu
            and addon.db.profile.micromenu.grayscale_icons
        if _G.PVPMicroButton and not useGrayscale then
            SetupPVPButton(_G.PVPMicroButton)
        end
        QueueMicroButtonStateSync(true)
    end, 'NEUTRAL_FACTION_SELECT_RESULT')

    addon.package:Subscribe(function()
        local xOffset = ResolveMicroStripOffset()

        layoutMicroButtons(xOffset);

        if addon.RefreshBags then
            addon.RefreshBags();
        end

        addon.core:ScheduleTimer(function()
            -- Check if frames need to be registered
            if _G.DragonUI_MicroButtonBar and not _G.DragonUI_MicroButtonBar.registeredInEditor then
                -- Force re-setup to register frames
                layoutMicroButtons(xOffset)
            end

            if _G.DragonUI_BagButtonBar and not _G.DragonUI_BagButtonBar.registeredInEditor then
                -- Force bags setup
                if MainMenuMicroButtonMixin.SetupBagButtons then
                    MainMenuMicroButtonMixin:SetupBagButtons()
                end
            end
        end, 0.5)
    end, 'PLAYER_LOGIN');

    -- Mark as applied
    MicromenuModule.applied = true

    -- Execute setup immediately only after login; pre-login passes can produce transient bad geometry.
    if IsLoggedIn() then
        local xOffset = ResolveMicroStripOffset()

        layoutMicroButtons(xOffset)

        if MainMenuMicroButtonMixin.SetupBagButtons then
            MainMenuMicroButtonMixin:SetupBagButtons()
        end

        if addon.RefreshBags then
            addon.RefreshBags()
        end

        if addon.RefreshMicromenu then
            addon.RefreshMicromenu()
        end

        -- Late stabilization pass for startup race conditions.
        addon.core:ScheduleTimer(function()
            if IsModuleEnabled() then
                layoutMicroButtons(xOffset)
                if addon.RefreshMicromenu then addon.RefreshMicromenu() end
                if addon.RefreshBags then addon.RefreshBags() end
            end
        end, 0.2)
    end

    -- Setup all hooks
    if not MicromenuModule.hooks.MiniMapLFG_UpdateIsShown and _G.MiniMapLFG_UpdateIsShown then
        MicromenuModule.hooks.MiniMapLFG_UpdateIsShown = true
        hooksecurefunc('MiniMapLFG_UpdateIsShown', function()
            if IsModuleEnabled() then
                ApplyLFGFrameStyle()
            end
        end)
    end

    if not MicromenuModule.hooks.PaperDollItemSlotButton_Update and _G.PaperDollItemSlotButton_Update then
        MicromenuModule.hooks.PaperDollItemSlotButton_Update = true
        hooksecurefunc('PaperDollItemSlotButton_Update', function(slotButton)
            if IsModuleEnabled() and bagslotLookup[slotButton] then
                UpdateBagSlotAlpha()
            end
        end)
    end

    addon.package:Subscribe(function(self, event, slotID)
        if not IsModuleEnabled() then return end

        -- Bag slot swaps (equipped container changes) must refresh icons explicitly.
        -- Container 0 is the backpack (no inventory slot); equipped bags are 1-4.
        if slotID and slotID >= ContainerIDToInventoryID(1) and slotID <= ContainerIDToInventoryID(4) then
            RefreshBagSlotIcons()
            UpdateBagSlotAlpha()
            HideUnwantedBagFrames()
        end
    end, 'PLAYER_EQUIPMENT_CHANGED')
end

-- ============================================================================
-- PUBLIC API
-- ============================================================================

-- Found by the registry, which still keeps micromenu running until a reload (its restore leaves art behind).
addon.RestoreMicromenuSystem = RestoreMicromenuSystem

function addon.RefreshMicromenuSystem()
    if IsModuleEnabled() then
        if not MicromenuModule.applied then
            ApplyMicromenuSystem()
        end
        -- Refresh settings if already applied
        if addon.RefreshMicromenu then
            addon.RefreshMicromenu()
        end
        if addon.RefreshBags then
            addon.RefreshBags()
        end
    else
        if addon:ShouldDeferModuleDisable("micromenu", MicromenuModule) then
            return
        end
        RestoreMicromenuSystem()
    end
end

-- Keep all the existing refresh functions as they are
-- They will only work when the module is enabled
-- ============================================================================
-- Function to load default widget settings
-- ============================================================================

local function LoadDefaultWidgetSettings()
    -- Ensure widget configuration exists
    if not addon.db.profile.widgets then
        addon.db.profile.widgets = {}
    end

    if not addon.db.profile.widgets.micromenu then
        -- Calculate default position based on current configuration
        local useGrayscale = addon.db.profile.micromenu and addon.db.profile.micromenu.grayscale_icons
        local configMode = useGrayscale and "grayscale" or "normal"
        local config = addon.db.profile.micromenu and addon.db.profile.micromenu[configMode]

        if config then
            local xOffset = HasCollectionsButton() and -180 or -166
            addon.db.profile.widgets.micromenu = {
                anchor = "BOTTOMRIGHT",
                posX = xOffset + config.x_position,
                posY = config.y_position
            }
        else
            -- Absolute fallback
            addon.db.profile.widgets.micromenu = {
                anchor = "BOTTOMRIGHT",
                posX = -166,
                posY = 4
            }
        end
    end
end
-- ============================================================================
-- INITIALIZATION
-- ============================================================================

local function Initialize()
    if MicromenuModule.initialized then
        return
    end

    -- Ensure default widget coordinates exist before module setup runs.
    LoadDefaultWidgetSettings()

    -- Only apply if module is enabled
    if IsModuleEnabled() then
        -- Wait for PLAYER_LOGIN to apply system
        addon.package:Subscribe(function()
            ApplyMicromenuSystem()
        end, 'PLAYER_LOGIN')
    end

    MicromenuModule.initialized = true
end

-- Auto-initialize when addon loads
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("ADDON_LOADED")
initFrame:SetScript("OnEvent", function(self, event, addonName)
    if addonName == "DragonUI" then
        Initialize()
        self:UnregisterAllEvents()
    end
end)
