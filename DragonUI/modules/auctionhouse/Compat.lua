-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.
-- Native DragonUI548 (MoP 5.4.8) compatibility bridge for the Retail-style Auction House module.

local addon = select(2, ...)
if not addon then return end

local _G = _G
local ipairs = ipairs
local pairs = pairs
local pcall = pcall
local select = select
local type = type
local tostring = tostring
local math_abs = math.abs
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local strlower = string.lower
local CreateFrame = CreateFrame
local GetCursorPosition = GetCursorPosition
local GetAuctionItemInfo = GetAuctionItemInfo
local PlaySound = PlaySound
local UISpecialFrames = UISpecialFrames
local tinsert = table.insert

local CP = addon.CharacterPanel

local NE = {}
addon._AHCompat = NE

NE.ah = {}
NE.dragon = addon

-- Localized string lookup backed by DragonUI's AceLocale (silent mode so dynamic keys never warn).
local silentL
local function getSilentLocale()
    if silentL then return silentL end
    local AceLocale = _G.LibStub and _G.LibStub("AceLocale-3.0", true)
    if AceLocale and AceLocale.GetLocale then
        local ok, tbl = pcall(AceLocale.GetLocale, AceLocale, "DragonUI", nil, true)
        if ok and type(tbl) == "table" then
            silentL = tbl
            return silentL
        end
    end
    return addon.L
end

NE.L = setmetatable({}, {
    __index = function(_, key)
        local strings = getSilentLocale()
        local val = strings and strings[key]
        if type(val) == "string" and val ~= "" then
            return val
        end
        return key
    end,
})

function NE.Log(tag, msg)
    if addon.Debug then
        addon:Debug("[" .. tostring(tag) .. "] " .. tostring(msg))
    end
end

-- MoP 5.4.8 sound kit mapping (5.4.8 PlaySound takes string sound names, not Legion numeric SOUNDKITs).
NE.SOUNDKIT = {
    AUCTION_WINDOW_OPEN = "AuctionWindowOpen",
    AUCTION_WINDOW_CLOSE = "AuctionWindowClose",
    LOOT_WINDOW_COIN_SOUND = "LOOTWINDOWCOINSOUND",
    IG_MAINMENU_OPTION_CHECKBOX_ON = "igMainMenuOptionCheckBoxOn",
}

-- MoP 5.4.8 OnUpdate-backed timer (C_Timer does not exist in 5.4.8).
local timerQueue = {}
local timerFrame = CreateFrame("Frame")
timerFrame:Hide()
timerFrame:SetScript("OnUpdate", function(self, elapsed)
    local i = 1
    while i <= #timerQueue do
        local job = timerQueue[i]
        job.rem = job.rem - (elapsed or 0)
        if job.rem <= 0 then
            table.remove(timerQueue, i)
            pcall(job.fn)
        else
            i = i + 1
        end
    end
    if #timerQueue == 0 then
        self:Hide()
    end
end)

function NE.After(delay, fn)
    if type(fn) ~= "function" then return end
    if addon.After then
        addon:After(delay or 0, fn)
        return
    end
    timerQueue[#timerQueue + 1] = { rem = delay or 0, fn = fn }
    timerFrame:Show()
end

function NE.IsAddOnLoaded(name)
    local fn = _G.IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, name)
    return (ok and loaded) and true or false
end

function NE.IsEnabled()
    if addon.IsModuleEnabled then
        return addon:IsModuleEnabled("auctionhouse")
    end
    return true
end

