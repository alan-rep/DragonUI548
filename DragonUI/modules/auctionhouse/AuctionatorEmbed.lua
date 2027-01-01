-- DragonUI_NewEra/modules/auctionhouse/AuctionatorEmbed.lua
-- Full embed + reskin of Auctionator's UI inside the NE Auction House shell.
--
-- Auctionator builds ALL of its Buy/Sell/More UI as ONE frame -- Atr_Main_Panel, parented to the
-- legacy AuctionFrame at TOPLEFT (210, 0), with its left-column controls hanging off at negative
-- x offsets (down to -195) and a few pieces poking past the panel's right edge (+66). The old
-- TabBridge behavior for its tabs was to UNCLOAK the legacy AuctionFrame and dismiss the shell,
-- dropping the player back into the stock Blizzard window.
--
-- This module instead reparents Atr_Main_Panel INTO the shell's ExternalPane and keeps the legacy
-- AuctionFrame permanently cloaked. That works because the cloak never :Hide()s AuctionFrame --
-- it stays :IsShown() == true, which is the only thing Auctionator's own logic ever checks (its
-- scans, shift-click search, tab state all test AuctionFrame:IsShown(), never alpha). The panel's
-- children keep their panel-relative anchors, so the whole three-tab UI moves as one unit; only
-- the handful of pieces that overflow the shell's 800px width get re-anchored individually.
--
-- The reskin pass then swaps Auctionator's parchment/tooltip-border chrome for the same treatment
-- the shell's own panes use: uniform dark fill (WHITE8X8 0.06/0.06/0.07) + gold-trim AttachInset
-- panels, minimal-scrollbar BuildCustom bars, zebra-striped rows with additive gold hover, the
-- Browse-style dark search box, and reskinned Current/History/Other top tabs.
--
-- Everything is fail-safe: each step is pcall'd and nil-guarded, so a different Auctionator build
-- missing a frame just skips that step; if Atr_Main_Panel never appears at all, ATR.IsEmbedded()
-- stays false and TabBridge falls back to the old uncloak-and-dismiss behavior untouched.

local addon = select(2, ...)
local NE = addon and addon._AHCompat
if not NE then return end
if not NE then return end

NE.ah = NE.ah or {}
local AH = NE.ah
AH.atr = AH.atr or {}
local ATR = AH.atr

