-- Auto: "Make group". Pick a dungeon in the Pugsmith window, click once, and this keeps
-- inviting the best fit for every open slot until the group is full.
--
-- What it does without you: scores the list, invites (tank and healer first if you
-- like), notices declines / no answers / "already in a group", invites the next best
-- player, converts to a raid for raid-size activities, and stops when the group is full.
--
-- What still needs a click: the search itself. The game only accepts C_LFGList.Search from
-- a mouse click or key press, so when the list runs dry or gets old the window asks for
-- "Search again" (also a key binding), plays a sound and flashes the taskbar.
local addonName, ns = ...

local Auto = {}
ns.Auto = Auto

Auto.STALE = 240          -- seconds a result list is trusted for new invites
Auto.TICK = 5             -- seconds between housekeeping passes while working
Auto.SEARCH_GAP = 4       -- minimum seconds between two searches (the server throttles)
Auto.SEARCH_TIMEOUT = 10  -- seconds to wait for an answer to a search
Auto.LEAVE_CHECK = 2      -- seconds before a missing member counts as gone

Auto.active = false
Auto.activity = nil       -- dungeon picked in the window (table from Read.ActivityFromID)
Auto.startedAt = nil      -- GetTime() when the running build started
Auto.searchAt = nil       -- GetTime() of our last search request
Auto.resultsAt = nil      -- GetTime() when results last arrived
Auto.waiting = false      -- a search is in flight
Auto.needSearch = false   -- the window should ask for "Search again"
Auto.awaitConfirm = nil   -- preview mode: number of invites waiting for your click
Auto.confirmed = false    -- preview mode: you clicked, send this batch
Auto.replace = nil        -- { name, role } of a member who left, while offering a refill
Auto.built = false        -- a build has run this session (replace offers need one)
Auto.sentThisBuild = 0
Auto.note = nil           -- status text for the window
Auto.searchBlocked = false

local ticking = false
local alerted = false

local function Now()
	return (GetTime and GetTime()) or 0
end

local function Cfg()
	return (ns.db and ns.db.settings) or ns.DEFAULTS
end

