-- Pugsmith's own window (/pug). It does not need Blizzard's Group Finder open: it reads
-- the same list through the game's API. Pick a dungeon, click Make group, and
-- Core/Auto.lua fills the open slots. Every frame here is Pugsmith's own.
local _, ns = ...

local Window = {}
ns.Window = Window

local W = 400
local MAX_LINES = 10
local MAX_LIST_H = 600 -- cards stop being added once the list is this tall
local LINE_W = W - 24
local TEXT_X = 30
local TEXT_W = LINE_W - TEXT_X - 10
local LIST_ROWS = 12
local LIST_ROW_H = 18
local ROLE_NEXT = { DAMAGER = "TANK", TANK = "HEALER", HEALER = "DAMAGER" }

local frame
local lines = {}
local listOffset = 0

local function Now()
	return (GetTime and GetTime()) or 0
end

local function ShortName(name)
	if type(name) ~= "string" then return "?" end
	return name:match("^([^%-]+)") or name
end

local function H(fs)
	local v = fs:GetStringHeight()
	return type(v) == "number" and v or 0
end

local function MyLevel()
	local l = UnitLevel and ns.S(UnitLevel("player"))
	return type(l) == "number" and l or nil
end

local function BandText(a)
	if (a.minSugg or 0) > 0 then
		return ("%d-%d"):format(a.minSugg, math.max(a.maxSugg or 0, a.minSugg))
	end
	if (a.minLevel or 0) > 0 then return a.minLevel .. "+" end
	return ""
end

local function InBand(a, level)
	if not level or (a.minSugg or 0) <= 0 then return false end
	return level >= a.minSugg and level <= math.max(a.maxSugg or 0, a.minSugg)
end

local function ActivityLabel(a)
	if not a then return "Pick a dungeon" end
	local band = BandText(a)
	return (a.name or a.short or "?") .. (band ~= "" and ("  (" .. band .. ")") or "")
end

function Window.IsShown()
	return frame ~= nil and frame:IsShown() and true or false
end

-- Saved dungeon, else the first 5-player dungeon whose level range fits you.
local function DefaultActivity()
	local acts = ns.Read.Activities()
	if #acts == 0 then return nil end
	local saved = ns.charDB and ns.charDB.activityID
	if saved then
		for _, a in ipairs(acts) do
			if a.id == saved then return a end
		end
	end
	local lvl = MyLevel()
	for _, a in ipairs(acts) do
		if (a.maxPlayers or 5) <= 5 and InBand(a, lvl) then return a end
	end
	return nil
end

local function SimpleTip(owner, title, body)
	if not GameTooltip then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(title)
	if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
	GameTooltip:Show()
end

local function HideTip()
	if GameTooltip then GameTooltip:Hide() end
end

-- Dungeon list ---------------------------------------------------------------------

local function ListRefresh()
	local list = frame.list
	local acts = ns.Read.Activities()
	local n = #acts
	listOffset = ns.Clamp(listOffset, 0, math.max(0, n - LIST_ROWS))
	local lvl = MyLevel()
	local picked = ns.Auto.activity and ns.Auto.activity.id
	for i = 1, LIST_ROWS do
		local row = list.rows[i]
		local a = acts[i + listOffset]
		row.activity = a
		if a then
			local color = (a.id == picked and "ffffd100") or (InBand(a, lvl) and "ffffffff") or "ff999999"
			local raid = (a.maxPlayers or 5) > 5 and (" |cffff8040(%d players)|r"):format(a.maxPlayers) or ""
			row.text:SetText(("|c%s%s|r%s"):format(color, a.name or "?", raid))
			row.band:SetText(BandText(a))
			row:Show()
		else
			row:Hide()
		end
	end
	if n == 0 then
		list.foot:SetText("No dungeons available yet. Close this and try again in a moment.")
	elseif n > LIST_ROWS then
		list.foot:SetText(("%d-%d of %d  -  mouse wheel scrolls"):format(listOffset + 1, math.min(listOffset + LIST_ROWS, n), n))
	else
		list.foot:SetText("")
	end
end

local function ListToggle()
	local list = frame.list
	if list:IsShown() then
		list:Hide()
		return
	end
	-- Open scrolled to your level range (or to the picked dungeon).
	local acts = ns.Read.Activities()
	local lvl = MyLevel()
	local picked = ns.Auto.activity and ns.Auto.activity.id
	local at
	for i, a in ipairs(acts) do
		if a.id == picked then at = i break end
	end
	if not at then
		for i, a in ipairs(acts) do
			if InBand(a, lvl) then at = i break end
		end
	end
	listOffset = at and math.max(0, at - 3) or 0
	list:Show()
	ListRefresh()