-- MoP 5.4.8 GetAuctionItemInfo(kind, index) wrapper.
-- 5.4.8 build 18414 returns 16 values (levelColHeader at #7, bidderFullName at #13, ownerFullName at #15):
-- name, texture, count, quality, canUse, level, levelColHeader, minBid, minIncrement,
-- buyoutPrice, bidAmount, highBidder, bidderFullName, owner, ownerFullName, saleStatus
function NE.GetAuctionItemInfo(kind, index)
    if type(GetAuctionItemInfo) ~= "function" then return nil end
    local ok, name, texture, count, quality, canUse, level, levelColHeader,
        minBid, minIncrement, buyoutPrice, bidAmount, highBidder,
        bidderFullName, owner, ownerFullName, saleStatus = pcall(GetAuctionItemInfo, kind, index)
    if not ok then return nil end
    return name, texture, count, quality, canUse, level,
        minBid, minIncrement, buyoutPrice, bidAmount, highBidder,
        owner, saleStatus, levelColHeader, bidderFullName, ownerFullName
end

-- ============================================================================
-- Texture & Atlas Registry (local AH sheets + DragonUI548 SetAtlasTexture fallback)
-- ============================================================================
NE.tex = {
    localFiles = {
        -- FDID 374155 = ui-background-rock (Window.lua body background; avoids SetTexture(374155)
        -- being interpreted as RGBA solid red on MoP 5.4.8).
        [374155] = (addon._dir or "Interface\\AddOns\\DragonUI\\Textures\\") .. "UI\\ui-background-rock",
    },
    atlases = {},
}

function NE.tex.RegisterLocal(fdid, path)
    if fdid and path then
        NE.tex.localFiles[fdid] = path
    end
end

function NE.tex.RegisterAtlases(tbl)
    if type(tbl) ~= "table" then return end
    for name, entry in pairs(tbl) do
        NE.tex.atlases[strlower(name)] = entry
    end
end

function NE.tex._atlasEntry(name)
    if type(name) ~= "string" then return nil end
    return NE.tex.atlases[strlower(name)]
end

function NE.tex.SetAtlas(tex, name, useAtlasSize)
    if not (tex and type(name) == "string") then return false end
    local entry = NE.tex.atlases[strlower(name)]
    if entry then
        local path = NE.tex.localFiles[entry.file]
        if not path then return false end
        local prefix = name:sub(1, 1)
        local horizTile = (prefix == "_")
        local vertTile = (prefix == "!")
        tex:SetTexture(path, horizTile and "REPEAT" or "CLAMP", vertTile and "REPEAT" or "CLAMP")
        tex:SetTexCoord(entry.left, entry.right, entry.top, entry.bottom)
        if tex.SetHorizTile then tex:SetHorizTile(horizTile) end
        if tex.SetVertTile then tex:SetVertTile(vertTile) end
        if useAtlasSize and entry.width and entry.height then
            tex:SetSize(entry.width, entry.height)
        end
        return true
    end
    if tex.SetAtlasTexture then
        local ok = pcall(tex.SetAtlasTexture, tex, name, useAtlasSize and true or false)
        if ok and tex:GetTexture() then
            return true
        end
    end
    return false
end

-- ============================================================================
-- NineSlice bridge (delegates to DragonUI_NineSlice)
-- ============================================================================
NE.nineslice = {}

function NE.nineslice.ApplyLayout(container, layoutName)
    if not (container and _G.DragonUI_NineSlice) then return false end
    local layout = _G.DragonUI_NineSlice.GetLayout(layoutName)
    if not layout then return false end
    _G.DragonUI_NineSlice.ApplyLayout(container, layout)
    return true
end

function NE.nineslice.AttachInset(parent, tlx, tly, brx, bry)
    if not parent then return nil end
    local ns = CreateFrame("Frame", nil, parent)
    ns:SetPoint("TOPLEFT", parent, "TOPLEFT", tlx or 0, tly or 0)
    ns:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", brx or 0, bry or 0)
    ns:EnableMouse(false)
    NE.nineslice.ApplyLayout(ns, "InsetFrameTemplate")
    return ns
end

-- ============================================================================
-- Panel Chrome & Portrait bridge
-- ============================================================================
NE.panelchrome = {}

function NE.panelchrome.EnsureTitle(f, text)
    if not f then return nil end
    if not f._duiAHTitle then
        -- Parent to a high-level overlay frame so the title always draws ABOVE f.NineSlice.
        local host = f._duiAHTitleHost
        if not host then
            host = CreateFrame("Frame", nil, f)
            host:SetAllPoints(f)
            host:EnableMouse(false)
            host:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
            f._duiAHTitleHost = host
        end
        local fs = host:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("TOP", host, "TOP", 0, -5)
        f._duiAHTitle = fs
    end
    if text ~= nil then
        f._duiAHTitle:SetText(text)
    end
    return f._duiAHTitle
end

function NE.panelchrome.SetTitle(frame, text, fs)
    local target = fs or (frame and frame._duiAHTitle) or NE.panelchrome.EnsureTitle(frame)
    if target and text ~= nil then
        target:SetText(text)
    end
    return target
end

function NE.panelchrome.ModernizeCloseButton(target, opts)
    if not target then return end
    opts = opts or {}
    local owner = opts.parent or target:GetParent()
    if CP and CP.ModernizeCloseButton then
        CP.ModernizeCloseButton(target, owner, opts.x or 1, opts.y or 0)
    end
    local bump = opts.frameLevelBump or 20
    if owner and target.SetFrameLevel then
        target:SetFrameLevel((owner:GetFrameLevel() or 1) + bump + 15)
    end
end

NE.portrait = {}

function NE.portrait.ApplyCutout(tex, parent, opts)
    if not (tex and parent) or tex._neCutout then return end
    opts = opts or {}
    local size = opts.size or 60
    local layer = opts.layer or "ARTWORK"
    local anchor = opts.anchor or { "TOPLEFT", -5, 8 }
    local point = anchor[1]
    tex:ClearAllPoints()
    tex:SetPoint(point, parent, point, anchor[2], anchor[3])
    tex:SetSize(size, size)
    tex:SetDrawLayer(layer, opts.sublevel)
    tex._neCutout = true
end

-- ============================================================================
-- Tabs bridge (delegates to DragonUI548 CharacterPanel.ReskinTab)
-- ============================================================================
NE.tabs = {}

function NE.tabs.ReskinClassicTab(tabName, opts)
    local tab = _G[tabName]
    if not tab then return false end
    if CP and CP.ReskinTab then
        CP.ReskinTab(tab, false)
    end
    opts = opts or {}
    if not opts.skipTextY then
        tab.selectedTextY = opts.selectedTextY or -3
        tab.deselectedTextY = opts.deselectedTextY or 2
    end
    return true
end

function NE.tabs.MakeTopTab(tabName)
    local tab = _G[tabName]
    if not tab then return end
    if CP and CP.ReskinTab then
        tab._duiReskinned = nil
        CP.ReskinTab(tab, true)
    end
end

local function sizeTabToText(tab, minWidth, textPadding)
    if not tab then return end
    local text = _G[tab:GetName() .. "Text"]
    if text then text:SetWidth(0) end
    local textW = (text and text:GetStringWidth()) or 0
    tab:SetWidth(math_max(minWidth or 70, math_floor(textW + (textPadding or 24) + 0.5)))
end

function NE.tabs.SizeAndAnchorTabs(parent, tabNames, opts)
    opts = opts or {}
    local startX = opts.startX or 11
    local startY = opts.startY or 2
    local gap = opts.gap or 1
    local minW = opts.minWidth or 70
    local pad = opts.textPadding or 24
    local pPoint = opts.parentPoint or "BOTTOMLEFT"

    local prev = nil
    for _, name in ipairs(tabNames) do
        local tab = _G[name]
        if tab and tab:IsShown() then
            sizeTabToText(tab, minW, pad)
            tab:ClearAllPoints()
            if prev then
                tab:SetPoint("TOPLEFT", prev, "TOPRIGHT", gap, 0)
            else
                tab:SetPoint("TOPLEFT", parent, pPoint, startX, startY)
            end
            tab._duiRelayout = function()
                NE.tabs.SizeAndAnchorTabs(parent, tabNames, opts)
            end
            prev = tab
        end
    end
end

-- ============================================================================
-- Button Skin watcher (skins UIPanelButtonTemplate buttons with DragonUI red buttons)
-- ============================================================================
NE.buttonskin = {}

local function isRedSkinnableButton(btn)
    if not (btn and btn.GetObjectType and btn:GetObjectType() == "Button") then return false end
    if btn._duiAHBtnSkinned or btn._neSkipButtonSkin or btn._duiReskinned then return false end
    local name = btn.GetName and btn:GetName() or ""
    if name:find("Tab%d+$") or name:find("CloseButton") or name:find("Scroll") then return false end
    local n = btn.GetNormalTexture and btn:GetNormalTexture()
    local tex = n and n.GetTexture and n:GetTexture()
    if type(tex) == "string" and strlower(tex):find("ui%-panel%-button") then
        return true
    end
    -- Also detect named UIPanelButtonTemplate pieces (Left/Middle/Right)
    if btn.Left and btn.Middle and btn.Right then
        local lt = btn.Left.GetTexture and btn.Left:GetTexture()
        if type(lt) == "string" and strlower(lt):find("ui%-panel%-button") then
            return true
        end
    end
    return false
end

local function walkButtons(root)
    if not (root and addon.SkinRedButton) then return end
    if isRedSkinnableButton(root) then
        root._duiAHBtnSkinned = true
        pcall(addon.SkinRedButton, root)
    end
    if root.GetChildren then
        local children = { root:GetChildren() }
        for i = 1, #children do
            walkButtons(children[i])
        end
    end
end

function NE.buttonskin.Watch(root)
    if not root then return end
    walkButtons(root)
    if not root._duiAHBtnWatchHooked and root.HookScript then
        root._duiAHBtnWatchHooked = true
        root:HookScript("OnShow", function(self)
            walkButtons(self)
        end)
    end
end

-- ============================================================================
-- Unified rounded dark input & dropdown styling (matching Bagster's search box)
-- ============================================================================
local INPUT_BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local INPUT_BACKDROP_COMPACT = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 10,
    insets = { left = 2, right = 2, top = 2, bottom = 2 },
}

-- Styles an EditBox or Button with the exact rounded dark UI-Tooltip-Border look used by
-- Bagster's search box. When opts.bgFrame is true, draws the backdrop on a child Frame at a lower
-- level so pre-existing icon textures (e.g. Auctionator's MoneyInputFrame coin icons) stay on top.
function NE.StyleInputBox(frame, opts)
    if not frame then return end
    opts = opts or {}
    local bd = opts.compact and INPUT_BACKDROP_COMPACT or INPUT_BACKDROP
    local target = frame
    if opts.bgFrame then
        local bg = frame._duiAHInputBg
        if not bg then
            bg = CreateFrame("Frame", nil, frame)
            bg:EnableMouse(false)
            bg:SetFrameLevel(math_max(0, (frame:GetFrameLevel() or 1) - 1))
            bg:SetPoint("TOPLEFT", frame, "TOPLEFT", opts.padLeft or 0, opts.padTop or 0)
            bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", opts.padRight or 0, opts.padBottom or 0)
            frame._duiAHInputBg = bg
        end
        target = bg
    end
    if target.SetBackdrop then
        target:SetBackdrop(bd)
        target:SetBackdropColor(0, 0, 0, 0.55)
        target:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    end
    if not frame._duiAHInputFocusHooked and frame.HookScript then
        frame._duiAHInputFocusHooked = true
        local ot = frame.GetObjectType and frame:GetObjectType()
        if ot == "EditBox" then
            frame:HookScript("OnEditFocusGained", function()
                if target.SetBackdropBorderColor then target:SetBackdropBorderColor(0.85, 0.68, 0.25, 1) end
            end)
            frame:HookScript("OnEditFocusLost", function()
                if target.SetBackdropBorderColor then target:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9) end
            end)
        elseif ot == "Button" then
            frame:HookScript("OnEnter", function()
                if target.SetBackdropBorderColor then target:SetBackdropBorderColor(0.85, 0.68, 0.25, 1) end
            end)
            frame:HookScript("OnLeave", function()
                if target.SetBackdropBorderColor then target:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9) end
            end)
        end
    end