----------------------------------------------------------------------
-- Layout knobs. Auctionator was designed to sit in the legacy AuctionFrame, whose content area is
-- ~820px wide (its own modal mask is 820 wide) -- WIDER than the shell's default 800. So while an
-- Auctionator tab is active the shell is grown to ATR_W x ATR_H (SetWindowForExternal below) and
-- restored to the shell's own BASE_W x BASE_H when a base Buy/Sell/Auctions tab is selected.
--
-- PANEL_X centers Auctionator's content (which spans panel x -195 .. +588, width ~783) inside the
-- grown window: panel + 196 == ATR_W/2. PANEL_Y = -8 lifts the layout so the search row (panel
-- y -45) lands near the shell's own top-bar controls and the 447-tall layout clears the money bar.
----------------------------------------------------------------------
local BASE_W, BASE_H = 840, 538      -- shell's own default (Window.lua createWindow)
local ATR_W,  ATR_H  = 840, 538      -- matches base shell width so switching tabs never resizes
-- Content spans panel x -192 (left col) .. +614 (results inset incl. scrollbar) = 806px.
-- Centered inside ATR_W (840) -> 17px symmetric margin on both left and right edges.
local PANEL_X, PANEL_Y = 209, -8
local SIDE_MARGIN = 17
local TOPBAR_Y = -24 -- window y=-32 (sits cleanly inside DragonUI's top streaks header band)
local LIST_L, LIST_R = 6, 614
-- Unified 3-zone grid shared across Buy, Sell, and Undercuts:
--   Zone 1 (Top Action Bar):   panel y = -24 .. -46 (search + Recherche/Advanced/Scan/Options)
--   Zone 2 (Left Column):      panel x = -192..+2, y = -56 .. -460 (identical frame on all 3 tabs)
--   Zone 3 (Right Context+List): context strip y = -56 .. -112, top tabs on LIST_INSET_TOP (-128),
--                                12 rows x 25px = 300px (-154 .. -454) matching LEFTCOL_B (-460).
local HEADINGS_Y = -114
local LIST_INSET_TOP = HEADINGS_Y - 14 -- -128
local LIST_SCROLL_TOP = LIST_INSET_TOP - 26 -- -154 (clears 22px header strip + border)
local LIST_ROW_H = 25
local LIST_VISIBLE_ROWS = 12

local LEFTCOL_L, LEFTCOL_T = -192, -56
local LEFTCOL_R, LEFTCOL_B = 2, -460

-- Exact Atr_Main_Panel-relative coordinates for the Buy / Undercuts left column.
-- Both tabs share a 36px header strip (-56..-92), a 1px divider at -92, list rows starting
-- directly below at -98, and bottom action buttons anchored cleanly above LEFTCOL_B (-460).
local BUYMORE_WIDGETS = {
  { name = "Atr_DropDownSL",         point = "TOPLEFT", x = -192, y = -63,  center = true },
  { name = "Atr_ActiveItems_Text",   point = "TOPLEFT", x = -192, y = -69,  center = true },
  { name = "Atr_Hlist_ScrollFrame",  point = "TOPLEFT", x = -184, y = -98   },
  { name = "Atr_Hlist",              point = "TOPLEFT", x = -184, y = -98   },
  { name = "Atr_AddToSListButton",   point = "TOPLEFT", x = -185, y = -370, w = 86  },
  { name = "Atr_RemFromSListButton", point = "TOPLEFT", x = -91,  y = -370, w = 86  },
  { name = "Atr_SrchSListButton",    point = "TOPLEFT", x = -160, y = -392, w = 130, center = true },
  { name = "Atr_MngSListsButton",    point = "TOPLEFT", x = -170, y = -414, w = 145, center = true },
  { name = "Atr_NewSListButton",     point = "TOPLEFT", x = -160, y = -436, w = 125, center = true },
  { name = "Atr_CheckActiveButton",  point = "TOPLEFT", x = -175, y = -434, w = 160, center = true },
}

local WHITE = "Interface\\Buttons\\WHITE8X8"

local function isAddonLoaded(name)
  if NE.IsAddOnLoaded then return NE.IsAddOnLoaded(name) end
  if _G.IsAddOnLoaded then
    local ok, loaded = pcall(_G.IsAddOnLoaded, name)
    return ok and loaded and true or false
  end
  return false
end

local function isAuctionatorLoaded()
  return isAddonLoaded("Auctionator")
    or isAddonLoaded("AuctionatorRemastered")
    or (_G.Atr_Main_Panel ~= nil)
end

function ATR.IsEmbedded()
  return ATR._embedded and true or false
end

-- Grow the shell to Auctionator's native footprint while one of its tabs is active, and restore
-- the shell's own size on the base tabs. Called from Window.lua's setMode. The shell's chrome
-- (rock bg, streaks, nineslice, close button, money bar, base tabs) all anchor to the frame's
-- edges, so it reflows cleanly on resize; the base panes are hidden while external, so their
-- resize is invisible.
function ATR.SetWindowForExternal(active)
  local f = AH.frame
  if not (f and ATR._embedded) then return end
  if active then
    if not ATR._sizedForAtr then
      ATR._sizedForAtr = true
      f:SetSize(ATR_W, ATR_H)
    end
  elseif ATR._sizedForAtr then
    ATR._sizedForAtr = nil
    f:SetSize(BASE_W, BASE_H)
  end
end

----------------------------------------------------------------------
-- Shared styling helpers (mirroring the conventions in Browse.lua/Sell.lua/Window.lua).
----------------------------------------------------------------------

-- Reverse of Window.lua's cloak, which may already have run over Atr_Main_Panel while it was
-- still a child of AuctionFrame (AH.Show cloaks the whole legacy tree before this module gets to
-- reparent on the same event): alpha back to 1, plus mouse re-enabled ONLY on the interactive
-- widget types. Show/Hide states are intentionally untouched.
--
-- Why type-aware (not the blanket EnableMouse(true) that Window.lua's restoreFrameTree uses):
-- Auctionator's containers -- Atr_Main_Panel itself, Atr_Hlist, Atr_HeadingsBar, Atr_SellControls
-- -- are plain <Frame>s with NO enableMouse in the XML, i.e. mouse-TRANSPARENT by design so clicks
-- fall through to the row/heading buttons layered over them. Blanket-enabling mouse turned the
-- full-area Atr_Main_Panel into a click-eater sitting over its own AuctionatorEntry/HEntry rows, so
-- NO list row was clickable on ANY tab. The cloak only ever disabled mouse on widgets that HAD it
-- (Auctionator's Buttons/EditBoxes/ScrollFrames -- verified: every drop target in Auctionator.xml
-- is a Button), so re-enabling just those restores exactly the original interactivity and leaves
-- the containers transparent.
local function restoreTree(frame, depth)
  if not frame or (depth or 0) > 10 then return end
  if frame.SetAlpha then pcall(frame.SetAlpha, frame, 1) end
  local ot = frame.GetObjectType and frame:GetObjectType()
  if ot == "Button" or ot == "CheckButton" or ot == "EditBox" or ot == "Slider"
     or ot == "ScrollFrame" then
    if frame.EnableMouse then pcall(frame.EnableMouse, frame, true) end
  end
  if ot == "ScrollFrame" or ot == "Slider" then
    if frame.EnableMouseWheel then pcall(frame.EnableMouseWheel, frame, true) end
  end
  if frame.GetChildren then
    local kids = { frame:GetChildren() }
    for i = 1, #kids do restoreTree(kids[i], (depth or 0) + 1) end
  end
end

local function darkFill(host, r, g, b, a)
  local t = host:CreateTexture(nil, "BACKGROUND")
  t:SetTexture(WHITE)
  t:SetVertexColor(r or 0.06, g or 0.06, b or 0.07, a or 0.95)
  t:SetAllPoints(host)
  return t
end

-- Textured panel background that fills `host` at the art's TRUE proportions: it shows a centered
-- sub-region of the atlas whose aspect matches the host, instead of stretching the whole art to
-- fit (which squashes the wide sell-panel art when the host is a different shape -- e.g.
-- Auctionator's tall-narrow left column). Re-crops on size change; falls back to the flat dark
-- fill if the atlas isn't registered.
local function croppedInsetBg(host, atlasName)
  local t = host:CreateTexture(nil, "BACKGROUND")
  t:SetAllPoints(host)
  local entry = NE.tex and NE.tex._atlasEntry and NE.tex._atlasEntry(atlasName)
  if not (entry and NE.tex.SetAtlas and NE.tex.SetAtlas(t, atlasName, false)) then
    t:SetTexture(WHITE)
    t:SetVertexColor(0.06, 0.06, 0.07, 0.95)
    return t
  end
  local uL, uR = entry.left or 0, entry.right or 1
  local vT, vB = entry.top or 0, entry.bottom or 1
  local artAspect = (entry.width or 1) / (entry.height or 1)
  local function recrop()
    local fw, fh = host:GetWidth(), host:GetHeight()
    if not (fw and fh and fw > 0 and fh > 0) then return end
    local fa = fw / fh
    if fa < artAspect then
      -- host narrower than the art: keep full height, crop width to a centered vertical slice.
      local keep = fa / artAspect
      local m = (uR - uL) * (1 - keep) / 2
      t:SetTexCoord(uL + m, uR - m, vT, vB)
    else
      -- host wider than the art: keep full width, crop height to a centered horizontal band.
      local keep = artAspect / fa
      local m = (vB - vT) * (1 - keep) / 2
      t:SetTexCoord(uL, uR, vT + m, vB - m)
    end
  end
  recrop()
  NE.After(0, recrop)
  host:HookScript("OnSizeChanged", recrop)
  return t
end

local function attachInset(host, tlx, tly, brx, bry)
  if NE.nineslice and NE.nineslice.AttachInset then
    local ok, ns = pcall(NE.nineslice.AttachInset, host, tlx or 0, tly or 0, brx or 0, bry or 0)
    if ok then return ns end
  end
end

-- Hide a frame's own texture regions whose file path contains any of the given substrings
-- (plain find). Used to kill parchment/dialog-header art baked into Auctionator's XML that has
-- no global name to address directly.
local function hideTexturesByFile(frame, ...)
  if not (frame and frame.GetRegions) then return end
  local pats = { ... }
  for j = 1, #pats do pats[j] = string.lower(pats[j]) end
  local regions = { frame:GetRegions() }
  for i = 1, #regions do
    local r = regions[i]
    if r and r.IsObjectType and r:IsObjectType("Texture") and r.GetTexture then
      local file = r:GetTexture()
      if type(file) == "string" then
        local lfile = string.lower(file)
        for j = 1, #pats do
          if string.find(lfile, pats[j], 1, true) then
            r:SetTexture(nil)
            r:Hide()
            break
          end
        end
      end
    end
  end
end

-- Browse.lua's search-box treatment for a stock InputBoxTemplate-style EditBox: hide the gold
-- input art, dark tooltip backdrop instead. Handles both named pieces ($parentLeft/Middle/Right)
-- and unnamed Common-Input-Border regions.
--
-- `flat` (used for MoneyInputFrameTemplate's Gold/Silver/Copper boxes) draws a plain dark fill and
-- NO border edge. The bordered backdrop's tiled edge (12px per side) is wider than the ~25px
-- Silver/Copper boxes can hold, so it overflowed the box bounds and bled over the denomination
-- coin icons anchored just past each box's right edge -- making the coins look like they sat under
-- the boxes. A borderless fill stays strictly within the box (the coins, drawn on a higher layer,
-- read cleanly beside it) and keeps all three money boxes looking consistent with each other.
local function reskinInput(eb, flat)
  if not eb or eb._neAtrSkinned then return end
  eb._neAtrSkinned = true
  local n = eb.GetName and eb:GetName()
  local found = false
  if n then
    for _, s in ipairs({ "Left", "Middle", "Right" }) do
      local t = _G[n .. s]
      if t and t.Hide then t:Hide(); found = true end
    end
  end
  if not found then
    hideTexturesByFile(eb, "Common-Input-Border")
  end
  if flat then
    if eb.SetBackdrop then eb:SetBackdrop(nil) end
    -- Draw the rounded dark Bagster-style backdrop on a lower child frame so Auctionator's own
    -- coin icon stays crisp on top, inset -2 on the right so Gold/Silver/Copper stay separated.
    NE.StyleInputBox(eb, { compact = true, bgFrame = true, padLeft = -2, padRight = -2, padTop = 1, padBottom = -1 })
    return
  end
  NE.StyleInputBox(eb)
  -- Stock InputBoxTemplate draws its left border outside the EditBox (x=-5) with 0 text insets.
  -- Give our flush-bordered boxes explicit inner padding so text & selection highlight stay inside.
  if eb.SetTextInsets then
    local w = eb.GetWidth and eb:GetWidth() or 0
    if w > 0 and w <= 50 then
      eb:SetTextInsets(5, 5, 2, 2)
    else
      eb:SetTextInsets(8, 8, 2, 2)
    end
  end
end

-- NE list-row treatment (zebra stripe + additive gold hover/pressed) for Auctionator's row
-- buttons. Replacing the highlight texture keeps LockHighlight-based selection working -- the
-- locked state just shows our gold wash instead of the stock blue.
local function reskinRow(btn, i)
  if not btn or btn._neAtrSkinned then return end
  btn._neAtrSkinned = true
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture(WHITE)
  bg:SetAllPoints(btn)
  bg:SetVertexColor(0.07, 0.07, 0.08, (i % 2 == 0) and 0.30 or 0.20)
  btn:SetHighlightTexture(WHITE)
  local hl = btn:GetHighlightTexture()
  if hl then hl:SetVertexColor(1, 0.82, 0, 0.12); hl:SetBlendMode("ADD") end
  btn:SetPushedTexture(WHITE)
  local pt = btn:GetPushedTexture()
  if pt then pt:SetVertexColor(1, 0.82, 0, 0.20); pt:SetBlendMode("ADD") end
end

-- Minimal scrollbar for a FauxScrollFrame, with the same strata fix every list in this window
-- needs (see Browse.lua): the shell is DIALOG, BuildCustom's bar defaults to HIGH -- behind the
-- rows -- and the arrows were leveled against the bar's build-time strata.
local function buildBar(scroll, opts)
  if not (scroll and NE.scrollbar and NE.scrollbar.BuildCustom) then return end
  local ok, bar = pcall(NE.scrollbar.BuildCustom, scroll, opts)
  if ok and bar then
    -- Keep Auctionator's FauxScroll container mouse-transparent so entry buttons behind/around it
    -- remain the primary click target even when overflow enables scrolling.
    if scroll.EnableMouse then pcall(scroll.EnableMouse, scroll, false) end
    if scroll.EnableMouseWheel then pcall(scroll.EnableMouseWheel, scroll, true) end
    if not scroll._neAtrMouseHooked then
      scroll._neAtrMouseHooked = true
      scroll:HookScript("OnShow", function(s)
        if s.EnableMouse then pcall(s.EnableMouse, s, false) end
        if s.EnableMouseWheel then pcall(s.EnableMouseWheel, s, true) end
      end)
    end

    -- FauxScrollFrameTemplate still owns an internal slider (<name>ScrollBar) even when we draw a
    -- custom bar. If that stock slider pops back shown while overflow exists, it can sit as an
    -- invisible mouse layer over row buttons. Keep it non-interactive and hidden at all times.
    local sName = scroll.GetName and scroll:GetName()
    local stock = sName and _G[sName .. "ScrollBar"]
    if stock then
      if stock.EnableMouse then pcall(stock.EnableMouse, stock, false) end
      stock:SetAlpha(0)
      if not stock._neAtrHideHooked then
        stock._neAtrHideHooked = true
        stock:HookScript("OnShow", function(s) s:Hide() end)
      end
      stock:Hide()
    end

    -- Keep the row buttons explicitly interactive; this is idempotent and avoids regressions if
    -- an external cloak/restore pass touched click-enable state earlier.
    if sName and string.find(sName, "AuctionatorScrollFrame", 1, true) then
      for i = 1, 15 do
        local row = _G["AuctionatorEntry" .. i]
        if row and row.EnableMouse then row:EnableMouse(true) end
      end
    end

    bar:SetFrameStrata("DIALOG")
    bar:SetFrameLevel((scroll:GetFrameLevel() or 1) + 10)
    if bar._upBtn then bar._upBtn:SetFrameStrata("DIALOG"); bar._upBtn:SetFrameLevel(bar:GetFrameLevel() + 1) end
    if bar._downBtn then bar._downBtn:SetFrameStrata("DIALOG"); bar._downBtn:SetFrameLevel(bar:GetFrameLevel() + 1) end

    -- BuildCustom parents the bar to the scroll frame's PARENT (Atr_Main_Panel), not the scroll
    -- frame, so it does NOT inherit Hide() when Auctionator hides a list on tabs that don't use
    -- it -- the left Hlist is hidden on the Sell tab, but its bar was left floating over the sell
    -- controls (cutting off the copper money box). Its self-sync only runs on the scroll frame's
    -- OnUpdate, which doesn't fire while hidden, so it never corrected itself. Tie the bar's
    -- visibility to the scroll frame's own shown state.
    if not scroll._neAtrBarVis then
      scroll._neAtrBarVis = true
      local function setBarShown(on)
        if on then bar:Show() else bar:Hide() end
        if bar._upBtn then if on then bar._upBtn:Show() else bar._upBtn:Hide() end end
        if bar._downBtn then if on then bar._downBtn:Show() else bar._downBtn:Hide() end end
      end
      scroll:HookScript("OnShow", function() setBarShown(true) end)
      scroll:HookScript("OnHide", function() setBarShown(false) end)
      if not scroll:IsShown() then setBarShown(false) end
    end
  end
end

----------------------------------------------------------------------
-- Embed steps
----------------------------------------------------------------------

local function embedPanel()
  local p = _G.Atr_Main_Panel
  local pane = AH.frame.ExternalPane
  p:SetParent(pane)
  p:ClearAllPoints()
  p:SetPoint("TOPLEFT", pane, "TOPLEFT", PANEL_X, PANEL_Y)
  p:SetFrameLevel((pane:GetFrameLevel() or 1) + 3)
  restoreTree(p, 0)
end

-- Re-anchor the pieces whose XML positions poke past the shell's 800px width (they were tuned
-- for the 832-wide legacy AuctionFrame). All of these are positioned ONLY in XML -- Auctionator's
-- Lua never re-anchors them -- so a one-time re-anchor here is stable.
-- AuctionatorRemastered widens Atr_Adv_Search_Button to "Advanced..." (80px) and chains the
-- entire top search row off AuctionFrame TOPRIGHT. Re-anchor that chain to ExternalPane instead.
local function layoutRemasteredSearchBar()
  local pane = AH.frame and AH.frame.ExternalPane
  local panel = _G.Atr_Main_Panel
  if not (pane and panel) then return end
  local opt = _G.Auctionator1Button
  local fullScan = _G.Atr_FullScanButton
  local adv = _G.Atr_Adv_Search_Button
  local search = _G.Atr_Search_Button
  local input = _G.Atr_Search_Box
  if opt then
    opt:ClearAllPoints()
    opt:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -SIDE_MARGIN, PANEL_Y + TOPBAR_Y)
    if _G.AuctionatorRemastered then opt:SetSize(70, 22) end
  end
  if _G.AuctionatorRemastered and opt and fullScan and adv and search and input then
    adv:SetText("Advanced...")
    fullScan:ClearAllPoints()
    fullScan:SetPoint("RIGHT", opt, "LEFT", -6, 0)
    fullScan:SetSize(80, 22)
    adv:ClearAllPoints()
    adv:SetPoint("RIGHT", fullScan, "LEFT", -6, 0)
    adv:SetSize(80, 22)
    search:ClearAllPoints()
    search:SetPoint("RIGHT", adv, "LEFT", -6, 0)
    search:SetSize(74, 22)
    input:ClearAllPoints()
    input:SetPoint("LEFT", panel, "TOPLEFT", LIST_L, TOPBAR_Y - 11)
    input:SetPoint("RIGHT", search, "LEFT", -8, 0)
    input:SetHeight(22)
  end
end

local function anchorExtras()
  local pane = AH.frame.ExternalPane

  -- "Options" button (and Remastered's widened FullScan/Advanced/Search/SearchBox chain).
  layoutRemasteredSearchBar()

  -- The CLOSE button duplicates the shell's own close X, and its OnClick
  -- (HideUIPanel(parent:GetParent())) would now target the shell's ContentRoot. Retire it.
  local close = _G.AuctionatorCloseButton
  if close then
    close:Hide()
    if not close._neAtrHideHooked then
      close._neAtrHideHooked = true
      close:HookScript("OnShow", function(s) s:Hide() end)
    end
  end

  -- "Cancel Auctions" becomes the right anchor of the bottom cluster; give "Buy" a clean 6px
  -- gap to its left (XML anchors Buy at +4, which makes the two buttons touch/overlap).
  local cancel = _G.Atr_CancelSelectionButton
  if cancel then
    cancel:ClearAllPoints()
    cancel:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -SIDE_MARGIN, 33)
    local buy = _G.Atr_Buy1_Button
    if buy then
      buy:ClearAllPoints()
      buy:SetPoint("RIGHT", cancel, "LEFT", -6, 0)
    end
  end

  -- Lift Atr_HeadingsBar and AuctionatorScrollFrame to reclaim the large empty gap above the
  -- results table and expand the 12 visible rows to fill the full height down to LEFTCOL_B.
  local panel = _G.Atr_Main_Panel
  local headings = _G.Atr_HeadingsBar
  if panel and headings then
    headings:ClearAllPoints()
    headings:SetPoint("TOPLEFT", panel, "TOPLEFT", LIST_L, HEADINGS_Y)
  end
  local sf = _G.AuctionatorScrollFrame
  if panel and sf then
    sf:ClearAllPoints()
    sf:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, LIST_SCROLL_TOP)
    sf:SetHeight(LIST_VISIBLE_ROWS * LIST_ROW_H)
  end
  for i = 1, LIST_VISIBLE_ROWS do
    local row = _G["AuctionatorEntry" .. i]
    if row and row.SetHeight then row:SetHeight(LIST_ROW_H) end
  end
  for i = LIST_VISIBLE_ROWS + 1, 15 do
    local row = _G["AuctionatorEntry" .. i]
    if row and row.Hide then row:Hide() end
  end

  -- Current/History/Other tabs sit on top of the results inset.
  local tabs = _G.Atr_ListTabs
  if tabs and headings then
    tabs:ClearAllPoints()
    tabs:SetPoint("BOTTOMRIGHT", headings, "TOPRIGHT", -4, -15)
  end

  -- Unified right-column context header strip (panel y = -56 .. -112), shared across Buy, Sell,
  -- and Undercuts. Compact spacing keeps the per-stack / per-item lines completely clear of both
  -- the 37x37 item icon (x=10..47) and the Actuel/Historique/My Purchases/My Auctions top tabs.
  local recIcon = _G.Atr_RecommendItem_Tex
  local recText = _G.Atr_Recommend_Text
  if panel and recIcon then
    recIcon:ClearAllPoints()
    recIcon:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -60)
  end
  if panel and recText then
    local function syncRecommendTextAnchor()
      recText:ClearAllPoints()
      if recIcon and recIcon:IsShown() then
        recText:SetPoint("TOPLEFT", panel, "TOPLEFT", 56, -58)
      else
        -- On Buy search summaries (no item icon), align flush left with the search box & table.
        recText:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -72)
      end
    end
    syncRecommendTextAnchor()
    if recIcon and not recIcon._neAtrTextSyncHooked then
      recIcon._neAtrTextSyncHooked = true
      recIcon:HookScript("OnShow", syncRecommendTextAnchor)
      recIcon:HookScript("OnHide", syncRecommendTextAnchor)
    end
    -- Sell-only recommendation lines (recText & recIcon are hidden on Sell since the left
    -- Sell Controls column already displays the slotted item icon and name). Anchor directly
    -- to the panel so the stack/unit prices and basis sit flush-left with zero dead space.
    local stackPrice = _G.Atr_RecommendPerStack_Price
    local stackWrap = stackPrice and stackPrice:GetParent()
    if stackWrap and stackWrap ~= panel then
      stackWrap:SetWidth(122)
      stackWrap:ClearAllPoints()
      stackWrap:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -58)
    end
    local stackText = _G.Atr_RecommendPerStack_Text
    if stackText then
      stackText:ClearAllPoints()
      stackText:SetPoint("TOPLEFT", panel, "TOPLEFT", 136, -61)
    end
    local itemPrice = _G.Atr_RecommendPerItem_Price
    local itemWrap = itemPrice and itemPrice:GetParent()
    if itemWrap and itemWrap ~= panel then
      itemWrap:SetWidth(122)
      itemWrap:ClearAllPoints()
      itemWrap:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -76)
    end
    local itemText = _G.Atr_RecommendPerItem_Text
    if itemText then
      itemText:ClearAllPoints()
      itemText:SetPoint("TOPLEFT", panel, "TOPLEFT", 136, -79)
    end
    local basis = _G.Atr_Recommend_Basis_Text
    if basis then
      basis:ClearAllPoints()
      basis:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -96)
    end
  end

  -- Drop-target highlight: Auctionator calls SetSize(805, 341) when Sell is empty (full area)
  -- and SetSize(610, 116) when an item is slotted (upper-right zone above the results list).
  -- Re-anchor both states to exact embedded panel coordinates so the hover frame aligns cleanly
  -- with the left column and right results inset.
  local hilite = _G.Atr_Hilite1
  local hiliteBtn = _G.Atr_Hilite1_btn
  local function applyHiliteRect(isFull)
    if not (panel and hilite) then return end
    local x1 = isFull and LEFTCOL_L or LIST_L
    local y1 = LEFTCOL_T
    local w = LIST_R - x1
    local h = isFull and (y1 - LEFTCOL_B) or (y1 - (LIST_INSET_TOP + 4))
    for _, target in ipairs({ hilite, hiliteBtn }) do
      if target then
        target._neAtrClamping = true
        target:ClearAllPoints()
        target:SetPoint("TOPLEFT", panel, "TOPLEFT", x1, y1)
        target:SetSize(w, h)
        target._neAtrClamping = nil
      end
    end
  end
  for _, h in ipairs({ hilite, hiliteBtn }) do
    if h and not h._neAtrClamp then
      h._neAtrClamp = true
      hooksecurefunc(h, "SetSize", function(s, w, hh)
        if s._neAtrClamping then return end
        local isFull = (w and w > 700) or (hh and hh > 200)
        applyHiliteRect(isFull)
      end)
    end
  end
  if hilite then
    local w, hh = hilite:GetSize()
    applyHiliteRect((not w or w > 700) or (hh and hh > 200))
  end
