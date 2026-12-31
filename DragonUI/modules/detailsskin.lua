-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- Retail-style theme for Details! Damage Meter (adapted from DragonUI_NewEra for MoP 5.4.8).

local addon = select(2, ...)
local L = addon.L or setmetatable({}, { __index = function(_, k) return k end })

local DS = {}
addon.DetailsSkin = DS

local IS_MOP = (select(4, GetBuildInfo()) or 0) >= 50000
local SKIN_NAME = "DragonUI"

local ART    = [[Interface\AddOns\DragonUI\Textures\DetailsSkin\]]
local HEADER = ART .. "7499559-dm-header"
local PANEL  = ART .. "7499559-dm-panel-bg"
local BAR    = ART .. "6704514-dm-bar-fill"
local BAR_BG = ART .. "7499559-dm-bar-shadowbg"

local MEDIA_HEADER = "DragonUI Meter Header"
local MEDIA_PANEL  = "DragonUI Meter Panel"
local MEDIA_BAR    = "DragonUI Meter Bar"
local MEDIA_BAR_BG = "DragonUI Meter Bar BG"

local HEADER_H = 24
local ART_ROWS, ART_BAR_TOP, ART_BAR_END = 32, 1, 27
local BAR_CENTRE_Y = HEADER_H * (ART_BAR_TOP + ART_BAR_END) / 2 / ART_ROWS + 3.5
local HEADER_OVERHANG = 4

local ROW_INSET_X    = 4
local BALL_INNER_X   = 21
local BALL_R_INNER_X = 32
local ICON_SIZE      = 16
local TITLE_SIZE     = 13
local floor = math.floor

local function getDetails()
    local D = _G._detalhes or _G.Details
    if D and type(D.InstallSkin) == "function" and type(D.skins) == "table" then
        return D
    end
    return nil
end

function DS.IsDetailsLoaded()
    return (IsAddOnLoaded and IsAddOnLoaded("Details")) or (getDetails() ~= nil)
end

local function ensureDB()
    if not (addon.db and addon.db.profile) then return nil end
    addon.db.profile.modules = addon.db.profile.modules or {}
    if type(addon.db.profile.modules.detailsskin) ~= "table" then
        addon.db.profile.modules.detailsskin = {}
    end
    return addon.db.profile.modules.detailsskin
end

function DS.SetChosen(v)
    local t = ensureDB()
    if t then
        t.chosen = v and true or false
    end
end

function DS.IsChosen()
    local t = addon.db and addon.db.profile and addon.db.profile.modules and addon.db.profile.modules.detailsskin
    return (type(t) == "table" and t.chosen) and true or false
end

local function registerMedia()
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not (LSM and LSM.Register) then return false end
    pcall(LSM.Register, LSM, "statusbar", MEDIA_HEADER, HEADER .. ".blp")
    pcall(LSM.Register, LSM, "statusbar", MEDIA_PANEL,  PANEL  .. ".blp")
    pcall(LSM.Register, LSM, "statusbar", MEDIA_BAR,    BAR    .. ".blp")
    pcall(LSM.Register, LSM, "statusbar", MEDIA_BAR_BG, BAR_BG .. ".blp")
    return true
end

local HEADER_PIECES = { "ball", "emenda", "ball_r", "top_bg" }

local function setDetailsHeaderShown(inst, shown)
    local cab = inst and inst.baseframe and inst.baseframe.cabecalho
    if not cab then return end
    local saved = inst._duiSavedHeader
    if shown then
        if not saved then return end
        for _, key in ipairs(HEADER_PIECES) do
            local piece = cab[key]
            if piece and saved[key] ~= nil then
                if saved[key] then piece:Show() else piece:Hide() end
            end
        end
        inst._duiSavedHeader = nil
    else
        if saved then return end
        saved = {}
        for _, key in ipairs(HEADER_PIECES) do
            local piece = cab[key]
            if piece then
                saved[key] = (piece.IsShown and piece:IsShown()) and true or false
                piece:Hide()
            end
        end
        inst._duiSavedHeader = saved
    end
end