end

-- Skins a classic Blizzard UIDropDownMenuTemplate frame to match DragonUI's dark rounded chrome.
function NE.SkinDropDown(dd)
    if not dd or dd._duiAHDropSkinned then return end
    dd._duiAHDropSkinned = true
    local name = dd.GetName and dd:GetName()
    if name then
        for _, suffix in ipairs({ "Left", "Middle", "Right" }) do
            local tex = _G[name .. suffix]
            if tex then
                tex:SetTexture(nil)
                tex:Hide()
            end
        end
    end
    local bg = CreateFrame("Frame", nil, dd)
    bg:EnableMouse(false)
    bg:SetFrameLevel(math_max(0, (dd:GetFrameLevel() or 1) - 1))
    bg:SetPoint("TOPLEFT", dd, "TOPLEFT", 16, -2)
    bg:SetPoint("BOTTOMRIGHT", dd, "BOTTOMRIGHT", -16, 4)
    bg:SetBackdrop(INPUT_BACKDROP)
    bg:SetBackdropColor(0, 0, 0, 0.55)
    bg:SetBackdropBorderColor(0.4, 0.4, 0.4, 0.9)
    dd._duiAHDropBg = bg

    local btn = name and _G[name .. "Button"]
    if btn then
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", bg, "RIGHT", -2, 0)
        btn:SetSize(20, 20)
        local fAtlas = addon.ForeverAtlas
        if addon.ForeverUI and fAtlas and fAtlas["common-dropdown-a-button"] then
            local function setBtnTex(kind, atlasName, blend)
                local info = fAtlas[atlasName]
                if not info then return end
                btn["Set" .. kind .. "Texture"](btn, info[1])
                local t = btn["Get" .. kind .. "Texture"](btn)
                if t then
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

    local text = name and _G[name .. "Text"]
    if text then
        text:ClearAllPoints()
        text:SetPoint("LEFT", bg, "LEFT", 8, 0)
        text:SetPoint("RIGHT", bg, "RIGHT", -24, 0)
        text:SetJustifyH("LEFT")
    end
