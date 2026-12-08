--[[
	Disenchant Flips  -  the window: every feature on a button (loaded after Options.lua; see the .toc)

	/df, or a left-click on the minimap button, opens and closes it; Escape or the X closes it; drag it by any free spot
	to move it (where it was left is kept: DisenchantFlipsDB.window).

	* At the top, the state of things, read again every second while it is shown: the auction house you are at and its
	  cut, the margin, how many materials have a live price (an older one, TSM's, none), the price average, the
	  warm-up, and whether the auction house is open (prices are only read then).
	* Item value: drop a weapon or armor piece on the slot (or click the slot with one on the cursor). It says what the
	  item is worth disenchanted after the cut and what to buy it at; hovering the slot shows the item's tooltip with
	  the addon's lines; a click on the filled slot writes the whole working in chat (/df value); a right-click empties
	  it.
	* Auction house cut: Auto (told from the zone), Faction, Neutral: which house's cut and prices the math uses
	  (/df ah). The one in use stays lit.
	* Material prices (/df prices), Check item IDs (/df check), Status and commands (/df help), Options (the game's
	  Options > AddOns > Disenchant Flips), Tooltip lines on / off (/df tooltip), Minimap button shown / hidden
	  (/df minimap).
	* Deals (0.4.0): what the scanner is doing (Scan.statusText), and the deals it has found, the most profit first:
	  the item, its buyout, what it is worth (after the cut; "vendor" when the vendor pays more, "TSM" when the value
	  leans on TradeSkillMaster), and the profit. A row a press would not buy right now is greyed out (the warm-up is
	  not done, a limit, a TSM value: Buy.why; the row's tooltip says which). Hovering a row shows the item.
	* Buying (0.5.0): the Buy button buys the best deal, as the bound key does; a click on a row buys that row. Beside
	  it: what the next press buys (or why it buys nothing), the key, the wheel, and what the session spent.

	* 0.6.0: the Ignore list button (the menu of items to leave out, Ignore.lua), the button for how often the
	  materials are read (a click goes to the next of 15 s, 30 s, 1, 2, 5 and 10 minutes; a right-click back), a
	  right-click on a deal's row puts its item on the Ignore list, and a deal the press would ask about first
	  (Buy.lua: no TradeSkillMaster disenchant value, or far over it) is marked "(check)".

	* 0.7.0 (the owner's asks): a right-click on a deal's row opens a menu (Menu.lua: buy it, ignore it, the value math
	  in chat, the Ignore list) instead of ignoring at once; the tooltips of a deal's row and of the Item value slot
	  show how the value is worked out (Value.breakdown, with the prices of now); the materials button sets how often
	  a new average scan starts ("Avg scan: always", then 2, 5, 10 and 15 minutes; Prices.lua) and the state line says
	  what the scans are doing.

	* 0.9.0 (the owner's asks): the Sessions & disenchant button (the window of DisenchantWindow.lua: numbered
	  sessions, the items to disenchant, what they made and sold) and the End session / Start session button beside it;
	  a Mouse wheel buys tick box under the Buy button (the setting `wheel`, as /df wheel).

	Each button runs the same code as its command, so they always agree. Not checked in the game yet.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local P, V, H, Sc, Buy, Ig = DF.Prices, DF.Value, DF.House, DF.Scan, DF.Buy, DF.Ignore

local Win = {}
DF.Window = Win

local WIDTH, PAD = 380, 12
local BTN_W, BTN_H = 175, 22
local DEAL_ROWS, DEAL_H = 8, 16

local frame = CreateFrame("Frame", "DisenchantFlipsFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
frame:SetSize(WIDTH, 386 + 60 + DEAL_ROWS * DEAL_H + 66 + 26)
frame:SetFrameStrata("HIGH")
frame:SetToplevel(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetClampedToScreen(true)
frame:Hide()
if frame.SetBackdrop then
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0, 0, 0, 0.85)
end
frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
frame:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local point, _, relPoint, x, y = self:GetPoint()
	local db = Core.db()
	if db and point then db.window = { point = point, relPoint = relPoint, x = x, y = y } end
end)
if UISpecialFrames then table.insert(UISpecialFrames, "DisenchantFlipsFrame") end -- (Escape closes it)
Win.frame = frame

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PAD, -10)
title:SetText("Disenchant Flips")
local versionText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
versionText:SetPoint("TOPRIGHT", -32, -12)
versionText:SetTextColor(0.6, 0.6, 0.6)
-- (0.8.0, the owner's ask) beside the title: "Warming up 2:45" (orange) until buying may start, then "Live" (green);
-- "Not live" (grey) with the auction house shut. After it, in small grey: when the last average scan finished.
local liveText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
liveText:SetPoint("LEFT", title, "RIGHT", 10, 0)
local agoText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
agoText:SetPoint("LEFT", liveText, "RIGHT", 6, 0)
agoText:SetPoint("RIGHT", versionText, "LEFT", -6, 0) -- (stops short of the version: cut off with "..." if ever too long)
agoText:SetJustifyH("LEFT")
agoText:SetWordWrap(false)
agoText:SetTextColor(0.6, 0.6, 0.6)
Win.liveLabel, Win.agoLabel = liveText, agoText
local LIVE_COLOR = { warming = { 1, 0.6, 0.1 }, live = { 0.2, 1, 0.2 }, closed = { 0.6, 0.6, 0.6 } }
local function ShowLive()
	local state, text, ago = P.liveState()
	liveText:SetText(text)
	local c = LIVE_COLOR[state] or LIVE_COLOR.closed
	liveText:SetTextColor(c[1], c[2], c[3])
	liveText.state = state
	agoText:SetText(ago or "")
end
local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
close:SetScript("OnClick", function() frame:Hide() end)
Win.closeButton = close

local function Heading(text, y)
	local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fs:SetPoint("TOPLEFT", PAD, y)
	fs:SetText(text)
	return fs
end

local function Tip(owner, heading, text)
	owner:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(heading, 1, 1, 1)
		GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

Win.buttons = {}
local function Button(key, text, x, y, w, tip, onClick)
	local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	b:SetSize(w or BTN_W, BTN_H)
	b:SetPoint("TOPLEFT", x, y)
	b:SetText(text)
	b:SetScript("OnClick", function(self, mouse) onClick(self, mouse) end)
	Tip(b, text, tip)
	Win.buttons[key] = b
	return b
end

-- the state of things ---------------------------------------------------------------
local status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", PAD, -32)
status:SetWidth(WIDTH - 2 * PAD)
status:SetJustifyH("LEFT")
status:SetJustifyV("TOP")
Win.status = status

function Win.statusText()
	local db = Core.db()
	local live, last, tsm, none = P.counts()
	return table.concat({
		("%s. Margin %s%%."):format(H.text(), tostring(db.margin)),
		("Materials: %d live, %d older, %d from TSM, %d with no price."):format(live, last, tsm, none),
		("Live price: %s. Warm-up: %s."):format(P.shortText(), P.warmText()),
		P.state.open and ("|cff40ff40The auction house is open: " .. P.scanNow() .. ".|r")
			or "|cff999999Prices are read while the auction house is open.|r",
	}, "\n")
end

-- item value ----------------------------------------------------------------------------
Heading("Item value", -100)
local slot = CreateFrame("Button", "DisenchantFlipsItemSlot", frame)
slot:SetSize(36, 36)
slot:SetPoint("TOPLEFT", PAD, -118)
slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
local empty = slot:CreateTexture(nil, "BACKGROUND")
empty:SetAllPoints(slot)
empty:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
local icon = slot:CreateTexture(nil, "ARTWORK")
icon:SetAllPoints(slot)
icon:Hide()
slot:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
Win.slot = slot

local valueText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
valueText:SetPoint("TOPLEFT", slot, "TOPRIGHT", 8, 0)
valueText:SetWidth(WIDTH - 2 * PAD - 44)
valueText:SetJustifyH("LEFT")
valueText:SetJustifyV("TOP")
Win.valueLabel = valueText

Win.HINT = "Drop a weapon or armor piece here to see what it is worth disenchanted."

-- what the slot's item is worth, in a few lines
function Win.valueText(item)
	if not item then return Win.HINT end
	local v, why = V.of(item)
	local name = (C_Item.GetItemInfo(item)) or tostring(item)
	if not v then
		if why == "loading" then return name .. ": loading, a moment..." end
		if type(why) == "string" and why:find("^no price") then why = why .. " yet (open the auction house)" end
		return ("%s: %s."):format(name, tostring(why))
	end
	local lines = { v.link or v.name or name, ("Disenchant: %s after the %s%% cut (%s)."):format(Core.money(v.net), tostring(v.cut), V.sourceText(v)) }
	if v.best == "vendor" then
		lines[#lines + 1] = ("The vendor pays more: %s."):format(Core.money(v.vendor))
	else
		lines[#lines + 1] = ("Buy at or under %s (%s%% margin)."):format(Core.money(v.maxBuy), tostring(v.margin))
	end
	return table.concat(lines, "\n")
end

-- put an item in the slot (a link or an item ID), or empty it (nil)
function Win.setItem(item)
	if type(item) == "number" then item = "item:" .. item end
	Win.item = item
	if item then
		local tex = C_Item.GetItemIconByID and C_Item.GetItemIconByID(item)
		icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark") -- (an item the client has not loaded yet)
		icon:Show()
	else
		icon:Hide()
	end
	Win.refresh()
end

-- an item on the cursor goes in the slot (and back to its bag)
local function TakeCursor()
	local kind, id, link = GetCursorInfo()
	if kind ~= "item" then return false end
	ClearCursor()
	Win.setItem(link or id)
	return true
end

slot:SetScript("OnReceiveDrag", function() TakeCursor() end)
slot:SetScript("OnClick", function(_, mouse)
	if mouse == "RightButton" then Win.setItem(nil) return end
	if TakeCursor() then return end
	if Win.item then Core.run("value", Win.item) end
end)
slot:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if Win.item then
		GameTooltip:SetHyperlink(Win.item)
		local v = V.of(Win.item)
		if v then
			GameTooltip:AddLine(" ")
			for _, line in ipairs(V.breakdown(v)) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, false) end
		end
	else
		GameTooltip:SetText("Item value", 1, 1, 1)
		GameTooltip:AddLine(Win.HINT .. " Click the filled slot for the working in chat; right-click empties it.", 0.9, 0.9, 0.9, true)
	end
	GameTooltip:Show()
end)
slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- which auction house ---------------------------------------------------------------
Heading("Auction house cut", -170)
local AH_TIP = "Which auction house's cut and prices the math uses. Auto: told from the zone you are in (Booty Bay, Gadgetzan, Everlook: neutral). Faction or Neutral: set by hand until you log out."
local MODE_W = math.floor((WIDTH - 2 * PAD - 2 * 6) / 3)
for i, m in ipairs({ { "auto", "Auto" }, { "faction", "Faction" }, { "neutral", "Neutral" } }) do
	Button(m[1], m[2], PAD + (i - 1) * (MODE_W + 6), -186, MODE_W, AH_TIP, function() H.set(m[1]); Win.refresh() end)
end

-- the rest --------------------------------------------------------------------------
Heading("More", -218)
local COL2 = PAD + BTN_W + 6
Button("prices", "Material prices", PAD, -234, nil, "Every dust, essence and shard: its price at this auction house and where it comes from (live, read earlier, TSM). In chat; the same as /df prices.",
	function() Core.run("prices") end)
Button("check", "Check item IDs", COL2, -234, nil, "Compares each material's item ID with the name your game gives it. It should say 24 named as expected. In chat; the same as /df check.",
	function() Core.run("check") end)
Button("help", "Status and commands", PAD, -262, nil, "The state of things and every /df command, in chat (/df help).",
	function() Core.status() end)
Button("options", "Options", COL2, -262, nil, "Margin, warm-up, price average, bait guard, the auction houses' cuts, tooltip lines, minimap button: in the game's Options, under AddOns > Disenchant Flips.",
	function() DF.Options.open() end)
Button("tooltip", "Tooltip lines", PAD, -290, nil, "The disenchant value and the price to buy at, on the tooltips of weapons and armor (/df tooltip on|off).",
	function() Core.set("tooltip", not Core.get("tooltip")) end)
Button("minimap", "Minimap button", COL2, -290, nil, "The Disenchant Flips button on the edge of the minimap (/df minimap on|off).",
	function() Core.set("minimap", not Core.get("minimap")) end)
Button("ignore", "Ignore list", PAD, -318, nil, "Opens the Ignore list: tick items to leave them out of the deals, so they are never bought; untick or remove them to bring them back (/df ignore). A right-click on a deal's row opens a menu that ignores that item too.",
	function() Ig.toggleMenu() end)
-- how often the materials are read: a click goes to the next of these, a right-click back (any value: the options)
Win.MATS_STEPS = { 15, 120, 300, 600, 900 }
function Win.nextMatsEvery(now, back)
	-- (only the steps that make a difference: "always", and the ones long enough to pause between scans)
	local steps = {}
	for _, v in ipairs(Win.MATS_STEPS) do
		if v == Win.MATS_STEPS[1] or v > P.window() + P.EVERY then steps[#steps + 1] = v end
	end
	if back then
		for i = #steps, 1, -1 do if steps[i] < now then return steps[i] end end
		return steps[#steps]
	end
	for _, v in ipairs(steps) do if v > now then return v end end
	return steps[1]
end
-- the button's words: "Avg scan: always" while the scans run into each other, else "Avg scan every 5 min"
function Win.matsText()
	if not P.bursting() then return "Avg scan: always" end
	return "Avg scan every " .. Core.duration(P.every())
end
local matsButton = Button("matsEvery", "Avg scan: always", COL2, -318, nil, "How often a new average scan of the dusts, essences and shards starts. Each scan reads them for the Average scan length (1 minute to start with), a reading every 15 s, and the live price is the average of the last scan. Always: they are read every 15 s and the price is a running average. A click: less often (always, 2, 5, 10, 15 min, then back to always); a right-click: more often. Any value in the options, or /df matscan 5m.",
	function(_, mouse) Core.set("matsEvery", Win.nextMatsEvery(P.every(), mouse == "RightButton")) end)
matsButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")

-- sessions (0.9.0) -------------------------------------------------------------------------
Button("sessions", "Sessions & disenchant", PAD, -346, nil, "The numbered sessions: what each bought, the items still to disenchant (one press each), the materials they made, what has sold, and the profit (/df de).",
	function() if DF.DisenchantWindow then DF.DisenchantWindow.toggle() end end)
Button("session", "End session", COL2, -346, nil, "Ends the open session now: nothing more is bought until you start the next one. A session also ends by itself when it is tapped out (under 5% of Most per session left). When none is open: starts the next (/df session end, /df session start).",
	function()
		if DF.Session.current() then DF.Session.finish("button") else DF.Session.start() end
	end)

-- the deals ------------------------------------------------------------------------------
local DEALS_Y = -378
Heading("Deals", DEALS_Y)
local scanText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
scanText:SetPoint("TOPLEFT", PAD, DEALS_Y - 14)
scanText:SetWidth(WIDTH - 2 * PAD)
scanText:SetJustifyH("LEFT")
scanText:SetJustifyV("TOP")
Win.scanLabel = scanText

-- the columns: the item, then three amounts, right-aligned
local NAME_W, MONEY_W = WIDTH - 2 * PAD - 3 * 64, 64
local function Cells(parent, font)
	local c = {}
	c.name = parent:CreateFontString(nil, "OVERLAY", font)
	c.name:SetPoint("LEFT", 0, 0)
	c.name:SetWidth(NAME_W)
	c.name:SetJustifyH("LEFT")
	if c.name.SetWordWrap then c.name:SetWordWrap(false) end
	for i, k in ipairs({ "buyout", "worth", "profit" }) do
		c[k] = parent:CreateFontString(nil, "OVERLAY", font)
		c[k]:SetPoint("LEFT", NAME_W + (i - 1) * MONEY_W, 0)
		c[k]:SetWidth(MONEY_W)
		c[k]:SetJustifyH("RIGHT")
	end
	return c
end
local head = CreateFrame("Frame", nil, frame)
head:SetSize(WIDTH - 2 * PAD, DEAL_H)
head:SetPoint("TOPLEFT", PAD, DEALS_Y - 44)
local headCells = Cells(head, "GameFontNormalSmall")
headCells.name:SetText("Item")
headCells.buyout:SetText("Buyout")
headCells.worth:SetText("Worth")
headCells.profit:SetText("Profit")

local QUALITY_COLOR = { [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }

-- a deal's name as the list shows it: the name from its link (with its random suffix), in its quality's colour, and
-- where its worth comes from when that is not live prices
function Win.dealName(d)
	local name = (type(d.link) == "string" and d.link:match("%[(.-)%]")) or d.name or ("item " .. tostring(d.itemID))
	local tag = ""
	if d.best == "vendor" then tag = " |cffbbbbbb(vendor)|r"
	elseif d.source == "tsm" or d.kind == "tsm" then tag = " |cffbbbbbb(TSM)|r"
	elseif d.kind == "last" then tag = " |cffbbbbbb(older prices)|r" end
	if Buy.warning(d) then tag = tag .. " |cffff9900(check)|r" end
	return "|c" .. (QUALITY_COLOR[d.quality] or "ffffffff") .. name .. "|r" .. tag
end

Win.dealRows = {}
for i = 1, DEAL_ROWS do
	local row = CreateFrame("Button", nil, frame)
	row:SetSize(WIDTH - 2 * PAD, DEAL_H)
	row:SetPoint("TOPLEFT", PAD, DEALS_Y - 44 - i * DEAL_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.cells = Cells(row, "GameFontHighlightSmall")
	row:SetScript("OnEnter", function(self)
		local d = self.deal
		if not d then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if d.link then GameTooltip:SetHyperlink(d.link) else GameTooltip:SetText(d.name or "?", 1, 1, 1) end
		GameTooltip:AddLine(("Buyout %s. Worth %s (%s). Profit %s."):format(Core.money(d.buyout), Core.money(d.worth),
			d.best == "vendor" and "at a vendor" or V.sourceText(d), Core.money(d.profit)), 0.9, 0.9, 0.9, true)
		local warning = Buy.warning(d)
		if warning then GameTooltip:AddLine(warning .. " A press asks before buying it.", 1, 0.6, 0, true) end
		local why = Buy.why(d)
		if why then
			GameTooltip:AddLine("Not bought: " .. why .. ".", 1, 0.5, 0.5, true)
		else
			GameTooltip:AddLine("Click to buy this one.", 0.25, 1, 0.25, true)
		end
		local now = V.of(d.link or d.itemID, d.house) -- (with the prices of now: the deal's worth was worked out when found)
		if now then
			GameTooltip:AddLine(" ")
			for _, line in ipairs(V.breakdown(now, d.buyout)) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, false) end
		end
		GameTooltip:AddLine("Right-click: a menu (ignore it, the math in chat, the Ignore list).", 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- a click is a hardware event: it may buy (Buy.lua); a right-click opens the menu (Menu.lua: ignore it, and more)
	row:SetScript("OnClick", function(self, mouse)
		local d = self.deal
		if not d then return end
		if mouse == "RightButton" then
			DF.Menu.forItem(d.itemID, d.link, d.name, d)
			return
		end
		local ok, why = Buy.buy(d, "row")
		if not ok then Core.Print("Not bought: %s.", tostring(why)) end
	end)
	row:Hide()
	Win.dealRows[i] = row
end

-- the scanner's state, and how many deals there are
function Win.scanText(list, warm)
	list = list or Sc.list()
	if warm == nil then warm = P.warmState() end
	local n = #list
	local second
	if n == 0 then
		second = "No deals at the moment."
	else
		second = ("%d deal%s%s."):format(n, n == 1 and "" or "s", n > DEAL_ROWS and (", the best " .. DEAL_ROWS .. " shown") or "")
		if not warm then
			second = second .. " |cff999999Greyed out until the warm-up is done (" .. P.warmText() .. ").|r"
		else
			local greyed = 0
			for i = 1, math.min(n, DEAL_ROWS) do if Buy.why(list[i]) then greyed = greyed + 1 end end
			if greyed > 0 then second = second .. " |cff999999A greyed-out one is not bought: hover it for why.|r" end
		end
	end
	return Sc.statusText() .. "\n" .. second
end

local function ShowDeals()
	local list, warm = Sc.list(), P.warmState()
	scanText:SetText(Win.scanText(list, warm))
	for i, row in ipairs(Win.dealRows) do
		local d = list[i]
		row.deal = d
		if d then
			local c = row.cells
			c.name:SetText(Win.dealName(d))
			c.buyout:SetText(Core.money(d.buyout))
			c.worth:SetText(Core.money(d.worth))
			c.profit:SetText(Core.money(d.profit))
			-- (grey: a press would not buy it right now)
			row.grey = Buy.why(d) ~= nil
			local shade = row.grey and 0.5 or 1
			for _, k in ipairs({ "name", "buyout", "worth", "profit" }) do c[k]:SetTextColor(shade, shade, shade) end
			if not row.grey then c.profit:SetTextColor(0.25, 1, 0.25) end
			row:Show()
		else
			row:Hide()
		end
	end
end
Win.showDeals = ShowDeals

-- buying -----------------------------------------------------------------------------------
local BUY_Y = DEALS_Y - 44 - (DEAL_ROWS + 1) * DEAL_H - 6
local nextText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
nextText:SetPoint("TOPLEFT", PAD, BUY_Y)
nextText:SetWidth(WIDTH - 2 * PAD)
nextText:SetJustifyH("LEFT")
nextText:SetJustifyV("TOP")
Win.nextLabel = nextText
local buyButton = CreateFrame("Button", "DisenchantFlipsBuyButton", frame, "UIPanelButtonTemplate")
buyButton:SetSize(130, 28)
buyButton:SetPoint("TOPLEFT", PAD, BUY_Y - 28)
buyButton:SetText("Nothing to buy")
buyButton:SetScript("OnClick", function() Buy.press("button") end) -- (a click is a hardware event: it may buy)
Tip(buyButton, "Buy", "Buys the deal with the most profit that may be bought right now: one a click. The same as the key bound under Esc > Options > Keybindings > AddOns (/df key F8), and as a tick of the mouse wheel when that is turned on (/df wheel on). A click on a row of the list buys that row. Nothing is bought before the warm-up is done, over the limits (/df cap), or on a TradeSkillMaster value unless that is ticked in the options.")
Win.buyButton = buyButton
local buyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
buyText:SetPoint("TOPLEFT", PAD + 130 + 8, BUY_Y - 29)
buyText:SetWidth(WIDTH - 2 * PAD - 130 - 8)
buyText:SetJustifyH("LEFT")
buyText:SetJustifyV("TOP")
Win.buyLabel = buyText
-- the mouse wheel, on and off (0.9.0, the owner's ask: "put the mouse wheel buys as a checkbox on the main window")
local wheelBox = CreateFrame("CheckButton", "DisenchantFlipsWheelBox", frame, "UICheckButtonTemplate")
wheelBox:SetSize(24, 24)
wheelBox:SetPoint("TOPLEFT", PAD - 4, BUY_Y - 58)
local wheelLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") -- (its own label, as the Ignore list's ticks)
wheelLabel:SetPoint("LEFT", wheelBox, "RIGHT", 2, 0)
wheelLabel:SetText("Mouse wheel buys")
Win.wheelLabel = wheelLabel
wheelBox:SetScript("OnClick", function(self) Core.set("wheel", self:GetChecked() and true or false) end)
Tip(wheelBox, "Mouse wheel buys", "Ticked: while the auction house is open, every tick of the mouse wheel is a press of Buy (and the wheel does not zoom the camera). Lists and chat still scroll. The same as /df wheel on|off and the option.")
Win.wheelBox = wheelBox
local function ShowBuying()
	buyButton:SetText(Buy.buttonText())
	nextText:SetText(Buy.nextText())
	buyText:SetText(Buy.sessionText())
	wheelBox:SetChecked(Core.get("wheel") and true or false)
	Win.buttons.session:SetText(DF.Session.current() and "End session" or ("Start session " .. DF.Session.nextNumber()))
end

-- showing it ---------------------------------------------------------------------------
function Win.refresh()
	if not frame:IsShown() or not Core.db() then return end
	versionText:SetText("v" .. Core.version())
	ShowLive()
	status:SetText(Win.statusText())
	valueText:SetText(Win.valueText(Win.item))
	ShowDeals()
	ShowBuying()
	local mode = H.mode()
	for _, m in ipairs({ "auto", "faction", "neutral" }) do
		local b = Win.buttons[m]
		b.selected = (m == mode)
		if b.selected then b:LockHighlight() else b:UnlockHighlight() end
	end
	Win.buttons.tooltip:SetText("Tooltip lines: " .. (Core.get("tooltip") and "on" or "off"))
	Win.buttons.minimap:SetText("Minimap button: " .. (Core.get("minimap") and "shown" or "hidden"))
	local n = Ig.count()
	Win.buttons.ignore:SetText(n > 0 and ("Ignore list (" .. n .. ")") or "Ignore list")
	Win.buttons.matsEvery:SetText(Win.matsText())
end

local function Place()
	local p = Core.db().window or {}
	frame:ClearAllPoints()
	if p.point then
		frame:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	end
end

function Win.show()
	if not Core.db() then return end
	Place()
	frame:Show()
	if frame.Raise then frame:Raise() end
	Win.refresh()
end
function Win.hide() frame:Hide() end
function Win.toggle()
	if frame:IsShown() then Win.hide() else Win.show() end
end

-- every second while shown: prices and the warm-up move
frame:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + (elapsed or 0)
	if self.acc >= 1 then
		self.acc = 0
		Win.refresh()
	end
end)

Core.onSet(function() Win.refresh() end)
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "ZONE_CHANGED_NEW_AREA" }) do Core.on(e, function() Win.refresh() end) end
Core.on("PLAYER_MONEY", function() Win.refresh() end)
Core.command("window", function() Win.toggle() end)