end

-- Push the Buy/More left column (dropdown/list/shopping-list buttons) down by BUYMORE_SHIFT_Y so
-- its top lines up with the Sell tab's sell-controls frame (see the constant's comment above).
-- Each widget keeps its ORIGINAL x and its position relative to the others -- only the shared
-- panel-relative y changes, so this can't disturb anything about their own internal layout
-- (list row spacing, button widths, dropdown menu content), just where the group sits vertically.
local LEFTCOL_CENTER_X = (LEFTCOL_L + LEFTCOL_R) / 2

local function alignBuyMoreColumn()
  local p = _G.Atr_Main_Panel
  if not p then return end
  for i = 1, #BUYMORE_WIDGETS do
    local w = BUYMORE_WIDGETS[i]
    local f = _G[w.name]
    if f then
      if w.w and f.SetWidth then f:SetWidth(w.w) end
      local point = w.point
      local x = w.x
      if w.center then
        point = "TOPLEFT"
        local fw = (f.GetWidth and f:GetWidth()) or 0
        x = LEFTCOL_CENTER_X - (fw / 2)
      end
      f:ClearAllPoints()
      f:SetPoint(point, p, point, x, w.y)
    end
  end
end

-- Auctionator's dialogs + modal mask are parented to UIParent at fixed offsets tuned for the
-- legacy frame's screen position; the shell is centered. Re-anchor them over the shell.
local function anchorDialogs()
  local f = AH.frame

  local mask = _G.Atr_Mask
  local function layoutMask()
    if not mask then return end
    mask:ClearAllPoints()
    mask:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -20)
    mask:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
    -- FULLSCREEN sits above the shell's DIALOG but below the dialogs' FULLSCREEN_DIALOG.
    mask:SetFrameStrata("FULLSCREEN")
    if mask.SetBackdropColor then mask:SetBackdropColor(0, 0, 0, 0.6) end
  end
  if mask then
    layoutMask()
    -- Same issue as the dialogs below: Auctionator re-anchors/resizes Atr_Mask (tuned for the
    -- legacy standalone AuctionFrame) itself each time it shows one, which only covered part of
    -- this bigger shell -- leaving the uncovered strip look like a stray shadow/seam next to
    -- whatever dialog was open. Re-apply on every OnShow so it always covers the full shell.
    if not mask._neAtrLayoutHooked then
      mask._neAtrLayoutHooked = true
      mask:HookScript("OnShow", function()
        layoutMask()
        if NE.After then NE.After(0, function() if mask:IsShown() then layoutMask() end end) end
      end)
    end
  end

  local dialogNames = {
    "Atr_Buy_Confirm_Frame", "Atr_CheckActives_Frame", "Atr_CancelAuction_Confirm_Frame",
    "Atr_FullScanFrame", "Atr_Adv_Search_Dialog", "Atr_Error_Frame", "Atr_Confirm_Frame",
  }
  local function centerDialog(d)
    d:ClearAllPoints()
    d:SetPoint("CENTER", f, "CENTER", 0, 0)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
  end
  for i = 1, #dialogNames do
    local d = _G[dialogNames[i]]
    if d then
      centerDialog(d)
      -- Auctionator (and Remastered's fitAdvancedMask() hooked on OnShow) re-anchors dialogs and
      -- Atr_Mask to AuctionFrame / UIParent on open. Re-apply both right after OnShow and next frame.
      if not d._neAtrCenterHooked then
        d._neAtrCenterHooked = true
        d:HookScript("OnShow", function(self)
          centerDialog(self)
          if mask and mask:IsShown() then layoutMask() end
          if NE.After then
            NE.After(0, function()
              if self:IsShown() then centerDialog(self) end
              if mask and mask:IsShown() then layoutMask() end
            end)
          end
        end)
      end
    end
  end

  -- AuctionatorRemastered re-centers its dialogs and Atr_Mask on the cloaked AuctionFrame inside
  -- deferred OnUpdate calls after OnShow. Re-center on AH.frame after each of those runs.
  if not ATR._remasteredDialogHooks then
    ATR._remasteredDialogHooks = true
    local dialogFns = {
      Atr_StyleFullScanDialog       = "Atr_FullScanFrame",
      Atr_StyleBuyConfirmDialog     = "Atr_Buy_Confirm_Frame",
      Atr_StyleAdvancedSearchDialog = "Atr_Adv_Search_Dialog",
      Atr_StyleErrorDialog          = "Atr_Error_Frame",
    }
    local function polishAdvancedSearchDialog(d)
      if not d then return end
      local searchBox = _G.Atr_AS_Searchtext
      if searchBox then
        -- Align flush with Atr_AS_Searchtext_Label (x=24) and the right button margin (520-24=496)
        -- instead of Remastered's legacy x=28 indent, and give 24px height + insets so the
        -- selection highlight never paints over the rounded border.
        searchBox:ClearAllPoints()
        searchBox:SetPoint("TOPLEFT", d, "TOPLEFT", 24, -66)
        searchBox:SetSize(472, 24)
        if searchBox.SetTextInsets then searchBox:SetTextInsets(8, 8, 2, 2) end
      end
      for _, n in ipairs({ "Atr_AS_Minlevel", "Atr_AS_Maxlevel", "Atr_AS_MinItemlevel", "Atr_AS_MaxItemlevel" }) do
        local eb = _G[n]
        if eb then
          if eb.SetHeight then eb:SetHeight(24) end
          if eb.SetTextInsets then eb:SetTextInsets(5, 5, 2, 2) end
        end
      end
      if NE.SkinDropDown then
        for _, ddName in ipairs({ "Atr_ASDD_Class", "Atr_ASDD_Subclass", "Atr_ASDD_Rarity" }) do
          NE.SkinDropDown(_G[ddName])
        end
      end
    end
    for fnName, frameName in pairs(dialogFns) do
      if type(_G[fnName]) == "function" then
        hooksecurefunc(fnName, function()
          local d = _G[frameName]
          if d then
            centerDialog(d)
            if frameName == "Atr_Adv_Search_Dialog" then polishAdvancedSearchDialog(d) end
            if NE.buttonskin and NE.buttonskin.Watch then pcall(NE.buttonskin.Watch, d) end
          end
          if mask and mask:IsShown() then
            mask:ClearAllPoints()
            mask:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -20)
            mask:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -4, 4)
            mask:SetFrameStrata("FULLSCREEN")
          end
        end)
      end
    end
  end