end

-- ============================================================================
-- Custom Minimal Scrollbar for FauxScrollFrameTemplate
-- ============================================================================
NE.scrollbar = {}

local CB_WIDTH = 8
local CB_CAP_H = 8
local CB_MIN_THUMB = 24
local CB_X_INSET = -2
local CB_ARROW_W = 17
local CB_ARROW_H = 11
local CB_ARROW_GAP = CB_CAP_H + 6

local function setScrollAtlas(tex, atlas, useSize)
    if not tex then return end
    NE.tex.SetAtlas(tex, atlas, useSize)
end

local function cbSetThumbState(bar, suffix)
    local c = (suffix == "-down") and 0.72 or ((suffix == "-over") and 1.15 or 1.0)
    if bar._thumbMid then bar._thumbMid:SetVertexColor(c, c, c, 1) end
    if bar._thumbTop then bar._thumbTop:SetVertexColor(c, c, c, 1) end
    if bar._thumbBot then bar._thumbBot:SetVertexColor(c, c, c, 1) end
end

local function cbSync(bar)
    local slider = bar._slider
    if not slider then return end
    local minV, maxV = slider:GetMinMaxValues()
    minV = minV or 0
    maxV = maxV or 0
    local range = maxV - minV

    if range <= 0 then
        if not bar._alwaysShow then
            bar:Hide()
            if bar._upBtn then bar._upBtn:Hide() end
            if bar._downBtn then bar._downBtn:Hide() end
            return
        end
        bar:Show()
        if bar._upBtn then bar._upBtn:Show() end
        if bar._downBtn then bar._downBtn:Show() end
        if bar._thumb then bar._thumb:Hide() end
        return
    end

    bar:Show()
    if bar._upBtn then bar._upBtn:Show() end
    if bar._downBtn then bar._downBtn:Show() end
    if bar._thumb then bar._thumb:Show() end

    local trackH = bar:GetHeight() or 0
    if trackH <= 0 then return end

    local thumbH = trackH * math_max(0.18, math_min(0.6, 1 / (1 + range / trackH)))
    if thumbH < CB_MIN_THUMB then thumbH = CB_MIN_THUMB end
    if thumbH > trackH then thumbH = trackH end
    bar._thumb:SetHeight(thumbH)

    local val = slider:GetValue() or minV
    local frac = (val - minV) / range
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    local travel = trackH - thumbH
    bar._thumb:ClearAllPoints()
    bar._thumb:SetPoint("TOP", bar, "TOP", 0, -(frac * travel))
