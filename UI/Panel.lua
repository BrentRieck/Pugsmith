-- Picks panel: docked to the right of the Group Finder's Browse tab. One line per open
-- slot, in three rows: the pick and score; the reason (up to two lines); then the
-- runner-up with Whisper / Invite / hide on their own row, so nothing overlaps.
local _, ns = ...

local Panel = {}
ns.Panel = Panel

local WIDTH = 300
local MAX_LINES = 6
-- Line rows: top row (icon, name, score), reason block, then the button row.
local TOP_ROW = 29
local BUTTON_ROW = 30
local REASON_LINE = 12

local frame
local lines = {}
Panel.lines = lines

local function ClassColorHex(class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if not c then return "ffffffff" end
	if type(c.colorStr) == "string" then return c.colorStr end
	return ("ff%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255))
end
Panel.ClassColorHex = ClassColorHex

local function Colored(name, class)
	return "|c" .. ClassColorHex(class) .. (name or "?") .. "|r"
end
Panel.Colored = Colored

local function ShortName(name)
	if type(name) ~= "string" then return "?" end
	return name:match("^([^%-]+)") or name
end

-- Whisper text from the template.
function Panel.WhisperText(role)
	local db = ns.db and ns.db.settings or ns.DEFAULTS
	local tpl = db.whisper or ""
	local a = ns.ctx and ns.ctx.activity
	local dungeon = (a and (a.name or a.short)) or "a dungeon"
	local roleText = (ns.ROLE_LABEL[role] or "player"):lower()
	if role == "DAMAGER" then roleText = "DPS" end
	tpl = tpl:gsub("{dungeon}", function() return dungeon end)
	tpl = tpl:gsub("{role}", function() return roleText end)
	return tpl
end

-- Invites one pick (Core/Invites.lua tracks it until they answer).
function Panel.Invite(cand, role)
	return ns.Invites.Send(cand, role)
end

function Panel.Whisper(cand, role)
	if not cand or not cand.name then return end
	local util = ChatFrameUtil
	local text = Panel.WhisperText(role)
	if util and text ~= "" and util.SendTellWithMessage then
		pcall(util.SendTellWithMessage, cand.name, text)
	elseif text ~= "" and ChatFrame_SendTellWithMessage then
		pcall(ChatFrame_SendTellWithMessage, cand.name, text)
	elseif util and util.SendTell then
		pcall(util.SendTell, cand.name)
	elseif ChatFrame_SendTell then
		pcall(ChatFrame_SendTell, cand.name)
	else
		ns.Print(("Couldn't open a whisper here. Type /w %s"):format(cand.name))
	end
end

local function ShowTooltip(owner, line)
	local p = line.pick
	if not p or not p.cand or not GameTooltip then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local c = p.cand
	GameTooltip:AddLine(("%s  Lv %s"):format(Colored(ShortName(c.name), c.class), tostring(c.level or "?")))
	GameTooltip:AddDoubleLine(("Score as %s"):format(ns.ROLE_LABEL[p.role] or p.role), tostring(p.rating.total), 1, 0.82, 0, 1, 1, 1)
	ns.AddBreakdown(GameTooltip, p.rating)
	ns.AddNote(GameTooltip, c)
	if p.alt and p.altRating then
		GameTooltip:AddLine(" ")
		GameTooltip:AddDoubleLine("Runner-up: " .. Colored(ShortName(p.alt.name), p.alt.class) .. " Lv " .. tostring(p.alt.level or "?"),
			tostring(p.altRating.total), 1, 1, 1, 0.8, 0.8, 0.8)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Alt-click: add to or remove from your liked list", 0.6, 0.6, 0.6)
	GameTooltip:AddLine("x: hide for this session · Shift-x: avoid for good", 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

-- Adds a player's listing note to a tooltip (protected notes still display).
function ns.AddNote(tip, cand)
	if not (ns.db and ns.db.settings.showNotes) then return end
	local note = cand and cand.comment
	if type(note) ~= "string" or note == "" then return end
	tip:AddLine(" ")
	tip:AddLine('Note: "' .. note .. '"', 0.9, 0.8, 0.5, true)
end

-- Adds the factor breakdown of a rating to a tooltip.
function ns.AddBreakdown(tip, rating)
	if not rating then return end
	local parts = {}
	for _, part in ipairs(rating.parts) do parts[#parts + 1] = part end
	table.sort(parts, function(a, b) return a.pts > b.pts end)
	for _, part in ipairs(parts) do
		local v = ns.Score.FormatPts(part.pts)
		if v ~= "0" then
			if part.pts >= 0 then
				tip:AddDoubleLine(part.text, v, 0.85, 0.85, 0.85, 0.3, 1, 0.3)
			else
				tip:AddDoubleLine(part.text, v, 0.85, 0.85, 0.85, 1, 0.35, 0.35)
			end
		end
	end
end

-- Look: Blizzard's own templates and Group Finder art, so the panel matches the Forever UI.
-- DefaultPanelTemplate gives the metal frame, title bar and rock background (Forever swaps in
-- its own frame art); InsetFrameTemplate gives the inner marble well; each pick sits on the
-- same highlight bars the Browse list uses.
local LINE_W = WIDTH - 24

local function SmallButton(parent, text, width)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 20)
	b:SetText(text)
	local fs = b:GetFontString()
	if fs then fs:SetFontObject("GameFontNormalSmall") end
	return b
end

local function ScoreColor(total)
	if total >= 70 then return "ff40ff40" end
	if total >= 50 then return "ffffd100" end
	return "ffff6060"
end
Panel.ScoreColor = ScoreColor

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

local function CreateLine(i)
	local line = CreateFrame("Button", nil, frame.inset)
	line:SetSize(LINE_W, TOP_ROW + REASON_LINE + BUTTON_ROW)
	line:RegisterForClicks("LeftButtonUp")

	-- Same bar art as the Browse list's rows, with its blue hover glow.
	line.bg = line:CreateTexture(nil, "BACKGROUND")
	line.bg:SetAtlas("groupfinder-highlightbar")
	line.bg:SetAllPoints()
	line.hl = line:CreateTexture(nil, "HIGHLIGHT")
	line.hl:SetAtlas("groupfinder-highlightbar-blue")
	line.hl:SetBlendMode("ADD")
	line.hl:SetAllPoints()

	-- Row 1: role icon, name and level, score at the right edge.
	line.icon = line:CreateTexture(nil, "ARTWORK")
	line.icon:SetSize(20, 20)
	line.icon:SetPoint("TOPLEFT", 6, -5)

	line.score = line:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	line.score:SetPoint("RIGHT", line, "TOPRIGHT", -10, -15)
	line.score:SetJustifyH("RIGHT")

	line.name = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	line.name:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
	line.name:SetPoint("RIGHT", line.score, "LEFT", -6, 0)
	line.name:SetJustifyH("LEFT")
	line.name:SetWordWrap(false)

	-- Row 2: the reason, full width, wrapping to a second line rather than cutting off.
	line.reason = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	line.reason:SetPoint("TOPLEFT", 8, -TOP_ROW)
	line.reason:SetWidth(LINE_W - 16)
	line.reason:SetJustifyH("LEFT")
	line.reason:SetJustifyV("TOP")
	line.reason:SetWordWrap(true)
	if line.reason.SetMaxLines then line.reason:SetMaxLines(2) end

	-- Row 3: runner-up at the left; Whisper, Invite and hide at the right.
	line.hide = CreateFrame("Button", nil, line)
	line.hide:SetSize(16, 16)
	line.hide:SetPoint("BOTTOMRIGHT", -8, 9)
	line.hide:SetNormalAtlas("groupfinder-icon-redx")
	line.hide:SetHighlightAtlas("groupfinder-icon-redx")
	local hl = line.hide:GetHighlightTexture()
	if hl and hl.SetBlendMode then hl:SetBlendMode("ADD") end

	line.invite = SmallButton(line, "Invite", 56)
	line.invite:SetPoint("RIGHT", line.hide, "LEFT", -6, 0)

	line.whisper = SmallButton(line, "Whisper", 64)
	line.whisper:SetPoint("RIGHT", line.invite, "LEFT", -2, 0)

	line.alt = line:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	line.alt:SetPoint("LEFT", line, "BOTTOMLEFT", 8, 17)
	line.alt:SetPoint("RIGHT", line.whisper, "LEFT", -6, 0)
	line.alt:SetJustifyH("LEFT")
	line.alt:SetWordWrap(false)

	line:SetScript("OnEnter", function(self) ShowTooltip(self, self) end)
	line:SetScript("OnLeave", HideTip)
	line:SetScript("OnClick", function(self)
		local p = self.pick
		if not (p and p.cand) then return end
		if IsAltKeyDown and IsAltKeyDown() then
			ns.ToggleLike(p.cand.name)
		end
	end)
	line.invite:SetScript("OnClick", function()
		local p = line.pick
		if p and p.cand then Panel.Invite(p.cand, p.role) end
	end)
	line.whisper:SetScript("OnClick", function()
		local p = line.pick
		if p and p.cand then Panel.Whisper(p.cand, p.role) end
	end)
	line.whisper:SetScript("OnEnter", function(self)
		SimpleTip(self, "Whisper", "Opens a whisper with your template. Nothing is sent until you press Enter.")
	end)
	line.whisper:SetScript("OnLeave", HideTip)
	line.hide:SetScript("OnClick", function()
		local p = line.pick
		if not (p and p.cand) then return end
		if IsShiftKeyDown and IsShiftKeyDown() then
			ns.SetList(p.cand.name, "avoid")
		else
			ns.hidden[p.cand.key] = true
			ns.RequestUpdate()
		end
	end)
	line.hide:SetScript("OnEnter", function(self)
		SimpleTip(self, "Hide", "Click: hide for this session.\nShift-click: add to your avoid list.")
	end)
	line.hide:SetScript("OnLeave", HideTip)

	if i == 1 then
		line:SetPoint("TOP", frame.inset, "TOP", 0, -4)
	else
		line:SetPoint("TOP", lines[i - 1], "BOTTOM", 0, -2)
	end
	return line
end

-- Sit beside the Group Finder, clear of its tall side tabs (Listing, Browse, Who).
local function SideTabWidth()
	local parentFrame = _G.LFGParentFrame
	local tab = parentFrame and type(parentFrame) == "table" and parentFrame.ListingTab
	if type(tab) ~= "table" or not tab.IsShown or not tab:IsShown() then return 0 end
	local ok, w = pcall(tab.GetWidth, tab)
	if ok and type(w) == "number" and w > 0 then return w end
	return 0
end

function Panel.Anchor()
	if not frame then return end
	local parent = _G.LFGBrowseFrame
	if not parent then return end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", parent, "TOPRIGHT", SideTabWidth() + 2, 0)
end

function Panel.Create()
	if frame then return frame end
	local parent = _G.LFGBrowseFrame
	if not parent then return nil end
	frame = CreateFrame("Frame", "PugsmithPanel", parent, "DefaultPanelTemplate")
	frame:SetWidth(WIDTH)
	frame:SetFrameStrata(parent:GetFrameStrata() or "MEDIUM")
	frame:EnableMouse(true)
	Panel.frame = frame
	Panel.Anchor()

	-- Title in the template's title bar.
	local title = type(frame.TitleContainer) == "table" and frame.TitleContainer.TitleText
	if type(title) ~= "table" then
		title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOP", 0, -5)
	end
	title:SetText("Pugsmith")
	frame.title = title

	-- Forever's own close button art and placement.
	frame.close = CreateFrame("Button", nil, frame, "UIPanelCloseButtonDefaultAnchors")
	frame.close:SetScript("OnClick", function()
		ns.db.settings.showPanel = false
		frame:Hide()
		ns.Print("Panel hidden. Type /pug to show it again.")
	end)

	-- Find & invite: one press searches, then invites the best fit for each open slot.
	frame.find = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	frame.find:SetSize(WIDTH - 24, 24)
	frame.find:SetPoint("TOPLEFT", 12, -28)
	frame.find:SetText("Find & invite")
	frame.find:SetScript("OnClick", function() ns.Invites.FindAndInvite() end)
	frame.find:SetScript("OnEnter", function(self)
		SimpleTip(self, "Find & invite", "Builds a group for the dungeon shown here: searches, invites the best fit for each open slot, "
			.. "and invites the next best player when someone declines or doesn't answer. "
			.. "Same as Make group in the Pugsmith window (/pug).")
	end)
	frame.find:SetScript("OnLeave", HideTip)

	frame.header = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.header:SetPoint("TOPLEFT", frame.find, "BOTTOMLEFT", 2, -7)
	frame.header:SetWidth(WIDTH - 28)
	frame.header:SetJustifyH("LEFT")

	frame.target = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.target:SetPoint("TOPLEFT", frame.header, "BOTTOMLEFT", 0, -3)
	frame.target:SetWidth(WIDTH - 28)
	frame.target:SetJustifyH("LEFT")

	frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.status:SetPoint("TOPLEFT", frame.target, "BOTTOMLEFT", 0, -3)
	frame.status:SetWidth(WIDTH - 28)
	frame.status:SetJustifyH("LEFT")

	-- Inner well that holds the pick lines.
	frame.inset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
	frame.inset:SetPoint("TOPLEFT", frame.status, "BOTTOMLEFT", -6, -6)
	frame.inset:SetPoint("BOTTOMRIGHT", -8, 8)

	frame.more = frame.inset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	frame.more:SetJustifyH("LEFT")

	for i = 1, MAX_LINES do lines[i] = CreateLine(i) end

	frame:SetScript("OnShow", function()
		Panel.Anchor()
		ns.RequestUpdate()
	end)
	return frame
end

-- Find & invite button: label shows how many slots are open; disabled when it can't help.
function Panel.UpdateFindButton(result, ctx)
	local b = frame and frame.find
	if not b then return end
	local open = 0
	if type(result) == "table" then
		for _, r in ipairs(ns.ROLES) do open = open + (result.need[r] or 0) end
	elseif ctx then
		local need = ns.Score.Need(ctx)
		for _, r in ipairs(ns.ROLES) do open = open + (need[r] or 0) end
	end
	local pendingN = ns.Invites.PendingCount()
	if ns.Auto.active and result ~= "locked" then
		b:SetText(ns.Auto.waiting and "Searching..." or (ns.Auto.awaitConfirm and ("Invite %d (preview)"):format(ns.Auto.awaitConfirm) or "Building... (search again)"))
		b:SetEnabled(not ns.Auto.waiting)
	elseif result == "locked" then
		b:SetText("Find & invite (paused: chat lockdown)")
		b:SetEnabled(false)
	elseif not ns.Read.CanInvite() then
		b:SetText("Find & invite (lead needed)")
		b:SetEnabled(false)
	elseif open == 0 then
		b:SetText(pendingN > 0 and ("Waiting on %d invite%s"):format(pendingN, pendingN == 1 and "" or "s") or "Group full")
		b:SetEnabled(false)
	else
		b:SetText(("Find & invite (%d open)"):format(open))
		b:SetEnabled(true)
	end
end

local function NeedText(need)
	local bits = {}
	for _, r in ipairs(ns.ROLES) do
		local n = need[r] or 0
		if n == 1 then
			bits[#bits + 1] = ns.ROLE_LABEL[r]
		elseif n > 1 then
			bits[#bits + 1] = n .. " " .. ns.ROLE_LABEL[r] .. (r == "DAMAGER" and "" or "s")
		end
	end
	return table.concat(bits, ", ")
end
Panel.NeedText = NeedText

local function TargetText(ctx)
	local a = ctx and ctx.activity
	if not a then return "Levels unmatched: filter to one dungeon." end
	local band = ""
	if (a.minSugg or 0) > 0 then band = (", levels %d-%d"):format(a.minSugg, math.max(a.maxSugg or 0, a.minSugg)) end
	return (a.name or a.short or "?") .. band
end

-- Redraws the panel from a Score.Run result (or a state string).
function Panel.Refresh(result, ctx)
	if not frame then return end
	local show = ns.db and ns.db.settings.showPanel
	if not show then frame:Hide(); return end
	frame:Show()

	local status = ""
	local header = ""
	local target = ""
	local picks = {}
	if result == "locked" then
		status = "Group Finder data is hidden (chat lockdown). Picks return when it lifts."
	elseif result == "empty" or not result then
		status = "Press Find & invite, or Refresh, to get picks."
	else
		local needText = NeedText(result.need)
		if needText == "" then
			header = ns.Invites.PendingCount() > 0 and "Every open slot has an invite out." or "Your group is full."
		else
			header = "Need: |cffffffff" .. needText .. "|r"
			target = TargetText(ctx)
			picks = result.picks
			if not ns.Read.CanInvite() then
				status = "You need to lead or assist the group to invite."
			elseif #picks > 0 and (result.need.TANK > 0 or result.need.HEALER > 0) and (result.need.DAMAGER or 0) > 0 then
				status = "DPS dimmed until a tank or healer joins."
			end
		end
	end
	local waiting = ns.Invites.PendingText()
	if waiting then
		status = "|cffffd100" .. waiting .. "|r" .. (status ~= "" and ("\n" .. status) or "")
	end
	frame.header:SetText(header)
	frame.target:SetText(target)
	frame.status:SetText(status)
	Panel.UpdateFindButton(result, ctx)

	local function H(fs) local v = fs:GetStringHeight(); return type(v) == "number" and v or 0 end
	local dim = result and type(result) == "table" and ((result.need.TANK or 0) > 0 or (result.need.HEALER or 0) > 0)
	local shown = 0
	local linesH = 0
	for i = 1, MAX_LINES do
		local line = lines[i]
		local p = picks[i]
		line.pick = p
		if p then
			shown = i
			line:Show()
			line.icon:SetAtlas(ns.ROLE_ATLAS_LARGE[p.role] or ns.ROLE_ATLAS[p.role], false)
			if p.cand then
				local c = p.cand
				local tag = ""
				if ns.invited[c.key] then tag = " |cff88ff88(invited)|r" end
				line.name:SetText(("%s |cffbbbbbbLv %s|r%s"):format(Colored(ShortName(c.name), c.class), tostring(c.level or "?"), tag))
				line.score:SetText(("|c%s%d|r"):format(ScoreColor(p.rating.total), p.rating.total))
				line.reason:SetText(ns.Score.Reason(p.rating))
				if p.alt then
					line.alt:SetText(("or %s Lv %s (%d)"):format(ShortName(p.alt.name), tostring(p.alt.level or "?"), p.altRating.total))
				else
					line.alt:SetText("")
				end
				line.invite:Show(); line.whisper:Show(); line.hide:Show()
				line.invite:SetEnabled(ns.Read.CanInvite())
			else
				line.name:SetText(("|cff999999No solo %s listed yet|r"):format((ns.ROLE_LABEL[p.role] or p.role):lower()))
				line.score:SetText("")
				line.reason:SetText("|cff999999Try Refresh again in a minute.|r")
				line.alt:SetText("")
				line.invite:Hide(); line.whisper:Hide(); line.hide:Hide()
			end
			line:SetAlpha((dim and p.role == "DAMAGER") and 0.55 or 1)
			-- Height follows the reason (one or two lines), plus the button row when there is one.
			local reasonH = math.min(math.max(H(line.reason), REASON_LINE), REASON_LINE * 2 + 2)
			local lineH = TOP_ROW + reasonH + (p.cand and BUTTON_ROW or 8)
			line:SetHeight(lineH)
			linesH = linesH + lineH + (i > 1 and 2 or 0)
		else
			line:Hide()
		end
	end

	local extra = #picks - MAX_LINES
	frame.more:ClearAllPoints()
	if extra > 0 then
		frame.more:SetPoint("TOPLEFT", lines[MAX_LINES], "BOTTOMLEFT", 4, -2)
		frame.more:SetText(("+%d more open slots (see /pug debug)"):format(extra))
		frame.more:Show()
	else
		frame.more:SetText("")
		frame.more:Hide()
	end

	-- Height: title bar, header block, inset with lines, bottom edge.
	local h = 28 + 24 + 7 + H(frame.header) + 3 + H(frame.target) + 3 + H(frame.status) + 6
	if shown > 0 then
		frame.inset:Show()
		h = h + 4 + linesH + (extra > 0 and 16 or 0) + 4 + 8
	else
		frame.inset:Hide()
		h = h + 8
	end
	frame:SetHeight(math.max(h, 80))
end
