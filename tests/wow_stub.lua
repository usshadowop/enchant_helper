-- Minimal WoW: Forever client stub for exercising Disenchant Flips headlessly under Lua 5.1.
-- Copied from Item Sniper (usshadowop/item_sniper, tests/wow_stub.lua, 1.133.0); additions for Disenchant Flips are
-- marked "(DF)".
-- Fakes: frames/events/scripts, a throttled auction house with commodity + item search,
-- commodity quotes, PlaceBid, and the hardware-event rule for restricted functions.

local W = {}
_G.WOWSTUB = W

W.now = 0
W.frames = {}
W.chat = {}
W.hw = false            -- true while simulating a key press / click
W.violations = {}       -- restricted calls made outside a hardware event
W.calls = {}            -- log of auction house calls

function GetTime() return W.now end
function time() return 1700000000 + math.floor(W.now) end
function date(fmt, t) return "d" end
function GetMoney() return W.money or 100000000 end
function InCombatLockdown() return W.combat and true or false end -- (DF: W.combat)
function GetCursorInfo() return W.cursor and W.cursor.kind, W.cursor and W.cursor.id, W.cursor and W.cursor.link end
function ClearCursor() W.cursor = nil end
function PlaySound(kit)
	W.sounds = (W.sounds or 0) + 1
	W.lastSound = kit
	if SOUNDKIT and kit == SOUNDKIT.TELL_MESSAGE then W.whisperSounds = (W.whisperSounds or 0) + 1 end -- (never: the owner's rule)
end
function FlashClientIcon() W.flashes = (W.flashes or 0) + 1 end
function GetMoneyString(c) return string.format("%dg%ds%dc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100) end
W.bindings = {}
function GetBindingKey(action) for k, a in pairs(W.bindings) do if a == action then return k end end end
function SetBinding(key, action) if action then W.bindings[key] = action else W.bindings[key] = nil end return true end
function GetBuildInfo() return "1.60.1", "70862", "Nov 7 2026", 16001 end
C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and W.version or nil end } -- W.version: read from the .toc by the test
W.loadedAddOns = {} -- (DF) other addons loaded: C_AddOns.IsAddOnLoaded(name)
C_AddOns.IsAddOnLoaded = function(name) return W.loadedAddOns[name] and true or false end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
-- (DF) a key that clicks a named button: kept as the game shows it, "CLICK <name>:LeftButton"
function SetBindingClick(key, name, mouse) W.bindings[key] = "CLICK " .. name .. ":" .. (mouse or "LeftButton") return true end
-- (DF) spells: Disenchant (13262) by name; W.spells[id] = name for more
C_Spell = { GetSpellName = function(id) return (W.spells and W.spells[id]) or (id == 13262 and "Disenchant") or nil end }
-- (DF) the client's loot lines (GlobalStrings) and the backpack plus four bags
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
LOOT_ITEM = "%s receives loot: %s."
NUM_BAG_SLOTS = 4
-- (DF) the cast running: W.casting = spell name, or nil
function UnitCastingInfo(unit) if unit == "player" and W.casting then return W.casting end end
SOUNDKIT = { ALARM_CLOCK_WARNING_3 = 12889, RAID_WARNING = 8959, TELL_MESSAGE = 3081, LOOT_WINDOW_COIN_SOUND = 120 }
-- hooksecurefunc("Name", fn): fn runs after the global function of that name, with the same arguments;
-- hooksecurefunc(table, "Name", fn): the same for a function in a table (C_AuctionHouse.PostCommodity)
function hooksecurefunc(a, b, c)
	local tbl, name, fn = _G, a, b
	if type(a) == "table" then tbl, name, fn = a, b, c end
	if type(name) ~= "string" or type(fn) ~= "function" or type(tbl[name]) ~= "function" then return end
	local original = tbl[name]
	tbl[name] = function(...)
		local results = { original(...) }
		fn(...)
		return unpack(results)
	end
end

-- chat filters: W.chatFilters[event] = { fn, ... }; W.systemLine(msg, frames) calls them for each window as the game
-- would, and returns the windows that would show the line. As on the Forever client (1.60.1): the filter is put in
-- with ChatFrameUtil.AddMessageEventFilter; the old global ChatFrame_AddMessageEventFilter exists only while the
-- game's "loadDeprecationFallbacks" setting is on, which it is not to start with, so it is not here.
W.chatFilters = {}
ChatFrameUtil = {
	AddMessageEventFilter = function(event, fn) W.chatFilters[event] = W.chatFilters[event] or {}; table.insert(W.chatFilters[event], fn) end,
	-- (the client's own way of writing a system line into the main window)
	AddSystemMessage = function(msg) local info = ChatTypeInfo.SYSTEM; DEFAULT_CHAT_FRAME:AddMessage(msg, info.r, info.g, info.b) end,
}
ChatTypeInfo = { SYSTEM = { r = 1, g = 1, b = 0 } }
function W.systemLine(msg, frames)
	local shown = {}
	for _, f in ipairs(frames) do
		local hide = false
		for _, fn in ipairs(W.chatFilters.CHAT_MSG_SYSTEM or {}) do if fn(f, "CHAT_MSG_SYSTEM", msg) then hide = true end end
		if not hide then shown[#shown + 1] = f; if f.AddMessage then f:AddMessage(msg) end end
	end
	return shown
end

-- vendors ---------------------------------------------------------------------
-- W.merchant[index] = { itemID, price, stack }: what the open vendor sells; a purchase is noted in W.merchantBuys,
-- the item comes with the loot channel's line, as in the game ("You receive item: ...")
W.merchant = {}
function GetMerchantItemInfo(i)
	local m = W.merchant[i]
	if not m then return nil end
	return (W.items[m.itemID] and W.items[m.itemID].name) or "?", 1, m.price, m.stack or 1, -1, true, true, 0
end
function GetMerchantItemID(i) return W.merchant[i] and W.merchant[i].itemID end
function BuyMerchantItem(i, qty) W.merchantBuys = W.merchantBuys or {}; W.merchantBuys[#W.merchantBuys + 1] = { index = i, qty = qty } end
-- (1.103.0) the buyback list: W.buyback[i] = { itemID, qty, price }, as the game keeps it (12 at most: a sale into a
-- full list takes the place of the oldest). W.sellToVendor sells units from the bags the way a right-click at a
-- vendor does; BuybackItem(i) buys an entry back (the bags get it, the entry goes).
W.buyback = {}
function GetNumBuybackItems() return #W.buyback end
function GetBuybackItemInfo(i)
	local b = W.buyback[i]
	if not b then return nil end
	return (W.items[b.itemID] and W.items[b.itemID].name) or "?", 1, b.price, b.qty, -1, true
end
function GetBuybackItemLink(i)
	local b = W.buyback[i]
	return b and ("|cffffffff|Hitem:" .. b.itemID .. "::::::::::|h[" .. ((W.items[b.itemID] and W.items[b.itemID].name) or "?") .. "]|h|r") or nil
end
function W.sellToVendor(itemID, qty, price)
	W.takeFromBags(itemID, qty)
	local e = { itemID = itemID, qty = qty, price = price }
	if #W.buyback >= 12 then
		W.buyback[1] = e -- (the oldest: here always the first)
	else
		W.buyback[#W.buyback + 1] = e
	end
	W.fire("BAG_UPDATE_DELAYED")
	W.fire("MERCHANT_UPDATE")
end
function BuybackItem(i)
	W.buybackCalls = (W.buybackCalls or 0) + 1
	W.pendingBuyback = i -- (the game answers a moment later: W.answerBuyback)
end
function W.answerBuyback()
	local b = W.pendingBuyback and table.remove(W.buyback, W.pendingBuyback)
	W.pendingBuyback = nil
	if b then W.giveToBags(b.itemID, b.qty); W.fire("MERCHANT_UPDATE") end
end

-- the mailbox ----------------------------------------------------------------
-- W.inbox[i] = { sender, subject, money, cod, daysLeft, canReply, items = { [a] = { name, itemID, count } },
--               invoice = { kind = "seller" | "buyer" | "seller_temp_invoice", itemName, buyer, bid, deposit, consignment, count } }
-- Taking gold or items is answered a moment later (W.mailDelay, 0.2 s): until then the mail is as it was, as in
-- the game. An emptied mail goes, the ones after it move up, and MAIL_INBOX_UPDATE fires.
W.inbox = {}
ATTACHMENTS_MAX_RECEIVE = 16
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
AUCTION_REMOVED_MAIL_SUBJECT = "Auction canceled: %s" -- (as the game writes it: seen in a screenshot of the inbox)
AUCTION_DURATION_ONE, AUCTION_DURATION_TWO, AUCTION_DURATION_THREE = "2 Hours", "8 Hours", "24 Hours"
function GetInboxNumItems() return #W.inbox, #W.inbox end
function GetInboxHeaderInfo(i)
	local m = W.inbox[i]
	if not m then return nil end
	local n = 0
	for _ in pairs(m.items or {}) do n = n + 1 end
	return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, m.daysLeft or 30, n, false, false, nil, m.canReply or false, false
end
function GetInboxInvoiceInfo(i)
	local v = W.inbox[i] and W.inbox[i].invoice
	if not v then return nil end
	return v.kind, v.itemName, v.buyer, v.bid, v.bid, v.deposit or 0, v.consignment or 0, 0, 0, 0, v.count, true
end
function GetInboxItem(i, a)
	local it = W.inbox[i] and W.inbox[i].items and W.inbox[i].items[a]
	if not it then return nil end
	return it.name, it.itemID, 1, it.count, 1, true
end
local function mailAnswer(fn)
	W.ah.pending[#W.ah.pending + 1] = { at = W.now + (W.mailDelay or 0.2), kind = "call", fn = function() fn(); W.fire("MAIL_INBOX_UPDATE") end }
end
local function mailEmpty(m) return (m.money or 0) <= 0 and next(m.items or {}) == nil end
local function mailDrop(m) for i, x in ipairs(W.inbox) do if x == m then table.remove(W.inbox, i) return end end end
-- the gold of a mail reaches the character (GetMoney), with the game's event for it
local function mailGold(m)
	local gold = m.money or 0
	m.money = 0
	if gold > 0 then
		W.money = GetMoney() + gold
		W.fire("PLAYER_MONEY")
	end
end
-- W.bagsFull: the game refuses to take items out of the mail (nothing arrives, the mail stays as it is)
function TakeInboxMoney(i)
	local m = W.inbox[i]
	if not m then return end
	mailAnswer(function()
		mailGold(m)
		if mailEmpty(m) then mailDrop(m) end
	end)
end
function TakeInboxItem(i, a)
	local m = W.inbox[i]
	local it = m and m.items and m.items[a]
	if not it or W.bagsFull then return end
	mailAnswer(function()
		if m.items[a] == it then m.items[a] = nil; W.giveToBags(it.itemID, it.count) end
		if mailEmpty(m) then mailDrop(m) end
	end)
end
function AutoLootMailItem(i)
	local m = W.inbox[i]
	if not m then return end
	mailAnswer(function()
		mailGold(m)
		if not W.bagsFull then
			for _, it in pairs(m.items or {}) do W.giveToBags(it.itemID, it.count) end
			m.items = {}
		end
		if mailEmpty(m) then mailDrop(m) end
	end)
end
W.whispers = {}
function SendChatMessage(msg, chatType, lang, target)
	restricted_chat = true
	W.calls[#W.calls + 1] = "SendChatMessage"
	if not W.hw then W.violations[#W.violations + 1] = "SendChatMessage" end
	W.whispers[#W.whispers + 1] = { msg = msg, chatType = chatType, target = target }
end
function GetRealmName() return "Forever-Normal" end
function UnitName() return "Tester" end
ChatFontNormal = {}
function IsShiftKeyDown() return W.shift or false end
function IsControlKeyDown() return W.ctrl or false end
function IsAltKeyDown() return W.alt or false end
W.overrides = {}
function SetOverrideBindingClick(owner, prio, key, button) W.overrides[key] = button end
function ClearOverrideBindings(owner) W.overrides = {} end
ChatFontSmall = {}
Enum = {
	AuctionHouseSortOrder = { Price = 0, Name = 1, Level = 2, Bid = 3, Buyout = 4, TimeRemaining = 5 },
	-- (DF) the numbers of AuctionHouseEnumsDocumentation, forever branch 1.60.1 (Item Sniper's stub had DatabaseError as 2)
	AuctionHouseError = { NotEnoughMoney = 0, HigherBid = 1, BidIncrement = 2, BidOwn = 3, ItemNotFound = 4, IsBusy = 7, Unavailable = 8, DatabaseError = 10 },
	ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 },
	TooltipDataType = { Item = 0, Spell = 1, Unit = 2 }, -- (DF) TooltipInfoSharedDocumentation, forever branch 1.60.1
	AuctionHouseFilter = { UncommonQuality = 8, RareQuality = 9, EpicQuality = 10 }, -- (DF) AuctionHouseEnumsDocumentation
}
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) W.chat[#W.chat + 1] = msg; if W.verbose then print("  [chat] " .. msg) end end }
W.tooltipLines = {} -- every line a tooltip was given (tests clear it before looking)
GameTooltip = setmetatable({
	SetText = function(_, text) W.tooltipLines[#W.tooltipLines + 1] = tostring(text) end,
	AddLine = function(_, text) W.tooltipLines[#W.tooltipLines + 1] = tostring(text) end,
	-- (DF) a left and a right text on one line, kept as "left | right"
	AddDoubleLine = function(_, l, r) W.tooltipLines[#W.tooltipLines + 1] = tostring(l) .. " | " .. tostring(r) end,
	-- (DF) the item the tooltip shows: name, link, itemID (W.tooltipItem, set by W.showItemTooltip)
	GetItem = function() local id = W.tooltipItem; if id and W.items[id] then return W.items[id].name, W.link(id), id end end,
}, { __index = function() return function() end end })

-- (DF) items as the game names them ------------------------------------------
-- the link the game would give an item ("|cff1eff00|Hitem:15210::::::::::|h[Raider Shortsword]|h|r"); W.itemIDOf reads
-- an ID back from a number, an "item:" string or a link
-- (a random suffix, as the game writes it: the 7th field of the link, and "of ..." after the name)
function W.link(id, suffix)
	local it = W.items[id]
	if suffix and suffix ~= 0 then
		return "|cffffffff|Hitem:" .. id .. "::::::" .. suffix .. ":::::|h[" .. (it and it.name or "?") .. " of Suffix " .. suffix .. "]|h|r"
	end
	return "|cffffffff|Hitem:" .. id .. "::::::::::|h[" .. (it and it.name or "?") .. "]|h|r"
end
function W.itemIDOf(x)
	if type(x) == "number" then return x end
	if type(x) == "string" then return tonumber(x:match("item:(%d+)") or x:match("^i:(%d+)") or x:match("^(%d+)$")) end
end

-- (DF) TooltipDataProcessor, as the forever branch has it (Blizzard_SharedXMLGame/Tooltip/TooltipDataHandler.lua):
-- AddTooltipPostCall(type, fn) runs fn(tooltip, data) after the game has filled a tooltip of that type.
-- W.showItemTooltip(id) shows an item on GameTooltip the way hovering it in the bags does.
W.tooltipPostCalls = {}
TooltipDataProcessor = { AllTypes = "ALL" }
function TooltipDataProcessor.AddTooltipPostCall(kind, fn)
	W.tooltipPostCalls[kind] = W.tooltipPostCalls[kind] or {}
	table.insert(W.tooltipPostCalls[kind], fn)
end
function W.showItemTooltip(id, tooltip)
	tooltip = tooltip or GameTooltip
	W.tooltipLines = {}
	W.tooltipItem = id
	local data = { type = Enum.TooltipDataType.Item, id = id, lines = {} }
	for _, kind in ipairs({ TooltipDataProcessor.AllTypes, Enum.TooltipDataType.Item }) do
		for _, fn in ipairs(W.tooltipPostCalls[kind] or {}) do fn(tooltip, data) end
	end
	return W.tooltipLines
end

-- (DF) GameTooltip:SetHyperlink(link) on an item fills the tooltip and runs the item post-calls, as the game does
GameTooltip.SetHyperlink = function(self, link) W.tooltipLink = link; W.showItemTooltip(W.itemIDOf(link), self) end

-- (DF) The game's options panel, as the forever branch has it (Blizzard_Settings_Shared, 1.60.1; its
-- Blizzard_ImplementationReadme.lua): a vertical list per category, proxy settings read and written through the
-- addon's get / set, sliders, tick boxes, section headers and buttons added to the category's layout in order.
-- W.settings.byVar[variable] is each setting; W.settingsDefaults(category) is the panel's Defaults button;
-- W.settings.opened lists what Settings.OpenToCategory was asked to open.
W.settings = { categories = {}, addOn = {}, byVar = {}, opened = {} }
Settings = { VarType = { Boolean = "boolean", String = "string", Number = "number" }, Default = { True = true, False = false } }
function Settings.RegisterVerticalLayoutCategory(name)
	local layout = { initializers = {} }
	function layout:AddInitializer(i) self.initializers[#self.initializers + 1] = i end
	local c = { name = name, ID = 1000 + #W.settings.categories, layout = layout }
	function c:GetID() return self.ID end
	function c:GetName() return self.name end
	W.settings.categories[#W.settings.categories + 1] = c
	return c, layout
end
function Settings.RegisterAddOnCategory(c) W.settings.addOn[#W.settings.addOn + 1] = c end
function Settings.OpenToCategory(id) W.settings.opened[#W.settings.opened + 1] = id end
function Settings.RegisterProxySetting(category, variable, varType, name, default, get, set)
	assert(not W.settings.byVar[variable], "a setting variable registered twice: " .. tostring(variable))
	local st = { category = category, variable = variable, varType = varType, name = name, default = default, get = get, set = set, notified = 0 }
	function st:GetValue() return self.get() end
	-- (as SettingMixin:ApplyValue: the value must be of the setting's type; an unchanged value is not written)
	function st:SetValue(v)
		if type(v) ~= self.varType then error(("SetValue '%s' requires '%s' type, not '%s' type."):format(self.name, self.varType, type(v))) end
		if self.get() ~= v then self.set(v) end
	end
	function st:SetValueToDefault() if self.default ~= nil then self:SetValue(self.default) end end
	function st:GetDefaultValue() return self.default end
	function st:GetName() return self.name end
	function st:GetVariable() return self.variable end
	function st:GetVariableType() return self.varType end
	function st:NotifyUpdate() self.notified = self.notified + 1 end
	W.settings.byVar[variable] = st
	return st
end
function Settings.CreateSliderOptions(minValue, maxValue, rate)
	local o = { minValue = minValue or 0, maxValue = maxValue or 1, steps = rate and (maxValue - minValue) / rate or 100 }
	function o:SetLabelFormatter(labelType, fn) self.formatters = self.formatters or {}; self.formatters[labelType] = fn end
	return o
end
local function AddToLayout(category, i) category.layout:AddInitializer(i); return i end
function Settings.CreateSlider(category, setting, options, tooltip)
	assert(setting:GetVariableType() == "number" and options ~= nil, "a slider needs a number setting and options")
	return AddToLayout(category, { kind = "slider", setting = setting, options = options, tooltip = tooltip })
end
function Settings.CreateCheckbox(category, setting, tooltip)
	assert(setting:GetVariableType() == "boolean", "a tick box needs a boolean setting")
	return AddToLayout(category, { kind = "checkbox", setting = setting, tooltip = tooltip })
end
function CreateSettingsListSectionHeaderInitializer(name, tooltip) return { kind = "header", name = name, tooltip = tooltip } end
function CreateSettingsButtonInitializer(name, buttonText, buttonClick, tooltip, addSearchTags)
	assert(addSearchTags ~= nil, "CreateSettingsButtonInitializer asserts addSearchTags is given")
	return { kind = "button", name = name, text = buttonText, click = buttonClick, tooltip = tooltip }
end
MinimalSliderWithSteppersMixin = { Label = { Left = 1, Right = 2, Top = 3, Min = 4, Max = 5 } }
function W.settingsDefaults(category)
	for _, i in ipairs(category.layout.initializers) do if i.setting then i.setting:SetValueToDefault() end end
end
UISpecialFrames = {}

-- (DF) TradeSkillMaster: W.tsm[source][itemID] = copper. TSM_API.GetCustomPriceValue(source, "i:<id>") answers from it,
-- or nil and a reason, as TSM does. W.noTSM = true: TSM is not loaded.
W.tsm = {}
W.tsmCalls = 0
local tsmAPI = {
	GetCustomPriceValue = function(source, itemString)
		W.tsmCalls = W.tsmCalls + 1
		local id = W.itemIDOf(itemString)
		local v = W.tsm[source] and id and W.tsm[source][id]
		if v then return v end
		return nil, "No value for this item."
	end,
}
TSM_API = setmetatable({}, { __index = function(_, k) if not W.noTSM then return tsmAPI[k] end end })

-- (DF) where the player is: W.zone, W.subzone (English names, as the client gives them), W.faction
function GetRealZoneText() return W.zone or "Orgrimmar" end
function GetSubZoneText() return W.subzone or "" end
function UnitFactionGroup() return W.faction or "Horde", W.faction or "Horde" end

-- frames ---------------------------------------------------------------------
local Frame = {}
Frame.__index = function(t, k)
	if Frame[k] then return Frame[k] end
	-- widget methods are PascalCase; anything else (entry, icon, _text ...) is a plain field
	if type(k) == "string" and k:match("^%u") then return function() end end
	return nil
end
-- An anchor as the game reports it (GetPoint): point, relativeTo, relativePoint, x, y, whichever way SetPoint was
-- called: SetPoint(point), SetPoint(point, x, y), SetPoint(point, rel, x, y), SetPoint(point, rel, relPoint, x, y).
-- An anchor with no frame named is to the parent.
local function NormPoint(parent, a)
	local point, rel, relPoint, x, y = a[1], a[2], a[3], a[4], a[5]
	if rel == nil or type(rel) == "number" then
		rel, relPoint, x, y = parent, point, a[2], a[3]
	elseif type(relPoint) == "number" then
		relPoint, x, y = point, a[3], a[4]
	end
	if type(rel) == "string" then rel = _G[rel] end
	return { point, rel, relPoint or point, x or 0, y or 0 }
end
W.normPoint = NormPoint
-- (a second SetPoint for the same point replaces the first, as in the game)
local function AddPoint(obj, parent, args)
	-- (1.105.1) SetPoint(point, <nothing>, relPoint, ...): the frame named is missing (a variable that does not exist).
	-- The game refuses such an anchor with a Lua error ("anchor family connection", seen in game in 1.102.0 to 1.105.0
	-- when the analyzer's status line still named a button that had been renamed), so the tests do too.
	if args[2] == nil and type(args[3]) == "string" then
		error(("SetPoint(%q, nil, %q, ...): the frame to anchor to is missing"):format(tostring(args[1]), args[3]), 3)
	end
	local n = NormPoint(parent, args)
	local pts = rawget(obj, "_npts") or {} -- (rawget: a region answers every field it lacks with a function)
	rawset(obj, "_npts", pts)
	for i, q in ipairs(pts) do if q[1] == n[1] then pts[i] = n return end end
	pts[#pts + 1] = n
end
W.addPoint = AddPoint
local function NewRegion(parent)
	return setmetatable({ _text = "", _parent = parent, _shown = true }, {
		__index = function(t, k)
			if k == "SetText" then return function(self, s) self._text = s end end
			if k == "GetText" then return function(self) return self._text end end
			-- (shown or not, as the game keeps it)
			if k == "Show" then return function(self) self._shown = true end end
			if k == "Hide" then return function(self) self._shown = false end end
			if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
			if k == "IsShown" then return function(self) return self._shown end end
			if k == "GetParent" then return function(self) return self._parent end end
			-- (where and how big, as the game keeps them: the minimap button's layout is checked; _point is the last
			--  SetPoint as it was called, GetPoint answers as the game does)
			if k == "SetPoint" then return function(self, ...) self._point = { ... }; AddPoint(self, self._parent, { ... }) end end
			if k == "SetAllPoints" then return function(self, rel) rel = rel or self._parent; self._npts = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } } end end
			if k == "ClearAllPoints" then return function(self) rawset(self, "_point", nil); rawset(self, "_npts", nil) end end
			if k == "GetNumPoints" then return function(self) local p = rawget(self, "_npts"); return p and #p or 0 end end
			if k == "GetPoint" then return function(self, i) local p = rawget(self, "_npts"); local q = p and p[i or 1]; if q then return unpack(q, 1, 5) end end end
			if k == "SetSize" then return function(self, w, h) self._w, self._h = w, h end end
			if k == "GetSize" then return function(self) return self._w, self._h end end
			-- (colours, as the game keeps them: a texture's vertex colour, a font string's text colour)
			if k == "SetVertexColor" then return function(self, r, g, b, a) self._vc = { r, g, b, a or 1 } end end
			if k == "GetVertexColor" then return function(self) local c = self._vc or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end end
			if k == "SetTextColor" then return function(self, r, g, b, a) self._tc = { r, g, b, a or 1 } end end
			if k == "GetTextColor" then return function(self) local c = self._tc or { 1, 1, 1, 1 }; return c[1], c[2], c[3], c[4] end end
			return function() end
		end })
end
function CreateFrame(kind, name, parent, template)
	local f = setmetatable({ _scripts = {}, _events = {}, _shown = true, _kind = kind, _name = name, _parent = parent, _text = "" }, Frame)
	if name then _G[name] = f end
	if type(template) == "string" and template:find("UIPanelButtonTemplate", 1, true) then
		-- the game's red button: its art in three pieces, and its label (GameFontNormal: yellow)
		f.Left, f.Middle, f.Right = NewRegion(f), NewRegion(f), NewRegion(f)
		f._fs = NewRegion(f)
		f._fs._tc = { 1, 0.82, 0, 1 }
	end
	W.frames[#W.frames + 1] = f
	return f
end
function Frame:SetScript(h, fn) self._scripts[h] = fn end
function Frame:GetFontString() return self._fs end
function Frame:GetName() return self._name end
function Frame:GetScript(h) return self._scripts[h] end
function Frame:RegisterEvent(e) self._events[e] = true end
function Frame:UnregisterEvent(e) self._events[e] = nil end
-- (a window raises itself when shown or clicked: W.raised counts the raises, frame._raisedAt orders them)
W.raised = 0
function Frame:SetToplevel(b) self._toplevel = b and true or false end
function Frame:Raise() W.raised = W.raised + 1; self._raisedAt = W.raised end
-- (DF) showing or hiding a frame runs its OnShow / OnHide, as the game does (Escape hides a frame listed in
-- UISpecialFrames: its OnHide runs)
function Frame:Show()
	if self._shown then return end
	self._shown = true
	if self._scripts and self._scripts.OnShow then self._scripts.OnShow(self) end
end
function Frame:Hide()
	if not self._shown then return end
	self._shown = false
	if self._scripts and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Frame:SetShown(b) if b then self:Show() else self:Hide() end end
function Frame:IsShown() return self._shown end
-- (DF) shown, and every parent shown too (UIParent hidden with Alt-Z: nothing on it is visible)
function Frame:IsVisible()
	local f = self
	while f do
		if not f._shown then return false end
		f = f._parent
	end
	return true
end
function Frame:CreateTexture() local r = NewRegion(self); self._regions = self._regions or {}; self._regions[#self._regions + 1] = r; return r end
function Frame:CreateFontString(name) local r = NewRegion(self); self._regions = self._regions or {}; self._regions[#self._regions + 1] = r; if name then _G[name] = r end; return r end -- (named, as in the game: a global)
-- a frame's child frames, in the order they were made, and its own textures and font strings
function Frame:GetChildren() local out = {}; for _, c in ipairs(W.frames) do if c._parent == self then out[#out + 1] = c end end; return unpack(out) end
function Frame:GetRegions() return unpack(self._regions or {}) end
-- how big, as the game keeps it
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:GetWidth() return self._w or 0 end
function Frame:GetHeight() return self._h or 0 end
function Frame:GetSize() return self._w or 0, self._h or 0 end
function Frame:SetText(s) self._text = s end
function Frame:GetText() return self._text end
function Frame:SetChecked(b) self._checked = b end
-- enabled or not (a button starts enabled, as in the game)
function Frame:SetEnabled(b) self._disabled = not b end
function Frame:Enable() self._disabled = false end
function Frame:Disable() self._disabled = true end
function Frame:IsEnabled() return not self._disabled end
-- (a button's state: "NORMAL" or "PUSHED"; locked = it stays so until set again)
function Frame:SetButtonState(state, locked) self._state, self._stateLocked = state, locked and true or false end
function Frame:GetButtonState() return self._state or "NORMAL" end
function Frame:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Frame:GetMinMaxValues() return self._min or 0, self._max or 0 end
function Frame:SetValue(v) self._value = v end
function Frame:GetValue() return self._value or 0 end
function Frame:GetThumbTexture() return nil end
function Frame:GetChecked() return self._checked end
-- (DF) attributes, as a secure button keeps them; and a parent that can change
function Frame:SetAttribute(k, v) self._attr = self._attr or {}; self._attr[k] = v end
function Frame:GetAttribute(k) return self._attr and self._attr[k] end
function Frame:SetParent(p) self._parent = p end
function Frame:GetPoint(i)
	local q = self._npts and self._npts[i or 1]
	if q then return unpack(q, 1, 5) end
	return "CENTER", nil, "CENTER", 0, 0
end
function Frame:GetNumPoints() return self._npts and #self._npts or 0 end
function Frame:SetPoint(...) self._points = self._points or {}; self._points[#self._points + 1] = { ... }; AddPoint(self, self._parent, { ... }) end -- (_points as called, kept for tests: W.anchor)
function Frame:SetAllPoints(rel) rel = rel or self._parent; self._npts = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } } end
function Frame:ClearAllPoints() self._points, self._npts = nil, nil end
-- where a frame was anchored last, as one text: "LEFT>ItemSniperBuysButton>RIGHT>6>0"
function W.anchor(f)
	local p = f and f._points and f._points[#f._points]
	if not p then return nil end
	local out = {}
	for i = 1, 5 do
		local v = p[i]
		out[#out + 1] = type(v) == "table" and tostring(v._name or v) or tostring(v)
	end
	return table.concat(out, ">")
end
function Frame:GetParent() return self._parent end
function Frame:GetEffectiveScale() return 1 end -- (DF)
function Frame:HasFocus() return false end
UIParent = CreateFrame("Frame", "UIParent")
Minimap = CreateFrame("Frame", "Minimap")
function GetCursorPosition() return W.cursorX or 0, W.cursorY or 0 end

function W.fire(event, ...)
	for _, f in ipairs(W.frames) do
		if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
	end
end
function W.tick(dt)
	W.now = W.now + (dt or 0.016)
	W.ah.step()
	for _, f in ipairs(W.frames) do
		if f._shown and f._scripts.OnUpdate then f._scripts.OnUpdate(f, dt) end
	end
end
function W.run(seconds, dt)
	dt = dt or 0.05
	local n = math.floor(seconds / dt + 0.5)
	for _ = 1, n do W.tick(dt) end
end
function W.press(fn) -- simulate a hardware event
	W.hw = true
	fn()
	W.hw = false
end
function W.slash(msg) SlashCmdList.DISENCHANTFLIPS(msg) end
-- (DF) the Escape key: the game hides the shown frames named in UISpecialFrames (their OnHide runs)
function W.escape()
	local n = 0
	for _, name in ipairs(UISpecialFrames) do
		local f = _G[name]
		if f and f:IsShown() then f:Hide(); n = n + 1 end
	end
	return n
end
-- (DF) a mouse click on a button: its OnClick, inside a hardware event ("LeftButton" unless named)
function W.click(btn, mouse)
	assert(btn and btn._scripts.OnClick, "a button with an OnClick")
	W.press(function() btn._scripts.OnClick(btn, mouse or "LeftButton") end)
end

-- (DF) a press of a secure action button: its PreClick, then what the game would do, then its PostClick. W.casts
-- gets one line a press: "<spell> <target-bag> <target-slot>" for a type "spell" button (Forever's template casts it
-- and puts it on that bag slot when the spell waits for an item), "" when the button has no type (nothing happens).
-- The test plays the cast's events.
W.casts = {}
function W.secureClick(btn, mouse)
	W.press(function()
		mouse = mouse or "LeftButton"
		if btn._scripts.PreClick then btn._scripts.PreClick(btn, mouse, false) end
		local kind = btn:GetAttribute("type")
		if kind == "spell" then
			W.casts[#W.casts + 1] = ("%s %s %s"):format(tostring(btn:GetAttribute("spell")), tostring(btn:GetAttribute("target-bag")), tostring(btn:GetAttribute("target-slot")))
		else
			W.casts[#W.casts + 1] = ""
		end
		if btn._scripts.PostClick then btn._scripts.PostClick(btn, mouse, false) end
	end)
end

-- items ---------------------------------------------------------------------
W.items = {
	-- ilvl: the item level the server files listings under. Forever lists commodities under item keys that
	-- carry it (Wool Cloth 15, Silk Cloth 30, seen in game); a level-0 key is a different, empty key.
	-- infoLevel overrides what GetItemInfo reports (default: ilvl).
	[2589] = { name = "Linen Cloth", commodity = true, ilvl = 5 },
	[2592] = { name = "Wool Cloth", commodity = true, sellPrice = 40, ilvl = 15 }, -- live value differs from the built-in 33
	[14131] = { name = "Ritual Belt", equipment = true, ilvl = 25 },
	[4306] = { name = "Silk Cloth", commodity = true, ilvl = 30 },
	[2996] = { name = "WRONG NAME FOR 2996", commodity = true, ilvl = 10 }, -- simulates a stale built-in ID
	[7073] = { name = "Broken Fang" },
	[6948] = { name = "Hearthstone" },
}
W.bags = { [0] = { 6948, 2589 } } -- bag 0 holds a Hearthstone and Linen Cloth
ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bag = bag, slot = slot, itemID = W.bags[bag] and W.bags[bag][slot] } end }
function StaticPopup_Hide(which) W.hiddenPopups = (W.hiddenPopups or 0) + 1 end
-- W.bagCounts[bag][slot] = how many are in that slot (a slot without an entry holds 1). Only slots that have an
-- entry are emptied by a post (W.takeFromBags), so tests written before stacks existed keep their bags.
C_Container = {
	GetContainerNumSlots = function(bag) return W.bags[bag] and #W.bags[bag] or 0 end,
	GetContainerItemID = function(bag, slot) return W.bags[bag] and W.bags[bag][slot] end,
	GetContainerItemInfo = function(bag, slot)
		local id = W.bags[bag] and W.bags[bag][slot]
		if not id then return nil end
		return { itemID = id, stackCount = (W.bagCounts and W.bagCounts[bag] and W.bagCounts[bag][slot]) or 1, isLocked = false, isBound = (W.bound and W.bound[id]) and true or false }
	end,
}
function W.bagCount(itemID)
	local n = 0
	for bag, slots in pairs(W.bags) do
		for slot, id in ipairs(slots) do
			if id == itemID then n = n + ((W.bagCounts and W.bagCounts[bag] and W.bagCounts[bag][slot]) or 1) end
		end
	end
	return n
end
-- puts units of an item into bag 0 as one stack (what collecting mail does)
function W.giveToBags(itemID, qty)
	W.bags[0] = W.bags[0] or {}
	W.bagCounts = W.bagCounts or {}
	W.bagCounts[0] = W.bagCounts[0] or {}
	W.bags[0][#W.bags[0] + 1] = itemID
	W.bagCounts[0][#W.bags[0]] = qty
	W.fire("BAG_UPDATE_DELAYED")
end
-- (1.125.0) C_Container.UseContainerItem at an open vendor (W.merchantOpen) sells the slot's whole stack, as a
-- right-click there does: the buyback list gets it; W.useCalls counts the calls, open vendor or not
function C_Container.UseContainerItem(bag, slot)
	W.useCalls = (W.useCalls or 0) + 1
	if not W.merchantOpen then return end
	local slots = W.bags[bag]
	local id = slots and slots[slot]
	if not id then return end
	local counts = W.bagCounts and W.bagCounts[bag]
	local n = (counts and counts[slot]) or 1
	table.remove(slots, slot)
	if counts then for i = slot, #slots + 1 do counts[i] = counts[i + 1] end end
	local e = { itemID = id, qty = n, price = ((W.items[id] and W.items[id].sellPrice) or 0) * n }
	if #W.buyback >= 12 then W.buyback[1] = e else W.buyback[#W.buyback + 1] = e end
	W.fire("BAG_UPDATE_DELAYED")
	W.fire("MERCHANT_UPDATE")
end
function W.takeFromBags(itemID, qty)
	for bag, slots in pairs(W.bags) do
		local slot = 1
		while slot <= #slots and qty > 0 do
			local counts = W.bagCounts and W.bagCounts[bag]
			if slots[slot] == itemID and counts and counts[slot] then
				local take = math.min(qty, counts[slot])
				counts[slot], qty = counts[slot] - take, qty - take
				if counts[slot] <= 0 then
					table.remove(slots, slot)
					for i = slot, #slots + 1 do counts[i] = counts[i + 1] end
					slot = slot - 1
				end
			end
			slot = slot + 1
		end
	end
end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
C_Item = {
	-- (1.88.0) what the bags hold of an item (the stub has no bank)
	GetItemCount = function(id) return W.bagCount(id) end,
	-- (DF) as the game: itemID, type, subtype, equip slot, icon, classID, subclassID, from an ID or a link, with no
	-- server data needed. Forever: name lookups return nothing.
	GetItemInfoInstant = function(x)
		local id = W.itemIDOf(x)
		if not id then return nil end
		local it = W.items[id] or {}
		return id, "", "", it.equipLoc or "", 1, it.classID or 7, it.subclassID or 5
	end,
	-- (DF) item fields: quality (1 white, 2 green, 3 blue, 4 purple), minLevel (required level), classID (2 weapon,
	-- 4 armor, 7 trade goods), subclassID, equipLoc; an ID or a link, as in the game
	GetItemInfo = function(x) local id = W.itemIDOf(x); local it = id and W.items[id]; if it and not it.uncached then return it.name, W.link(id), it.quality or 1, it.infoLevel or it.ilvl or 1, it.minLevel or 1, "Trade Goods", "Trade Goods", it.stack or 20, it.equipLoc or "", 1, it.sellPrice, it.classID or 7, it.subclassID or 5, it.bind end end, -- (14th: how it binds, 1 = on pickup, 4 = quest)
	GetItemIconByID = function() return 1 end,
	GetItemID = function(location) return type(location) == "table" and location.itemID or nil end,
	-- like the client: an item it already has is answered inside the call (ITEM_DATA_LOAD_RESULT fires before
	-- this returns). A handler that asks again from that answer would recurse without end; the depth check turns
	-- that into a plain error instead of a crashed test run.
	RequestLoadItemDataByID = function(id)
		W.itemLoads = (W.itemLoads or 0) + 1
		if not W.items[id] or W.items[id].uncached then return end -- not in the client yet: no answer inside the call
		W.itemLoadDepth = (W.itemLoadDepth or 0) + 1
		if W.itemLoadDepth > 20 then W.itemLoadDepth = 0; error("C stack overflow: item " .. tostring(id) .. " requested from inside its own answer") end
		W.fire("ITEM_DATA_LOAD_RESULT", id, true)
		W.itemLoadDepth = W.itemLoadDepth - 1
	end,
}

-- auction house -------------------------------------------------------------
local ah = { listings = {}, results = {}, pending = {}, lastSend = -10, quote = nil, resultsDelay = 0.15, throttle = 0.4 }
W.ah = ah
ah.hasResults = {}

local function restricted(name)
	W.calls[#W.calls + 1] = name
	if W.callLog then W.callLog[#W.callLog + 1] = { name = name, t = W.now } end
	if not W.hw then W.violations[#W.violations + 1] = name end
end
W.callLog = {} -- the same calls with their times
local function log(name)
	W.calls[#W.calls + 1] = name
	W.callLog[#W.callLog + 1] = { name = name, t = W.now }
	if #W.callLog > 4000 then table.remove(W.callLog, 1) end
end

-- the key the server files an item's listings under; a commodity search for any other key finds nothing
local function serverKey(id)
	local it = W.items[id]
	return { itemID = id, itemLevel = it and it.ilvl or 0, itemSuffix = 0, battlePetSpeciesID = 0 }
end
W.serverKey = serverKey
local function keyStr(k) return k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0) end
-- ah.itemLevels[itemID] = L: the listings of this item, not a stackable one, are filed under a key with level L as
-- well: asked with another level nothing is found, and what was found is read back only with the key it was asked with.
ah.itemLevels = {}
local function commoditySearchHits(key)
	local it = W.items[key.itemID]
	if not (it and it.commodity) then
		local level = ah.itemLevels[key.itemID]
		return level == nil or (key.itemLevel or 0) == level
	end
	return (key.itemLevel or 0) == (it.ilvl or 0) and (key.itemSuffix or 0) == 0
end
-- ah.pageSize = n: the client is given an item's listings n rows at a time (ah.shown[itemID] of them so far); the
-- rest comes with RequestMore...SearchResults, each part a request, answered with ..._SEARCH_RESULTS_ADDED.
ah.shown = {}
local function shownRows(itemID, rows)
	local n = ah.pageSize and ah.shown[itemID]
	if not n or n >= #rows then return rows end
	local out = {}
	for i = 1, n do out[i] = rows[i] end
	return out
end
-- may this key read the item's rows back? (see ah.itemLevels)
local function readable(key)
	return ah.itemLevels[key.itemID] == nil or ah.resultKey == nil or ah.resultKey[key.itemID] == nil or ah.resultKey[key.itemID] == keyStr(key)
end
ah.searchKey = {} -- itemID -> the key the client last searched with (Refresh* reuses it)
-- (DF) Gear with random suffixes: a listing row may carry `suffix`; the browse gives one row per item key (itemID, the
-- item's level, the suffix), and a search of a key lists that suffix's auctions only (the cleared key, level 0 and
-- suffix 0: every one, as the sell search does). The rows a search found are kept per key (ah.keyResults[key text]),
-- and read back only with the key they were asked with.
ah.keyResults, ah.keyOf = {}, {}
local function keyRows(itemID, key)
	local out = {}
	local cleared = (key.itemLevel or 0) == 0 and (key.itemSuffix or 0) == 0
	for _, r in ipairs(ah.listings[itemID] or {}) do
		if cleared or (r.suffix or 0) == (key.itemSuffix or 0) then
			local c = {}; for k, v in pairs(r) do c[k] = v end; out[#out + 1] = c
		end
	end
	return out
end
local function sortedKeyRows(key)
	local rows = {}
	for i, r in ipairs(ah.keyResults[key.itemID .. ":" .. (key.itemLevel or 0) .. ":" .. (key.itemSuffix or 0)] or {}) do rows[#rows + 1] = r; r._i = i end
	table.sort(rows, function(a, b)
		local x, y = a.buyout or 1e12, b.buyout or 1e12
		if x ~= y then return x < y end
		return a._i < b._i
	end)
	return rows
end

-- listings: commodity -> list of {unitPrice, quantity, owner}; item -> list of {auctionID, buyout, quantity}
function ah.setCommodity(itemID, rows) ah.listings[itemID] = rows end
function ah.setItems(itemID, rows) ah.listings[itemID] = rows end

local function sortedCommodity(itemID, live)
	local rows = {}
	for i, r in ipairs((live and ah.listings[itemID]) or ah.results[itemID] or {}) do rows[#rows + 1] = r; r._i = i end
	table.sort(rows, function(a, b) if a.unitPrice ~= b.unitPrice then return a.unitPrice < b.unitPrice end return a._i < b._i end)
	if live then return rows end
	return shownRows(itemID, rows)
end
local function sortedItems(itemID)
	local rows = {}
	for i, r in ipairs(ah.results[itemID] or {}) do rows[#rows + 1] = r; r._i = i end
	table.sort(rows, function(a, b)
		local x, y = a.buyout or 1e12, b.buyout or 1e12
		if x ~= y then return x < y end
		return a._i < b._i
	end)
	return shownRows(itemID, rows)
end

-- ah.real: the server as a trace from the game showed it (set to a table to switch it on; times in seconds):
--   quote      a price quote arrives this long after the purchase is started (0.6 in game), priced at that moment
--   confirm    a confirmed purchase is carried out this long after the confirm (0.85); if the units quoted are no
--              longer the cheapest by then it FAILS as a whole (COMMODITY_PURCHASE_FAILED)
--   failBusy   after a failed purchase every request is answered with DatabaseError and no data for this long (0.3)
--   cancelEcho every cancelled quote is followed by a DatabaseError event this much later (0.1)
--   refire     and by a repeat of the item's result event with the rows the client already holds (0.26)
--   the quote's unit price is the average, rounded down
local function priceUnits(itemID, qty)
	local rows, left, total = {}, qty, 0
	for _, r in ipairs(ah.listings[itemID] or {}) do rows[#rows + 1] = r end
	table.sort(rows, function(a, b) return a.unitPrice < b.unitPrice end)
	for _, r in ipairs(rows) do
		if left <= 0 then break end
		local take = math.min(left, r.quantity)
		total = total + take * r.unitPrice
		left = left - take
	end
	return left <= 0 and total or nil
end

local function enqueueResults(itemID, key)
	key = key or ah.searchKey[itemID] or { itemID = itemID, itemLevel = 0, itemSuffix = 0 }
	ah.pending[#ah.pending + 1] = { at = W.now + ah.resultsDelay, itemID = itemID, hk = keyStr(key), hits = commoditySearchHits(key), key = key }
end

function ah.step()
	local i = 1
	while i <= #ah.pending do
		local p = ah.pending[i]
		if W.now >= p.at then
			table.remove(ah.pending, i)
			local twoStep
			if not p.kind then
				-- the client keeps a snapshot of the results until the next refresh answers
				ah.hasResults[p.hk] = true
				local snap = {}
				for _, r in ipairs(p.hits and ah.listings[p.itemID] or {}) do
					local c = {}; for k, v in pairs(r) do c[k] = v end; snap[#snap + 1] = c
				end
				-- Commodity searches answer in two steps, as on Forever (seen in game, and Blizzard's own list waits
				-- the same way): COMMODITY_SEARCH_RESULTS_UPDATED names the item while the result list is still empty,
				-- then the rows arrive with COMMODITY_SEARCH_RESULTS_RECEIVED (no payload). ah.twoStep = seconds between
				-- the two (0 = same frame, the default); ah.twoStep = false = rows already there at UPDATED.
				if ah.pageSize then ah.shown[p.itemID] = ah.pageSize end
				ah.resultKey = ah.resultKey or {}
				ah.resultKey[p.itemID] = p.hk
				local gear = not W.items[p.itemID].commodity
				if gear and p.key then -- (DF) the rows of this key only
					snap = p.hits and keyRows(p.itemID, p.key) or {}
					ah.keyOf[p.hk] = p.key
				end
				if ah.twoStep ~= false and W.items[p.itemID].commodity then
					twoStep = snap
					ah.results[p.itemID] = {}
				elseif ah.itemRowsLate and gear then
					-- ah.itemRowsLate = seconds: an item that is not stackable is answered with no rows; they come
					-- that much later, with ITEM_SEARCH_RESULTS_ADDED
					ah.results[p.itemID] = {}
					ah.keyResults[p.hk] = {}
					ah.pending[#ah.pending + 1] = { at = W.now + ah.itemRowsLate, kind = "call", fn = function()
						ah.results[p.itemID] = snap
						ah.keyResults[p.hk] = snap
						W.fire("ITEM_SEARCH_RESULTS_ADDED", p.key or { itemID = p.itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 })
					end }
				else
					ah.results[p.itemID] = snap
					if gear then ah.keyResults[p.hk] = snap end
				end
			end
			if p.kind == "call" then
				p.fn() -- (the mailbox's answer to a take)
			elseif p.kind == "browsepage" then
				W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
			elseif p.kind == "created" then
				if p.take then W.takeFromBags(p.take.itemID, p.take.qty); W.fire("BAG_UPDATE_DELAYED") end
				-- the auction is yours on the auction house from here (C_AuctionHouse.GetOwnedAuctionInfo)
				if p.own then ah.owned = ah.owned or {}; ah.owned[#ah.owned + 1] = p.own end
				-- ah.postsListed: what you post shows among the item's listings too, as yours (the auto post tests)
				if p.own and ah.postsListed then
					ah.listings[p.own.itemID] = ah.listings[p.own.itemID] or {}
					local row = { auctionID = p.own.auctionID, quantity = p.own.quantity, own = true }
					if W.items[p.own.itemID] and W.items[p.own.itemID].commodity then row.unitPrice = p.own.unitPrice else row.buyout = p.own.unitPrice end
					table.insert(ah.listings[p.own.itemID], row)
				end
				W.fire("AUCTION_HOUSE_AUCTION_CREATED", p.auctionID)
			elseif p.kind == "posterror" then
				W.fire("AUCTION_HOUSE_POST_ERROR")
			elseif p.kind == "browse" then
				ah.browse = p.results
				if ah.budget then W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED") end -- (the game's order)
				W.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
			elseif p.kind == "quote" then
				W.fire("COMMODITY_PRICE_UPDATED", p.unitPrice, p.totalPrice)
			elseif p.kind == "quote_live" then
				local total = priceUnits(p.itemID, p.qty)
				if ah.quote and ah.quote.itemID == p.itemID then ah.quote.total = total end
				if total then W.fire("COMMODITY_PRICE_UPDATED", math.floor(total / p.qty), total) else W.fire("COMMODITY_PRICE_UNAVAILABLE") end
			elseif p.kind == "confirm_live" then
				local total = priceUnits(p.itemID, p.qty)
				if total and (p.any or total == p.total) then
					local rows, left = {}, p.qty
					for _, r in ipairs(ah.listings[p.itemID]) do rows[#rows + 1] = r end
					table.sort(rows, function(a, b) return a.unitPrice < b.unitPrice end)
					for _, r in ipairs(rows) do
						if left <= 0 then break end
						local take = math.min(left, r.quantity)
						r.quantity = r.quantity - take
						left = left - take
					end
					local keep = {}
					for _, r in ipairs(ah.listings[p.itemID]) do if r.quantity > 0 then keep[#keep + 1] = r end end
					ah.listings[p.itemID] = keep
					ah.bought = ah.bought or {}
					ah.bought[#ah.bought + 1] = { itemID = p.itemID, qty = p.qty }
					W.fire("COMMODITY_PURCHASE_SUCCEEDED")
					W.fire("COMMODITY_PURCHASED", p.itemID, p.qty)
				else
					ah.failAt = W.now
					ah.failed = (ah.failed or 0) + 1
					W.fire("COMMODITY_PURCHASE_FAILED")
				end
			elseif p.kind == "fail_now" then
				ah.failAt = W.now
				W.fire("COMMODITY_PURCHASE_FAILED")
			elseif p.kind == "refire" then
				W.fire("COMMODITY_SEARCH_RESULTS_UPDATED", p.itemID)
			elseif p.kind == "quote_unavailable" then
				W.fire("COMMODITY_PRICE_UNAVAILABLE")
			elseif p.kind == "confirm" then
				W.fire("COMMODITY_PURCHASE_SUCCEEDED")
				W.fire("COMMODITY_PURCHASED", p.itemID, p.qty)
			elseif p.kind == "bid" then
				W.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", p.auctionID)
				-- (DF) ah.resend: after your buyout the server sends the item's rows again, unasked (quick start,
				-- section 5: ITEM_SEARCH_RESULTS_UPDATED), for every key of the item the client holds
				if ah.resend then
					for hk, key in pairs(ah.keyOf) do
						if key.itemID == p.itemID and ah.keyResults[hk] then
							ah.keyResults[hk] = keyRows(p.itemID, key)
							W.fire("ITEM_SEARCH_RESULTS_UPDATED", key, p.auctionID)
						end
					end
				end
			elseif p.kind == "browseadded" then
				W.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", p.added)
			elseif p.kind == "biderror" then
				W.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.ItemNotFound)
			elseif p.kind == "dberror" then
				W.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.DatabaseError)
			elseif p.kind == "rows" then
				ah.results[p.itemID] = p.snap
				W.fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
			elseif W.items[p.itemID].commodity then
				W.fire("COMMODITY_SEARCH_RESULTS_UPDATED", p.itemID)
				if twoStep then
					if (ah.twoStep or 0) > 0 then
						ah.pending[#ah.pending + 1] = { at = W.now + ah.twoStep, kind = "rows", itemID = p.itemID, snap = twoStep }
					else
						ah.results[p.itemID] = twoStep
						W.fire("COMMODITY_SEARCH_RESULTS_RECEIVED")
					end
				end
			else
				W.fire("ITEM_SEARCH_RESULTS_UPDATED", p.key or { itemID = p.itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }) -- (DF: the key that was searched)
			end
			if p.kind ~= "rows" then W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED") end
		else
			i = i + 1
		end
	end
	if not ah.readyFired and W.now - ah.lastSend >= ah.throttle then
		ah.readyFired = true
		W.fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
	end
end

-- ah.budget (a table switches it on): the request budget the traces from the game showed. Every request costs
-- one; one comes back per second, up to `cap`. A request that finds less than one left is served all the same,
-- but the game then holds the next request back `extra` seconds longer (1.0 s after the answer instead of 0.5 s).
-- Once it is empty exactly one request per second gets through. { cap = 75, level = 75, rate = 1, extra = 0.5 };
-- the stand-in fills in .requests and .slow (how many long waits it handed out).
local function budgetExtra(at)
	local b = ah.budget
	if not b then return 0 end
	at = at or W.now
	local level = math.min(b.cap, (b.level or b.cap) + (at - (b.at or at)) * (b.rate or 1))
	b.at = at
	local slow = level < 1
	b.level = level - 1
	b.requests = (b.requests or 0) + 1
	if slow then b.slow = (b.slow or 0) + 1 end
	b.lastSlow = slow
	return slow and (b.extra or 0.5) or 0
end
ah.budgetExtra = budgetExtra

local function throttledSend(name, itemID, key)
	log(name)
	if W.now - ah.lastSend < ah.throttle or W.now < (ah.blockUntil or 0) then
		W.throttleViolations = (W.throttleViolations or 0) + 1
		W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
		return
	end
	if ah.real and ah.real.failBusy and ah.failAt and W.now - ah.failAt < ah.real.failBusy then
		-- the server is still on the failed purchase: the request is used up and answered with an error
		ah.lastSend = W.now + budgetExtra()
		ah.readyFired = false
		ah.busyRejects = (ah.busyRejects or 0) + 1
		ah.sendLog = ah.sendLog or {}
		ah.sendLog[#ah.sendLog + 1] = { t = W.now, itemID = itemID, name = name, key = key, rejected = true }
		ah.pending[#ah.pending + 1] = { at = W.now + 0.1, kind = "dberror" }
		return
	end
	if ah.real and name == "RefreshCommoditySearchResults" then
		-- in game the client empties the item's rows when a refresh goes out and says so at once
		ah.results[itemID] = {}
		W.fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemID)
	end
	ah.lastSend = W.now + budgetExtra()
	ah.readyFired = false
	ah.sends = (ah.sends or 0) + 1
	ah.sendLog = ah.sendLog or {}
	ah.sendLog[#ah.sendLog + 1] = { t = W.now, itemID = itemID, name = name, key = key }
	if key then ah.searchKey[itemID] = key end
	enqueueResults(itemID, key)
end

ah.browse = nil
C_AuctionHouse = {
	SendBrowseQuery = function(q)
		log("SendBrowseQuery")
		assert(type(q.searchString) == "string" and type(q.sorts) == "table")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; return end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		local found = {}
		-- (DF) a browse with filters, as the game's own window sends it (AuctionHouseBrowseQuery, forever branch
		-- 1.60.1): minLevel / maxLevel (required level; 0 or nil: no limit at that end), filters (the quality ones:
		-- Enum.AuctionHouseFilter.PoorQuality = 6 is quality 0, and so on), itemClassFilters ({ classID = ... }),
		-- sorts (Price: by lowest price, cheapest first unless reversed). One row per item key: gear with random
		-- suffixes has a row per suffix. Pages of ah.browsePageSize rows (50); the rest with RequestMoreBrowseResults,
		-- answered with AUCTION_HOUSE_BROWSE_RESULTS_ADDED and the rows added.
		-- ah.browseIgnoresLevels: the level limits are not applied. ah.browseLog: every such query, for the tests.
		if q.itemClassFilters or q.filters or (q.minLevel or 0) > 0 or (q.maxLevel or 0) > 0 then
			ah.sends = (ah.sends or 0) + 1
			ah.sendLog = ah.sendLog or {}
			ah.sendLog[#ah.sendLog + 1] = { t = W.now, itemID = 0, name = "SendBrowseQuery", minLevel = q.minLevel, maxLevel = q.maxLevel }
			ah.browseLog = ah.browseLog or {}
			ah.browseLog[#ah.browseLog + 1] = { t = W.now, query = q }
			local classes, quals
			for _, f in ipairs(q.itemClassFilters or {}) do classes = classes or {}; classes[f.classID] = true end
			for _, f in ipairs(q.filters or {}) do if f >= 6 and f <= 12 then quals = quals or {}; quals[f - 6] = true end end
			local lo, hi = q.minLevel or 0, q.maxLevel or 0
			if ah.browseIgnoresLevels then lo, hi = 0, 0 end
			for id, rows in pairs(ah.listings) do
				local it = W.items[id]
				local req = it and it.minLevel or 0
				if it and not it.commodity and (not classes or classes[it.classID or 7]) and (not quals or quals[it.quality or 1])
					and (lo <= 0 or req >= lo) and (hi <= 0 or req <= hi)
					and (q.searchString == "" or it.name:lower():find(q.searchString:lower(), 1, true)) then
					local bySuffix = {}
					for _, r in ipairs(rows) do
						local sfx = r.suffix or 0
						local g = bySuffix[sfx]
						if not g then
							g = { itemKey = { itemID = id, itemLevel = it.ilvl or 0, itemSuffix = sfx, battlePetSpeciesID = 0 }, totalQuantity = 0, minPrice = nil, containsOwnerItem = false }
							bySuffix[sfx] = g
							found[#found + 1] = g
						end
						g.totalQuantity = g.totalQuantity + (r.quantity or 1)
						local price = r.buyout or r.bid -- (an auction with no buyout shows its bid)
						if price and (not g.minPrice or price < g.minPrice) then g.minPrice = price end
						if r.own then g.containsOwnerItem = true end
					end
				end
			end
			for _, g in ipairs(found) do g.minPrice = g.minPrice or 0 end
			local sort = q.sorts[1]
			if sort and sort.sortOrder == Enum.AuctionHouseSortOrder.Price and not ah.browseUnsorted then
				table.sort(found, function(a, b)
					if a.minPrice ~= b.minPrice then if sort.reverseSort then return a.minPrice > b.minPrice end return a.minPrice < b.minPrice end
					if a.itemKey.itemID ~= b.itemKey.itemID then return a.itemKey.itemID < b.itemKey.itemID end
					return a.itemKey.itemSuffix < b.itemKey.itemSuffix
				end)
			else
				table.sort(found, function(a, b)
					if a.itemKey.itemID ~= b.itemKey.itemID then return a.itemKey.itemID > b.itemKey.itemID end
					return a.itemKey.itemSuffix < b.itemKey.itemSuffix
				end)
			end
			ah.browseDF = true
			ah.browseAll = found
			local first = {}
			for i = 1, math.min(ah.browsePageSize or 50, #found) do first[#first + 1] = found[i] end
			ah.browseFull = #first >= #found
			if ah.browseSilent then return end -- (no answer at all)
			-- (ah.browseEmptyFirst: the list is announced once while it is still empty, as the game does for a commodity
			--  search (quick start, "Searching"); whether it does for a browse is not known)
			if ah.browseEmptyFirst then ah.pending[#ah.pending + 1] = { at = W.now + 0.05, kind = "browse", results = {} } end
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "browse", results = first }
			return
		end
		ah.browseDF = false
		if q.searchString == "" then
			-- whole house: one row per item with its total quantity and lowest price, delivered in pages of 2
			local ids = {}
			for id in pairs(ah.listings) do ids[#ids + 1] = id end
			table.sort(ids)
			for _, id in ipairs(ids) do
				local total, low = 0, nil
				for _, r in ipairs(ah.listings[id]) do
					total = total + (r.quantity or 1)
					local p = r.unitPrice or (r.buyout and (r.pieces and r.buyout or r.buyout / (r.quantity or 1))) -- (a pieces row: the buyout is one piece)
					if p and (not low or p < low) then low = p end
				end
				if total > 0 then found[#found + 1] = { itemKey = serverKey(id), totalQuantity = total, minPrice = low or 0, containsOwnerItem = false } end
			end
			ah.browseAll = found
			ah.browse = {}
			for i = 1, math.min(2, #found) do ah.browse[#ah.browse + 1] = found[i] end
			ah.browseFull = #ah.browse >= #found
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "browsepage" }
			return
		end
		for id, it in pairs(W.items) do
			if it.name:lower():find(q.searchString:lower(), 1, true) then
				found[#found + 1] = { itemKey = serverKey(id), totalQuantity = 1, minPrice = 1, containsOwnerItem = false }
			end
		end
		ah.browseFull = true
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "browse", results = found }
	end,
	SearchForItemKeys = function(keys, sorts)
		log("SearchForItemKeys")
		assert(type(keys) == "table" and #keys >= 1 and type(sorts) == "table")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"); return end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.sends = (ah.sends or 0) + 1
		ah.sendLog = ah.sendLog or {}
		ah.sendLog[#ah.sendLog + 1] = { t = W.now, itemID = 0, name = "SearchForItemKeys", keys = #keys }
		local found = {}
		for _, k in ipairs(keys) do
			local total, low, own = 0, nil, false
			for _, r in ipairs(ah.listings[k.itemID] or {}) do
				total = total + (r.quantity or 1)
				local p = r.unitPrice or (r.buyout and (r.pieces and r.buyout or r.buyout / (r.quantity or 1))) -- (a pieces row: the buyout is one piece)
				if p and (not low or p < low) then low = p end
				if r.own then own = true end
			end
			-- ah.zeroRows[itemID] = n: the next n answers carry this item's row with quantity 0 (the zero-quantity
			-- quirk hitting one item while the others answer normally)
			if ah.zeroRows and (ah.zeroRows[k.itemID] or 0) > 0 then
				ah.zeroRows[k.itemID] = ah.zeroRows[k.itemID] - 1
				found[#found + 1] = { itemKey = serverKey(k.itemID), totalQuantity = 0, minPrice = 0, containsOwnerItem = false }
			elseif total > 0 then found[#found + 1] = { itemKey = serverKey(k.itemID), totalQuantity = total, minPrice = low or 0, containsOwnerItem = own } end
			-- as seen in game: a requested commodity key that differs from the server's comes back as an
			-- extra empty "None available" row
			local it = W.items[k.itemID]
			if it and it.commodity and not commoditySearchHits(k) then
				found[#found + 1] = { itemKey = { itemID = k.itemID, itemLevel = k.itemLevel or 0, itemSuffix = k.itemSuffix or 0, battlePetSpeciesID = 0 }, totalQuantity = 0, minPrice = 0, containsOwnerItem = false }
			end
		end
		ah.lastKeys = keys
		ah.browseFull = true
		-- ah.batchRowLimit = n: the answer is cut to its n cheapest rows and is not "full" (a first page only)
		if ah.batchRowLimit and #found > ah.batchRowLimit then
			table.sort(found, function(x, y) return x.minPrice < y.minPrice end)
			for i = #found, ah.batchRowLimit + 1, -1 do found[i] = nil end
			ah.browseFull = false
		end
		ah.pending[#ah.pending + 1] = { at = W.now + 0.15, kind = "browse", results = found }
	end,
	RequestMoreBrowseResults = function()
		log("RequestMoreBrowseResults")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; return end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		local have = #ah.browse
		if ah.browseDF then -- (DF) the next page of a browse with filters: the rows added come with ..._ADDED
			ah.sends = (ah.sends or 0) + 1
			ah.sendLog[#ah.sendLog + 1] = { t = W.now, itemID = 0, name = "RequestMoreBrowseResults" }
			local added = {}
			for i = have + 1, math.min(have + (ah.browsePageSize or 50), #ah.browseAll) do ah.browse[#ah.browse + 1] = ah.browseAll[i]; added[#added + 1] = ah.browseAll[i] end
			ah.browseFull = #ah.browse >= #ah.browseAll
			-- (ah.browseMoreUpdated: the whole list is announced again instead, with ..._UPDATED)
			ah.pending[#ah.pending + 1] = ah.browseMoreUpdated and { at = W.now + 0.2, kind = "browsepage" } or { at = W.now + 0.2, kind = "browseadded", added = added }
			return
		end
		for i = have + 1, math.min(have + 2, #ah.browseAll) do ah.browse[#ah.browse + 1] = ah.browseAll[i] end
		ah.browseFull = #ah.browse >= #ah.browseAll
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "browsepage" }
	end,
	GetBrowseResults = function() return ah.browse or {} end,
	HasFullBrowseResults = function() return ah.browseFull ~= false end,
	MakeItemKey = function(id, lvl, suf, pet) return { itemID = id, itemLevel = lvl or 0, itemSuffix = suf or 0, battlePetSpeciesID = pet or 0 } end,
	GetItemKeyInfo = function(key)
		local it = W.items[key.itemID]
		if not it or it.uncached then return nil end
		return { itemID = key.itemID, itemName = it.name, isCommodity = it.commodity or false, isEquipment = it.equipment or false, isPet = false, quality = 1, iconFileID = 1, battlePetSpeciesID = 0 }
	end,
	-- (ah.real: a purchase request is a throttled message as well; in game the system was ready again about
	--  0.5 s after the quote came back, and no search could be sent while the quote was on its way)
	IsThrottledMessageSystemReady = function() return W.now - ah.lastSend >= ah.throttle and W.now >= (ah.blockUntil or 0) end,
	HasSearchResults = function(key) return ah.hasResults[keyStr(key)] or false end,
	-- (DF: sorted by Price, as Item Sniper asks, or by Buyout, as the game's own item list asks)
	SendSearchQuery = function(key, sorts, sep) assert(sorts[1].sortOrder == 0 or sorts[1].sortOrder == Enum.AuctionHouseSortOrder.Buyout); throttledSend("SendSearchQuery", key.itemID, key) end,
	-- (DF) the required level of an item key (AuctionHouseDocumentation, forever branch)
	GetItemKeyRequiredLevel = function(key) local it = W.items[key.itemID]; return it and it.minLevel or 0 end,
	SendSellSearchQuery = function(key, sorts, sep) assert(key.itemLevel == 0 and key.itemSuffix == 0, "gear sell search needs the cleared key"); throttledSend("SendSellSearchQuery", key.itemID, key) end,
	RefreshCommoditySearchResults = function(itemID) throttledSend("RefreshCommoditySearchResults", itemID) end,
	RefreshItemSearchResults = function(key) throttledSend("RefreshItemSearchResults", key.itemID, key) end,
	GetNumCommoditySearchResults = function(itemID) return #sortedCommodity(itemID) end,
	-- the listings come in parts when ah.pageSize is set (see there)
	HasFullCommoditySearchResults = function(itemID) return not ah.pageSize or (ah.shown[itemID] or 0) >= #(ah.results[itemID] or {}) end,
	HasFullItemSearchResults = function(key) return not ah.pageSize or (ah.shown[key.itemID] or 0) >= #(ah.results[key.itemID] or {}) end,
	RequestMoreCommoditySearchResults = function(itemID)
		log("RequestMoreCommoditySearchResults")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; return false end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.sends = (ah.sends or 0) + 1
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function()
			ah.shown[itemID] = (ah.shown[itemID] or 0) + (ah.pageSize or 0)
			W.fire("COMMODITY_SEARCH_RESULTS_ADDED", itemID)
		end }
		return false
	end,
	RequestMoreItemSearchResults = function(key)
		log("RequestMoreItemSearchResults")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; return false end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.sends = (ah.sends or 0) + 1
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function()
			ah.shown[key.itemID] = (ah.shown[key.itemID] or 0) + (ah.pageSize or 0)
			W.fire("ITEM_SEARCH_RESULTS_ADDED", key)
		end }
		return false
	end,
	GetCommoditySearchResultsQuantity = function(itemID) local t = 0; for _, r in ipairs(ah.results[itemID] or {}) do t = t + (r.quantity or 1) end return t end,
	GetItemSearchResultsQuantity = function(key) local t = 0; for _, r in ipairs(ah.results[key.itemID] or {}) do t = t + (r.quantity or 1) end return t end,
	GetCommoditySearchResultInfo = function(itemID, i)
		local r = sortedCommodity(itemID)[i]
		if not r then return nil end
		return { itemID = itemID, quantity = r.quantity, unitPrice = r.unitPrice, auctionID = r.auctionID or i, owners = r.owner and { r.owner } or {}, totalNumberOfOwners = 1, numOwnerItems = r.own and (r.ownUnits or r.quantity) or 0, containsOwnerItem = r.own or false, containsAccountItem = false }
	end,
	-- (DF) read back only with the key the rows were asked with (ah.keyResults); the link names the suffix; a row with
	-- account = true is another character's of yours
	GetNumItemSearchResults = function(key) return #sortedKeyRows(key) end,
	GetItemSearchResultInfo = function(key, i)
		local r = sortedKeyRows(key)[i]
		if not r then return nil end
		return { itemKey = key, owners = r.owner and { r.owner } or {}, totalNumberOfOwners = 1, timeLeft = 3, auctionID = r.auctionID, quantity = r.quantity or 1, itemLink = W.link(key.itemID, r.suffix), containsOwnerItem = r.own or false, containsAccountItem = r.account or false, containsSocketedItem = false, buyoutAmount = r.buyout, minBid = r.bid or 1 }
	end,
	StartCommoditiesPurchase = function(itemID, qty)
		restricted("StartCommoditiesPurchase")
		ah.startLog = ah.startLog or {}
		ah.startLog[#ah.startLog + 1] = { t = W.now, itemID = itemID, qty = qty }
		-- ah.cancelBusy (seconds): seen in game, a purchase sent right behind a cancelled one is rejected with
		-- DatabaseError; how long the real server needs is not known
		if ah.cancelBusy and ah.lastCancel and W.now - ah.lastCancel < ah.cancelBusy then
			ah.busyRejects = (ah.busyRejects or 0) + 1
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "dberror" }
			return
		end
		ah.quote = { itemID = itemID, qty = qty }
		if ah.real then
			if ah.real.queued then
				-- as the game does it: the request waits until the throttle lets it go (0.5 s after the last answer,
				-- or 1.0 s with the budget empty), the quote is back `net` seconds later (0.15), and the game is
				-- ready again 0.5 s (or 1.0 s) after that
				local leave = math.max(W.now, ah.lastSend + ah.throttle, ah.blockUntil or 0)
				local quoteAt = leave + (ah.real.net or 0.15)
				ah.pending[#ah.pending + 1] = { at = quoteAt, kind = "quote_live", itemID = itemID, qty = qty }
				ah.blockUntil = quoteAt + (ah.real.afterQuote or 0.5) + budgetExtra(leave)
				ah.startLog[#ah.startLog].leave, ah.startLog[#ah.startLog].quoteAt = leave, quoteAt
				return
			end
			ah.pending[#ah.pending + 1] = { at = W.now + (ah.real.quote or 0.6), kind = "quote_live", itemID = itemID, qty = qty }
			ah.blockUntil = W.now + (ah.real.quote or 0.6) + (ah.real.afterQuote or 0.5)
			return
		end
		-- price the order cheapest-first from current listings
		local rows, left, total, maxUnit = sortedCommodity(itemID, true), qty, 0, 0
		for _, r in ipairs(rows) do
			if left <= 0 then break end
			local take = math.min(left, r.quantity)
			total = total + take * r.unitPrice
			maxUnit = math.max(maxUnit, r.unitPrice)
			left = left - take
		end
		if left > 0 then
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "quote_unavailable", itemID = itemID }
		else
			-- ah.quoteAverage: report the average unit price instead of the highest tier's (which of the two the
			-- real server sends is not known, so the addon must be safe under both)
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "quote", itemID = itemID, unitPrice = ah.quoteAverage and math.ceil(total / qty) or maxUnit, totalPrice = total }
		end
	end,
	ConfirmCommoditiesPurchase = function(itemID, qty)
		log("ConfirmCommoditiesPurchase")
		assert(ah.quote and ah.quote.itemID == itemID and ah.quote.qty == qty, "confirm without matching quote")
		if ah.real then
			if ah.quote.total == nil then
				-- a confirm before the quote has been delivered. What the real server does is not known; the test
				-- picks one: ah.real.earlyConfirm = "ignore" (nothing happens, the quote still comes; the default),
				-- "accept" (carried out as usual, at whatever the units cost then) or "fail"
				local mode = ah.real.earlyConfirm or "ignore"
				if mode == "accept" then
					ah.pending[#ah.pending + 1] = { at = W.now + (ah.real.confirm or 0.85), kind = "confirm_live", itemID = itemID, qty = qty, any = true }
				elseif mode == "fail" then
					ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "fail_now" }
				end
				return
			end
			ah.pending[#ah.pending + 1] = { at = W.now + (ah.real.confirm or 0.85), kind = "confirm_live", itemID = itemID, qty = qty, total = ah.quote.total }
			ah.quote = nil
			return
		end
		-- remove the units from the book
		local rows, left = sortedCommodity(itemID, true), qty
		for _, r in ipairs(rows) do
			if left <= 0 then break end
			local take = math.min(left, r.quantity)
			r.quantity = r.quantity - take
			left = left - take
		end
		local keep = {}
		for _, r in ipairs(ah.listings[itemID]) do if r.quantity > 0 then keep[#keep + 1] = r end end
		ah.listings[itemID] = keep
		ah.bought = ah.bought or {}
		ah.bought[#ah.bought + 1] = { itemID = itemID, qty = qty }
		ah.pending[#ah.pending + 1] = { at = W.now + (ah.confirmDelay or 0.2), kind = "confirm", itemID = itemID, qty = qty }
		ah.quote = nil
	end,
	CancelCommoditiesPurchase = function()
		log("CancelCommoditiesPurchase")
		local q = ah.quote
		ah.quote = nil; ah.lastCancel = W.now
		if ah.real then
			if ah.real.cancelEcho then ah.pending[#ah.pending + 1] = { at = W.now + ah.real.cancelEcho, kind = "dberror" } end
			if ah.real.refire and q then ah.pending[#ah.pending + 1] = { at = W.now + ah.real.refire, kind = "refire", itemID = q.itemID } end
		end
	end,
	-- posting: throttled, restricted, asks for confirmation below 5c (or below ah.postWarnBelow).
	-- ah.postError = n: the next n posts are refused (AUCTION_HOUSE_POST_ERROR); ah.postSilent: no answer at all.
	PostCommodity = function(location, duration, quantity, unitPrice)
		restricted("PostCommodity")
		assert(location and location.itemID, "no item location")
		assert(quantity >= 1 and quantity <= math.max(1, W.bagCount(location.itemID)), "posting more than the bags hold")
		if W.now - ah.lastSend < ah.throttle then W.postThrottled = (W.postThrottled or 0) + 1 end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		if unitPrice < (ah.postWarnBelow or 5) then return true end
		ah.posts = ah.posts or {}
		if ah.postSilent then return false end
		-- (1.110.0) ah.postNoEvent: the post goes through (the units leave the bags, the auction is yours) but the
		-- game's answer (AUCTION_HOUSE_AUCTION_CREATED) never comes
		if ah.postNoEvent then
			ah.posts[#ah.posts + 1] = { itemID = location.itemID, duration = duration, quantity = quantity, unitPrice = unitPrice, t = W.now }
			W.takeFromBags(location.itemID, quantity)
			ah.owned = ah.owned or {}
			ah.owned[#ah.owned + 1] = { auctionID = 5000 + #ah.posts, itemID = location.itemID, quantity = quantity, unitPrice = unitPrice, timeLeftSeconds = 7200 }
			W.fire("BAG_UPDATE_DELAYED")
			return false
		end
		if (ah.postError or 0) > 0 then
			ah.postError = ah.postError - 1
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "posterror" }
			return false
		end
		ah.posts[#ah.posts + 1] = { itemID = location.itemID, duration = duration, quantity = quantity, unitPrice = unitPrice, t = W.now }
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "created", auctionID = 5000 + #ah.posts, take = { itemID = location.itemID, qty = quantity },
			own = { auctionID = 5000 + #ah.posts, itemID = location.itemID, quantity = quantity, unitPrice = unitPrice, timeLeftSeconds = ({ 7200, 28800, 86400 })[duration] } }
		return false
	end,
	-- Your own auctions. ah.owned = { { auctionID, itemID, quantity, unitPrice, timeLeftSeconds, sold = true, incoming = copper, buyer } }:
	-- a post adds to it; a test may write it by hand. Asking for the list is a request like any other; the answer is
	-- OWNED_AUCTIONS_UPDATED. Cancelling is restricted and a request; ah.cancelError: the next cancel is refused;
	-- ah.cancelSilent: it is ignored; ah.cancelNoEvent / ah.cancelEventID: it goes through without AUCTION_CANCELED,
	-- or with another number in it.
	-- A cancelled auction's units arrive in the mailbox as the game writes it: "Auction canceled: Raptor Hide (3)",
	-- the number of units in brackets when there is more than one.
	QueryOwnedAuctions = function(sorts)
		log("QueryOwnedAuctions")
		assert(type(sorts) == "table", "QueryOwnedAuctions needs a table of sorts")
		if W.now - ah.lastSend < ah.throttle then W.throttleViolations = (W.throttleViolations or 0) + 1; return end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.sends = (ah.sends or 0) + 1
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function()
			ah.ownedView = {}
			for i, o in ipairs(ah.owned or {}) do ah.ownedView[i] = o end
			W.fire("OWNED_AUCTIONS_UPDATED")
		end }
	end,
	GetNumOwnedAuctions = function() return #(ah.ownedView or {}) end,
	GetOwnedAuctionInfo = function(i)
		local o = ah.ownedView and ah.ownedView[i]
		if not o then return nil end
		local it = W.items[o.itemID] or {}
		return { auctionID = o.auctionID, itemKey = { itemID = o.itemID, itemLevel = it.commodity and (it.ilvl or 0) or 0, itemSuffix = 0, battlePetSpeciesID = 0 },
			itemLink = it.name and ("|cffffffff|Hitem:" .. o.itemID .. "::::::::::|h[" .. it.name .. "]|h|r") or nil,
			status = o.sold and 1 or 0, quantity = o.quantity, timeLeftSeconds = o.timeLeftSeconds, buyoutAmount = o.sold and o.incoming or o.unitPrice, bidder = o.buyer }
	end,
	-- the kinds of item you have up, as the game's own Auctions tab lists them: each with the key its listings are
	-- filed under. W.noOwnedTypes: the client has no such list.
	GetNumOwnedAuctionTypes = function()
		if W.noOwnedTypes then return 0 end
		local seen, n = {}, 0
		for _, o in ipairs(ah.ownedView or {}) do if not seen[o.itemID] then seen[o.itemID] = true; n = n + 1 end end
		return n
	end,
	GetOwnedAuctionType = function(i)
		local seen, n = {}, 0
		for _, o in ipairs(ah.ownedView or {}) do
			if not seen[o.itemID] then
				seen[o.itemID] = true
				n = n + 1
				if n == i then
					local it = W.items[o.itemID] or {}
					return { itemID = o.itemID, itemLevel = (it.commodity and (it.ilvl or 0)) or ah.itemLevels[o.itemID] or 0, itemSuffix = 0, battlePetSpeciesID = 0 }
				end
			end
		end
	end,
	CanCancelAuction = function(id)
		for _, o in ipairs(ah.owned or {}) do if o.auctionID == id then return not o.sold end end
		return false
	end,
	GetCancelCost = function(id) return ah.cancelFee or 0 end,
	CancelAuction = function(id)
		restricted("CancelAuction")
		if W.now - ah.lastSend < ah.throttle then W.cancelThrottled = (W.cancelThrottled or 0) + 1 end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.cancels = ah.cancels or {}
		if ah.cancelSilent then return end
		for i, o in ipairs(ah.owned or {}) do
			if o.auctionID == id and not o.sold and not ah.cancelError then
				table.remove(ah.owned, i)
				ah.cancels[#ah.cancels + 1] = id
				ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function()
					local it = W.items[o.itemID] or {}
					table.insert(W.inbox, 1, { sender = "Horde Auction House", subject = "Auction canceled: " .. tostring(it.name) .. (o.quantity > 1 and (" (" .. o.quantity .. ")") or ""), daysLeft = 30,
						items = { { name = it.name, itemID = o.itemID, count = o.quantity } } })
					-- (ah.cancelNoEvent: the cancel goes through and no AUCTION_CANCELED comes, as seen in game in 1.61.0;
					--  ah.cancelEventID: it comes with that number instead of the auction's)
					if not ah.cancelNoEvent then W.fire("AUCTION_CANCELED", ah.cancelEventID or id) end
				end }
				return
			end
		end
		ah.cancelError = nil
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function() W.fire("AUCTION_HOUSE_SHOW_ERROR", 4) end }
	end,
	GetAvailablePostCount = function(location) return W.bagCount(location.itemID) end,
	CalculateCommodityDeposit = function(itemID, duration, quantity) return quantity * 10 * duration end,
	CalculateItemDeposit = function(location, duration, quantity) return 150 * duration end,
	GetItemCommodityStatus = function(location)
		local it = W.items[location.itemID]
		if not it or W.noCommodityStatus then return 0 end
		return it.commodity and 2 or 1
	end,
	-- (1.124.1) as in game: a location in the reagent bag (bag 5, after the four bag slots) is refused with an error, not a no
	IsSellItemValid = function(location)
		if location.bag == 5 then error("bad argument #1 to 'IsSellItemValid' (Usage: local valid = C_AuctionHouse.IsSellItemValid(item [, displayError]))") end
		return not (W.unsellable and W.unsellable[location.itemID])
	end,
	ConfirmPostCommodity = function(location, duration, quantity, unitPrice)
		restricted("ConfirmPostCommodity")
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.posts = ah.posts or {}
		ah.posts[#ah.posts + 1] = { itemID = location.itemID, duration = duration, quantity = quantity, unitPrice = unitPrice, confirmed = true }
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "created", auctionID = 5000 + #ah.posts }
	end,
	PostItem = function(location, duration, quantity, bid, buyout)
		restricted("PostItem")
		if W.now - ah.lastSend < ah.throttle then W.postThrottled = (W.postThrottled or 0) + 1 end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		ah.posts = ah.posts or {}
		ah.posts[#ah.posts + 1] = { itemID = location and location.itemID, duration = duration, quantity = quantity, buyout = buyout, bid = bid, item = true, t = W.now }
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "created", auctionID = 5000 + #ah.posts, take = location and location.itemID and { itemID = location.itemID, qty = 1 } or nil,
			own = (ah.postsListed and location and location.itemID) and { auctionID = 5000 + #ah.posts, itemID = location.itemID, quantity = 1, unitPrice = buyout, timeLeftSeconds = ({ 7200, 28800, 86400 })[duration] } or nil }
		return false
	end,
	ConfirmPostItem = function() restricted("ConfirmPostItem") end,
	-- (DF) A buyout is a request like any other: it takes the gate (quick start, section 5: one gate for every
	-- message). W.bidThrottled counts the ones sent while it was shut; ah.bidDropWhenShut: those are lost without an
	-- answer (what the game does then is not known; ah.bidDropSays: it says so). ah.bidSilent: no answer at all.
	-- ah.bidRefuse: refused with that error, the auction stays. The gold leaves at once
	-- (PLAYER_MONEY); too little gold is refused with NotEnoughMoney.
	PlaceBid = function(auctionID, amount)
		restricted("PlaceBid")
		ah.bids = ah.bids or {}
		ah.bids[#ah.bids + 1] = { t = W.now, auctionID = auctionID, amount = amount, hw = W.hw }
		local shut = W.now - ah.lastSend < ah.throttle
		if shut then W.bidThrottled = (W.bidThrottled or 0) + 1 end
		if shut and ah.bidDropWhenShut then
			-- (ah.bidDropSays: the game names the loss, AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED)
			if ah.bidDropSays then ah.pending[#ah.pending + 1] = { at = W.now + 0.05, kind = "call", fn = function() W.fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED") end } end
			return
		end
		ah.lastSend = W.now + budgetExtra(); ah.readyFired = false
		if ah.bidSilent then return end
		if ah.bidRefuse then -- (the auction house will not sell it, and it stays listed: ah.bidRefuse is the error it gives)
			local err = ah.bidRefuse
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function() W.fire("AUCTION_HOUSE_SHOW_ERROR", err) end }
			return
		end
		if GetMoney() < amount then
			ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "call", fn = function() W.fire("AUCTION_HOUSE_SHOW_ERROR", Enum.AuctionHouseError.NotEnoughMoney) end }
			return
		end
		for itemID, rows in pairs(ah.listings) do
			for i, r in ipairs(rows) do
				if r.auctionID == auctionID then
					assert(amount == r.buyout, "wrong buyout amount")
					local got = r.quantity or 1
					if r.pieces then
						-- r.pieces: an item that cannot stack, as Forever lists it: one row is one price with the pieces
						-- listed at it ("7s 98c, 17 available"), buyout = what ONE piece costs. A buyout takes one piece;
						-- the row then stands for the next piece's auction.
						got = 1
						r.quantity = (r.quantity or 1) - 1
						r.auctionID = r.auctionID + 1000
						if r.quantity <= 0 then table.remove(rows, i) end
					else
						table.remove(rows, i)
					end
					ah.bought = ah.bought or {}
					ah.bought[#ah.bought + 1] = { itemID = itemID, auctionID = auctionID, price = amount, qty = got }
					W.money = GetMoney() - amount
					W.fire("PLAYER_MONEY")
					ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "bid", itemID = itemID, auctionID = auctionID }
					return
				end
			end
		end
		ah.pending[#ah.pending + 1] = { at = W.now + 0.2, kind = "biderror" }
	end,
}

return W
