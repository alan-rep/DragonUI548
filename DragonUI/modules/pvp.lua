-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- MoP 5.4.8 Retail-style reskin for Blizzard_PVPUI (Joueur contre Joueur / PvP).
-- Strictly visual & taint-safe: never modifies UIPanelWindows or secure handlers.

local addon = select(2, ...)
if not addon then return end

if (select(4, GetBuildInfo()) or 0) < 50000 then return end

local _G = _G
local ipairs = ipairs
local math_max = math.max
local pcall = pcall
local rawget = rawget
local strlower = string.lower
local type = type
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsAddOnLoaded = IsAddOnLoaded
local UpdateUIPanelPositions = UpdateUIPanelPositions
local hooksecurefunc = hooksecurefunc

local PVPModule = { initialized = false, applied = false }

local function localized(key)
    local strings = addon.L
    local text = type(strings) == "table" and rawget(strings, key)
    if type(text) ~= "string" or text == "" then return key end
    return text
end

if addon.RegisterModule then
    addon:RegisterModule("pvp", PVPModule,
        localized("Player vs. Player"),
        localized("Retail-style frame, dropdowns, and buttons for the PvP window"),
        { lifecyclePrefix = "PVP", loadOnce = true })
end

local PANEL_X_NUDGE = 6

local INPUT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

local STOCK_REGION_KEYS = {
    "Bg", "TitleBg", "TopTileStreaks", "PortraitFrame",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "BtnCornerLeft", "BtnCornerRight", "ButtonBottomBorder",
    "TopFiligree", "BottomLine", "Shadow",
}

local KNOWN_BUTTONS = {
    "HonorFrameQueueButton",
    "HonorFrameSoloQueueButton",
    "HonorFrameGroupQueueButton",
    "ConquestJoinButton",
    "WarGameStartButton",
}

local chrome

local function CP()
    return addon.CharacterPanel
end

local function IsModuleEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("pvp")
    end
    return true
end

local function neuterTexture(tex)
    if not tex or tex._duiPVPHidden then return end
    if tex.GetObjectType and tex:GetObjectType() ~= "Texture" then return end
    tex._duiPVPHidden = true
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

local function styleInputBox(eb)
    if not eb or eb._duiPVPInputSkinned then return end
    eb._duiPVPInputSkinned = true

    local name = eb.GetName and eb:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right", "Mid" }) do
            neuterTexture(_G[name .. suffix])
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Mid" }) do
        neuterTexture(eb[key])
    end

    if addon.ForeverUI and addon.ForeverUI.SkinEditBox then
        addon.ForeverUI.SkinEditBox(eb, { height = 22 })
    elseif eb.SetBackdrop then
        eb:SetBackdrop(INPUT_BACKDROP)
        eb:SetBackdropColor(0, 0, 0, 0.55)
        eb:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    end
end

