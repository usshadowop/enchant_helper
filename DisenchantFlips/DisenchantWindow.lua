--[[
	Disenchant Flips  -  the Sessions & disenchant window (loaded after Window.lua; see the .toc)

	0.9.0, the owner's ask: "From that we'll queue everything up to disenchant in a disenchant window we make here."

	/df de, or the Sessions & disenchant button in the main window, opens and closes it. It shows:
	* A session (the open one, or the last; < and > step through them): what it bought and spent, what it has
	  disenchanted, the materials made, what they are worth unsold at today's prices, what has sold, and the profit
	  (Session.lua's Se.lines). End session / Start session.
	* The items to disenchant (Disenchant.lua's De.queue), oldest first, and how many of them are not in the bags yet
	  (still in the mailbox).
	* The Disenchant next button: one press, one disenchant (a secure button: the game lets no addon cast by itself).
	  Its key: /df dekey <key>.

	It holds a secure button, so it does not open or close in combat (the game would refuse), and Escape does not close
	it (the X does). Not checked in the game yet.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print
local Se, De, D = DF.Session, DF.Disenchant, DF.Data

local Dw = {}
DF.DisenchantWindow = Dw

local WIDTH, PAD, ROWS, ROW_H = 400, 12, 8, 16

local frame = CreateFrame("Frame", "DisenchantFlipsDisenchantFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
frame:SetSize(WIDTH, 470)
frame:SetFrameStrata("HIGH")
frame:SetToplevel(true)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame:SetClampedToScreen(true)
frame:SetPoint("CENTER", UIParent, "CENTER", 400, 40)
frame:Hide()
if frame.SetBackdrop then
	frame:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		tile = true, tileSize = 16, edgeSize = 14,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	frame:SetBackdropColor(0, 0, 0, 0.9)
end
frame:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end) -- (it holds a secure button)
frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
Dw.frame = frame

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOPLEFT", PAD, -10)
title:SetText("Sessions & disenchanting")
local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
close:SetScript("OnClick", function() Dw.hide() end)
Dw.closeButton = close

local function Tip(owner, heading, text)
	owner:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(heading, 1, 1, 1)
		GameTooltip:AddLine(text, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function Text(y, h)
	local t = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t:SetPoint("TOPLEFT", PAD, y)
	t:SetWidth(WIDTH - 2 * PAD)
	if h then t:SetHeight(h) end
	t:SetJustifyH("LEFT")
	t:SetJustifyV("TOP")
	return t
end

-- the session shown -------------------------------------------------------------------------
Dw.viewing = nil -- (nil: the open session, or the last)
function Dw.shown()
	if Dw.viewing and Se.get(Dw.viewing) then return Dw.viewing end
	local s = Se.current() or Se.last()
	return s and s.n
end
local prev = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
prev:SetSize(24, 20)
prev:SetPoint("TOPLEFT", PAD, -30)
prev:SetText("<")
prev:SetScript("OnClick", function() Dw.view((Dw.shown() or 1) - 1) end)
Dw.prevButton = prev
local nxt = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
nxt:SetSize(24, 20)
nxt:SetPoint("TOPLEFT", PAD + 28, -30)
nxt:SetText(">")
nxt:SetScript("OnClick", function() Dw.view((Dw.shown() or 0) + 1) end)
Dw.nextButton = nxt
local sessionButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
sessionButton:SetSize(130, 20)
sessionButton:SetPoint("TOPRIGHT", -PAD, -30)
sessionButton:SetText("End session")
sessionButton:SetScript("OnClick", function()
	if Se.current() then Se.finish("button") else Se.start() end
	Dw.viewing = nil
	Dw.refresh()
end)
Tip(sessionButton, "End session / Start session", "End session: nothing more is bought until you start the next. A session also ends by itself when it is tapped out (under 5% of Most per session left). Start session: buying goes on, counted to the next number.")
Dw.sessionButton = sessionButton
local which = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
which:SetPoint("LEFT", nxt, "RIGHT", 8, 0)
Dw.whichLabel = which

local lines = Text(-56, 150)
Dw.linesLabel = lines

-- the queue ----------------------------------------------------------------------------------
local head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
head:SetPoint("TOPLEFT", PAD, -212)
head:SetText("To disenchant")
local queueText = Text(-228)
Dw.queueLabel = queueText

Dw.rows = {}
for i = 1, ROWS do
	local row = CreateFrame("Button", nil, frame)
	row:SetSize(WIDTH - 2 * PAD, ROW_H)
	row:SetPoint("TOPLEFT", PAD, -246 - (i - 1) * ROW_H)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", 0, 0)
	row.name:SetWidth(WIDTH - 2 * PAD - 130)
	row.name:SetJustifyH("LEFT")
	if row.name.SetWordWrap then row.name:SetWordWrap(false) end
	row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.note:SetPoint("RIGHT", 0, 0)
	row.note:SetWidth(126)
	row.note:SetJustifyH("RIGHT")
	row:SetScript("OnEnter", function(self)
		local e = self.entry
		if not e then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if e.link then GameTooltip:SetHyperlink(e.link) elseif e.itemID then GameTooltip:SetHyperlink("item:" .. e.itemID) end
		GameTooltip:AddLine(("Bought in session %s for %s; worth %s disenchanted then."):format(tostring(e.session), Core.money(e.paid or 0),
			Core.money(e.worth or 0)), 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:Hide()
	Dw.rows[i] = row
end

-- the press: the secure button made in Disenchant.lua, here (out of combat: at load)
local deButton = De.button
deButton:SetParent(frame)
deButton:ClearAllPoints()
deButton:SetPoint("TOPLEFT", PAD, -246 - ROWS * ROW_H - 8)
deButton:SetSize(190, 26)
deButton:Show()
Tip(deButton, "Disenchant next", "One press disenchants the first item of the list (the oldest purchase in your bags). The game lets no addon cast a spell by itself, so each disenchant is a press: this button, or a key (/df dekey F9). What it gave is written down: to its session, and to the item's own drop rates (/df detable). Nothing happens in combat.")
Dw.deButton = deButton
local keyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
keyText:SetPoint("LEFT", deButton, "RIGHT", 8, 0)
keyText:SetWidth(WIDTH - 2 * PAD - 198)
keyText:SetJustifyH("LEFT")
Dw.keyLabel = keyText

local ratesText = Text(-246 - ROWS * ROW_H - 44)
Dw.ratesLabel = ratesText

-- showing it ---------------------------------------------------------------------------------
-- the queue's words: "12 in your bags. 3 more not in your bags yet (still in the mailbox?)."
function Dw.queueText(q, missing)
	local out
	if #q == 0 then
		out = "Nothing in your bags to disenchant."
	else
		out = ("%d in your bags, oldest first."):format(#q)
	end
	if missing > 0 then
		out = out .. (" %d more not in your bags yet: take what you bought out of the mailbox."):format(missing)
	end
	if De.known() == false then out = out .. " |cffff9900This character does not know Disenchant.|r" end
	return out
end

function Dw.ratesText()
	local n, used = 0, 0
	local least = tonumber(Core.get("ownRates")) or 0
	for _, row in pairs(Core.db().detable or {}) do
		n = n + 1
		if least > 0 and row.n >= least then used = used + 1 end
	end
	if n == 0 then return "Your own drop rates: none measured yet. Each disenchant here is written down (/df detable)." end
	if least <= 0 then
		return ("Your own drop rates: %d item(s) measured (/df detable). They show beside the table; Options: Use my drop rates after, to have them replace it."):format(n)
	end
	return ("Your own drop rates: %d item(s) measured, %d with %d or more, which replace the table in their value (/df detable)."):format(n, used, least)
end

function Dw.refresh()
	if not frame:IsShown() or not Core.db() then return end
	local n = Dw.shown()
	local s = Se.get(n)
	which:SetText(s and ("Session %d of %d"):format(n, #Se.list()) or "No sessions yet")
	lines:SetText(table.concat(Se.lines(n), "\n"))
	prev:SetEnabled(n ~= nil and n > 1)
	nxt:SetEnabled(n ~= nil and n < #Se.list())
	sessionButton:SetText(Se.current() and ("End session " .. Se.current().n) or ("Start session " .. Se.nextNumber()))
	local q, missing = De.queue()
	queueText:SetText(Dw.queueText(q, missing))
	for i, row in ipairs(Dw.rows) do
		local t = q[i]
		row.entry = t and t.entry
		if t then
			local e = t.entry
			row.name:SetText(e.link or e.name or ("item " .. tostring(e.itemID)))
			row.note:SetText(("session %s, %s"):format(tostring(e.session), Core.money(e.worth or 0)))
			row:Show()
		else
			row:Hide()
		end
	end
	-- (the label of a secure button may change in combat; where it sits may not)
	deButton:SetText(#q > 0 and ("Disenchant next (%d left)"):format(#q) or "Nothing to disenchant")
	local key = De.keyText()
	keyText:SetText(key and ("Key: " .. key) or "No key: /df dekey F9 binds one")
	ratesText:SetText(Dw.ratesText())
end

function Dw.view(n)
	if not Se.get(n) then return end
	Dw.viewing = n
	Dw.refresh()
end

function Dw.show()
	if not Core.db() then return end
	if InCombatLockdown() then Print("The disenchant window cannot open in combat.") return end
	frame:Show()
	if frame.Raise then frame:Raise() end
	Dw.refresh()
end
function Dw.hide()
	if InCombatLockdown() then Print("The disenchant window cannot close in combat.") return end
	frame:Hide()
end
function Dw.toggle()
	if frame:IsShown() then Dw.hide() else Dw.show() end
end

frame:SetScript("OnUpdate", function(self, elapsed)
	self.acc = (self.acc or 0) + (elapsed or 0)
	if self.acc >= 1 then
		self.acc = 0
		Dw.refresh()
	end
end)
Core.on("BAG_UPDATE_DELAYED", function() Dw.refresh() end)

-- /df de
Core.command("de", function() Dw.toggle() end, "/df de: the Sessions & disenchant window (sessions, what to disenchant, what it made, profit)")
