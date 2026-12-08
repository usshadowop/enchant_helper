--[[
	Disenchant Flips  -  one auction house request at a time, and the trace (loaded after House.lua; see the .toc)

	The game has one gate for every auction house message (C_AuctionHouse.IsThrottledMessageSystemReady; quick start,
	section 5), and the answers to a whole-house browse and to a batch of item keys come through the same list
	(GetBrowseResults). So one part of the addon owns the request in flight, and nothing else is sent until its answer
	is here or given up on:

	* Gate.free(): the auction house is open, nothing of ours is in flight, and the game's gate is open.
	* Gate.take(who, what): `who` ("materials", "browse", "more", "search", "buy") now owns the request it is about to
	  send. Gate.release(who) when its answer has come. An answer not here in Gate.TIMEOUT seconds is given up on
	  (what.onTimeout is told).
	* Gate.paced(): free, and a second since the last request. The game hands out about one request a second; sent
	  faster, the budget behind the gate runs out within minutes and even a purchase then waits the long second
	  (quick start, "Throttle and request budget"). Routine scanning keeps to it; a purchase does not wait for it.
	* Gate.claimList(who) / releaseList(who): the browse list belongs to `who` until it lets go. The scanner holds it
	  while it reads a band's pages, so the materials' reading (which answers through the same list) waits for the band.
	* Gate.hold(seconds) / Gate.unhold(): a purchase is on its way (Buy.lua): nothing of ours is sent until it is
	  answered. A request already in flight keeps its answer.
	* Gate.add(fn): fn runs every frame while the auction house is open, in the order added (Prices.lua first: the
	  materials' reading goes before the scanner).

	The trace (/df trace on): one line per request, answer, deal and press into DisenchantFlipsTrace, a saved table of
	its own, so the owner can show what the game really does (most of what is known about this client came from such
	traces in Item Sniper). Off, it costs one test per call site: `if Gate.tracing then Gate.trace(...) end`.
]]

local DF = _G.DisenchantFlips
local Core = DF.Core
local Print = Core.Print

local G = {}
DF.Gate = G

G.TIMEOUT = 5   -- seconds: an answer not here by then is given up on
G.PACE = 1.0    -- seconds between routine requests

local S = { open = false, busy = nil, list = nil, lastSend = -100, sent = 0, timeouts = 0, holdUntil = nil }
G.state = S

function G.isOpen() return S.open end
function G.busy() return S.busy end

-- give up on an answer that is too late
function G.expire()
	local b = S.busy
	if b and GetTime() - b.at > G.TIMEOUT then
		S.busy = nil
		S.timeouts = S.timeouts + 1
		if G.tracing then G.trace("TIMEOUT %s: no answer in %d s", b.who, G.TIMEOUT) end
		if b.what and b.what.onTimeout then b.what.onTimeout(b.what) end
	end
end

function G.free()
	if not S.open then return false end
	G.expire()
	if S.busy then return false end
	if S.holdUntil then
		if GetTime() < S.holdUntil then return false end
		S.holdUntil = nil
	end
	return C_AuctionHouse.IsThrottledMessageSystemReady() and true or false
end

-- a purchase is on its way: nothing else is sent for this long, or until unhold
function G.hold(seconds) S.holdUntil = GetTime() + seconds end
function G.unhold() S.holdUntil = nil end
function G.held() return S.holdUntil ~= nil and GetTime() < S.holdUntil end

function G.paced()
	return GetTime() - S.lastSend >= G.PACE and G.free()
end

-- seconds since the last request of ours
function G.sinceSend() return GetTime() - S.lastSend end

function G.take(who, what)
	S.busy = { who = who, at = GetTime(), what = what }
	S.lastSend = GetTime()
	S.sent = S.sent + 1
	return S.busy
end

function G.release(who)
	if S.busy and (who == nil or S.busy.who == who) then S.busy = nil end
end

function G.claimList(who) S.list = who end
function G.releaseList(who) if S.list == who then S.list = nil end end
function G.listFree(who) return S.list == nil or S.list == who end

-- every frame while the auction house is open
local clients = {}
function G.add(fn) clients[#clients + 1] = fn end
function G.update()
	if not S.open then return end
	G.expire()
	for _, fn in ipairs(clients) do fn() end
end

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function() G.update() end)

-- told when the auction house opens and closes, in the order added (after the gate's own state is set)
local onOpen, onClose = {}, {}
function G.onOpen(fn) onOpen[#onOpen + 1] = fn end
function G.onClose(fn) onClose[#onClose + 1] = fn end

Core.on("AUCTION_HOUSE_SHOW", function()
	S.open, S.busy, S.list, S.holdUntil = true, nil, nil, nil
	if G.tracing then G.trace("AUCTION_HOUSE_SHOW (%s)", DF.House.text()) end
	driver:Show()
	for _, fn in ipairs(onOpen) do fn() end
	G.update()
end)
Core.on("AUCTION_HOUSE_CLOSED", function()
	if not S.open then return end -- (in case the game says it more than once)
	S.open, S.busy, S.list, S.holdUntil = false, nil, nil, nil -- (no answer comes once it is closed)
	driver:Hide()
	if G.tracing then G.trace("AUCTION_HOUSE_CLOSED") end
	for _, fn in ipairs(onClose) do fn() end
end)

-- the trace ---------------------------------------------------------------------------
G.KEEP = 4000 -- lines kept; the oldest go
G.tracing = false

-- a value for a trace line: nil as "-", a secret as "secret", an item key as "key:15210/19/0"
function G.tv(v)
	if v == nil then return "-" end
	if Core.IsSecret(v) then return "secret" end
	if type(v) == "table" then
		return v.itemID and ("key:" .. tostring(v.itemID) .. "/" .. tostring(v.itemLevel or 0) .. "/" .. tostring(v.itemSuffix or 0)) or "table"
	end
	return tostring(v)
end

function G.trace(fmt, ...)
	local t = DisenchantFlipsTrace
	if not t or not t.lines then return end
	local lines = t.lines
	lines[#lines + 1] = ("%.2f "):format(GetTime() - (t.t0 or 0)) .. (select("#", ...) > 0 and fmt:format(...) or fmt)
	if #lines > G.KEEP + 500 then -- the oldest lines go, 500 at a time
		local keep = {}
		for i = #lines - G.KEEP + 1, #lines do keep[#keep + 1] = lines[i] end
		t.lines = keep
		t.dropped = (t.dropped or 0) + (#lines - G.KEEP)
	end
end

function G.setTrace(on)
	DisenchantFlipsTrace = DisenchantFlipsTrace or {}
	local t = DisenchantFlipsTrace
	t.lines = t.lines or {}
	G.tracing = on and true or false
	if on then
		t.t0 = GetTime()
		G.trace("==== trace on: Disenchant Flips %s, interface %s, %s, auction house %s ====", Core.version(),
			tostring(GetBuildInfo and (select(4, GetBuildInfo())) or "?"), DF.House.text(), S.open and "open" or "closed")
	end
end

-- the last n lines
function G.traceLines(n)
	local lines = DisenchantFlipsTrace and DisenchantFlipsTrace.lines or {}
	local out = {}
	for i = math.max(1, #lines - (n or 20) + 1), #lines do out[#out + 1] = lines[i] end
	return out
end

Core.afterLoad(function(db)
	if db.trace then G.setTrace(true) end
end)
Core.onSet(function(key, value)
	if key == "trace" then G.setTrace(value) end
end)

-- The game's own account of its request gate, for the trace only: what became of each request. It matters most for
-- a buyout pressed while the gate was shut (Buy.lua): queued and sent a moment later, or dropped. The game's own
-- window sends its buyouts without asking the gate, which suggests they are queued; not seen in the game yet.
for _, event in ipairs({ "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" }) do
	-- (pcall: a client that does not know one of these names refuses to register it, and nothing here needs it)
	pcall(Core.on, event, function()
		if G.tracing then G.trace("GAME %s (%.2f s after our last request)", event, G.sinceSend()) end
	end)
end

-- /df trace [on | off | clear | show <n>]
Core.command("trace", function(rest)
	local word, n = (rest or ""):lower():match("^%s*(%S*)%s*(%d*)")
	local count = DisenchantFlipsTrace and DisenchantFlipsTrace.lines and #DisenchantFlipsTrace.lines or 0
	if word == "on" then
		Core.set("trace", true)
		Print("Trace on: every auction house request, answer, deal and press is written down. It is saved at /reload or logout, in WTF\\Account\\<account>\\SavedVariables\\DisenchantFlips.lua (DisenchantFlipsTrace). /df trace show: the last lines here.")
	elseif word == "off" then
		Core.set("trace", false)
		Print("Trace off. %d line(s) are kept until /df trace clear.", count)
	elseif word == "clear" then
		if DisenchantFlipsTrace then DisenchantFlipsTrace.lines, DisenchantFlipsTrace.dropped = {}, nil end
		Print("Trace emptied.")
	elseif word == "show" then
		local lines = G.traceLines(tonumber(n) or 20)
		Print("Trace, the last %d of %d line(s):", #lines, count)
		for _, l in ipairs(lines) do Print("  %s", l) end
	else
		Print("Trace: %s, %d line(s). /df trace on | off | clear | show <lines>.", G.tracing and "on" or "off", count)
	end
end, "/df trace on|off|show: write down every auction house request and answer (to show what the game does)")