local function skinDropDown(dd)
    if not dd or dd._duiPVPDropSkinned then return end
    dd._duiPVPDropSkinned = true

    local name = dd.GetName and dd:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
            neuterTexture(_G[name .. suffix])
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        neuterTexture(dd[key])
    end

    local bg = CreateFrame("Frame", nil, dd)
    bg:EnableMouse(false)
    bg:SetFrameLevel(math_max(0, (dd:GetFrameLevel() or 1) - 1))
    bg:SetPoint("TOPLEFT", dd, "TOPLEFT", 16, -2)
    bg:SetPoint("BOTTOMRIGHT", dd, "BOTTOMRIGHT", -16, 4)
    bg:SetBackdrop(INPUT_BACKDROP)
    bg:SetBackdropColor(0, 0, 0, 0.55)
    bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    dd._duiPVPDropBg = bg

    local btn = (name and _G[name .. "Button"]) or dd.Button
    if btn then
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", bg, "RIGHT", -2, 0)
        btn:SetSize(24, 24)
        local fAtlas = addon.ForeverAtlas
        if addon.ForeverUI and fAtlas and fAtlas["common-dropdown-a-button"] then
            local function setBtnTex(kind, atlasName, blend)
                local info = fAtlas[atlasName]
                if not info then return end
                btn["Set" .. kind .. "Texture"](btn, info[1])
                local t = btn["Get" .. kind .. "Texture"](btn)
                if t then
                    -- XML defines 24x24 offset state textures; pin all states to btn so the chevron stays centered and never jumps on click.
                    t:ClearAllPoints()
                    t:SetAllPoints(btn)
                    t:SetTexCoord(info[4], info[5], info[6], info[7])
                    if blend then t:SetBlendMode(blend) end
                end
            end
            setBtnTex("Normal", "common-dropdown-a-button")
            setBtnTex("Pushed", "common-dropdown-a-button-pressed")
            setBtnTex("Highlight", "common-dropdown-a-button-hover", "ADD")
            setBtnTex("Disabled", "common-dropdown-a-button-disabled")
        end
        btn:HookScript("OnEnter", function() bg:SetBackdropBorderColor(0.85, 0.68, 0.25, 1) end)
        btn:HookScript("OnLeave", function() bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9) end)
    end

    local text = (name and _G[name .. "Text"]) or dd.Text
    if text then
        text:ClearAllPoints()
        text:SetPoint("LEFT", bg, "LEFT", 8, 0)
        if btn then
            text:SetPoint("RIGHT", btn, "LEFT", -4, 0)
        else
            text:SetPoint("RIGHT", bg, "RIGHT", -24, 0)
        end
        text:SetJustifyH("LEFT")
    end
end