end

local function cbOnThumbUpdate(thumb)
    local bar = thumb._bar
    local slider = bar and bar._slider
    if not slider then return end
    local minV, maxV = slider:GetMinMaxValues()
    minV = minV or 0
    maxV = maxV or 0
    local range = maxV - minV
    if range <= 0 then return end

    local trackTop = bar:GetTop()
    local thumbTop = thumb:GetTop()
    local trackH = bar:GetHeight() or 0
    local thumbH = thumb:GetHeight() or 0
    local travel = trackH - thumbH
    if not (trackTop and thumbTop) or travel <= 0 then return end

    local frac = (trackTop - thumbTop) / travel
    if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
    local newVal = minV + frac * range
    if math_abs(newVal - (slider:GetValue() or minV)) >= 0.5 then
        slider:SetValue(newVal)
    end
end

local function applyArrowAtlas(tex, atlas, fallbackAtlas)
    if not tex then return end
    tex:SetTexture(nil)
    if not NE.tex.SetAtlas(tex, atlas, false) and fallbackAtlas then
        NE.tex.SetAtlas(tex, fallbackAtlas, false)
    end
end

local function cbReskinArrow(button, normalAtlas, overAtlas, downAtlas, bar, anchor)
    if not button then return end
    local n = button:GetNormalTexture()
    local p = button:GetPushedTexture()
    local d = button:GetDisabledTexture()
    local h = button:GetHighlightTexture()
    applyArrowAtlas(n, normalAtlas)
    if n then n:SetVertexColor(1, 1, 1, 1) end
    applyArrowAtlas(p, normalAtlas)
    if p then p:SetVertexColor(0.65, 0.65, 0.65, 1) end
    applyArrowAtlas(d, normalAtlas)
    if d then d:SetDesaturated(true); d:SetAlpha(0.35) end
    applyArrowAtlas(h, normalAtlas)
    if h then h:SetBlendMode("ADD"); h:SetVertexColor(1, 1, 1, 0.35) end
    button:SetSize(CB_ARROW_W, CB_ARROW_H)
    button:ClearAllPoints()
    if anchor == "TOP" then
        button:SetPoint("BOTTOM", bar, "TOP", 0, CB_ARROW_GAP)
    else
        button:SetPoint("TOP", bar, "BOTTOM", 0, -CB_ARROW_GAP)
    end
    button:EnableMouse(true)
    button:Show()
