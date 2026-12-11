-- Events, hooks into Blizzard's Group Finder, the update loop, history and slash commands.
local addonName, ns = ...

local BLIZZ = "Blizzard_GroupFinder_VanillaStyle"
local HISTORY_MAX = 400

ns.hidden = {}      -- names hidden for this session (key -> true)
ns.invited = {}     -- names you invited this session (key -> time)
ns.result = nil     -- last Score.Run result, or "locked" / "empty"
ns.ctx = nil
ns.debug = false

local hooked = false
local lastError, lastErrorAt
local LeftCheck
local pending = false
local inGroupNow = {}

function ns.Debug(msg)
	if ns.debug then ns.Print("|cff999999" .. tostring(msg) .. "|r") end
end

local function BrowseVisible()
	local b = _G.LFGBrowseFrame
	return b and b.IsVisible and b:IsVisible()
end

-- Re-reads the list and party, re-scores, redraws.
function ns.Update()
	pending = false
	if not ns.db then return end
	local browse = hooked and BrowseVisible()
	local win = ns.Window.IsShown()
	if not (browse or win or ns.Auto.active) then return end
	local ok, err = pcall(function()
		local ctx = ns.Read.Context()
		ns.ctx = ctx
		local shownResult
		if ns.Read.InLockdown() then
			ns.result = "locked"
			shownResult = "locked"
		else
			local cands = ns.Read.Candidates()
			ns.result = ns.Score.Run(ctx, cands)
			shownResult = ns.result
			-- Nothing listed at all (no search yet): show the hint, unless your group is full.
			local total = ns.Try(C_LFGList.GetFilteredSearchResults)
			if #cands == 0 and #ns.result.picks > 0 and (not total or total == 0) then
				shownResult = "empty"
			end
		end
		ns.Auto.AfterUpdate(ns.result, ctx)
		ns.MinimapButton.Refresh()
		if browse then
			ns.Panel.Refresh(shownResult, ctx)
			ns.Rows.RefreshVisible()
		end
		if win then ns.Window.Refresh(shownResult, ctx) end
	end)
	if not ok then
		-- Say it once, not four times a second.
		local now = GetTime and GetTime() or 0
		err = tostring(err)
		if err ~= lastError or not lastErrorAt or now - lastErrorAt > 30 then
			lastError, lastErrorAt = err, now
			ns.Print("Update error (please report it): " .. err)
		end
	end
end

-- Debounced update (several events often fire together).
function ns.RequestUpdate()
	if pending then return end
	pending = true
	if C_Timer and C_Timer.After then
		C_Timer.After(0.25, ns.Update)
	else
		ns.Update()
	end
end

-- Liked / avoided lists (keyed by lower-case name without realm).
function ns.SetList(name, kind)
	local key = ns.Key(name)
	if not key then return end
	ns.db.lists[key] = kind
	if kind == "avoid" then
		ns.Print(("Avoiding %s. Type /pug unlist %s to undo."):format(name, name))
	elseif kind == "like" then
		ns.Print(("Added %s to your liked list."):format(name))
	else
		ns.Print(("Removed %s from your lists."):format(name))
	end
	ns.RequestUpdate()
end

function ns.ToggleLike(name)
	local key = ns.Key(name)
	if not key then return end
	if ns.db.lists[key] == "like" then ns.SetList(name, nil) else ns.SetList(name, "like") end
end

