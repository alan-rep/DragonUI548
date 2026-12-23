-- Copyright (c) 2026 NeticSoul. Licensed under the MIT License; see LICENSE.

local addon = select(2, ...)

local parts = addon.merchantParts or {}
addon.merchantParts = parts
local localized = parts.localized

local BUTTON_NAME = "DragonUI_MerchantSellAllJunkButton"
local DIALOG_KEY = "DRAGONUI_SELL_ALL_JUNK"
local WARNING_KEY = "You are about to sell all junk items and will not be able to buy them back.\n\nAre you sure you want to proceed?"
local REFRESH_EVENTS = { "MERCHANT_SHOW", "MERCHANT_UPDATE", "BAG_UPDATE" }

-- Grey links carry this colour code even while GetItemInfo knows nothing about the item.
local GREY_LINK_START = "|cff9d9d9d"

local BATCH_SIZE = 6
local BATCH_INTERVAL = 0.15

local stateQueued = false
local sellSession = 0

local function isJunk(link, quality)
    if not link then
        return false
    end
    local grey = (quality == 0) or (link:sub(1, 10) == GREY_LINK_START)
    if not grey then
        return false
    end
    local price = select(11, GetItemInfo(link))
    -- Require an explicit positive vendor price so unsellable grey items are never clicked.
    return price ~= nil and price > 0
end

local function forEachJunkSlot(visit)
    for container = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, GetContainerNumSlots(container) or 0 do
            local _, count, locked, quality, _, _, link = GetContainerItemInfo(container, slot)
            link = link or GetContainerItemLink(container, slot)
            if not locked and isJunk(link, quality) then
                visit(container, slot, link, count or 1)
            end
        end
    end
end

local function countJunk()
    local total = 0
    forEachJunkSlot(function()
        total = total + 1
    end)
    return total
end

local function merchantReady()
    local window = _G.MerchantFrame
    return window ~= nil and window:IsShown() and window.selectedTab == 1
end

local function sellEveryJunkItem(onComplete)
    if not merchantReady() then
        if onComplete then onComplete(0, 0) end
        return 0, 0
    end

    local queue = {}
    local totalItems, totalCopper = 0, 0
    forEachJunkSlot(function(bag, slot, link, count)
        local price = select(11, GetItemInfo(link)) or 0
        queue[#queue + 1] = { bag = bag, slot = slot, count = count, copper = price * count }
        totalItems = totalItems + count
        totalCopper = totalCopper + price * count
    end)

    if #queue == 0 then
        if onComplete then onComplete(0, 0) end
        return 0, 0
    end

    sellSession = sellSession + 1
    local thisSession = sellSession
    local cursor, soldItems, soldCopper = 1, 0, 0

    local function sellBatch()
        if thisSession ~= sellSession or not merchantReady() then
            if soldItems > 0 then
                addon:Print(string.format(localized("Selling %d junk item(s) for %s."), soldItems, GetMoneyString(soldCopper)))
            end
            if onComplete then onComplete(soldItems, soldCopper) end
            return
        end

        local soldNow = 0
        while cursor <= #queue and soldNow < BATCH_SIZE do
            if not merchantReady() then
                break
            end
            local item = queue[cursor]
            cursor = cursor + 1
            local _, _, locked = GetContainerItemInfo(item.bag, item.slot)
            if not locked and pcall(UseContainerItem, item.bag, item.slot) then
                soldItems = soldItems + item.count
                soldCopper = soldCopper + item.copper
                soldNow = soldNow + 1
            end
        end

        if cursor <= #queue and merchantReady() then
            addon:After(BATCH_INTERVAL, sellBatch)
        else
            if soldItems > 0 then
                addon:Print(string.format(localized("Selling %d junk item(s) for %s."), soldItems, GetMoneyString(soldCopper)))
            end
            if onComplete then onComplete(soldItems, soldCopper) end
        end
    end

    sellBatch()
    return totalItems, totalCopper
end
parts.sellEveryJunkItem = sellEveryJunkItem

function parts.cancelSellJunk()
    sellSession = sellSession + 1
end

local function applyJunkState(button)
    stateQueued = false
    if not button:IsVisible() then
        return
    end
    local junk = countJunk()
    SetDesaturation(button.Icon, junk == 0)
    if junk > 0 then
        button:Enable()
    else
        button:Disable()
    end
end

local function queueJunkState(button)
    if stateQueued or not button:IsVisible() then
        return
    end
    stateQueued = true
    addon:After(0, function()
        applyJunkState(button)
    end)
end

local function defineDialog()
    if StaticPopupDialogs[DIALOG_KEY] then
        return
    end
    local dialog = { timeout = 0, whileDead = 1, hideOnEscape = 1 }
    dialog.text = localized(WARNING_KEY)
    dialog.button1, dialog.button2 = YES, NO
    -- A truthy return from OnAccept keeps the popup open, so drop the sale totals.
    dialog.OnAccept = function()
        sellEveryJunkItem()
    end
    StaticPopupDialogs[DIALOG_KEY] = dialog
end

local function askToSell()
    GameTooltip:Hide()
    StaticPopup_Show(DIALOG_KEY)
end

local function describe(button)
    local tip = GameTooltip
    tip:SetOwner(button, "ANCHOR_RIGHT")
    tip:SetText(localized("Sell all junk items"))
    tip:Show()
end

function parts.buildSellButton()
    local window = _G.MerchantFrame
    if not window or _G[BUTTON_NAME] then
        return
    end

    local button = CreateFrame("Button", BUTTON_NAME, window)
    button:SetSize(36, 36)
    button:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", 160, 33)

    local icon = button:CreateTexture(nil, "BORDER")
    icon:SetAtlasTexture("spellicon-256x256-selljunk", false)
    icon:SetAllPoints(button)
    button.Icon = icon

    local shine = button:CreateTexture(nil, "HIGHLIGHT")
    shine:SetAllPoints(button)
    shine:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    shine:SetBlendMode("ADD")
    button:SetHighlightTexture(shine)
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    defineDialog()

    local handlers = {
        OnEvent = queueJunkState,
        OnShow = queueJunkState,
        OnClick = askToSell,
        OnEnter = describe,
        OnLeave = GameTooltip_Hide,
    }
    for script, handler in pairs(handlers) do
        button:SetScript(script, handler)
    end
    for _, event in ipairs(REFRESH_EVENTS) do
        button:RegisterEvent(event)
    end

    queueJunkState(button)
end