end

function NE.scrollbar.BuildCustom(scrollFrame, opts)
    if not scrollFrame then return nil end
    if scrollFrame._neCustomBar then return scrollFrame._neCustomBar end

    local name = scrollFrame.GetName and scrollFrame:GetName()
    local slider = (name and _G[name .. "ScrollBar"]) or scrollFrame.ScrollBar or scrollFrame.scrollBar
    if not slider then return nil end
    local sName = slider.GetName and slider:GetName()
    local upBtn = sName and _G[sName .. "ScrollUpButton"]
    local downBtn = sName and _G[sName .. "ScrollDownButton"]

    opts = opts or {}
    local xInset = opts.x ~= nil and -opts.x or CB_X_INSET
    local wantArrows = opts.arrows ~= false

    if wantArrows then
        local newParent = scrollFrame:GetParent() or scrollFrame
        if upBtn then upBtn:SetParent(newParent) end
        if downBtn then downBtn:SetParent(newParent) end
        local function arrowClick(dir)
            return function()
                if not (slider and slider.GetValue) then return end
                local mn, mx = slider:GetMinMaxValues()
                local step = slider.GetValueStep and slider:GetValueStep() or nil
                if not step or step <= 0 then step = (slider:GetHeight() or 32) / 2 end
                local v = slider:GetValue() + dir * step
                if v < mn then v = mn elseif v > mx then v = mx end
                slider:SetValue(v)
                pcall(PlaySound, "UChatScrollButton")
            end
        end
        if upBtn then upBtn:SetScript("OnClick", arrowClick(-1)) end
        if downBtn then downBtn:SetScript("OnClick", arrowClick(1)) end
    end

    slider:Hide()
    if slider.HookScript then slider:HookScript("OnShow", function(s) s:Hide() end) end
    if not wantArrows then
        if upBtn then upBtn:Hide(); if upBtn.HookScript then upBtn:HookScript("OnShow", function(s) s:Hide() end) end end
        if downBtn then downBtn:Hide(); if downBtn.HookScript then downBtn:HookScript("OnShow", function(s) s:Hide() end) end end
    end

    local bar = CreateFrame("Frame", nil, scrollFrame:GetParent() or scrollFrame)
    bar:SetWidth(CB_WIDTH)
    local barYInset = wantArrows and (CB_ARROW_H + CB_ARROW_GAP) or 0
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", xInset, -barYInset)
    bar:SetPoint("BOTTOMLEFT", scrollFrame, "BOTTOMRIGHT", xInset, barYInset)
    bar:SetFrameStrata(scrollFrame:GetFrameStrata() or "HIGH")
    bar:SetFrameLevel((scrollFrame:GetFrameLevel() or 1) + 6)
    bar._slider = slider
    bar._alwaysShow = opts.alwaysShow and true or false

    if wantArrows then
        cbReskinArrow(upBtn, "minimal-scrollbar-arrow-top", "minimal-scrollbar-arrow-top-over", "minimal-scrollbar-arrow-top-down", bar, "TOP")
        cbReskinArrow(downBtn, "minimal-scrollbar-arrow-bottom", "minimal-scrollbar-arrow-bottom-over", "minimal-scrollbar-arrow-bottom-down", bar, "BOTTOM")
        if upBtn then upBtn:SetFrameStrata(bar:GetFrameStrata()); upBtn:SetFrameLevel(bar:GetFrameLevel() + 1) end
        if downBtn then downBtn:SetFrameStrata(bar:GetFrameStrata()); downBtn:SetFrameLevel(bar:GetFrameLevel() + 1) end
        bar._upBtn, bar._downBtn = upBtn, downBtn
    end

    local tTop = bar:CreateTexture(nil, "BACKGROUND")
    setScrollAtlas(tTop, "minimal-scrollbar-track-top", true)
    tTop:SetWidth(CB_WIDTH); tTop:SetHeight(CB_CAP_H)
    tTop:SetPoint("TOP", bar, "TOP", 0, 0)

    local tBot = bar:CreateTexture(nil, "BACKGROUND")
    setScrollAtlas(tBot, "minimal-scrollbar-track-bottom", true)
    tBot:SetWidth(CB_WIDTH); tBot:SetHeight(CB_CAP_H)
    tBot:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)

    local tMid = bar:CreateTexture(nil, "BACKGROUND")
    setScrollAtlas(tMid, "!minimal-scrollbar-track-middle", false)
    tMid:SetPoint("TOPLEFT", tTop, "BOTTOMLEFT", 0, 0)
    tMid:SetPoint("BOTTOMRIGHT", tBot, "TOPRIGHT", 0, 0)

    local thumb = CreateFrame("Frame", nil, bar)
    thumb:SetWidth(CB_WIDTH)
    thumb:SetHeight(CB_MIN_THUMB)
    thumb:SetPoint("TOP", bar, "TOP", 0, 0)
    thumb:SetFrameLevel((bar:GetFrameLevel() or 1) + 2)
    thumb:EnableMouse(true)
    thumb._bar = bar
    bar._thumb = thumb

    local thMid = thumb:CreateTexture(nil, "ARTWORK")
    setScrollAtlas(thMid, "minimal-scrollbar-small-thumb-middle", false)
    thMid:SetPoint("TOPLEFT", thumb, "TOPLEFT", 0, -CB_CAP_H)
    thMid:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", 0, CB_CAP_H)
    bar._thumbMid = thMid

    local thTop = thumb:CreateTexture(nil, "OVERLAY")
    setScrollAtlas(thTop, "minimal-scrollbar-small-thumb-top", true)
    thTop:SetWidth(CB_WIDTH); thTop:SetHeight(CB_CAP_H)
    thTop:SetPoint("TOP", thumb, "TOP", 0, 0)
    bar._thumbTop = thTop

    local thBot = thumb:CreateTexture(nil, "OVERLAY")
    setScrollAtlas(thBot, "minimal-scrollbar-small-thumb-bottom", true)
    thBot:SetWidth(CB_WIDTH); thBot:SetHeight(CB_CAP_H)
    thBot:SetPoint("BOTTOM", thumb, "BOTTOM", 0, 0)
    bar._thumbBot = thBot

    thumb:SetScript("OnMouseDown", function(self)
        cbSetThumbState(bar, "-down")
        self._dragging = true
        self:SetScript("OnUpdate", function(s)
            local trackTop = bar:GetTop()
            local trackH = bar:GetHeight() or 0
            local thumbH = s:GetHeight() or 0
            if not trackTop then return end
            local _, cursorY = GetCursorPosition()
            local scale = bar:GetEffectiveScale() or 1
            cursorY = cursorY / scale
            local desiredTop = cursorY + (thumbH / 2)
            local maxTop = trackTop
            local minTop = trackTop - (trackH - thumbH)
            if desiredTop > maxTop then desiredTop = maxTop end
            if desiredTop < minTop then desiredTop = minTop end
            s:ClearAllPoints()
            s:SetPoint("TOP", bar, "TOP", 0, -(maxTop - desiredTop))
            cbOnThumbUpdate(s)
        end)
    end)
    thumb:SetScript("OnMouseUp", function(self)
        self._dragging = false
        self:SetScript("OnUpdate", nil)
        cbSetThumbState(bar, "")
        cbSync(bar)
    end)
    thumb:SetScript("OnEnter", function() if not thumb._dragging then cbSetThumbState(bar, "-over") end end)
    thumb:SetScript("OnLeave", function() if not thumb._dragging then cbSetThumbState(bar, "") end end)

    local function scrollByWheel(delta)
        if not (slider and slider.GetMinMaxValues and slider.GetValue) then return end
        local mn, mx = slider:GetMinMaxValues()
        mn, mx = mn or 0, mx or 0
        if mx <= mn then return end
        local step = slider.GetValueStep and slider:GetValueStep() or 0
        if not step or step <= 0 then step = 16 end
        local v = (slider:GetValue() or mn) - ((delta or 0) * step * 3)
        if v < mn then v = mn elseif v > mx then v = mx end
        slider:SetValue(v)
        cbSync(bar)
    end
    scrollFrame._neScrollWheel = scrollByWheel
    bar._neScrollWheel = scrollByWheel

    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(_, delta) scrollByWheel(delta) end)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(_, delta) scrollByWheel(delta) end)
    thumb:EnableMouseWheel(true)
    thumb:SetScript("OnMouseWheel", function(_, delta) scrollByWheel(delta) end)

    local function sync() cbSync(bar) end
    scrollFrame:HookScript("OnVerticalScroll", sync)
    scrollFrame:HookScript("OnScrollRangeChanged", sync)
    if slider.HookScript then slider:HookScript("OnValueChanged", sync) end

    local accum = 0
    scrollFrame:HookScript("OnUpdate", function(_, elapsed)
        accum = accum + (elapsed or 0)
        if accum < 0.1 then return end
        accum = 0
        if not thumb._dragging then cbSync(bar) end
    end)

    scrollFrame._neCustomBar = bar
    sync()
    NE.After(0, sync)
    return bar