end

----------------------------------------------------------------------
-- Reskin steps
----------------------------------------------------------------------

local function reskinLists()
  local p = _G.Atr_Main_Panel

  -- Results list: one gold-trim inset wrapping the headings bar + the 12 visible row buttons,
  -- bottom-aligned to LEFTCOL_B so it matches the left column height with zero dead space.
  local headings = _G.Atr_HeadingsBar
  if headings and p and not ATR._listInset then
    local inset = CreateFrame("Frame", nil, p)
    inset:SetPoint("TOPLEFT", headings, "TOPLEFT", 0, -14)
    inset:SetPoint("BOTTOMRIGHT", p, "TOPLEFT", LIST_R, LEFTCOL_B)
    inset:EnableMouse(false)
    -- Created AFTER the row buttons (same default level, later creation order = drawn on top),
    -- so without this the dark fill would paint OVER the rows. Drop to the panel's own level;
    -- AttachInset's border pieces live on a child a level up, which keeps the gold trim visible.
    inset:SetFrameLevel(p:GetFrameLevel() or 1)
    -- Match Browse/Auctions right-panel art (auctionhouse-background-index) so Auctionator blends
    -- seamlessly with the rest of the Auction House shell instead of a pitch-black void.
    croppedInsetBg(inset, "auctionhouse-background-index")
    attachInset(inset)
    ATR._listInset = inset

    -- Headings bar: kill the parchment sheet and use the same 22px dark header strip as Buy/Sell.
    local mid = _G.Atr_HeadingsBarMiddle
    if mid then mid:SetTexture(nil); mid:Hide() end
    local strip = headings:CreateTexture(nil, "BACKGROUND")
    strip:SetTexture(WHITE)
    strip:SetVertexColor(0.06, 0.06, 0.07, 0.80)
    strip:SetPoint("TOPLEFT", inset, "TOPLEFT", 3, -2)
    strip:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -3, -2)
    strip:SetHeight(22)
    local div = headings:CreateTexture(nil, "BORDER")
    div:SetTexture(WHITE)
    div:SetVertexColor(0.32, 0.28, 0.22, 0.45)
    div:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", 0, 0)
    div:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
    div:SetHeight(1)
  end
  if ATR._listInset then
    for _, msgName in ipairs({ "AuctionatorMessageFrame", "AuctionatorMessage2Frame" }) do
      local msg = _G[msgName]
      if msg then
        msg:ClearAllPoints()
        msg:SetPoint("TOPLEFT", ATR._listInset, "TOPLEFT", 16, -28)
        msg:SetPoint("BOTTOMRIGHT", ATR._listInset, "BOTTOMRIGHT", -16, 16)
      end
    end
  end
  for i = 1, 15 do reskinRow(_G["AuctionatorEntry" .. i], i) end
  if _G.AuctionatorScrollFrame then
    buildBar(_G.AuctionatorScrollFrame, { x = -11, alwaysShow = false })
    local sf = _G.AuctionatorScrollFrame
    local function forwardListWheel(_, delta)
      if sf._neScrollWheel then sf._neScrollWheel(delta) end
    end
    for i = 1, 15 do
      local row = _G["AuctionatorEntry" .. i]
      if row and not row._neAtrWheelHooked then
        row._neAtrWheelHooked = true
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", forwardListWheel)
      end
    end
    if ATR._listInset and not ATR._listInset._neAtrWheelHooked then
      ATR._listInset._neAtrWheelHooked = true
      ATR._listInset:EnableMouseWheel(true)
      ATR._listInset:SetScript("OnMouseWheel", forwardListWheel)
    end
  end

  -- Left column (recent searches / active items / shopping lists). Strip ALL texture regions
  -- on Atr_Hlist (including its unnamed vertical UI-Tooltip-Border divider at x=174).
  local hl = _G.Atr_Hlist
  if hl and hl.atrListSurface and hl.atrListSurface.Hide then
    hl.atrListSurface:Hide()
  end
  if hl and not hl._neAtrSkinned then
    hl._neAtrSkinned = true
    if hl.SetBackdrop then hl:SetBackdrop(nil) end
    if hl.GetRegions then
      local regs = { hl:GetRegions() }
      for i = 1, #regs do
        local r = regs[i]
        if r and r.IsObjectType and r:IsObjectType("Texture") then
          r:SetTexture(nil)
          r:Hide()
        end
      end
    end
  end

  -- Dark textured backing for the whole left column -- dropdown + list + shopping-list buttons --
  -- with the same recessed inset border as the right-hand results list.
  -- Toggled with the list's shown state so it doesn't paint over the Sell tab's sell-controls box
  -- (the left column is empty on the Sell tab).
  if hl and p and not ATR._leftCol then
    local col = CreateFrame("Frame", nil, p)
    col:SetFrameLevel(p:GetFrameLevel() or 1)
    col:EnableMouse(false)
    col:SetPoint("TOPLEFT", p, "TOPLEFT", LEFTCOL_L, LEFTCOL_T)
    col:SetPoint("BOTTOMRIGHT", p, "TOPLEFT", LEFTCOL_R, LEFTCOL_B)
    croppedInsetBg(col, "auctionhouse-background-sell-left")
    attachInset(col)
    -- Subtle 1px gold divider below the 36px left-column header (dropdown on Buy, "Active Items"
    -- on Undercuts) so both tabs share identical header + list framing.
    local div = col:CreateTexture(nil, "BORDER")
    div:SetTexture(WHITE)
    div:SetVertexColor(0.32, 0.28, 0.22, 0.45)
    div:SetPoint("TOPLEFT", col, "TOPLEFT", 8, -36)
    div:SetPoint("TOPRIGHT", col, "TOPRIGHT", -8, -36)
    div:SetHeight(1)
    ATR._leftColDivider = div
    ATR._leftCol = col
    local function setColShown(on) if on then col:Show() else col:Hide() end end
    hl:HookScript("OnShow", function() setColShown(true) end)
    hl:HookScript("OnHide", function() setColShown(false) end)
    if not hl:IsShown() then col:Hide() end
  end
  if _G.Atr_Hlist_ScrollFrame then
    -- x=-3 / +3 centres the custom bar inside the 12px right gutter between the padded Hlist
    -- rows (panel x -184..-10) and the left-column box's right edge (+2).
    buildBar(_G.Atr_Hlist_ScrollFrame, { x = -3 })
    local sf = _G.Atr_Hlist_ScrollFrame
    local bar = sf._neCustomBar
    if bar and not bar._neHlistDrop then
      bar._neHlistDrop = true
      bar:ClearAllPoints()
      bar:SetPoint("TOPLEFT",    sf, "TOPRIGHT",    3, -25 - 6)
      bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 3,  25 - 6)
    end
  end

  -- Left-list rows are created lazily inside Atr_DisplayHlist -- restyle current ones now and
  -- any new ones after every display pass. Match the 178px symmetric width (8px left/right inside
  -- the 194px left column, flush with the dropdown & divider), shrinking to 168px only when the
  -- custom scrollbar is visible.
  local function forwardHlistWheel(_, delta)
    local sf = _G.Atr_Hlist_ScrollFrame
    if sf and sf._neScrollWheel then sf._neScrollWheel(delta) end
  end
  if ATR._leftCol and not ATR._leftCol._neAtrWheelHooked then
    ATR._leftCol._neAtrWheelHooked = true
    ATR._leftCol:EnableMouseWheel(true)
    ATR._leftCol:SetScript("OnMouseWheel", forwardHlistWheel)
  end
  local function reskinHEntries()
    local sf = _G.Atr_Hlist_ScrollFrame
    local barShown = sf and sf._neCustomBar and sf._neCustomBar:IsShown()
    local rowW = barShown and 168 or 178
    local i = 1
    while _G["AuctionatorHEntry" .. i] do
      local row = _G["AuctionatorHEntry" .. i]
      reskinRow(row, i)
      if not row._neAtrWheelHooked then
        row._neAtrWheelHooked = true
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", forwardHlistWheel)
      end
      if row.SetWidth then row:SetWidth(rowW) end
      local txt = _G["AuctionatorHEntry" .. i .. "_EntryText"]
      if txt and not txt._neAtrPadded then
        txt._neAtrPadded = true
        txt:ClearAllPoints()
        txt:SetPoint("LEFT", row, "LEFT", 6, 0)
        txt:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        if txt.SetJustifyH then txt:SetJustifyH("LEFT") end
      end
      i = i + 1
    end
  end
  reskinHEntries()
  if _G.Atr_Hlist_ScrollFrame and _G.Atr_Hlist_ScrollFrame._neCustomBar and not ATR._hlistBarWidthHook then
    ATR._hlistBarWidthHook = true
    local bar = _G.Atr_Hlist_ScrollFrame._neCustomBar
    bar:HookScript("OnShow", reskinHEntries)
    bar:HookScript("OnHide", reskinHEntries)
  end
  if type(_G.Atr_DisplayHlist) == "function" and not ATR._hlistHook then
    ATR._hlistHook = true
    hooksecurefunc("Atr_DisplayHlist", reskinHEntries)
  end