function DS.DecorateWindow(inst)
    local base = inst and inst.baseframe
    if not (base and base.CreateTexture) then return end
    local hdr = base._duiMeterHeader
    if not hdr then
        hdr = base:CreateTexture(nil, "OVERLAY")
        base._duiMeterHeader = hdr
    end
    hdr:SetTexture(HEADER .. ".blp")
    hdr:ClearAllPoints()
    hdr:SetPoint("BOTTOMLEFT",  base, "TOPLEFT",  -HEADER_OVERHANG, 0)
    hdr:SetPoint("BOTTOMRIGHT", base, "TOPRIGHT",  HEADER_OVERHANG, 0)
    hdr:SetHeight(HEADER_H)
    hdr:Show()
    setDetailsHeaderShown(inst, false)
end

local function hookChangeSkin(D)
    if DS._hookedChangeSkin or type(D.ChangeSkin) ~= "function" then return end
    DS._hookedChangeSkin = true
    local orig = D.ChangeSkin
    D.ChangeSkin = function(self, skinName, ...)
        local asked = skinName or (type(self) == "table" and self.skin) or nil
        local installed = D.skins and D.skins[SKIN_NAME] ~= nil
        local a, b, c = orig(self, skinName, ...)
        if type(self) ~= "table" then return a, b, c end

        local wearingOurs = (self.skin == SKIN_NAME)
        local base = self.baseframe
        local hdr = base and base._duiMeterHeader
        if hdr and not wearingOurs then hdr:Hide() end
        if not wearingOurs then setDetailsHeaderShown(self, true) end

        if installed then
            if wearingOurs then
                DS.SetChosen(true)
            elseif asked ~= SKIN_NAME then
                DS.SetChosen(false)
            end
        end
        return a, b, c
    end
end

local function buildSkinTable()
    return {
        file    = [[Interface\AddOns\Details\images\skins\flat_skin.blp]],
        author  = "DragonUI",
        version = "1.0",
        site    = "https://github.com/NeticSoul/DragonUI",
        desc    = "DragonUI — retail damage-meter look with gold header bar and class-colored bars.",

        micro_frames = { color = { 1, 1, 1, 1 }, font = "Arial Narrow", size = 10, textymod = 1 },
        can_change_alpha_head      = true,
        icon_anchor_main           = { -1, -5 },
        icon_anchor_plugins        = { -7, -13 },
        icon_plugins_size          = { 19, 18 },
        icon_point_anchor          = { -37, 0 },
        left_corner_anchor         = { -107, 0 },
        right_corner_anchor        = { 96, 0 },
        icon_point_anchor_bottom   = { -37, 12 },
        left_corner_anchor_bottom  = { -107, 0 },
        right_corner_anchor_bottom = { 96, 0 },
        icon_on_top                = true,
        icon_ignore_alpha          = true,
        icon_titletext_position    = { 3, 3 },

        instance_cprops = {
            color            = { 0.094, 0.094, 0.094, 0 },
            bg_r = 0.094, bg_g = 0.094, bg_b = 0.094, bg_alpha = 0,
            backdrop_texture = MEDIA_PANEL,
            show_statusbar   = false,
            statusbar_info   = { alpha = 0, overlay = { 0.094, 0.094, 0.094 } },
            show_sidebars    = false,
            wallpaper        = { enabled = false },
            hide_icon        = true,

            toolbar_side           = 1,
            menu_anchor            = { BALL_R_INNER_X - ICON_SIZE - ROW_INSET_X, floor(BAR_CENTRE_Y - ICON_SIZE / 2), side = 2 },
            plugins_grow_direction = 1,
            instance_button_anchor = { -27, 1 },
            menu_icons_size        = 1.0,
            desaturated_menu       = false,
            color_buttons          = { 1, 1, 1, 1 },

            attribute_text = {
                enabled = true, side = 1, shadow = true,
                show_timer = { true, true, true },
                text_size = TITLE_SIZE, text_face = "Friz Quadrata TT",
                text_color = { 1, 0.82, 0, 1 },
                custom_text = "{name}", enable_custom_text = false,
                anchor = { ROW_INSET_X - BALL_INNER_X, floor(BAR_CENTRE_Y - TITLE_SIZE / 2) },
            },

            row_info = {
                texture                        = MEDIA_BAR,
                texture_file                   = BAR .. ".blp",
                texture_class_colors           = true,
                texture_background             = MEDIA_BAR_BG,
                texture_background_file        = BAR_BG .. ".blp",
                texture_background_class_color = false,
                fixed_texture_color            = { 0, 0, 0 },
                fixed_texture_background_color = { 1, 1, 1, 1 },
                texture_highlight              = "Interface\\FriendsFrame\\UI-FriendsList-Highlight",
                height                         = 25,
                space                          = { left = ROW_INSET_X, right = -4, between = 4 },
                alpha                          = 1,
                no_icon                        = false,
                icon_file                      = "Interface\\AddOns\\Details\\images\\classes_small",
                spec_file                      = "Interface\\AddOns\\Details\\images\\spec_icons_normal",
                icon_offset                    = { 0, 0 },
                start_after_icon               = true,
                use_spec_icons                 = IS_MOP,
                font_face                      = "Arial Narrow",
                font_face_file                 = "Fonts\\ARIALN.TTF",
                font_size                      = 14,
                textL_show_number              = true,
                textL_outline                  = true,
                textL_class_colors             = false,
                textL_enable_custom_text       = false,
                textR_outline                  = true,
                textR_class_colors             = false,
                textR_enable_custom_text       = true,
                textR_custom_text              = "{data1} ({data2})",
                textR_separator                = ",",
                percent_type                   = 1,
            },
        },

        callback = function(skin, instance, just_updating)
            local dui = _G.DragonUI
            if dui and dui.DetailsSkin and dui.DetailsSkin.DecorateWindow then
                dui.DetailsSkin.DecorateWindow(instance)
            end
        end,
    }