end

if _G.FauxScrollFrame_Update and _G.hooksecurefunc then
    _G.hooksecurefunc("FauxScrollFrame_Update", function(scrollFrame)
        if scrollFrame and scrollFrame._neCustomBar then
            cbSync(scrollFrame._neCustomBar)
        end
    end)
end

-- ============================================================================
-- FrameUtil, ItemButton, Scale, PanelManager, Module Registration
-- ============================================================================
NE.FrameUtil = {}

function NE.FrameUtil.EscClose(frame)
    local name = type(frame) == "string" and frame or (frame and frame.GetName and frame:GetName())
    if not name then return end
    for _, n in ipairs(UISpecialFrames) do
        if n == name then return end
    end
    tinsert(UISpecialFrames, name)
end

function NE.FrameUtil.SetShown(obj, on)
    if not obj then return end
    if on then obj:Show() else obj:Hide() end
end

function NE.FrameUtil.SetEnabled(obj, on)
    if not obj then return end
    if obj.Enable then
        if on then obj:Enable() else obj:Disable() end
        return
    end
    obj:EnableMouse(on and true or false)
    if not on and obj.ClearFocus then obj:ClearFocus() end
    if obj.SetTextColor then
        if on then obj:SetTextColor(1, 1, 1) else obj:SetTextColor(0.5, 0.5, 0.5) end
    end