end

local function reskinSellControls()
  local p = _G.Atr_Main_Panel
  local sc = _G.Atr_SellControls
  if sc and p and not sc._neAtrSkinned then
    sc._neAtrSkinned = true
    if sc.SetBackdrop then sc:SetBackdrop(nil) end
    -- Align Atr_SellControls so its wrap box matches LEFTCOL_T (-56) and LEFTCOL_B (-460) exactly.
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT", p, "TOPLEFT", -190, -62)
    -- Hide the unnamed "Sell" / "Vendre" FontString that floated above the box in dead air
    -- (the window title bar and active bottom tab already label the Sell pane).
    if sc.GetRegions then
      local regs = { sc:GetRegions() }
      for i = 1, #regs do
        local r = regs[i]
        if r and r.IsObjectType and r:IsObjectType("FontString") and r.GetPoint then
          local pt, _, _, _, y = r:GetPoint(1)
          if pt and y and y > 0 then
            r:Hide()
          end
        end
      end
    end
    -- Fill + gold inset on a LOW frame parented to the panel (not sc), so it draws BEHIND sc's
    -- own controls (a child of sc created later would paint over the money boxes). Exact match
    -- to LEFTCOL_L..LEFTCOL_R (-192..+2) and LEFTCOL_T..LEFTCOL_B (-56..-460).
    local wrap = CreateFrame("Frame", nil, p)
    wrap:SetPoint("TOPLEFT", sc, "TOPLEFT", -2, 6)
    wrap:SetPoint("BOTTOMRIGHT", sc, "BOTTOMRIGHT", 2, -60)
    wrap:SetFrameLevel(p:GetFrameLevel() or 1)
    wrap:EnableMouse(false)
    -- Sell-left background art, cropped to the sell-controls column's tall-narrow proportions so
    -- the wide art shows an undistorted slice instead of being squashed, plus the same recessed
    -- inset border as the Buy/More left column so all three tabs' left panels match.
    croppedInsetBg(wrap, "auctionhouse-background-sell-left")
    attachInset(wrap)
    ATR._sellWrap = wrap
    -- Item slot: the shell Sell pane's empty-slot plate behind the 37px drop button, framed by
    -- the same "itemheaderframe" plate the normal (non-Auctionator) Sell tab wraps around its
    -- icon+name row (Sell.lua's `disp`/`hf`, native art 342x72 around a 54px icon inset 12,9).
    -- Scaled down to THIS icon's actual size (queried at runtime, not hardcoded) so the plate's
    -- proportions stay correct regardless of exactly how big Auctionator's own icon button is,
    -- and clamped so the plate can never poke past `wrap`'s own right edge. Drawn on `wrap`
    -- (parented to the panel, not sc) so it sits BEHIND sc's own icon/text, same as the rest of
    -- this wrap's background art. Only shown while an item is actually slotted for sale -- like
    -- the native Sell tab's item row, an empty slot shows no header plate.
    local slot = _G.Atr_SellControls_Tex
    if slot then
      -- Lift from XML y=-23 to y=-11 (panel y=-72-11=-83) so it sits on the exact same horizontal
      -- line as Atr_RecommendItem_Tex on the right without moving any other Sell controls.
      slot:ClearAllPoints()
      slot:SetPoint("TOPLEFT", sc, "TOPLEFT", 11, -11)
    end
    if slot and NE.tex and NE.tex.SetAtlas then
      local bg = slot:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints(slot)
      NE.tex.SetAtlas(bg, "auctionhouse-itemicon-empty", false)

      local hf = wrap:CreateTexture(nil, "ARTWORK")
      if NE.tex.SetAtlas(hf, "auctionhouse-itemheaderframe", false) then
        -- Extra native-art px added to the plate's height (top edge stays put, so this all lands
        -- at the bottom) -- at the plain 72-tall scale the icon's bottom edge touched/overlapped
        -- the plate's own bottom border line.
        local HEIGHT_PAD = 10
        local function layoutHf()
          local iconW = slot:GetWidth()
          if not (iconW and iconW > 0) then iconW = 37 end
          local scale = iconW / 54
          local maxW = wrap:GetWidth()
          if maxW and maxW > 0 then
            local capScale = (maxW - 4) / 342
            if capScale > 0 and scale > capScale then scale = capScale end
          end
          hf:SetSize(342 * scale, (72 + HEIGHT_PAD) * scale)
          hf:ClearAllPoints()
          hf:SetPoint("TOPLEFT", slot, "TOPLEFT", -18 * scale, 9 * scale)
        end
        layoutHf()
        NE.After(0, layoutHf)
        wrap:HookScript("OnSizeChanged", layoutHf)

        -- Gate on an item being slotted AND the Sell tab itself actually being the active tab.
        -- GetAuctionSellItemInfo() stays populated even while Buy/More are active (the slotted
        -- item persists across tabs), and sc:IsShown() alone isn't reliable -- Auctionator keeps
        -- Atr_SellControls in the shown state even off the Sell tab. Atr_Hlist (the Buy/More
        -- results/search list) IS reliably toggled per-tab elsewhere in this file, so use its
        -- shown state as the tab signal instead: Sell is active exactly when Hlist is hidden.
        local hl = _G.Atr_Hlist
        local function updateHfShown()
          local sellActive = sc:IsShown() and not (hl and hl:IsShown())
          if sellActive and GetAuctionSellItemInfo and GetAuctionSellItemInfo() then
            hf:Show()
          else
            hf:Hide()
          end
        end
        hf:Hide()
        sc:HookScript("OnShow", updateHfShown)
        sc:HookScript("OnHide", updateHfShown)
        if hl then
          hl:HookScript("OnShow", updateHfShown)
          hl:HookScript("OnHide", updateHfShown)
        end
        if not ATR._sellHfWatcher then
          local watcher = CreateFrame("Frame")
          watcher:RegisterEvent("NEW_AUCTION_UPDATE")
          watcher:RegisterEvent("AUCTION_HOUSE_SHOW")
          watcher:SetScript("OnEvent", updateHfShown)
          ATR._sellHfWatcher = watcher
        end
        updateHfShown()
      end
    end
  end
  -- MoneyInputFrame gold/silver/copper boxes get the borderless flat fill (see reskinInput's
  -- `flat`) so the backdrop border can't overflow the narrow boxes onto their coin icons.
  for _, base in ipairs({ "Atr_StackPrice", "Atr_ItemPrice", "Atr_StartingPrice" }) do
    for _, den in ipairs({ "Gold", "Silver", "Copper" }) do
      reskinInput(_G[base .. den], true)
    end
  end
  reskinInput(_G.Atr_Batch_NumAuctions)
  reskinInput(_G.Atr_Batch_Stacksize)
  -- Skin classic Blizzard UIDropDownMenuTemplate controls (Duration & Shopping Lists) so no
  -- legacy silver/grey dropdown art clashes with the modern dark shell.
  if NE.SkinDropDown then
    NE.SkinDropDown(_G.Atr_Duration)
    NE.SkinDropDown(_G.Atr_DropDownSL)
  end
  -- Atr_DropDownSL_OnShow resets width to 150 and text justification to CENTER on every OnShow.
  -- Force exact 210px frame width -> 178px visible box (+16/-16 inset) centered on LEFTCOL_CENTER_X
  -- so dropdown, divider, and list rows all share identical 8px left and 8px right margins.
  local ddSL = _G.Atr_DropDownSL
  if ddSL and not ddSL._neAtrLayoutHooked then
    ddSL._neAtrLayoutHooked = true
    local function layoutDropDownSL(self)
      if UIDropDownMenu_SetWidth then pcall(UIDropDownMenu_SetWidth, self, 160) end
      if self.SetWidth then self:SetWidth(210) end
      local panel = _G.Atr_Main_Panel
      if panel then
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", panel, "TOPLEFT", LEFTCOL_CENTER_X - 105, -63)
      end
      local txt = _G.Atr_DropDownSLText
      local bg = self._duiAHDropBg
      if txt and bg then
        txt:ClearAllPoints()
        txt:SetPoint("LEFT", bg, "LEFT", 8, 0)
        txt:SetPoint("RIGHT", bg, "RIGHT", -24, 0)
        if txt.SetJustifyH then txt:SetJustifyH("LEFT") end
      end
    end
    ddSL:HookScript("OnShow", layoutDropDownSL)
    layoutDropDownSL(ddSL)
  end
