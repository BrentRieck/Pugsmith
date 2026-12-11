-- Invites: sends invites, tracks the ones still waiting for an answer, and keeps the
-- fill statistics.
--
-- A pending invite counts as a filled slot (Read.Context adds it to the party), so the
-- next pick only covers slots nobody has been asked for yet. A slot opens again when the
-- player declines, the invite runs out, or it can't reach them. Players who said no (or
-- never answered) are left alone for SKIP_COOLDOWN before they can be picked again.
local addonName, ns = ...

local Invites = {}
ns.Invites = Invites

Invites.TIMEOUT = 75          -- seconds before an unanswered invite counts as expired (the game's own prompt lasts 60)
Invites.SKIP_COOLDOWN = 1200  -- seconds a player who declined / didn't answer is left alone
Invites.RATE_COUNT = 10       -- at most this many invites ...
Invites.RATE_WINDOW = 30      -- ... per this many seconds
Invites.SLOW_COUNT = 30       -- and at most this many ...
Invites.SLOW_WINDOW = 300     -- ... per this many seconds
Invites.FILL_SAMPLES = 20     -- fill times remembered per role

Invites.pending = {}          -- key -> { name, key, role, class, level, t, slotAt }
Invites.skipped = {}          -- key -> reason text
Invites.skippedAt = {}        -- key -> GetTime() when skipped

local sentTimes = {}

local function Now()
	return (GetTime and GetTime()) or 0
end

local function ShortName(name)
	if type(name) ~= "string" then return "?" end
	return name:match("^([^%-]+)") or name
end

-- System messages, built from the client's own format strings so they match its text.
local function Pattern(fmt, fallback)
	if type(fmt) ~= "string" or fmt == "" then fmt = fallback end
	local p = fmt:gsub("([%%%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
	p = p:gsub("%%%%%d+%%%$s", "(.+)") -- positional form (%1$s) used by some locales
	p = p:gsub("%%%%s", "(.+)")
	return "^" .. p .. "$"
end

local patterns
local function Patterns()
	if patterns then return patterns end
	patterns = {
		{ kind = "sent", pat = Pattern(_G.ERR_INVITE_PLAYER_S, "You have invited %s to join your group.") },
		{ kind = "declined", pat = Pattern(_G.ERR_DECLINE_GROUP_S, "%s declines your group invitation.") },
		{ kind = "busy", pat = Pattern(_G.ERR_ALREADY_IN_GROUP_S, "%s is already in a group.") },
		{ kind = "missing", pat = Pattern(_G.ERR_BAD_PLAYER_NAME_S, "Cannot find player '%s'.") },
		{ kind = "joined", pat = Pattern(_G.ERR_JOINED_GROUP_S, "%s joins the party.") },
		{ kind = "joined", pat = Pattern(_G.ERR_RAID_MEMBER_ADDED_S, "%s has joined the raid group.") },
	}
	return patterns
end
Invites._Patterns = Patterns -- for tests

local SKIP_TEXT = {
	declined = "declined your invite",
	busy = "already in a group",
	missing = "couldn't be found",
	expired = "didn't answer your invite",
	left = "left your group",
}

-- Statistics ------------------------------------------------------------------------

local function Stats()
	local db = ns.db
	if not db then return nil end
	local s = db.stats
	if type(s) ~= "table" then
		s = {}
		db.stats = s
	end
	s.sent = s.sent or 0
	s.joined = s.joined or 0
	s.declined = s.declined or 0
	s.expired = s.expired or 0
	s.unavailable = s.unavailable or 0
	if type(s.fill) ~= "table" then s.fill = {} end
	for _, r in ipairs(ns.ROLES) do
		if type(s.fill[r]) ~= "table" then s.fill[r] = {} end
	end
	return s
end

local function Count(field)
	local s = Stats()
	if s then s[field] = (s[field] or 0) + 1 end
end

local function Median(list)
	local n = #list
	if n == 0 then return nil end
	local copy = {}
	for i = 1, n do copy[i] = list[i] end
	table.sort(copy)
	if n % 2 == 1 then return copy[(n + 1) / 2] end
	return (copy[n / 2] + copy[n / 2 + 1]) / 2
end
Invites._Median = Median

local function Duration(sec)
	if sec < 90 then return ("%ds"):format(math.floor(sec + 0.5)) end
	return ("%d min"):format(math.floor(sec / 60 + 0.5))
end

-- One line for the window, or nil while there is too little to go on.
function Invites.StatsText()
	local s = Stats()
	if not s then return nil end
	local bits = {}
	for _, r in ipairs(ns.ROLES) do
		local list = s.fill[r]
		if #list >= 3 then
			bits[#bits + 1] = ("%s ~%s"):format((ns.ROLE_LABEL[r] or r):lower(), Duration(Median(list)))
		end
	end
	local answered = s.joined + s.declined + s.expired
	local out = {}
	if #bits > 0 then out[#out + 1] = "Lately to fill: " .. table.concat(bits, ", ") end
	if answered >= 5 then out[#out + 1] = ("%d%% of invites accepted"):format(math.floor(100 * s.joined / answered + 0.5)) end
	if #out == 0 then return nil end
	return table.concat(out, ". ") .. "."
end

-- /pug stats
function Invites.PrintStats()
	local s = Stats()
	if not s then return end
	ns.Print(("Invites sent: %d. Joined: %d. Declined: %d. No answer: %d. Couldn't be invited: %d."):format(
		s.sent, s.joined, s.declined, s.expired, s.unavailable))
	for _, r in ipairs(ns.ROLES) do
		local list = s.fill[r]
		if #list > 0 then
			ns.Print(("%s: usually filled in %s (last %d)."):format(ns.ROLE_LABEL[r] or r, Duration(Median(list)), #list))
		else
			ns.Print(("%s: no fill times yet."):format(ns.ROLE_LABEL[r] or r))
		end
	end
end

function Invites.ResetStats()
	if ns.db then ns.db.stats = nil end
	Stats()
end

-- Pending / skipped bookkeeping -------------------------------------------------------

local function Skip(key, kind)
	Invites.skipped[key] = SKIP_TEXT[kind] or kind
	Invites.skippedAt[key] = Now()
end
Invites.Skip = Skip

local function Joined(key)
	local p = Invites.pending[key]
	if not p then return end
	Invites.pending[key] = nil
	Count("joined")
	local s = Stats()
	if s and p.role and s.fill[p.role] and p.slotAt then
		local list = s.fill[p.role]
		list[#list + 1] = math.max(0, math.floor(Now() - p.slotAt + 0.5))
		while #list > Invites.FILL_SAMPLES do table.remove(list, 1) end
	end
end

-- Drops invites that ran out and lets cooled-down players back in. Returns true if any
-- invite expired.
function Invites.Expire()
	local now = Now()
	local changed = false
	for key, p in pairs(Invites.pending) do
		if now - p.t >= Invites.TIMEOUT then
			Invites.pending[key] = nil
			Skip(key, "expired")
			Count("expired")
			ns.Print(("%s didn't answer. Their %s slot is open again."):format(ShortName(p.name), ns.ROLE_LABEL[p.role] or "group"))
			changed = true
		end
	end
	for key, t in pairs(Invites.skippedAt) do
		if now - t >= Invites.SKIP_COOLDOWN then
			Invites.skippedAt[key] = nil
			Invites.skipped[key] = nil
		end
	end
	return changed
end

-- Pending invites as party members (role set), for scoring. Anyone already in the
-- party has joined, so they leave the pending list.
function Invites.AsMembers(party)
	Invites.Expire()
	local inParty = {}
	for _, m in ipairs(party or {}) do
		if m.key then inParty[m.key] = true end
	end
	local out = {}
	local joined
	for key, p in pairs(Invites.pending) do
		if inParty[key] then
			joined = joined or {}
			joined[#joined + 1] = key
		else
			out[#out + 1] = { name = p.name, key = key, class = p.class, level = p.level, role = p.role, pending = true }
		end
	end
	if joined then
		for _, key in ipairs(joined) do Joined(key) end
	end
	table.sort(out, function(a, b) return a.key < b.key end)
	return out
end

function Invites.PendingCount()
	local n = 0
	for _ in pairs(Invites.pending) do n = n + 1 end
	return n
end

-- One line for the panel: who has an invite out.
function Invites.PendingText()
	local list = {}
	for _, p in pairs(Invites.pending) do list[#list + 1] = p end
	if #list == 0 then return nil end
	table.sort(list, function(a, b) return a.t < b.t end)
	local bits = {}
	for _, p in ipairs(list) do
		bits[#bits + 1] = ("%s (%s)"):format(ShortName(p.name), ns.ROLE_LABEL[p.role] or "?")
	end
	return "Waiting on: " .. table.concat(bits, ", ")
end

-- Sending -----------------------------------------------------------------------------

-- Whisper sent along with an invite from Make group (off unless the option is ticked).
local function AutoWhisper(cand, role)
	local text = ns.Panel.WhisperText(role)
	if text == "" then return end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if type(send) == "function" then pcall(send, text, "WHISPER", nil, cand.name) end
end

-- True while another invite would go over the rate limit.
local function RateLimited()
	local now = Now()
	local fast, slow = 0, 0
	for i = #sentTimes, 1, -1 do
		local age = now - sentTimes[i]
		if age > Invites.SLOW_WINDOW then
			table.remove(sentTimes, i)
		else
			slow = slow + 1
			if age <= Invites.RATE_WINDOW then fast = fast + 1 end
		end
	end
	return fast >= Invites.RATE_COUNT or slow >= Invites.SLOW_COUNT
end
Invites.RateLimited = RateLimited

-- Sends one invite. Returns true if the call went out.
function Invites.Send(cand, role, quiet, auto)
	if not cand or not cand.name then return false end
	if not ns.Read.CanInvite() then
		if not quiet then ns.Print("You need to lead or assist the group to invite.") end
		return false
	end
	local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
	if type(invite) ~= "function" then
		if not quiet then ns.Print("Invite isn't available in this client.") end
		return false
	end
	local ok, err = pcall(invite, cand.name)
	if not ok then
		ns.Print("Invite failed: " .. tostring(err))
		return false
	end
	local now = Now()
	sentTimes[#sentTimes + 1] = now
	Count("sent")
	local key = cand.key or ns.Key(cand.name)
	if key then
		ns.assumedRole[key] = role
		ns.invited[key] = now
		local slotAt = (ns.Auto and ns.Auto.active and ns.Auto.startedAt) or now
		Invites.pending[key] = { name = cand.name, key = key, role = role, class = cand.class, level = cand.level, t = now, slotAt = slotAt }
		Invites.skipped[key] = nil
		Invites.skippedAt[key] = nil
	end
	if auto and ns.db and ns.db.settings.autoWhisper then AutoWhisper(cand, role) end
	if not quiet then
		ns.Print(("Invited %s as %s."):format(ns.Panel.Colored(ShortName(cand.name), cand.class), ns.ROLE_LABEL[role] or role))
	end
	if C_Timer and C_Timer.After then
		C_Timer.After(Invites.TIMEOUT + 1, ns.RequestUpdate)
	end
	ns.RequestUpdate()
	return true
end

-- Room left in a party (a party holds 5; raids need converting first).
local function PartyRoom(ctx)
	if IsInRaid and IsInRaid() then return 40 - #(ctx.party or {}) end
	return 5 - #(ctx.party or {})
end

-- Picks InviteAll would send right now: has a player, and isn't a DPS pick being held.
function Invites.Sendable(result, holdDPS)
	local n = 0
	if type(result) ~= "table" then return 0 end
	for _, p in ipairs(result.picks or {}) do
		if p.cand and not (holdDPS and p.role == "DAMAGER") then n = n + 1 end
	end
	return n
end

-- Invites the top pick for every open slot in a Score.Run result. With holdDPS, DPS
-- picks are left for later. Returns how many invites went out.
function Invites.InviteAll(result, ctx, auto, holdDPS)
	if type(result) ~= "table" then return 0 end
	local room = PartyRoom(ctx or {})
	local sent, names = 0, {}
	for _, p in ipairs(result.picks or {}) do
		if p.cand and not (holdDPS and p.role == "DAMAGER") and sent < room and not RateLimited() then
			if Invites.Send(p.cand, p.role, true, auto) then
				sent = sent + 1
				names[#names + 1] = ("%s (%s)"):format(ns.Panel.Colored(ShortName(p.cand.name), p.cand.class), ns.ROLE_LABEL[p.role] or p.role)
			end
		end
	end
	if sent > 0 then
		ns.Print("Invited " .. table.concat(names, ", ") .. ".")
	end
	return sent
end

-- The picks panel's button and its key binding: build a group for the dungeon the
-- Browse tab (or your listing) points at. Same engine as the window's Make group.
function Invites.FindAndInvite()
	local auto = ns.Auto
	if auto.active then
		auto.Press()
		return
	end
	local a = auto.activity
	if not (ns.Window and ns.Window.IsShown()) then
		a = ns.Read.Target() or a
	end
	if not a then
		ns.Print("Pick a dungeon first: type /pug, or filter the Group Finder's Browse tab to one dungeon.")
		return
	end
	if not auto.activity or auto.activity.id ~= a.id then auto.SetActivity(a) end
	auto.Start()
end

-- Events (Core forwards them).
function Invites.OnSystemMessage(msg)
	msg = ns.S(msg)
	if type(msg) ~= "string" then return end
	for _, entry in ipairs(Patterns()) do
		local name = msg:match(entry.pat)
		if name then
			local key = ns.Key(name)
			if not key then return end
			local p = Invites.pending[key]
			if entry.kind == "sent" then
				-- An invite sent another way (Blizzard's button, /invite): track it too when
				-- their listing shows a single role.
				if not p then
					local c = ns.lastSeen[key]
					local only, n = nil, 0
					if c and c.roles then
						for _, r in ipairs(ns.ROLES) do
							if c.roles[r] then only, n = r, n + 1 end
						end
					end
					if n == 1 then
						ns.assumedRole[key] = only
						Invites.pending[key] = { name = name, key = key, role = only, class = c.class, level = c.level, t = Now() }
						ns.RequestUpdate()
					end
				end
			elseif entry.kind == "joined" then
				Joined(key)
				ns.RequestUpdate()
			else
				Invites.pending[key] = nil
				Skip(key, entry.kind)
				if p then
					Count(entry.kind == "declined" and "declined" or "unavailable")
					ns.Print(("%s %s. Their %s slot is open again."):format(ShortName(p.name), SKIP_TEXT[entry.kind], ns.ROLE_LABEL[p.role] or "group"))
				end
				ns.RequestUpdate()
			end
			return
		end
	end
end

function Invites.ClearSkipped()
	Invites.skipped = {}
	Invites.skippedAt = {}
end

-- Key binding labels and the function the binding calls.
_G.BINDING_HEADER_PUGSMITH = "Pugsmith"
_G.BINDING_NAME_PUGSMITH_FIND = "Build for the Group Finder's dungeon"
_G.Pugsmith_FindAndInvite = function() Invites.FindAndInvite() end
