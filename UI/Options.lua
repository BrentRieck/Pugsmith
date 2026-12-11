-- Options page in the game's Settings (Options > AddOns > Pugsmith).
local _, ns = ...

local Options = {}
ns.Options = Options

local category

local function Changed()
	ns.RequestUpdate()
end

function Options.Register()
	if category then return true end
	if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterProxySetting) then return false end
	local layout
	category, layout = Settings.RegisterVerticalLayoutCategory("Pugsmith")
	if not category then return false end
	local Bool, Num = Settings.VarType.Boolean, Settings.VarType.Number
	-- Always read the live table: /pug reset may replace values.
	local function cfg() return ns.db.settings end

	local function section(name, tooltip)
		if layout and layout.AddInitializer and CreateSettingsListSectionHeaderInitializer then
			layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(name, tooltip))
		end
	end

	local function check(key, name, tooltip, get, set)
		local setting = Settings.RegisterProxySetting(category, "PUGSMITH_" .. key:upper(), Bool, name,
			ns.DEFAULTS[key] == true,
			get or function() return cfg()[key] == true end,
			set or function(value) cfg()[key] = value and true or false; Changed() end)
		Settings.CreateCheckbox(category, setting, tooltip)
	end

	local function slider(key, name, tooltip, minV, maxV, step, suffix)
		local setting = Settings.RegisterProxySetting(category, "PUGSMITH_" .. key:upper(), Num, name,
			ns.DEFAULTS[key],
			function() return cfg()[key] end,
			function(value) cfg()[key] = math.floor(value + 0.5); Changed() end)
		local opts = Settings.CreateSliderOptions(minV, maxV, step)
		if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin and MinimalSliderWithSteppersMixin.Label then
			opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
				return tostring(math.floor(v + 0.5)) .. (suffix or "")
			end)
		end
		Settings.CreateSlider(category, setting, opts, tooltip)
	end

	section("Display")
	check("showMinimap", "Show the minimap button", "Left-click opens the Pugsmith window. Drag it around the minimap.", nil,
		function(value) ns.db.settings.showMinimap = value and true or false; ns.MinimapButton.Refresh() end)
	check("showPanel", "Show the picks panel", "The panel beside the Group Finder's Browse tab.")
	check("showBadges", "Show scores on list rows", "A gold stripe marks each pick; other solo players show their score.")

	section("Make group")
	check("coreFirst", "Tank and healer first", "DPS invites wait until a tank or a healer has joined, so nobody sits in a group that never gets its tank.")
	check("confirmInvites", "Preview before inviting", "Make group shows who it would invite and waits for one more click. Use x on a pick to skip that player.")
	check("replacePrompt", "Offer a refill when someone leaves", "When a member leaves a group Pugsmith built, the window opens with a Replace button.")
	check("announceFull", "Post the line-up when the group is full", "Sends one line to party chat: the dungeon and who has which role.")
	check("flashTaskbar", "Flash the taskbar when it needs you", "When the group is full or a new search needs your click, the game's taskbar icon flashes.")
	check("autoWhisper", "Whisper players it invites", "Make group also sends your whisper template to each player it invites, so the invite isn't a surprise. Set the text with /pug whisper.")

	section("How much each factor counts", "100% is the default balance. 0% turns a factor off.")
	slider("weightLevel", "Level fit", "How close they are to the dungeon's level range (or your group's level).", 0, 200, 10, "%")
	slider("weightArmor", "Armor mix", "Bonus for an armor type your group lacks, minus for doubling up.", 0, 200, 10, "%")
	slider("weightClass", "Class mix", "Bonus for a new class, minus for duplicates.", 0, 200, 10, "%")
	slider("weightUtility", "Utility", "Dispels, crowd control, interrupts, buffs and summons your group lacks.", 0, 200, 10, "%")
	slider("weightWait", "Wait time", "Long-waiting players rise, more so when they fill a gap.", 0, 200, 10, "%")
	slider("weightSocial", "Friends, likes and zone", "Friends, guildmates, your liked list, past groupmates and players in your zone.", 0, 200, 10, "%")
	slider("weightListing", "Listing match", "Listed for your dungeon (plus), or only for others (minus).", 0, 200, 10, "%")

	section("Listing notes", "Players can write a note on their listing. If the game hides note text from addons, the two reserve options do nothing; /pug debug says which it is.")
	check("showNotes", "Show notes on picks", "Shows each pick's note in the window and in tooltips, so you can read it before inviting.")
	check("penaltyReserve", "Mark down notes that reserve loot", "Minus 15 for notes with words like reserve, resv, HR or SR.")
	check("skipReserve", "Never pick players who reserve loot", "Leaves them out entirely. Add your own words to leave out with /pug block word, word.")

	section("Penalties")
	check("penaltyNoXP", "No-XP risk", "Minus 15 when a player is more than 12 levels above the dungeon's lowest suggested level, since Forever then gives no XP for those mobs.")
	check("penaltyLoot", "Loot competition with you", "Minus 5 for players who want the same armor type and main stat as you.")
	check("penaltyOddRole", "Unusual role for the class", "Minus 8 when someone ticks a role their class doesn't normally play.")
	check("penaltyLeaver", "Leaver flag", "Minus 8 when the listing marks the player as a leaver.")
	check("carry", "Carry mode (this character)", "Turns off the no-XP penalty for runs where XP doesn't matter.",
		function() return ns.charDB.carry == true end,
		function(value) ns.charDB.carry = value and true or false; Changed() end)
	check("unknownAsDPS", "Count party members with no role as DPS", "When off, members with no role set and no remembered role don't fill a slot.")

	section("Raid role targets", "Used for 10- and 20-player raids. DPS fill the rest.")
	slider("raid10Tanks", "10-player: tanks", nil, 1, 4, 1)
	slider("raid10Healers", "10-player: healers", nil, 1, 5, 1)
	slider("raid20Tanks", "20-player: tanks", nil, 1, 6, 1)
	slider("raid20Healers", "20-player: healers", nil, 2, 8, 1)

	if Settings.RegisterAddOnCategory then Settings.RegisterAddOnCategory(category) end
	Options.category = category
	return true
end

function Options.Open()
	if not category then
		local ok = pcall(Options.Register)
		if not ok or not category then
			ns.Print("The options page isn't available; use /pug help for commands.")
			return
		end
	end
	local id = category.GetID and category:GetID()
	if Settings and Settings.OpenToCategory and id then
		pcall(Settings.OpenToCategory, id)
	end
end
