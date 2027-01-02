-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for QuestLogFrame and QuestLogDetailFrame (Journal des quêtes).
-- Strictly visual & taint-safe: never modifies UIPanelWindows or secure handlers.

local addon = select(2, ...)
if not addon then return end

if (select(4, GetBuildInfo()) or 0) < 50000 then return end

local _G = _G
local ipairs = ipairs
local pcall = pcall
local rawget = rawget
local strlower = string.lower
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UpdateUIPanelPositions = UpdateUIPanelPositions

local QuestLogModule = { initialized = false, applied = false }

local function localized(key)
    local strings = addon.L
    local text = type(strings) == "table" and rawget(strings, key)
    if type(text) ~= "string" or text == "" then return key end
    return text
end

if addon.RegisterModule then
    addon:RegisterModule("questlog", QuestLogModule,
        localized("Quest Log"),
        localized("Retail-style frame and buttons for the Quest Log and Quest Detail windows"),
        { lifecyclePrefix = "QuestLog", loadOnce = true })
end

local PANEL_X_NUDGE = 6

local STOCK_REGION_KEYS = {
    "Bg", "TitleBg", "TopTileStreaks", "PortraitFrame",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
    "TopFiligree", "BottomLine", "Shadow",
}

local KNOWN_BUTTONS = {
    "QuestLogFrameAbandonButton",
    "QuestLogFramePushQuestButton",
    "QuestLogFrameTrackButton",
    "QuestLogFrameCancelButton",
    "QuestLogFrameCompleteButton",
    "QuestLogFrameShowMapButton",
    "QuestLogDetailFrameAbandonButton",
    "QuestLogDetailFramePushQuestButton",
    "QuestLogDetailFrameTrackButton",
}

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("questlog")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiQLHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiQLHidden = true
    tex:SetAlpha(0)
    tex:Hide()
    tex.Show = tex.Hide
end

local function hideStockChrome(frame, prefix)
    if prefix then
        for _, key in ipairs(STOCK_REGION_KEYS) do
            neuterTexture(_G[prefix .. key])
        end
    end
    if frame then
        for _, key in ipairs(STOCK_REGION_KEYS) do
            neuterTexture(frame[key])
        end
    end
end

local function nudgePanel(frame)
    if not frame or not frame.SetAttribute or (InCombatLockdown and InCombatLockdown()) then return end
    if frame:GetAttribute("UIPanelLayout-xoffset") == PANEL_X_NUDGE then return end
    frame:SetAttribute("UIPanelLayout-xoffset", PANEL_X_NUDGE)
    if frame:IsShown() and UpdateUIPanelPositions then
        UpdateUIPanelPositions(frame)
    end
end

local function isRedSkinnableButton(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if btn._duiQLBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") or name:find("Title") then
        return false
    end
    local n = btn.GetNormalTexture and btn:GetNormalTexture()
    local tex = n and n.GetTexture and n:GetTexture()
    if type(tex) == "string" and strlower(tex):find("ui%-panel%-button") then
        return true
    end
    if btn.Left and btn.Middle and btn.Right then
        local lt = btn.Left.GetTexture and btn.Left:GetTexture()
        if type(lt) == "string" and strlower(lt):find("ui%-panel%-button") then
            return true
        end
    end
    return false
end

local function skinButtonsIn(root, depth)
    if not (root and addon.SkinRedButton) or (depth or 0) > 4 then return end
    if isRedSkinnableButton(root) then
        root._duiQLBtnSkinned = true
        pcall(addon.SkinRedButton, root)
    end
    if root.GetChildren then
        local children = { root:GetChildren() }
        for i = 1, #children do
            skinButtonsIn(children[i], (depth or 0) + 1)
        end
    end
end

local function skinKnownButtons()
    if not addon.SkinRedButton then return end
    for _, name in ipairs(KNOWN_BUTTONS) do
        local btn = _G[name]
        if btn and not btn._duiQLBtnSkinned then
            btn._duiQLBtnSkinned = true
            pcall(addon.SkinRedButton, btn)
        end
    end
end

local function skinPortraitWindow(frame, prefix)
    local cp = CP()
    if not frame or frame._duiQLSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiQLSkinned = true

    nudgePanel(frame)
    hideStockChrome(frame, prefix)

    local chrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)
    frame._duiQLChrome = chrome

    local function polish()
        hideStockChrome(frame, prefix)
        if cp.TintWindowChrome then cp.TintWindowChrome(chrome) end
        local portrait = _G[prefix .. "Portrait"] or frame.portrait
        if portrait and cp.FitWindowPortrait then
            cp.FitWindowPortrait(portrait, chrome)
            if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
        end
        local title = _G[prefix .. "TitleText"] or frame.TitleText
        if title then
            title:ClearAllPoints()
            title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
            title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
            title:SetHeight(16)
            title:SetJustifyH("CENTER")
        end
        skinKnownButtons()
        skinButtonsIn(frame, 0)
    end

    local closeBtn = _G[prefix .. "CloseButton"] or frame.CloseButton
    if closeBtn and cp.ModernizeCloseButton then
        cp.ModernizeCloseButton(closeBtn, chrome)
        closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
    end

    polish()

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        polish()
    end)
end

local function build()
    if _G.QuestLogFrame then
        skinPortraitWindow(_G.QuestLogFrame, "QuestLogFrame")
    end
    if _G.QuestLogDetailFrame then
        skinPortraitWindow(_G.QuestLogDetailFrame, "QuestLogDetailFrame")
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("Quest Log reskin failed: " .. tostring(err))
    end
end

function addon.ApplyQuestLogSystem()
    if not IsModuleEnabled() then return end
    QuestLogModule.initialized = true
    QuestLogModule.applied = true
    if InCombatLockdown and InCombatLockdown() and addon.CombatQueue then
        addon.CombatQueue:Add("questlog_apply", safeBuild)
        return
    end
    safeBuild()
end

function addon.RestoreQuestLogSystem()
    QuestLogModule.applied = false
end

function addon.RefreshQuestLogSystem()
    if IsModuleEnabled() then addon.ApplyQuestLogSystem() else addon.RestoreQuestLogSystem() end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    addon.ApplyQuestLogSystem()
end)