end

local function reskinSearchRow()
  local box = _G.Atr_Search_Box
  if box and not box._neAtrSearch then
    box._neAtrSearch = true
    reskinInput(box)
    box:SetTextInsets(24, 10, 0, 0)
    local icon = box:CreateTexture(nil, "OVERLAY")
    icon:SetSize(13, 13)
    icon:SetPoint("LEFT", box, "LEFT", 7, 0)
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  end
  -- Ensure all Auctionator buttons inside Atr_Main_Panel get the red DragonUI button skin.
  if NE.buttonskin and NE.buttonskin.Watch and _G.Atr_Main_Panel then
    pcall(NE.buttonskin.Watch, _G.Atr_Main_Panel)
  end
  -- EditBoxes inside the dialogs get the same input treatment.
  reskinInput(_G.Atr_Buy_Confirm_Numstacks)
  for _, n in ipairs({ "Atr_AS_Searchtext", "Atr_AS_Minlevel", "Atr_AS_Maxlevel",
                       "Atr_AS_MinItemlevel", "Atr_AS_MaxItemlevel" }) do
    reskinInput(_G[n])
  end
end

-- Current/History/Other are stock TabButtonTemplate tabs (same 6-piece art as the classic
-- bottom tabs) sitting on TOP of the list -- reskin then flip upward.
local function reskinListTabs()
  if not (NE.tabs and NE.tabs.ReskinClassicTab) then return end
  for i = 1, 4 do
    local name = "Atr_ListTabsTab" .. i
    if _G[name] then
      NE.tabs.ReskinClassicTab(name)
      if NE.tabs.MakeTopTab then NE.tabs.MakeTopTab(name) end
    end
  end
end