local function isRedSkinnableButton(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if btn._duiPVPBtnSkinned or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") or name:find("CategoryButton") then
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

local function isDropDownFrame(frame)
    if not frame then return false end
    -- Skip invisible popup-only MENU dropdowns (e.g. IncludedBattlegroundsDropDown, ArenaInviteMenu)
    if frame.displayMode == "MENU" then return false end
    if frame.IsShown and not frame:IsShown() then return false end
    local name = frame.GetName and frame:GetName()
    if name and (name == "IncludedBattlegroundsDropDown" or name == "ArenaTeamMemberDropDown" or name:find("Menu")) then
        return false
    end
    if frame.Left and frame.Middle and frame.Right and frame.Button then
        return true
    end
    if not name or name == "" then return false end
    return (_G[name .. "Left"] and _G[name .. "Middle"] and _G[name .. "Right"] and _G[name .. "Button"]) and true or false
end

local function hideMenuDropDown(dd)
    if not dd then return end
    local name = dd.GetName and dd:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
            neuterTexture(_G[name .. suffix])
        end
        local btn = _G[name .. "Button"]
        if btn and btn.Hide then
            btn:SetAlpha(0)
            btn:Hide()
            btn:EnableMouse(false)
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        neuterTexture(dd[key])
    end
    if dd.Button and dd.Button.Hide then
        dd.Button:SetAlpha(0)
        dd.Button:Hide()
        dd.Button:EnableMouse(false)
    end
    if dd._duiPVPDropBg then
        dd._duiPVPDropBg:Hide()
    end
end

local function walkAndSkinControls(root, depth)
    if not root or (depth or 0) > 8 then return end
    local ot = root.GetObjectType and root:GetObjectType()
    if ot == "Button" then
        if addon.SkinRedButton and isRedSkinnableButton(root) then
            root._duiPVPBtnSkinned = true
            pcall(addon.SkinRedButton, root)
        end
    elseif ot == "EditBox" then
        styleInputBox(root)
    elseif ot == "Frame" and isDropDownFrame(root) then
        skinDropDown(root)
    end
    if root.GetChildren then
        local children = { root:GetChildren() }
        for i = 1, #children do
            walkAndSkinControls(children[i], (depth or 0) + 1)
        end
    end
end

local function polishPVPContents(frame)
    local cp = CP()
    if chrome and cp then
        if cp.TintWindowChrome then cp.TintWindowChrome(chrome) end
        local portrait = _G.PVPUIFramePortrait or frame.portrait
        if portrait and cp.FitWindowPortrait then
            cp.FitWindowPortrait(portrait, chrome)
            if portrait.SetDrawLayer then portrait:SetDrawLayer("ARTWORK", 1) end
        end
        local title = _G.PVPUIFrameTitleText or frame.TitleText
        if title then
            title:ClearAllPoints()
            title:SetPoint("TOPLEFT", chrome, "TOPLEFT", 58, -5)
            title:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", -26, -5)
            title:SetHeight(16)
            title:SetJustifyH("CENTER")
        end
    end

    if addon.SkinRedButton then
        for _, name in ipairs(KNOWN_BUTTONS) do
            local btn = _G[name]
            if btn and not btn._duiPVPBtnSkinned then
                btn._duiPVPBtnSkinned = true
                pcall(addon.SkinRedButton, btn)
            end
        end
    end

    -- IncludedBattlegroundsDropDown is a hidden MENU anchor next to DiceButton; keep its stock arrow/cap hidden.
    hideMenuDropDown(_G.IncludedBattlegroundsDropDown)

    if _G.HonorFrameTypeDropDown then
        skinDropDown(_G.HonorFrameTypeDropDown)
    end

    walkAndSkinControls(frame, 0)
    if _G.HonorFrame then walkAndSkinControls(_G.HonorFrame, 0) end
    if _G.ConquestFrame then walkAndSkinControls(_G.ConquestFrame, 0) end
    if _G.WarGamesFrame then walkAndSkinControls(_G.WarGamesFrame, 0) end
end

local function build()
    local frame = _G.PVPUIFrame
    local cp = CP()
    if not frame or frame._duiPVPSkinned then return end
    if not (cp and cp.BuildWindowChrome) then return end
    frame._duiPVPSkinned = true

    -- On MoP 5.4.8, PVPUIFrame is a standalone PortraitFrameTemplate window.
    -- If a custom patch parents it inside PVEFrame, skip duplicate outer chrome.
    local isEmbedded = (_G.PVEFrame and frame:GetParent() == _G.PVEFrame)
    if not isEmbedded then
        nudgePanel(frame)
        hideStockChrome(frame, "PVPUIFrame")
        chrome = cp.BuildWindowChrome(frame, 0, 0, 0, 0)

        local closeBtn = _G.PVPUIFrameCloseButton or frame.CloseButton
        if closeBtn and cp.ModernizeCloseButton then
            cp.ModernizeCloseButton(closeBtn, chrome)
            closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 22)
        end
    end

    polishPVPContents(frame)

    frame:HookScript("OnShow", function()
        if not IsModuleEnabled() then return end
        if not isEmbedded then hideStockChrome(frame, "PVPUIFrame") end
        polishPVPContents(frame)
    end)

    if _G.PVPQueueFrame_ShowFrame and not frame._duiPVPShowHooked then
        frame._duiPVPShowHooked = true
        hooksecurefunc("PVPQueueFrame_ShowFrame", function()
            if not IsModuleEnabled() then return end
            polishPVPContents(frame)
        end)
    end
end

local function safeBuild()
    local ok, err = pcall(build)
    if not ok and addon.Error then
        addon:Error("PvP reskin failed: " .. tostring(err))
    end
end

function addon.ApplyPVPSystem()
    if not IsModuleEnabled() then return end
    PVPModule.initialized = true
    PVPModule.applied = true
    if IsAddOnLoaded("Blizzard_PVPUI") then
        safeBuild()
    end
end

function addon.RestorePVPSystem()
    PVPModule.applied = false
end

function addon.RefreshPVPSystem()
    if IsModuleEnabled() then addon.ApplyPVPSystem() else addon.RestorePVPSystem() end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:RegisterEvent("ADDON_LOADED")
boot:SetScript("OnEvent", function(_, event, name)
    if not IsModuleEnabled() then return end
    if event == "PLAYER_LOGIN" then
        addon.ApplyPVPSystem()
    elseif event == "ADDON_LOADED" and name == "Blizzard_PVPUI" then
        safeBuild()
    end
end)