local function Sound()
	if not PlaySound then return end
	local id = (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960
	pcall(PlaySound, id)
end

local function Flash()
	if Cfg().flashTaskbar and FlashClientIcon then pcall(FlashClientIcon) end
end

-- One sound and taskbar flash per "needs you" moment, not one per pass.
local function Alert()
	if alerted then return end
	alerted = true
	Sound()
	Flash()
end

-- The dungeon the window is building for, while the window is open or a build is running.
function Auto.Target()
	if Auto.activity and (Auto.active or (ns.Window and ns.Window.IsShown())) then
		return Auto.activity
	end
	return nil
end

function Auto.SetActivity(a)
	if Auto.active and a and Auto.activity and a.id ~= Auto.activity.id then
		Auto.Stop("Stopped: you picked another dungeon.")
	end
	Auto.activity = a
	if ns.charDB then ns.charDB.activityID = a and a.id or nil end
	Auto.resultsAt = nil -- the old list was for another dungeon
	Auto.needSearch = false
	Auto.replace = nil
	Auto.note = nil
	ns.RequestUpdate()
end

local function Tick()
	if not (Auto.active or (ns.Window and ns.Window.IsShown())) then
		ticking = false
		return
	end
	if Auto.waiting and Auto.searchAt and Now() - Auto.searchAt > Auto.SEARCH_TIMEOUT then
		Auto.waiting = false
		if Auto.active then
			Auto.needSearch = true
			Auto.note = "The search got no answer. Click Search again."
			Alert()
		end
	end
	ns.RequestUpdate()
	C_Timer.After(Auto.TICK, Tick)
end

function Auto.EnsureTick()
	if ticking or not (C_Timer and C_Timer.After) then return end
	ticking = true
	C_Timer.After(Auto.TICK, Tick)
end

-- Starts a search for the picked dungeon. Must be reached from a click or key press.
-- Returns true if the request went out.
function Auto.Search()
	local a = Auto.activity
	if not a or Auto.searchBlocked then return false end
	if not (C_LFGList and C_LFGList.Search) or not a.categoryID then return false end
	local lang = C_LFGList.GetLanguageSearchFilter and ns.Try(C_LFGList.GetLanguageSearchFilter) or nil
	Auto.searchAt = Now()
	-- categoryID, filter, preferredFilters, languageFilter, crossFaction, advancedFilter, activityIDs
	local ok, err = pcall(C_LFGList.Search, a.categoryID, 0, 0, lang, nil, nil, { a.id })
	if not ok then
		ns.Debug("search: " .. tostring(err))
		return false
	end
	-- A refused call doesn't raise: the client reports it through an event during the call.
	if Auto.searchBlocked then return false end
	Auto.waiting = true
	alerted = false
	return true
end

local FALLBACK = "Pugsmith couldn't start the search itself. Open the Group Finder's Browse tab, "
	.. "pick the dungeon and press Refresh: invites still go out from here."

local function DoSearch()
	if Auto.searchAt and Now() - Auto.searchAt < Auto.SEARCH_GAP then
		if Auto.waiting then Auto.note = "Searching..." end
		return
	end
	Auto.needSearch = false
	Auto.awaitConfirm = nil
	Auto.confirmed = false
	if Auto.Search() then
		Auto.note = "Searching..."
	else
		Auto.note = FALLBACK
	end
	ns.RequestUpdate()
end

function Auto.Stop(msg, done)
	local was = Auto.active
	Auto.active = false
	Auto.waiting = false
	Auto.needSearch = false
	Auto.awaitConfirm = nil
	Auto.confirmed = false
	Auto.note = (not done) and msg or nil -- a full group already says so in the window
	if was and msg then ns.Print(msg) end
	if was and done then
		Sound()
		Flash()
	end
	if ns.MinimapButton then ns.MinimapButton.Refresh() end
	ns.RequestUpdate()
end

local function OpenSlots(need)
	local open = 0
	for _, r in ipairs(ns.ROLES) do open = open + (need[r] or 0) end
	return open
end

function Auto.Start()
	local a = Auto.activity
	if not a then
		ns.Print("Pick a dungeon in the Pugsmith window first (/pug).")
		return
	end
	if ns.Read.InLockdown() then
		ns.Print("Chat lockdown is hiding the list right now. Try again when it lifts.")
		return
	end
	if not ns.Read.CanInvite() then
		ns.Print("You need to lead or assist the group to invite.")
		return
	end
	Auto.active = true
	local need = ns.Score.Need(ns.Read.Context())
	if OpenSlots(need) == 0 then
		Auto.active = false
		Auto.replace = nil
		Auto.note = ns.Invites.PendingCount() > 0 and "Every open slot has an invite out." or "Your group is full."
		ns.Print(Auto.note)
		ns.RequestUpdate()
		return
	end
	Auto.built = true
	Auto.replace = nil
	Auto.startedAt = Now()
	Auto.sentThisBuild = 0
	Auto.awaitConfirm = nil
	Auto.confirmed = false
	ns.Print(("Building a group for %s. Need: %s."):format(a.name or a.short or "your dungeon", ns.Panel.NeedText(need)))
	Auto.EnsureTick()
	DoSearch()
end

-- Group full and you lead it: the main button turns into a ready check.
function Auto.CanReadyCheck()
	return (IsInGroup and IsInGroup() and DoReadyCheck and ns.Read.CanInvite()) and true or false
end

-- The main button and the key binding.
--   not running: start (or ready check when the group is already full)
--   running:     confirm the previewed invites, else search again (Shift always searches)
function Auto.Press(forceSearch)
	if Auto.active then
		if Auto.awaitConfirm and not forceSearch then
			Auto.confirmed = true
			ns.RequestUpdate()
		else
			DoSearch()
		end
		return
	end
	if Auto.activity and not ns.Read.InLockdown() then
		local need = ns.Score.Need(ns.Read.Context())
		if OpenSlots(need) == 0 and ns.Invites.PendingCount() == 0 and Auto.CanReadyCheck() then
			pcall(DoReadyCheck)
			return
		end
	end
	Auto.Start()
end

-- "Deadmines group ready. Tank: A. Healer: B. DPS: C, D, E." for party chat.
local function Announce(ctx)
	if not Cfg().announceFull or Auto.sentThisBuild == 0 then return end
	if not (IsInGroup and IsInGroup()) then return end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if type(send) ~= "function" then return end
	local a = Auto.activity
	local name = a and (a.name or a.short) or "Group"
	local text
	local members = {}
	for _, m in ipairs(ctx.party or {}) do
		if not m.pending then members[#members + 1] = m end
	end
	if #members <= 5 then
		local bits = {}
		for _, r in ipairs(ns.ROLES) do
			local names = {}
			for _, m in ipairs(members) do
				if ns.Score.RoleOf(m, ctx.cfg) == r then
					names[#names + 1] = (type(m.name) == "string" and m.name:match("^([^%-]+)")) or "?"
				end
			end
			if #names > 0 then bits[#bits + 1] = ("%s: %s"):format(ns.ROLE_LABEL[r] or r, table.concat(names, ", ")) end
		end
		text = ("%s group ready. %s."):format(name, table.concat(bits, ". "))
	else
		text = ("%s group ready (%d players)."):format(name, #members)
	end
	if #text > 250 then text = text:sub(1, 250) end
	pcall(send, text, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
end

-- Core-first: DPS invites wait until a tank or a healer is actually in the group.
local function HoldDPS(ctx)
	if not Cfg().coreFirst then return false end
	for _, m in ipairs(ctx.party or {}) do
		if not m.pending and (m.role == "TANK" or m.role == "HEALER") then return false end
	end
	return true
end
Auto._HoldDPS = HoldDPS

-- Called from Core's update after scoring. Sends whatever invites the open slots allow.
function Auto.AfterUpdate(result, ctx)
	if not Auto.active then
		-- A refill offer ends when the group is whole again or has fallen apart.
		if Auto.replace and type(result) == "table" then
			if OpenSlots(result.need) == 0 or not (IsInGroup and IsInGroup()) then
				Auto.replace = nil
				Auto.note = nil
			end
		end
		return
	end
	if result == "locked" then
		Auto.note = "Paused: chat lockdown is hiding the list. It carries on when that lifts."
		return
	end
	if type(result) ~= "table" then return end
	if not ns.Read.CanInvite() then
		Auto.Stop("Stopped: you no longer lead or assist the group.")
		return
	end
	local open = OpenSlots(result.need)
	local pendingN = ns.Invites.PendingCount()
	if open == 0 and pendingN == 0 then
		local a = Auto.activity
		Announce(ctx)
		Auto.Stop(("Your group for %s is full."):format(a and (a.name or a.short) or "the dungeon"), true)
		return
	end
	-- Raid-size activity: a party stops at 5, so convert once there is someone to convert with.
	if (result.size or 5) > 5 and IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid())
		and UnitIsGroupLeader and UnitIsGroupLeader("player") and C_PartyInfo and C_PartyInfo.ConvertToRaid then
		pcall(C_PartyInfo.ConvertToRaid)
	end
	if open == 0 then
		Auto.needSearch = false
		Auto.awaitConfirm = nil
		Auto.note = nil -- every slot has an invite out; the window shows who
		return
	end
	if Auto.waiting then return end
	local fresh = Auto.resultsAt and (Now() - Auto.resultsAt) <= Auto.STALE
	if not fresh then
		Auto.needSearch = true
		Auto.awaitConfirm = nil
		if Auto.note ~= FALLBACK then
			Auto.note = Auto.resultsAt and "The list is a few minutes old. Click Search again for fresh players."
				or "Click Search again to load the list."
		end
		Alert()
		return
	end

	local hold = HoldDPS(ctx)
	local sendable = ns.Invites.Sendable(result, hold)

	-- Preview mode: show the batch and wait for one click.
	if Cfg().confirmInvites and sendable > 0 and not Auto.confirmed then
		Auto.awaitConfirm = sendable
		Auto.needSearch = false
		Auto.note = "Preview: check the picks (x skips one), then click Invite."
		Alert()
		return
	end
	Auto.awaitConfirm = nil
	Auto.confirmed = false

	local sent = sendable > 0 and ns.Invites.InviteAll(result, ctx, true, hold) or 0
	if sent > 0 then
		Auto.sentThisBuild = Auto.sentThisBuild + sent
		Auto.needSearch = false
		Auto.note = nil
		alerted = false
		return
	end

	-- Nothing went out. Say why.
	local missing, heldDPS = {}, 0
	for _, p in ipairs(result.picks) do
		if not p.cand then
			if not (hold and p.role == "DAMAGER") then
				local label = ns.ROLE_LABEL[p.role] or p.role
				if not missing[label] then
					missing[label] = true
					missing[#missing + 1] = label
				end
			end
		elseif hold and p.role == "DAMAGER" then
			heldDPS = heldDPS + 1
		end
	end
	if #missing > 0 then
		Auto.needSearch = true
		Auto.note = ("Nobody left to ask for: %s. Click Search again in a bit."):format(table.concat(missing, ", "))
		Alert()
	elseif hold and pendingN > 0 then
		Auto.needSearch = false
		Auto.note = "DPS invites go out once a tank or healer joins."
	elseif sendable > 0 and ns.Invites.RateLimited() then
		Auto.note = "Pacing invites. More go out in a few seconds."
	end
end

-- A member left (Core calls this once the roster has settled). Offers a one-click refill.
function Auto.OnMemberLeft(name, role)
	if Auto.active or not Auto.built or not Auto.activity then return end
	if not Cfg().replacePrompt then return end
	if not (IsInGroup and IsInGroup()) or not ns.Read.CanInvite() then return end
	Auto.replace = { name = name, role = role }
	local short = (type(name) == "string" and name:match("^([^%-]+)")) or "Someone"
	Auto.note = ("%s%s left. Click Replace to find another."):format(short, role and (" (" .. (ns.ROLE_LABEL[role] or role) .. ")") or "")
	alerted = false
	Alert()
	if ns.Window then ns.Window.Show() end
	ns.RequestUpdate()
end

-- Events (Core forwards them).
function Auto.OnSearchResults()
	Auto.resultsAt = Now()
	Auto.waiting = false
	if Auto.active and Auto.note == "Searching..." then Auto.note = nil end
end

function Auto.OnSearchFailed()
	if not Auto.waiting then return end
	Auto.waiting = false
	if Auto.active then
		Auto.needSearch = true
		Auto.note = "The search failed (too many in a row?). Click Search again in a few seconds."
		Alert()
	end
end

-- The client refused our own search: fall back to Blizzard's Refresh for this session.
function Auto.OnActionBlocked(who)
	if who ~= addonName then return end
	if not Auto.searchAt or Now() - Auto.searchAt > 1 then return end
	Auto.searchBlocked = true
	Auto.waiting = false
	Auto.note = FALLBACK
	ns.Print(FALLBACK)
	ns.RequestUpdate()
end

-- Key bindings.
_G.BINDING_NAME_PUGSMITH_MAKE = "Make group / Search again"
_G.BINDING_NAME_PUGSMITH_WINDOW = "Show or hide the window"
_G.Pugsmith_Make = function() Auto.Press() end
_G.Pugsmith_Window = function() if ns.Window then ns.Window.Toggle() end end