end

local function CreateList()
	local list = CreateFrame("Frame", nil, frame)
	list:SetFrameStrata("DIALOG")
	list:SetPoint("TOPLEFT", frame.dungeon, "BOTTOMLEFT", 0, -2)
	list:SetSize(W - 24, LIST_ROWS * LIST_ROW_H + 26)
	list:EnableMouse(true)
	list.bg = list:CreateTexture(nil, "BACKGROUND")
	list.bg:SetAllPoints()
	list.bg:SetColorTexture(0.04, 0.04, 0.05, 0.97)
	list.rows = {}
	for i = 1, LIST_ROWS do
		local row = CreateFrame("Button", nil, list)
		row:SetSize(W - 32, LIST_ROW_H)
		row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * LIST_ROW_H)
		row.hl = row:CreateTexture(nil, "HIGHLIGHT")
		row.hl:SetAllPoints()
		row.hl:SetColorTexture(1, 1, 1, 0.12)
		row.band = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		row.band:SetPoint("RIGHT", -4, 0)
		row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.text:SetPoint("LEFT", 4, 0)
		row.text:SetPoint("RIGHT", row.band, "LEFT", -6, 0)
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(false)
		row:SetScript("OnClick", function(self)
			if self.activity then
				ns.Auto.SetActivity(self.activity)
				list:Hide()
			end
		end)
		list.rows[i] = row
	end
	list.foot = list:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	list.foot:SetPoint("BOTTOMLEFT", 8, 6)
	list.foot:SetWidth(W - 40)
	list.foot:SetJustifyH("LEFT")
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		listOffset = listOffset - (delta or 0) * 3
		ListRefresh()
	end)
	list:Hide()
	return list
end

-- Slot lines -----------------------------------------------------------------------