end

function DS.Install(force)
    local D = getDetails()
    if not D then return false end
    registerMedia()
    hookChangeSkin(D)
    if D.skins[SKIN_NAME] and not force then return true end
    if force then D.skins[SKIN_NAME] = nil end
    local ok, installed = pcall(D.InstallSkin, D, SKIN_NAME, buildSkinTable())
    return (ok and installed) and true or false
end

function DS.Apply()
    local D = getDetails()
    if not D then return false end
    DS.Install(true)
    DS.SetChosen(true)

    D.ps_abbreviation, D.total_abbreviation = 2, 2
    if type(D.UpdateToKFunctions) == "function" then
        pcall(D.UpdateToKFunctions, D)
    end

    local applied = 0
    local num = (type(D.GetNumInstancesAmount) == "function" and D:GetNumInstancesAmount()) or 0
    for i = 1, num do
        local inst = D.GetInstance and D:GetInstance(i)
        if inst and inst.ChangeSkin then
            pcall(inst.ChangeSkin, inst, SKIN_NAME)
            DS.DecorateWindow(inst)
            applied = applied + 1
        end
    end
    return applied > 0
end

function DS.Restore()
    local D = getDetails()
    if not D then return false end
    DS.Install()
    local chosen = DS.IsChosen()
    local restored = 0
    local num = (type(D.GetNumInstancesAmount) == "function" and D:GetNumInstancesAmount()) or 0
    for i = 1, num do
        local inst = D.GetInstance and D:GetInstance(i)
        if inst and inst.baseframe then
            if inst.skin == SKIN_NAME then
                DS.DecorateWindow(inst)
                restored = restored + 1
            elseif chosen and inst.ChangeSkin then
                pcall(inst.ChangeSkin, inst, SKIN_NAME)
                DS.DecorateWindow(inst)
                restored = restored + 1
            end
        end
    end
    return restored > 0
end

local function slashHandler()
    if not DS.IsDetailsLoaded() then
        addon:Print(L["Details! is not installed."])
        return
    end
    if DS.Apply() then
        addon:Print(L["Details! DragonUI skin applied."])
    else
        addon:Print(L["Could not apply the skin — Details! is not ready yet."])
    end
end

SLASH_DRAGONUIDETAILS1 = "/duidetails"
SLASH_DRAGONUIDETAILS2 = "/nedetails"
SlashCmdList["DRAGONUIDETAILS"] = slashHandler

DS.Install()

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name ~= "Details" then return end
    DS.Install()
    if event ~= "PLAYER_LOGIN" then return end
    DS.Restore()
    if addon.After then
        addon:After(1, DS.Restore)
        addon:After(5, DS.Restore)
    end
end)