local function reskinDialogs()
  local names = {
    "Atr_Buy_Confirm_Frame", "Atr_CheckActives_Frame", "Atr_CancelAuction_Confirm_Frame",
    "Atr_FullScanFrame", "Atr_Adv_Search_Dialog", "Atr_Error_Frame", "Atr_Confirm_Frame",
  }
  for i = 1, #names do
    local d = _G[names[i]]
    if d and not d._neAtrSkinned then
      d._neAtrSkinned = true
      if d.SetBackdrop then d:SetBackdrop(nil) end
      -- the "Full Scan" / "Advanced Search" parchment banner texture
      hideTexturesByFile(d, "UI-DialogBox-Header")
      darkFill(d, 0.06, 0.06, 0.07, 0.97)
      attachInset(d)
      -- Red 3-slice on the dialogs' own buttons (Full Scan's Start Scanning/DONE/Reload,
      -- Advanced Search's Search/Cancel, the buy/cancel confirmations). Window.lua Watches the
      -- SHELL frame, which covers everything under ExternalPane -- but these dialogs are parented
      -- to UIParent, not to the shell, so that sweep never reaches them and they kept the stock
      -- UIPanelButtonTemplate art. Watch (rather than a one-shot sweep) re-runs on every OnShow,
      -- which also picks up anything Auctionator builds into a dialog lazily.
      if NE.buttonskin and NE.buttonskin.Watch then pcall(NE.buttonskin.Watch, d) end
    end
  end
  -- Nested results box inside the Full Scan dialog: border only (no second fill on a fill).
  local fsr = _G.Atr_FullScanResults
  if fsr and not fsr._neAtrSkinned then
    fsr._neAtrSkinned = true
    if fsr.SetBackdrop then fsr:SetBackdrop(nil) end
    attachInset(fsr)
  end
end

----------------------------------------------------------------------
-- Behaviour hooks
----------------------------------------------------------------------

-- Auctionator writes "Auctionator+ - Buy/Sell/More..." into its own in-panel title fontstring on
-- every tab switch. Hide the fontstring and mirror the text into the shell's title bar instead
-- (Window.lua's setTitleForMode also reads ATR._lastTitle for external modes).
local function hookTitle()
  local t = _G.AuctionatorTitle
  if not t or ATR._titleHooked then return end
  ATR._titleHooked = true
  t:SetAlpha(0)
  ATR._lastTitle = t:GetText()
  hooksecurefunc(t, "SetText", function(_, txt)
    ATR._lastTitle = txt
    local f = AH.frame
    if f and f:IsShown() and type(f._mode) == "string"
       and string.find(f._mode, "external:", 1, true) == 1 then
      if NE.panelchrome and NE.panelchrome.SetTitle then
        NE.panelchrome.SetTitle(f, txt or "")
      end
    end
  end)
end

-- Keep the shell's tab state in sync when Auctionator switches its own pane WITHOUT going
-- through our tabs -- e.g. alt-clicking a bag item or dropping an item on the sell pane both
-- call Atr_SelectPane(SELL_TAB) internally. ATR._clicking guards the reverse direction (our
-- TabBridge onSelect clicking the native tab would otherwise bounce back through here).
local function hookTabSync()
  if ATR._tabHooked or type(_G.Atr_AuctionFrameTab_OnClick) ~= "function" then return end
  ATR._tabHooked = true
  hooksecurefunc("Atr_AuctionFrameTab_OnClick", function(self, index)
    if not ATR._embedded or ATR._clicking then return end
    if type(index) ~= "number" then
      index = self and self.GetID and self:GetID()
    end
    if not index or index < 4 then return end
    local f = AH.frame
    if not (f and f:IsShown() and f.ExternalTabDefs) then return end
    local key = "AuctionatorNative" .. index
    local mode = "external:" .. key
    if f._mode == mode or not f.ExternalTabDefs[key] then return end
    -- Auctionator already switched its pane; mirror it in the shell without a second click
    -- (TabBridge's onSelect skips the click while ATR._syncing is set).
    ATR._syncing = true
    if AH.SetMode then pcall(AH.SetMode, mode) end
    ATR._syncing = nil
  end)
end

local function hookRowClickSafety()
  if ATR._rowClickHooked then return end
  ATR._rowClickHooked = true

  local function apply()
    local sf = _G.AuctionatorScrollFrame
    if sf then
      if sf.EnableMouse then pcall(sf.EnableMouse, sf, false) end
      if sf.EnableMouseWheel then pcall(sf.EnableMouseWheel, sf, true) end
      local rowLevel = (sf:GetFrameLevel() or 1) + 2
      for i = 1, 15 do
        local row = _G["AuctionatorEntry" .. i]
        if row then
          if row.SetFrameLevel and (row:GetFrameLevel() or 1) < rowLevel then
            row:SetFrameLevel(rowLevel)
          end
          if row.EnableMouse then row:EnableMouse(true) end
          if row.EnableMouseWheel then row:EnableMouseWheel(true) end
          if row.RegisterForClicks then row:RegisterForClicks("LeftButtonUp") end
        end
      end
    end
  end

  apply()
  if type(_G.Atr_RedisplayAuctions) == "function" then
    hooksecurefunc("Atr_RedisplayAuctions", apply)
  end
  if _G.AuctionatorScrollFrame and not _G.AuctionatorScrollFrame._neAtrClickSafetyHook then
    _G.AuctionatorScrollFrame._neAtrClickSafetyHook = true
    _G.AuctionatorScrollFrame:HookScript("OnShow", apply)
  end

  -- Auctionator's Atr_AuctionFrameTab_OnClick hides Atr_HeadingsBar and Atr_ListTabs and only
  -- re-shows them when gCurrentPane.currIndex ~= nil. On a multi-item search summary (e.g. Buy
  -- search with multiple matching items), currIndex is nil, so switching tabs and returning leaves
  -- the headings bar and top tabs hidden even while rows are displayed. Restore them whenever
  -- results are actually being rendered.
  local function ensureListChromeVisible()
    local panel = _G.Atr_Main_Panel
    if not (panel and panel:IsShown()) then return end
    local pane = _G.Atr_GetCurrentPane and _G.Atr_GetCurrentPane()
    local hasSummary = _G.Atr_ShowingSearchSummary and _G.Atr_ShowingSearchSummary()
    local hasScan = pane and pane.activeScan and pane.activeScan.IsNil and not pane.activeScan:IsNil()
    if hasSummary or hasScan then
      if _G.Atr_HeadingsBar and not _G.Atr_HeadingsBar:IsShown() then
        _G.Atr_HeadingsBar:Show()
      end
      if _G.Atr_ListTabs and not _G.Atr_ListTabs:IsShown() then
        _G.Atr_ListTabs:Show()
      end
    end
  end
  for _, fnName in ipairs({ "Atr_ShowSearchSummary", "Atr_ShowCurrentAuctions", "Atr_ShowHistory" }) do
    if type(_G[fnName]) == "function" then
      hooksecurefunc(fnName, ensureListChromeVisible)
    end
  end

  -- Hide the entire Sell recommendation block on all tabs:
  -- - On Buy/Undercuts, Atr_EntryOnClick calls Atr_UpdateRecommendation(true) unconditionally
  --   whenever an item is slotted in Sell, which would otherwise paint Sell's recommendation over
  --   Buy's header.
  -- - On Sell, the left Sell Controls panel already displays the slotted item icon, name, stack
  --   price, and per-item price, making the upper-right recommendation block redundant.
  local SELL_ONLY_REC = {
    "Atr_Recommend_Basis_Text",
    "Atr_RecommendPerStack_Price",
    "Atr_RecommendPerStack_Text",
    "Atr_RecommendPerItem_Price",
    "Atr_RecommendPerItem_Text",
  }
  local inIsolation = false
  local function enforceHeaderIsolation()
    if inIsolation then return end
    local panel = _G.Atr_Main_Panel
    if not (panel and panel:IsShown()) then return end
    inIsolation = true
    for i = 1, #SELL_ONLY_REC do
      local f = _G[SELL_ONLY_REC[i]]
      if f and f.Hide then f:Hide() end
    end
    local countTex = _G.Atr_RecommendItem_TexCount
    if countTex and countTex.Hide then countTex:Hide() end

    local isSell
    if type(_G.Atr_IsModeCreateAuction) == "function" then
      isSell = _G.Atr_IsModeCreateAuction() and true or false
    else
      local sc = _G.Atr_SellControls
      local hl = _G.Atr_Hlist
      isSell = (sc and sc:IsShown()) and not (hl and hl:IsShown())
    end
    if isSell then
      if _G.Atr_Recommend_Text and _G.Atr_Recommend_Text.Hide then _G.Atr_Recommend_Text:Hide() end
      if _G.Atr_RecommendItem_Tex and _G.Atr_RecommendItem_Tex.Hide then _G.Atr_RecommendItem_Tex:Hide() end
      if _G.Atr_MarketReferencePrice and _G.Atr_MarketReferencePrice:IsShown() then
        _G.Atr_MarketReferencePrice:Hide()
      end
      if _G.Atr_MarketReferenceDetails and _G.Atr_MarketReferenceDetails:IsShown() then
        _G.Atr_MarketReferenceDetails:Hide()
      end
    else
      local pane = _G.Atr_GetCurrentPane and _G.Atr_GetCurrentPane()
      local scn = pane and pane.activeScan
      if scn and scn.IsNil and not scn:IsNil() then
        if type(_G.Atr_ShowItemNameAndTexture) == "function" then
          _G.Atr_ShowItemNameAndTexture(scn.itemName)
        end
      else
        -- On Buy search summaries (no specific item selected), hide the duplicate search term
        -- already shown in Atr_Search_Box and the left recent-searches list.
        if _G.Atr_Recommend_Text and _G.Atr_Recommend_Text.Hide then _G.Atr_Recommend_Text:Hide() end
        if _G.Atr_RecommendItem_Tex and _G.Atr_RecommendItem_Tex.Hide then _G.Atr_RecommendItem_Tex:Hide() end
      end
    end
    inIsolation = false
  end
  for _, fnName in ipairs({ "Atr_UpdateRecommendation", "Atr_ShowItemNameAndTexture", "Atr_ShowCurrentAuctions", "Atr_ShowSearchSummary", "Atr_ShowHistory" }) do
    if type(_G[fnName]) == "function" then
      hooksecurefunc(fnName, enforceHeaderIsolation)
    end
  end
end

----------------------------------------------------------------------
-- AuctionatorRemastered analysis panels (Deals & Logs)
-- Created lazily inside Atr_Init and parented to the cloaked AuctionFrame.
-- Reparent and anchor them inside ExternalPane so they render cleanly inside the shell.
----------------------------------------------------------------------

local REMASTERED_PANELS = {
  { name = "Atr_DealsPanel",  closeBtn = "Atr_DealsCloseButton", title = "Auctionator - Deals" },
  { name = "Atr_TradingLogs", closeBtn = "Atr_LogsCloseButton",  title = "Auctionator - Logs"  },
}

local function layoutRemasteredPanel(panel, closeBtnName)
  local pane = AH.frame and AH.frame.ExternalPane
  if not (panel and pane) then return end
  if panel:GetParent() ~= pane then
    panel:SetParent(pane)
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", pane, "TOPLEFT", 6, -24)
  panel:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -6, 30)
  panel:SetFrameLevel((pane:GetFrameLevel() or 1) + 2)
  -- Strip the opaque outer shell backdrop painted by Atr_AnalysisBegin so Deals & Logs sit
  -- cleanly on DragonUI's rock background without covering the top-left NPC portrait.
  if panel.SetBackdrop then panel:SetBackdrop(nil) end
  restoreTree(panel, 0)
  local close = closeBtnName and _G[closeBtnName]
  if close then
    close:Hide()
    if not close._neAtrHideHooked then
      close._neAtrHideHooked = true
      close:HookScript("OnShow", function(s) s:Hide() end)
    end
  end
end

local function embedRemasteredPanels()
  if not (AH.frame and AH.frame.ExternalPane) then return end
  for i = 1, #REMASTERED_PANELS do
    local info = REMASTERED_PANELS[i]
    local panel = _G[info.name]
    if panel and not panel._neAtrRemasteredEmbedded then
      panel._neAtrRemasteredEmbedded = true
      layoutRemasteredPanel(panel, info.closeBtn)
      panel:HookScript("OnShow", function(self)
        layoutRemasteredPanel(self, info.closeBtn)
        local f = AH.frame
        if f and f:IsShown() and NE.panelchrome and NE.panelchrome.SetTitle then
          NE.panelchrome.SetTitle(f, info.title)
        end
      end)
      if NE.buttonskin and NE.buttonskin.Watch then
        pcall(NE.buttonskin.Watch, panel)
      end
    end
  end
  if type(_G.Atr_AnalysisFit) == "function" and not ATR._analysisFitHooked then
    ATR._analysisFitHooked = true
    hooksecurefunc("Atr_AnalysisFit", function(panel)
      if not (panel and panel._neAtrRemasteredEmbedded) then return end
      for i = 1, #REMASTERED_PANELS do
        local info = REMASTERED_PANELS[i]
        if _G[info.name] == panel then
          layoutRemasteredPanel(panel, info.closeBtn)
          break
        end
      end
    end)
  end
end
ATR.EmbedRemasteredPanels = embedRemasteredPanels

function ATR.HideRemasteredPanels()
  for i = 1, #REMASTERED_PANELS do
    local panel = _G[REMASTERED_PANELS[i].name]
    if panel and panel.Hide then pcall(panel.Hide, panel) end
  end
end

-- AuctionatorRemastered runs its own native shell/layout pass (AuctionLayout.Apply/StyleSidebar,
-- AuctionDialogs.StyleAdvancedButton, MarketPercent referencePrice) anchored to the cloaked
-- AuctionFrame on every tab switch/OnUpdate, which scatters controls across the screen when
-- Atr_Main_Panel is embedded inside DragonUI's ExternalPane. Neutralize the conflicting passes
-- and redirect its search bar and Market % summary to ExternalPane.
local function anchorRemasteredMarketSummary()
  local ref = _G.Atr_MarketReferencePrice
  local pane = AH.frame and AH.frame.ExternalPane
  if ref and pane then
    ref:ClearAllPoints()
    ref:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -SIDE_MARGIN, PANEL_Y - 58)
  end