end

function NE.FrameUtil.WireLiveTooltip(frame, enter, leave)
    if not (frame and enter) then return end
    local function onEnter(self, ...)
        enter(self, ...)
        self.UpdateTooltip = onEnter
    end
    frame:SetScript("OnEnter", onEnter)
    frame:SetScript("OnLeave", function(self, ...)
        self.UpdateTooltip = nil
        if leave then
            leave(self, ...)
        elseif _G.GameTooltip then
            _G.GameTooltip:Hide()
        end
    end)
    return onEnter
end

function NE.FrameUtil.WirePanelSounds(frame, openKit, closeKit, fallbackOpen, fallbackClose)
    if not frame or frame._neSoundWatcher then return end
    local function play(kit, fallback)
        if kit then
            local ok = pcall(PlaySound, kit)
            if ok then return end
        end
        if fallback then pcall(PlaySound, fallback) end
    end
    local w = CreateFrame("Frame", nil, frame)
    w:SetScript("OnShow", function() play(openKit, fallbackOpen) end)
    w:SetScript("OnHide", function() play(closeKit, fallbackClose) end)
    frame._neSoundWatcher = w
end

NE.itembtn = {}
function NE.itembtn.WrapTextByQuality(name, quality)
    local c = quality ~= nil and _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[quality]
    if c and c.hex then
        return c.hex .. (name or "") .. "|r"
    end
    return name or ""
end

NE.scale = {
    SetFrame = function() end,
    Apply = function() end,
}

NE.panelmgr = {
    Register = function() end,
}

-- Register the module with DragonUI548's module lifecycle.
local AuctionHouseModule = {
    initialized = true,
    applied = true,
}

if addon.RegisterModule then
    addon:RegisterModule("auctionhouse", AuctionHouseModule,
        NE.L["Auction House"],
        NE.L["Modern visual shell for Buy/Sell/Auctions with optional Auctionator tab embedding."],
        { lifecyclePrefix = "AuctionHouse", loadOnce = true })
end

function NE.RegisterPanel() end

function addon.ApplyAuctionHouseSystem()
    AuctionHouseModule.applied = NE.IsEnabled()
end

function addon.RestoreAuctionHouseSystem()
    AuctionHouseModule.applied = false
    if NE.ah and NE.ah.Hide then
        NE.ah.Hide()
    end
end

function addon.RefreshAuctionHouseSystem()
    if NE.IsEnabled() then
        addon.ApplyAuctionHouseSystem()
    else
        addon.RestoreAuctionHouseSystem()
    end
end