local function LineTooltip(line)
	local d = line.data
	if not d or d.kind ~= "pick" or not d.p.cand or not GameTooltip then return end
	local p = d.p
	GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
	GameTooltip:AddLine(("%s  Lv %s"):format(ns.Panel.Colored(ShortName(p.cand.name), p.cand.class), tostring(p.cand.level or "?")))
	GameTooltip:AddDoubleLine(("Score as %s"):format(ns.ROLE_LABEL[p.role] or p.role), tostring(p.rating.total), 1, 0.82, 0, 1, 1, 1)
	ns.AddBreakdown(GameTooltip, p.rating)
	ns.AddNote(GameTooltip, p.cand)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("x: skip for this session - Shift-x: avoid for good", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

-- Name as shown: both parts of a two-part name.
local function FullName(name)
	if type(name) ~= "string" or name == "" then return "?" end
	return (name:gsub("%-", " "))
end

local function ClassName(class, known)
	if type(known) == "string" and known ~= "" then return known end
	local loc = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
	if type(loc) == "string" then return loc end
	if type(class) == "string" and class ~= "" then return class:sub(1, 1) .. class:sub(2):lower() end
	return nil
end

-- Every scoring factor with its points, best first: "+8 Lv 20 fits 17-26, -6 2nd mage".
local function FactorsText(rating)
	if not rating then return "" end
	local parts = {}
	for _, part in ipairs(rating.parts) do parts[#parts + 1] = part end
	table.sort(parts, function(a, b)
		if a.pts ~= b.pts then return a.pts > b.pts end
		return a.text < b.text
	end)
	local bits = {}
	for _, part in ipairs(parts) do
		local v = ns.Score.FormatPts(part.pts)
		if v ~= "0" then
			bits[#bits + 1] = ("|cff%s%s|r %s"):format(part.pts >= 0 and "40ff40" or "ff6060", v, part.text)
		end
	end
	return table.concat(bits, ", ")
end

-- Who a listed player is: class, roles they ticked, where they are, how long listed.
local function CandInfo(c, ctx)
	local bits = {}
	local cls = ClassName(c.class, c.className)
	if cls then bits[#bits + 1] = cls end
	local roles = {}
	for _, r in ipairs(ns.ROLES) do
		if c.roles and c.roles[r] then roles[#roles + 1] = ns.ROLE_LABEL[r] end
	end
	if #roles > 0 then bits[#bits + 1] = "plays " .. table.concat(roles, "/") end
	if type(c.zone) == "string" and c.zone ~= "" then bits[#bits + 1] = c.zone end
	if (c.age or 0) >= 60 then
		bits[#bits + 1] = ("listed %dm"):format(math.floor(c.age / 60))
	elseif (c.age or 0) > 0 then
		bits[#bits + 1] = "just listed"
	end
	if c.friend then bits[#bits + 1] = "|cff40ff40friend or guildmate|r" end
	if ctx and ctx.lists and ctx.lists[c.key] == "like" then bits[#bits + 1] = "|cff40ff40liked|r" end
	if ctx and ctx.history and ctx.history[c.key] then bits[#bits + 1] = "grouped before" end
	if c.leaver then bits[#bits + 1] = "|cffff6060leaver|r" end
	return table.concat(bits, " · ")
end

local function CreateLine(i)
	local line = CreateFrame("Button", nil, frame.inset)
	line:SetSize(LINE_W, 30)
	if i == 1 then
		line:SetPoint("TOP", frame.inset, "TOP", 0, -4)
	else
		line:SetPoint("TOP", lines[i - 1], "BOTTOM", 0, -2)
	end
	-- Card background, a little lighter on every other one.
	line.bg = line:CreateTexture(nil, "BACKGROUND")
	line.bg:SetAllPoints()
	line.bg:SetColorTexture(1, 1, 1, (i % 2 == 1) and 0.06 or 0.03)

	-- Wrapping text blocks stacked under the name; DrawLine places the ones in use.
	local function Block(font)
		local fs = line:CreateFontString(nil, "OVERLAY", font)
		fs:SetWidth(TEXT_W)
		fs:SetJustifyH("LEFT")
		fs:SetJustifyV("TOP")
		fs:SetWordWrap(true)
		return fs
	end
	line.info = Block("GameFontHighlightSmall")
	line.factors = Block("GameFontHighlightSmall")
	line.note = Block("GameFontHighlightSmall")
	line.alt = Block("GameFontDisableSmall")
	line.blocks = { line.info, line.factors, line.note, line.alt }

	line.icon = line:CreateTexture(nil, "ARTWORK")
	line.icon:SetSize(18, 18)
	line.icon:SetPoint("TOPLEFT", 6, -3)

	line.hide = CreateFrame("Button", nil, line)
	line.hide:SetSize(14, 14)
	line.hide:SetPoint("TOPRIGHT", -6, -5)
	line.hide:SetNormalAtlas("groupfinder-icon-redx")
	line.hide:SetHighlightAtlas("groupfinder-icon-redx")

	line.right = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	line.right:SetPoint("TOPRIGHT", -26, -5)
	line.right:SetJustifyH("RIGHT")

	line.name = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	line.name:SetPoint("TOPLEFT", 30, -5)
	line.name:SetPoint("RIGHT", line.right, "LEFT", -6, 0)
	line.name:SetJustifyH("LEFT")
	line.name:SetWordWrap(false)

	line:SetScript("OnEnter", LineTooltip)
	line:SetScript("OnLeave", HideTip)
	line.hide:SetScript("OnClick", function()
		local d = line.data
		if not (d and d.kind == "pick" and d.p.cand) then return end
		if IsShiftKeyDown and IsShiftKeyDown() then
			ns.SetList(d.p.cand.name, "avoid")
		else
			ns.hidden[d.p.cand.key] = true
			ns.RequestUpdate()
		end
	end)
	line.hide:SetScript("OnEnter", function(self)
		SimpleTip(self, "Skip", "Click: skip this player for the session.\nShift-click: add to your avoid list.")
	end)
	line.hide:SetScript("OnLeave", HideTip)
	return line
end

-- Group view: members, invites out, then the next pick for each open slot.
local function BuildRows(result, ctx)
	local rows = {}
	local cfg = ctx.cfg or {}
	local picks = type(result) == "table" and result.picks or {}
	for _, role in ipairs(ns.ROLES) do
		for _, m in ipairs(ctx.party or {}) do
			if ns.Score.RoleOf(m, cfg) == role then
				rows[#rows + 1] = { kind = m.pending and "pending" or "member", role = role, m = m }
			end
		end
		for _, p in ipairs(picks) do
			if p.role == role then rows[#rows + 1] = { kind = "pick", role = role, p = p } end
		end
	end
	for _, m in ipairs(ctx.party or {}) do
		if not ns.Score.RoleOf(m, cfg) then rows[#rows + 1] = { kind = "member", m = m } end
	end
	return rows
end

-- Draws one card and returns its height. Every card shows all it knows: who the player
-- is, every scoring factor, their note and the runner-up. Nothing is cut off.
local function DrawLine(line, d, ctx)
	line.data = d
	line.hide:Hide()
	if d.role then
		line.icon:SetAtlas(ns.ROLE_ATLAS_LARGE[d.role] or ns.ROLE_ATLAS[d.role], false)
		line.icon:Show()
	else
		line.icon:Hide()
	end
	local info, factors, note, alt = "", "", "", ""
	local function Header(who, class, level)
		line.name:SetText(("%s |cffbbbbbbLv %s|r"):format(ns.Panel.Colored(FullName(who), class), tostring(level or "?")))
	end
	if d.kind == "member" then
		local m = d.m
		Header(m.name, m.class, m.level)
		line.right:SetText("|cff40ff40in group|r")
		local bits = {}
		local cls = ClassName(m.class)
		if cls then bits[#bits + 1] = cls end
		bits[#bits + 1] = d.role and (ns.ROLE_LABEL[d.role] or d.role) or "role unknown"
		if m.isMe then bits[#bits + 1] = "you" end
		info = table.concat(bits, " · ")
	elseif d.kind == "pending" then
		local m = d.m
		local p = ns.Invites.pending[m.key]
		local left = p and math.max(0, math.floor(ns.Invites.TIMEOUT - (Now() - p.t))) or 0
		Header(m.name, m.class, m.level)
		line.right:SetText("|cffffd100invited|r")
		local bits = {}
		local cls = ClassName(m.class)
		if cls then bits[#bits + 1] = cls end
		bits[#bits + 1] = "invited as " .. (ns.ROLE_LABEL[d.role] or "player")
		bits[#bits + 1] = ("waiting for an answer, %ds left"):format(left)
		info = table.concat(bits, " · ")
	else
		local p = d.p
		if p.cand then
			local c = p.cand
			Header(c.name, c.class, c.level)
			line.right:SetText(("|c%s%d|r"):format(ns.Panel.ScoreColor(p.rating.total), p.rating.total))
			info = CandInfo(c, ctx)
			factors = FactorsText(p.rating)
			if ns.db and ns.db.settings.showNotes and type(c.comment) == "string" and c.comment ~= "" then
				note = ('|cffe6cc80Note: "%s"|r'):format(c.comment)
			end
			if p.alt and p.altRating then
				alt = ("Runner-up: %s, Lv %s, score %d"):format(FullName(p.alt.name), tostring(p.alt.level or "?"), p.altRating.total)
			end
			line.hide:Show()
		else
			local role = (ns.ROLE_LABEL[d.role] or "player"):lower()
			line.name:SetText(("|cff999999No %s to ask|r"):format(role))
			line.right:SetText("")
			info = ("|cff999999Nobody listed for this dungeon is offering to %s right now.|r"):format(
				d.role == "TANK" and "tank" or (d.role == "HEALER" and "heal" or "DPS"))
		end
	end
	line.info:SetText(info)
	line.factors:SetText(factors)
	line.note:SetText(note)
	line.alt:SetText(alt)
	-- Stack the blocks that have text under the name.
	local y = 21
	for _, fs in ipairs(line.blocks) do
		local text = fs:GetText()
		fs:ClearAllPoints()
		if text and text ~= "" then
			fs:SetPoint("TOPLEFT", TEXT_X, -y)
			fs:Show()
			y = y + math.max(H(fs), 10) + 3
		else
			fs:Hide()
		end
	end
	local h = math.max(y + 3, 28)
	line:SetHeight(h)
	return h
end

-- Window ---------------------------------------------------------------------------

local function SavePosition()
	if not (frame and ns.charDB) then return end
	local point, _, relPoint, x, y = frame:GetPoint(1)
	if point then ns.charDB.windowPos = { point, relPoint or point, x or 0, y or 0 } end
end

local function MyRole()
	return (ns.charDB and ns.charDB.myRole) or "DAMAGER"
end

function Window.Create()
	if frame then return frame end
	frame = CreateFrame("Frame", "PugsmithWindow", UIParent, "DefaultPanelTemplate")
	frame:SetSize(W, 200)
	frame:SetFrameStrata("MEDIUM")
	if frame.SetToplevel then frame:SetToplevel(true) end
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition()
	end)
	local pos = ns.charDB and ns.charDB.windowPos
	if type(pos) == "table" and pos[1] then
		frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], pos[3] or 0, pos[4] or 0)
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 320, 60)
	end
	if type(UISpecialFrames) == "table" then
		UISpecialFrames[#UISpecialFrames + 1] = "PugsmithWindow" -- Esc closes it
	end
	Window.frame = frame

	local title = type(frame.TitleContainer) == "table" and frame.TitleContainer.TitleText
	if type(title) ~= "table" then
		title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOP", 0, -5)
	end
	title:SetText("Pugsmith")

	frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
	frame.close:SetScript("OnClick", function() frame:Hide() end)

	-- Row 1: dungeon picker, and your own role.
	frame.dungeon = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.dungeon:SetSize(W - 24 - 76, 24)
	frame.dungeon:SetPoint("TOPLEFT", 12, -28)
	frame.dungeon:SetScript("OnClick", ListToggle)
	frame.dungeon:SetScript("OnEnter", function(self)
		SimpleTip(self, "Dungeon", "The dungeon to build a group for. White entries fit your level.")
	end)
	frame.dungeon:SetScript("OnLeave", HideTip)

	frame.role = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.role:SetSize(72, 24)
	frame.role:SetPoint("LEFT", frame.dungeon, "RIGHT", 4, 0)
	frame.role:SetScript("OnClick", function()
		if not ns.charDB then return end
		ns.charDB.myRole = ROLE_NEXT[MyRole()] or "DAMAGER"
		ns.RequestUpdate()
	end)
	frame.role:SetScript("OnEnter", function(self)
		SimpleTip(self, "Your role", "The slot you fill yourself. Click to change. A role the game has assigned you wins over this.")
	end)
	frame.role:SetScript("OnLeave", HideTip)

	-- Row 2: Make group / Search again, and Stop.
	frame.make = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.make:SetSize(W - 24 - 76, 26)
	frame.make:SetPoint("TOPLEFT", frame.dungeon, "BOTTOMLEFT", 0, -4)
	frame.make:SetScript("OnClick", function() ns.Auto.Press(IsShiftKeyDown and IsShiftKeyDown() or false) end)
	frame.make:SetScript("OnEnter", function(self)
		SimpleTip(self, "Make group", "Searches for players listed for this dungeon and invites the best fit for each open slot. "
			.. "When someone declines or doesn't answer, the next best player is invited without another click. "
			.. "The game only allows a search from a click or key press, so this button asks for 'Search again' "
			.. "when the list runs out (Shift-click searches again at any time). "
			.. "You can bind it to a key under Key Bindings, AddOns.")
	end)
	frame.make:SetScript("OnLeave", HideTip)

	frame.stop = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.stop:SetSize(72, 26)
	frame.stop:SetPoint("LEFT", frame.make, "RIGHT", 4, 0)
	frame.stop:SetText("Stop")
	frame.stop:SetScript("OnClick", function() ns.Auto.Stop("Stopped. Invites already out stay out.") end)

	frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.status:SetPoint("TOPLEFT", frame.make, "BOTTOMLEFT", 2, -6)
	frame.status:SetWidth(W - 28)
	frame.status:SetJustifyH("LEFT")
	frame.status:SetWordWrap(true)

	frame.inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
	frame.inset:SetPoint("TOPLEFT", frame.status, "BOTTOMLEFT", -6, -6)
	frame.inset:SetPoint("BOTTOMRIGHT", -8, 8)

	for i = 1, MAX_LINES do lines[i] = CreateLine(i) end
	frame.more = frame.inset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.more:SetPoint("BOTTOMLEFT", 8, 4)

	frame.list = CreateList()

	frame:SetScript("OnShow", function()
		if not ns.Auto.activity then ns.Auto.activity = DefaultActivity() end
		ns.Auto.EnsureTick()
		ns.RequestUpdate()
	end)
	frame:SetScript("OnHide", function()
		frame.list:Hide()
		if ns.Auto.active then ns.Print("Still building your group in the background. /pug shows the window, /pug stop stops.") end
	end)
	frame:Hide()
	return frame
end

function Window.Toggle()
	if not ns.db then return end
	Window.Create()
	if frame:IsShown() then frame:Hide() else frame:Show() end
end

function Window.Show()
	if not ns.db then return end
	Window.Create()
	frame:Show()
end

-- Redraws the window from a Score.Run result (or a state string) and the context.
function Window.Refresh(result, ctx)
	if not (frame and frame:IsShown()) then return end
	local auto = ns.Auto
	if not auto.activity then
		local a = DefaultActivity()
		if a then
			auto.activity = a
			ns.RequestUpdate() -- this pass was scored without a dungeon
		end
	end
	local a = auto.activity
	frame.dungeon:SetText(ActivityLabel(a))
	frame.role:SetText("I'm " .. (ns.ROLE_LABEL[MyRole()] or "DPS"))

	local isTable = type(result) == "table"
	local open = 0
	if isTable then
		for _, r in ipairs(ns.ROLES) do open = open + (result.need[r] or 0) end
	end
	local pendingN = ns.Invites.PendingCount()
	local canInvite = ns.Read.CanInvite()

	-- Main button.
	local b = frame.make
	if not a then
		b:SetText("Pick a dungeon first")
		b:SetEnabled(false)
	elseif result == "locked" then
		b:SetText("Paused: chat lockdown")
		b:SetEnabled(false)
	elseif not canInvite then
		b:SetText("Lead needed to invite")
		b:SetEnabled(false)
	elseif auto.active then
		if auto.waiting then
			b:SetText("Searching...")
		elseif auto.awaitConfirm then
			b:SetText(("|cffffd100Invite %d player%s|r"):format(auto.awaitConfirm, auto.awaitConfirm == 1 and "" or "s"))
		else
			b:SetText(auto.needSearch and "|cffffd100Search again|r" or "Search again")
		end
		b:SetEnabled(not auto.waiting)
	elseif isTable and open == 0 then
		if pendingN > 0 then
			b:SetText("Waiting on invites")
			b:SetEnabled(false)
		elseif auto.CanReadyCheck() then
			b:SetText("Ready check")
			b:SetEnabled(true)
		else
			b:SetText("Group full")
			b:SetEnabled(false)
		end
	elseif auto.replace and isTable then
		local r = auto.replace.role
		b:SetText("|cffffd100Replace " .. (r and (ns.ROLE_LABEL[r] or r):lower() or "player") .. "|r")
		b:SetEnabled(true)
	else
		b:SetText("Make group")
		b:SetEnabled(true)
	end
	frame.stop:SetEnabled(auto.active)

	-- Status.
	local bits = {}
	if isTable then
		local needText = ns.Panel.NeedText(result.need)
		if needText ~= "" then
			bits[#bits + 1] = "Need: |cffffffff" .. needText .. "|r"
		elseif pendingN > 0 then
			bits[#bits + 1] = "Every open slot has an invite out."
		else
			bits[#bits + 1] = "Your group is full."
		end
	end
	if auto.note then
		bits[#bits + 1] = "|cffffd100" .. auto.note .. "|r"
	elseif auto.active then
		bits[#bits + 1] = "|cff40ff40Building your group.|r"
	elseif a and isTable and open > 0 then
		bits[#bits + 1] = "Click Make group."
	end
	if not auto.active then
		local stats = ns.Invites.StatsText()
		if stats then bits[#bits + 1] = "|cff999999" .. stats .. "|r" end
	end
	frame.status:SetText(table.concat(bits, "\n"))

	-- Lines.
	local rows = BuildRows(result, ctx or {})
	local shown, linesH = 0, 0
	frame.inset:Show() -- text can only be measured while it is shown
	for i = 1, MAX_LINES do
		local line = lines[i]
		local d = rows[i]
		if d and linesH < MAX_LIST_H then
			line:Show()
			linesH = linesH + DrawLine(line, d, ctx) + (i > 1 and 2 or 0)
			shown = i
		else
			line.data = nil
			line:Hide()
		end
	end
	local extra = #rows - shown
	frame.more:SetText(extra > 0 and ("+%d more"):format(extra) or "")

	local h = 28 + 24 + 4 + 26 + 6 + H(frame.status) + 6
	if shown > 0 then
		h = h + 4 + linesH + (extra > 0 and 14 or 0) + 4 + 8
	else
		frame.inset:Hide()
		h = h + 8
	end
	frame:SetHeight(math.max(h, 110))
	if frame.list:IsShown() then ListRefresh() end
end