end

local function neutralizeRemasteredLayout()
  local rem = _G.AuctionatorRemastered
  local ui = rem and rem.UI
  if not ui then return end

  local layout = ui.AuctionLayout
  if layout and not ATR._remasteredLayoutNeutralized then
    ATR._remasteredLayoutNeutralized = true
    if type(layout.IsActive) == "function" and layout.IsActive() and type(layout.Restore) == "function" then
      pcall(layout.Restore)
    end
    layout.Apply = function() end
    layout.StyleSidebar = function() end
    layout.SyncHeadings = function() end
    layout.Restore = function() end
  end

  local dialogs = ui.AuctionDialogs
  if dialogs and not ATR._remasteredSearchRedirected then
    ATR._remasteredSearchRedirected = true
    dialogs.StyleAdvancedButton = layoutRemasteredSearchBar
  end

  if _G.Atr_Hlist and _G.Atr_Hlist.atrListSurface and _G.Atr_Hlist.atrListSurface.Hide then
    _G.Atr_Hlist.atrListSurface:Hide()
  end

  anchorRemasteredMarketSummary()
  if not ATR._remasteredMarketHooked then
    ATR._remasteredMarketHooked = true
    if type(_G.Atr_ShowCurrentAuctions) == "function" then
      hooksecurefunc("Atr_ShowCurrentAuctions", anchorRemasteredMarketSummary)
    end
    if type(_G.Atr_RedisplayAuctions) == "function" then
      hooksecurefunc("Atr_RedisplayAuctions", anchorRemasteredMarketSummary)
    end
  end

  -- Standalone Remastered popups (Shopping Planner, Offline Browser, Price Chart) use DIALOG
  -- strata -- the same strata as DragonUI's Auction House shell -- so their controls interleave
  -- behind Atr_Main_Panel when opened over the AH. Elevate them to FULLSCREEN (above DIALOG,
  -- below their own FULLSCREEN_DIALOG StaticPopups).
  if not ATR._remasteredPopupHooks then
    ATR._remasteredPopupHooks = true
    local popups = {
      { fn = "Atr_ShowBrowserShoppingLists", frame = "Atr_BrowserShoppingLists", level = 50 },
      { fn = "Atr_ToggleOfflineBrowser",     frame = "Atr_OfflineBrowser",       level = 50 },
      { fn = "Atr_ShowPriceChart",           frame = "Atr_PriceChart",           level = 100 },
    }
    for i = 1, #popups do
      local spec = popups[i]
      if type(_G[spec.fn]) == "function" then
        hooksecurefunc(spec.fn, function()
          local popup = _G[spec.frame]
          if popup and popup.SetFrameStrata then
            popup:SetFrameStrata("FULLSCREEN")
            if popup.SetFrameLevel then popup:SetFrameLevel(spec.level) end
            if popup.Raise then popup:Raise() end
          end
        end)
      end
    end
  end
end

----------------------------------------------------------------------
-- Driver
----------------------------------------------------------------------

local function tryEmbed()
  if not isAuctionatorLoaded() then return end
  if not (_G.Atr_Main_Panel and AH.frame and AH.frame.ExternalPane) then return end

  if not ATR._embedded then
    local steps = {
      neutralizeRemasteredLayout,
      embedPanel, anchorExtras, alignBuyMoreColumn, anchorDialogs,
      reskinLists, reskinSellControls, reskinSearchRow, reskinListTabs, reskinDialogs,
      hookTitle, hookTabSync, hookRowClickSafety, embedRemasteredPanels,
    }
    for i = 1, #steps do pcall(steps[i]) end

    ATR._embedded = true
    -- Window.lua reads this to keep the legacy AuctionFrame cloaked on external tabs.
    AH._atrEmbedded = true

    if AH.RefreshExternalTabs then pcall(AH.RefreshExternalTabs) end
  else
    -- Remastered Deals/Logs panels are created lazily inside Atr_Init, which may run after
    -- Atr_Main_Panel was already embedded.
    pcall(embedRemasteredPanels)
  end
end
ATR.TryEmbed = tryEmbed

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 ~= "Auctionator" and arg1 ~= "AuctionatorRemastered" and arg1 ~= "Blizzard_AuctionUI" then
    return
  end
  tryEmbed()
  -- Atr_Init (which creates Atr_Main_Panel and Remastered Deals/Logs panels) runs off
  -- Blizzard_AuctionUI's ADDON_LOADED, which lands in the same frame as the first
  -- AUCTION_HOUSE_SHOW -- retry shortly after, same as Window.lua's native-tab rescans.
  if event == "AUCTION_HOUSE_SHOW" and NE.After then
    NE.After(0, tryEmbed)
    NE.After(0.2, tryEmbed)
  end
end)