-- Remembers who you grouped with, and guesses the role of players who join from a listing.
local function OnRoster(isLogin)
	local party = ns.Read.Party()
	local now = time and time() or 0
	local seen = {}
	for _, m in ipairs(party) do
		if not m.isMe and m.key then
			seen[m.key] = m
			if not inGroupNow[m.key] and not isLogin then
				local h = ns.db.history[m.key] or { n = 0 }
				h.n = (h.n or 0) + 1
				h.t = now
				h.c = m.class
				h.l = m.level
				ns.db.history[m.key] = h
			elseif ns.db.history[m.key] then
				ns.db.history[m.key].t = now
			end
			-- Role guess for a new member with no role set: what we invited them as, else
			-- the only role they ticked in their listing.
			if not ns.assumedRole[m.key] then
				local c = ns.lastSeen[m.key]
				if c and c.roles then
					local only, n = nil, 0
					for _, r in ipairs(ns.ROLES) do
						if c.roles[r] then only, n = r, n + 1 end
					end
					if n == 1 then ns.assumedRole[m.key] = only end
				end
			end
		end
	end
	-- Members who were here a moment ago. The roster can blink while it updates, so
	-- look again shortly before treating anyone as gone.
	if not isLogin and C_Timer and C_Timer.After then
		for key, m in pairs(inGroupNow) do
			if not seen[key] and type(m) == "table" then
				local role = m.role or ns.assumedRole[key]
				C_Timer.After(ns.Auto.LEAVE_CHECK, function() LeftCheck(key, m.name, role) end)
			end
		end
	end
	inGroupNow = seen
	-- Left the group: forget remembered roles, except for invites still out.
	if not isLogin and IsInGroup and not IsInGroup() then
		for key in pairs(ns.assumedRole) do
			if not ns.Invites.pending[key] then ns.assumedRole[key] = nil end
		end
	end
	-- Trim history to the most recent entries.
	local keys = {}
	for k in pairs(ns.db.history) do keys[#keys + 1] = k end
	if #keys > HISTORY_MAX then
		table.sort(keys, function(a, b) return (ns.db.history[a].t or 0) > (ns.db.history[b].t or 0) end)
		for i = HISTORY_MAX + 1, #keys do ns.db.history[keys[i]] = nil end
	end
end

-- Still gone after the roster settled? Then they left: don't re-invite them soon, and
-- offer a refill.
LeftCheck = function(key, name, role)
	local ok = pcall(function()
		if not (IsInGroup and IsInGroup()) then return end -- the group is gone, or you left it
		for _, m in ipairs(ns.Read.Party()) do
			if m.key == key then return end
		end
		ns.Invites.Skip(key, "left")
		ns.Auto.OnMemberLeft(name, role)
	end)
	if not ok then ns.Debug("leave check failed") end
end
ns._LeftCheck = LeftCheck

local function TryHook()
	if hooked then return true end
	local browse = _G.LFGBrowseFrame
	if not browse or type(browse.UpdateResults) ~= "function" then return false end
	hooksecurefunc(browse, "UpdateResults", function() ns.RequestUpdate() end)
	if type(_G.LFGBrowseSearchEntry_Update) == "function" then
		hooksecurefunc("LFGBrowseSearchEntry_Update", function(row) ns.Rows.OnRowUpdate(row) end)
	else
		-- The panel still works; row badges are left off because rows can't be followed.
		ns.noRowHook = true
	end
	browse:HookScript("OnShow", function() ns.RequestUpdate() end)
	ns.Panel.Create()
	hooked = true
	ns.RequestUpdate()
	return true
end

local function InitDB()
	PugsmithDB = PugsmithDB or {}
	local db = PugsmithDB
	db.settings = ns.ApplyDefaults(db.settings or {}, ns.DEFAULTS)
	db.lists = db.lists or {}
	db.history = db.history or {}
	db.version = 1
	if db.seenIntro == nil then db.seenIntro = false end
	db.settings.searchBlocked = nil -- 1.2.0 saved this for good; it is per session now
	ns.db = db
	PugsmithCharDB = ns.ApplyDefaults(PugsmithCharDB or {}, ns.CHAR_DEFAULTS)
	ns.charDB = PugsmithCharDB
	-- Remembered roles survive /reload, so a tank you invited still counts as the tank.
	PugsmithCharDB.roles = PugsmithCharDB.roles or {}
	ns.assumedRole = PugsmithCharDB.roles
end

-- /pug debug: every scored player with factors, printed to chat.
local function DebugDump()
	if not hooked then
		ns.Print("Not attached to Blizzard's Group Finder (" .. (_G.LFGBrowseFrame and "LFGBrowseFrame.UpdateResults is missing" or "it isn't loaded yet") .. "). The Pugsmith window works without it.")
	end
	ns.Print(("Dungeons known: %d. Search by Pugsmith: %s. Results age: %s."):format(#ns.Read.Activities(),
		ns.Auto.searchBlocked and "refused by the game" or ((C_LFGList and C_LFGList.Search) and "available" or "missing"),
		ns.Auto.resultsAt and (math.floor(GetTime() - ns.Auto.resultsAt) .. "s") or "none yet"))
	if ns.noRowHook then ns.Print("Row badges are off: LFGBrowseSearchEntry_Update is missing in this client.") end
	local ctx = ns.Read.Context()
	if ns.Read.InLockdown() then ns.Print("Chat lockdown: listing data is hidden right now.") return end
	local cands = ns.Read.Candidates()
	local res = ns.Score.Run(ctx, cands)
	local a = ctx.activity
	local withNote, readable = 0, 0
	for _, c in ipairs(cands) do
		if type(c.comment) == "string" and c.comment ~= "" then
			withNote = withNote + 1
			if ns.Score.NoteReadable(c.comment) then readable = readable + 1 end
		end
	end
	if withNote == 0 then
		ns.Print("Listing notes: none in this list, so I can't tell yet whether the game lets addons read them.")
	elseif readable == 0 then
		ns.Print("Listing notes: hidden from addons by the game. They still show on picks, but the reserve and blocked-word filters can't work.")
	else
		ns.Print(("Listing notes: readable (%d of %d). The reserve and blocked-word filters work."):format(readable, withNote))
	end
	ns.Print(("Target: %s (%s). Need: %s. Party: %d. Solo listings: %d."):format(
		a and (a.name or "?") or "none", ctx.activitySource or "-", ns.Panel.NeedText(res.need), #ctx.party, #cands))
	for _, p in ipairs(res.picks) do
		if p.cand then
			ns.Print(("Pick %s: %s Lv %s = %d"):format(ns.ROLE_LABEL[p.role], p.cand.name, tostring(p.cand.level), p.rating.total))
		else
			ns.Print(("Pick %s: nobody"):format(ns.ROLE_LABEL[p.role]))
		end
	end
	local rows = {}
	for _, c in ipairs(cands) do rows[#rows + 1] = c end
	table.sort(rows, function(x, y)
		local rx, ry = res.byId[x.id], res.byId[y.id]
		return (rx and rx.total or -1) > (ry and ry.total or -1)
	end)
	for _, c in ipairs(rows) do
		local r = res.byId[c.id]
		local why = ns.Score.Excluded(ctx, c)
		if r then
			local bits = {}
			for _, part in ipairs(r.parts) do bits[#bits + 1] = ns.Score.FormatPts(part.pts) .. " " .. part.text end
			ns.Print(("%d %s %s Lv %s [%s]: %s"):format(r.total, ns.ROLE_LABEL[r.role], c.name, tostring(c.level), c.class or "?", table.concat(bits, "; ")))
		else
			ns.Print(("-- %s Lv %s: %s"):format(c.name, tostring(c.level), why or "no open role ticked"))
		end
	end
end

local HELP = {
	"/pug - show or hide the Pugsmith window (pick a dungeon, click Make group)",
	"/pug make - Make group, or Search again while it is running (also a key binding)",
	"/pug stop - stop building the group",
	"/pug minimap - show or hide the minimap button",
	"/pug panel - show or hide the picks panel beside Blizzard's Group Finder",
	"/pug find - same as Make group, for the dungeon the Group Finder's Browse tab is filtered to",
	"/pug preview - toggle preview mode (see the picks and confirm before invites go out)",
	"/pug block word, word - never pick players whose note contains one of these (/pug block clear)",
	"/pug stats - how long roles take to fill and how often invites are accepted (/pug stats reset)",
	"/pug options - open the options page",
	"/pug debug - print every score and its factors",
	"/pug like Name | /pug avoid Name | /pug unlist Name | /pug lists",
	"/pug carry - toggle carry mode (no-XP penalty off) for this character",
	"/pug whisper Text - set the whisper template ({dungeon} and {role} are filled in)",
	"/pug unhide - bring back players you hid, and ones who declined or didn't answer",
	"/pug reset - restore default settings (keeps your lists and history)",
}

local function Slash(msg)
	msg = ns.Trim(msg)
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	rest = ns.Trim(rest)
	if cmd == "" then
		ns.Window.Toggle()
	elseif cmd == "make" or cmd == "go" then
		ns.Window.Show()
		ns.Auto.Press()
	elseif cmd == "stop" then
		if ns.Auto.active then ns.Auto.Stop("Stopped. Invites already out stay out.") else ns.Print("Nothing is running.") end
	elseif cmd == "preview" then
		ns.db.settings.confirmInvites = not ns.db.settings.confirmInvites
		ns.Print(ns.db.settings.confirmInvites and "Preview mode on: Make group waits for your click before inviting." or "Preview mode off: Make group invites straight away.")
		ns.RequestUpdate()
	elseif cmd == "block" then
		if rest:lower() == "clear" then
			ns.db.settings.blockWords = ""
			ns.Print("Blocked note words cleared.")
		elseif rest ~= "" then
			ns.db.settings.blockWords = rest
			ns.Print("Never picking players whose note contains: " .. rest)
		else
			local w = ns.db.settings.blockWords or ""
			ns.Print(w ~= "" and ("Blocked note words: " .. w) or "No blocked note words. Usage: /pug block word, word")
		end
		ns.RequestUpdate()
	elseif cmd == "stats" then
		if rest:lower() == "reset" then
			ns.Invites.ResetStats()
			ns.Print("Statistics reset.")
		else
			ns.Invites.PrintStats()
		end
	elseif cmd == "minimap" then
		ns.db.settings.showMinimap = not ns.db.settings.showMinimap
		ns.MinimapButton.Refresh()
		ns.Print(ns.db.settings.showMinimap and "Minimap button shown." or "Minimap button hidden.")
	elseif cmd == "panel" then
		ns.db.settings.showPanel = not ns.db.settings.showPanel
		ns.Print(ns.db.settings.showPanel and "Panel shown." or "Panel hidden.")
		ns.RequestUpdate()
		if not ns.db.settings.showPanel and ns.Panel.frame then ns.Panel.frame:Hide() end
	elseif cmd == "find" then
		ns.Invites.FindAndInvite()
	elseif cmd == "options" or cmd == "config" then
		ns.Options.Open()
	elseif cmd == "debug" then
		DebugDump()
	elseif cmd == "like" or cmd == "avoid" then
		if rest == "" then ns.Print("Usage: /pug " .. cmd .. " Name") return end
		ns.SetList(rest, cmd)
	elseif cmd == "unlist" then
		if rest == "" then ns.Print("Usage: /pug unlist Name") return end
		ns.SetList(rest, nil)
	elseif cmd == "lists" then
		local likes, avoids = {}, {}
		for k, v in pairs(ns.db.lists) do
			if v == "like" then likes[#likes + 1] = k elseif v == "avoid" then avoids[#avoids + 1] = k end
		end
		table.sort(likes); table.sort(avoids)
		ns.Print("Liked: " .. (#likes > 0 and table.concat(likes, ", ") or "none"))
		ns.Print("Avoided: " .. (#avoids > 0 and table.concat(avoids, ", ") or "none"))
	elseif cmd == "carry" then
		ns.charDB.carry = not ns.charDB.carry
		ns.Print(ns.charDB.carry and "Carry mode on: no-XP penalty off." or "Carry mode off.")
		ns.RequestUpdate()
	elseif cmd == "whisper" then
		if rest == "" then
			ns.Print("Whisper template: " .. ns.db.settings.whisper)
		else
			ns.db.settings.whisper = rest
			ns.Print("Whisper template set.")
		end
	elseif cmd == "unhide" then
		ns.hidden = {}
		ns.Invites.ClearSkipped()
		ns.Print("Hidden players are back, along with anyone who declined or didn't answer.")
		ns.RequestUpdate()
	elseif cmd == "reset" then
		local st = ns.db.settings
		for k in pairs(st) do st[k] = nil end
		ns.ApplyDefaults(st, ns.DEFAULTS)
		ns.MinimapButton.Refresh()
		ns.Print("Settings reset to defaults. Reload (/reload) to refresh the options page.")
		ns.RequestUpdate()
	elseif cmd == "verbose" then
		ns.debug = not ns.debug
		ns.Print("Verbose errors " .. (ns.debug and "on." or "off."))
	else
		for _, line in ipairs(HELP) do ns.Print(line) end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PARTY_LEADER_CHANGED")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
events:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
events:RegisterEvent("LFG_LIST_SEARCH_FAILED")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 == addonName then
			InitDB()
		elseif arg1 == BLIZZ or not hooked then
			TryHook()
		end
	elseif event == "PLAYER_LOGIN" then
		if not ns.db then InitDB() end
		local ok, err = pcall(ns.Options.Register)
		if not ok then ns.Debug("options: " .. tostring(err)) end
		TryHook() -- in case the Group Finder loaded before us
		local okMM, errMM = pcall(ns.MinimapButton.Refresh)
		if not okMM then ns.Debug("minimap button: " .. tostring(errMM)) end
		SLASH_PUGSMITH1 = "/pug"
		SLASH_PUGSMITH2 = "/pugsmith"
		SlashCmdList.PUGSMITH = Slash
		if not ns.db.seenIntro then
			ns.db.seenIntro = true
			ns.Print("Type /pug (or click the minimap button), pick a dungeon and click Make group. /pug help lists the commands.")
		end
		local okRoster = pcall(OnRoster, true)
		if not okRoster then ns.Debug("roster read failed") end
		-- Roles remembered from a group you have since left (logged out, disbanded).
		if C_Timer and C_Timer.After then
			C_Timer.After(5, function()
				if IsInGroup and not IsInGroup() then
					for key in pairs(ns.assumedRole) do
						if not ns.Invites.pending[key] then ns.assumedRole[key] = nil end
					end
				end
			end)
		end
	elseif event == "GROUP_ROSTER_UPDATE" then
		if ns.db then pcall(OnRoster) end
		ns.RequestUpdate()
	elseif event == "CHAT_MSG_SYSTEM" then
		local ok, err = pcall(ns.Invites.OnSystemMessage, arg1)
		if not ok then ns.Debug("system message: " .. tostring(err)) end
	elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
		ns.Auto.OnSearchResults()
		ns.RequestUpdate()
	elseif event == "LFG_LIST_SEARCH_FAILED" then
		ns.Auto.OnSearchFailed()
		ns.RequestUpdate()
	elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
		ns.Auto.OnActionBlocked(arg1)
	else
		ns.RequestUpdate()
	end
end)

ns._Slash = Slash -- for tests
ns._TryHook = TryHook
ns._OnRoster = OnRoster
