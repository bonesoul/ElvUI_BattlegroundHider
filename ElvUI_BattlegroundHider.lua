--[[
	ElvUI_BattlegroundHider

	Hides ElvUI's party / raid1 / raid2 / raid3 group headers while the player is
	inside a battleground (instance type "pvp") and gives them back afterwards.
	Optionally (off by default, /bghider arena) it does the same inside arenas.

	How it works (see ElvUI/Game/Shared/Modules/UnitFrames/UnitFrames.lua):

	  ElvUI drives each group header's visibility with
	      RegisterStateDriver(Header, 'visibility', db.visibility)
	  inside UF:CreateAndUpdateHeaderGroup (and again in UF:HeaderConfig when the
	  config-mode preview is turned off).

	  This addon never writes to the ElvUI profile. Inside a battleground it
	  registers its own driver on the same header:
	      RegisterStateDriver(Header, 'visibility', 'hide')
	  and post-hooks the two ElvUI functions above so the override is re-applied
	  whenever ElvUI re-registers its own driver (profile change, options change,
	  Update_AllFrames, config mode, ...). Leaving the battleground re-registers
	  the driver with whatever string the *current* ElvUI profile holds.

	  Because nothing persistent is changed, /reload, disconnects, crashes,
	  logging out inside a battleground, profile switches and disabling or
	  uninstalling this addon can never leave "hide" stuck in the profile.
]]

local ADDON_NAME = ...

local _G = _G
local pairs, ipairs, type, tostring, pcall = pairs, ipairs, type, tostring, pcall
local format, strlower, strtrim = string.format, string.lower, strtrim

local IsInInstance = IsInInstance
local InCombatLockdown = InCombatLockdown
local RegisterStateDriver = RegisterStateDriver
local hooksecurefunc = hooksecurefunc
local C_Timer = C_Timer

local GROUPS = { 'party', 'raid1', 'raid2', 'raid3' }
local TRACKED = {}
for _, group in ipairs(GROUPS) do TRACKED[group] = true end

local HIDE = 'hide'
local RECHECK_DELAY = 1.5 -- one debounced re-check after zone transitions
local PREFIX = '|cff1784d1BG Hider:|r '

local defaults = { enabled = true, arena = false, debug = false }

local db -- ElvUI_BattlegroundHiderDB
local E, UF -- ElvUI engine and its UnitFrames module
local hooked = false
local overridden = {} -- [group] = true while our 'hide' driver is the active one
local pendingCombat = false -- a change was blocked by combat, retry on PLAYER_REGEN_ENABLED
local recheckToken = 0
local staleWarned = false

local frame = CreateFrame('Frame')

-- ---------------------------------------------------------------------------
-- Output
-- ---------------------------------------------------------------------------

local function Print(msg, ...)
	if select('#', ...) > 0 then msg = format(msg, ...) end
	print(PREFIX .. msg)
end

local function Debug(msg, ...)
	if db and db.debug then
		if select('#', ...) > 0 then msg = format(msg, ...) end
		print(PREFIX .. '|cff888888[debug]|r ' .. msg)
	end
end

local function YesNo(value)
	return value and '|cff40ff40yes|r' or '|cffff4040no|r'
end

-- ---------------------------------------------------------------------------
-- State helpers
-- ---------------------------------------------------------------------------

local function GetInstanceType()
	local inInstance, instanceType = IsInInstance()
	return instanceType or 'none', inInstance and true or false
end

local function InBattleground()
	local instanceType = GetInstanceType()
	return instanceType == 'pvp'
end

local function GetAddonVersion(name)
	local getter = (_G.C_AddOns and _G.C_AddOns.GetAddOnMetadata) or _G.GetAddOnMetadata
	local ok, version = pcall(getter, name, 'Version')
	return (ok and version) or 'unknown'
end

-- True once ElvUI's unit frame module is usable (enabled and its profile is loaded).
local function ElvUIReady()
	if not (E and UF) then return false end
	if not (E.private and E.private.unitframe and E.private.unitframe.enable) then return false end
	return UF.db and UF.db.units and true or false
end

local function GetProfileName()
	if E and E.data and E.data.GetCurrentProfile then
		local ok, name = pcall(E.data.GetCurrentProfile, E.data)
		if ok and name then return name end
	end
	return 'unknown'
end

-- Battlegrounds always count; arenas only when the user opted in.
local function InHideZone()
	local instanceType = GetInstanceType()
	return instanceType == 'pvp' or (instanceType == 'arena' and db and db.arena) or false
end

local function ShouldHide()
	return db and db.enabled and InHideZone() or false
end

-- ---------------------------------------------------------------------------
-- Core: apply / remove the runtime override for one group
-- ---------------------------------------------------------------------------

-- Returns false when the change had to be deferred because of combat lockdown.
local function ReconcileGroup(group, wantHide)
	local header = UF[group]
	local unitDB = UF.db.units[group]
	if not (header and unitDB) then return true end

	-- ElvUI's config-mode preview owns the driver while it is forced; ElvUI
	-- re-registers it through UF:HeaderConfig (hooked) when the preview ends.
	if header.isForced then
		overridden[group] = nil
		return true
	end

	-- A disabled group has no state driver at all and is hidden by ElvUI itself.
	if not unitDB.enable then
		overridden[group] = nil
		return true
	end

	if wantHide then
		if overridden[group] then return true end
		if InCombatLockdown() then return false end

		RegisterStateDriver(header, 'visibility', HIDE)
		overridden[group] = true
		Debug('%s: hidden (profile visibility untouched: "%s")', group, tostring(unitDB.visibility))
	elseif overridden[group] then
		if InCombatLockdown() then return false end

		-- hand the header back to exactly what the active ElvUI profile says
		RegisterStateDriver(header, 'visibility', unitDB.visibility)
		overridden[group] = nil
		Debug('%s: restored to "%s"', group, tostring(unitDB.visibility))
	end

	return true
end

local function Reconcile(reason)
	if not ElvUIReady() then
		Debug('reconcile (%s): ElvUI unit frames not available', tostring(reason))
		return
	end

	local wantHide = ShouldHide()
	local blocked = false

	for _, group in ipairs(GROUPS) do
		if not ReconcileGroup(group, wantHide) then
			blocked = true
		end
	end

	pendingCombat = blocked
	Debug('reconcile (%s): instance=%s hide=%s%s', tostring(reason), GetInstanceType(), tostring(wantHide),
		blocked and ' -> in combat, deferred until combat ends' or '')
end

-- One debounced, bounded re-check: instance info can lag a little behind the
-- zone events. The instance type is evaluated again when the timer fires.
local function ScheduleRecheck()
	recheckToken = recheckToken + 1
	local token = recheckToken

	C_Timer.After(RECHECK_DELAY, function()
		if token == recheckToken then
			Reconcile('delayed recheck')
		end
	end)
end

-- ---------------------------------------------------------------------------
-- ElvUI hooks: ElvUI just re-registered its own driver, so ours is gone
-- ---------------------------------------------------------------------------

local function AfterElvUIRegistered(group, source)
	if not TRACKED[group] then return end

	overridden[group] = nil

	if not ElvUIReady() or not ShouldHide() then return end

	if not ReconcileGroup(group, true) then
		pendingCombat = true
		Debug('%s: %s ran in combat, deferred', group, source)
	end
end

local function InstallHooks()
	if hooked or not UF then return end
	hooked = true

	-- every header create / update / profile refresh funnels through here
	hooksecurefunc(UF, 'CreateAndUpdateHeaderGroup', function(_, group)
		AfterElvUIRegistered(group, 'CreateAndUpdateHeaderGroup')
	end)

	-- leaving config mode (also forced by ElvUI on PLAYER_REGEN_DISABLED)
	-- re-registers header.db.visibility directly
	if type(UF.HeaderConfig) == 'function' then
		hooksecurefunc(UF, 'HeaderConfig', function(_, header, configMode)
			if configMode or not header or not header.groupName then return end
			if header.isForced then return end -- ElvUI bailed out (combat), nothing changed

			AfterElvUIRegistered(header.groupName, 'HeaderConfig')
		end)
	end
end

-- ---------------------------------------------------------------------------
-- Stale "hide" left in the profile by other addons (e.g. Eltruism)
-- ---------------------------------------------------------------------------

-- This addon never stores "hide" in the profile, so a literal "hide" found
-- there was either put there on purpose or left behind by another addon.
local function FindStale()
	local stale = {}
	if not ElvUIReady() then return stale end

	for _, group in ipairs(GROUPS) do
		local unitDB = UF.db.units[group]
		if unitDB and type(unitDB.visibility) == 'string' and strlower(strtrim(unitDB.visibility)) == HIDE then
			stale[#stale + 1] = group
		end
	end

	return stale
end

local function DefaultVisibility(group)
	local P = _G.ElvUI and _G.ElvUI[4] -- ElvUI's profile defaults table (E, L, V, P, G)
	local units = P and P.unitframe and P.unitframe.units
	return units and units[group] and units[group].visibility
end

local function WarnStale()
	if staleWarned then return end

	local stale = FindStale()
	if #stale == 0 then return end
	staleWarned = true

	Print('|cffffd200Warning:|r ElvUI profile "%s" has visibility set to "hide" for: %s.', GetProfileName(), table.concat(stale, ', '))
	Print('These frames will stay hidden everywhere, not only in battlegrounds. This is usually left over from Eltruism\'s battleground option.')
	Print('Type |cffffd200/bghider repair|r to review a fix. Nothing is changed automatically.')
end

local function Repair(confirm)
	if not ElvUIReady() then
		Print('ElvUI unit frames are not available.')
		return
	end

	local stale = FindStale()
	if #stale == 0 then
		Print('No stale "hide" visibility found in ElvUI profile "%s". Nothing to repair.', GetProfileName())
		return
	end

	if not confirm then
		Print('ElvUI profile "%s" - these would be reset to the ElvUI default:', GetProfileName())
		for _, group in ipairs(stale) do
			Print('  %s: "hide" -> "%s"', group, tostring(DefaultVisibility(group)))
		end
		Print('Type |cffffd200/bghider repair confirm|r to apply. Only these %d value(s) are changed. If you use custom conditions, set them yourself in /ec > UnitFrames > Group Units instead.', #stale)
		return
	end

	if InCombatLockdown() then
		Print('Cannot repair during combat. Try again after combat.')
		return
	end

	for _, group in ipairs(stale) do
		local default = DefaultVisibility(group)
		if type(default) == 'string' then
			UF.db.units[group].visibility = default
			Print('%s visibility reset to "%s"', group, default)

			-- narrow refresh of just this header; our hook re-applies the override if needed
			UF:CreateAndUpdateHeaderGroup(group, nil, nil, nil, true)
		else
			Print('%s: could not read the ElvUI default, left unchanged.', group)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Slash commands
-- ---------------------------------------------------------------------------

local function PrintHelp()
	Print('commands:')
	print('  |cffffd200/bghider on|r - enable automatic hiding in battlegrounds')
	print('  |cffffd200/bghider off|r - disable automatic hiding and show frames per your ElvUI profile')
	print('  |cffffd200/bghider arena|r - toggle also hiding the frames in arenas (off by default)')
	print('  |cffffd200/bghider status|r - show diagnostic information')
	print('  |cffffd200/bghider refresh|r - re-evaluate and apply now (deferred if in combat)')
	print('  |cffffd200/bghider debug|r - toggle detailed logging')
	print('  |cffffd200/bghider restore|r - remove all overrides and disable (use before uninstalling)')
	print('  |cffffd200/bghider repair|r - review/fix "hide" values stuck in the ElvUI profile')
	print('  |cffffd200/bghider help|r - this list')
end

local function PrintStatus()
	local instanceType, inInstance = GetInstanceType()

	Print('status')
	print(format('  Addon version: %s', GetAddonVersion(ADDON_NAME)))
	print(format('  ElvUI available: %s  version: %s  unit frames ready: %s', YesNo(E ~= nil),
		E and tostring(E.versionString or E.version) or 'n/a', YesNo(ElvUIReady())))
	print(format('  ElvUI profile: %s', GetProfileName()))
	print(format('  Instance type: %s (in instance: %s)', instanceType, YesNo(inInstance)))
	print(format('  In battleground: %s  in arena: %s', YesNo(instanceType == 'pvp'), YesNo(instanceType == 'arena')))
	print(format('  Combat lockdown: %s', YesNo(InCombatLockdown())))
	print(format('  Hide in arenas too: %s', YesNo(db.arena)))
	print(format('  Auto-hide enabled: %s  debug: %s  waiting for combat to end: %s', YesNo(db.enabled), YesNo(db.debug), YesNo(pendingCombat)))

	if ElvUIReady() then
		for _, group in ipairs(GROUPS) do
			local header, unitDB = UF[group], UF.db.units[group]
			print(format('  %s: profile visibility "%s"  enabled: %s  override: %s  shown: %s',
				group, tostring(unitDB and unitDB.visibility), YesNo(unitDB and unitDB.enable),
				YesNo(overridden[group]), YesNo(header and header:IsShown())))
		end

		local stale = FindStale()
		if #stale > 0 then
			print(format('  |cffffd200Stale "hide" in profile:|r %s  (see /bghider repair)', table.concat(stale, ', ')))
		end
	end
end

local function SlashHandler(input)
	local cmd, arg = strlower(strtrim(input or '')):match('^(%S*)%s*(.-)$')

	if cmd == '' or cmd == 'help' then
		if cmd == '' then
			Print('auto-hide is %s (arenas: %s). In battleground: %s.', db.enabled and 'enabled' or 'disabled', db.arena and 'on' or 'off', YesNo(InBattleground()))
		end
		PrintHelp()
	elseif cmd == 'on' then
		db.enabled = true
		Print('automatic battleground hiding |cff40ff40enabled|r.')
		Reconcile('/bghider on')
	elseif cmd == 'off' then
		db.enabled = false
		Print('automatic battleground hiding |cffff4040disabled|r.')
		Reconcile('/bghider off')
	elseif cmd == 'arena' then
		db.arena = not db.arena
		Print('hiding in arenas %s.', db.arena and '|cff40ff40enabled|r' or '|cffff4040disabled|r')
		Reconcile('/bghider arena')
	elseif cmd == 'restore' then
		db.enabled = false
		Reconcile('/bghider restore')
		if pendingCombat then
			Print('disabled. In combat: frames return to your ElvUI profile settings when combat ends.')
		else
			Print('disabled. All overrides removed; frames follow your ElvUI profile. Safe to disable or uninstall.')
		end
	elseif cmd == 'refresh' then
		Reconcile('/bghider refresh')
		Print(pendingCombat and 'in combat - will apply when combat ends.' or 'refreshed.')
	elseif cmd == 'debug' then
		db.debug = not db.debug
		Print('debug logging %s.', db.debug and 'on' or 'off')
	elseif cmd == 'status' then
		PrintStatus()
	elseif cmd == 'repair' then
		Repair(arg == 'confirm')
	else
		Print('unknown command "%s".', cmd)
		PrintHelp()
	end

	if pendingCombat and (cmd == 'on' or cmd == 'off' or cmd == 'arena') then
		Print('in combat - the change will apply when combat ends.')
	end
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local function OnAddonLoaded()
	if type(_G.ElvUI_BattlegroundHiderDB) ~= 'table' then
		_G.ElvUI_BattlegroundHiderDB = {}
	end

	db = _G.ElvUI_BattlegroundHiderDB
	for key, value in pairs(defaults) do
		if type(db[key]) ~= type(value) then
			db[key] = value
		end
	end

	E = _G.ElvUI and _G.ElvUI[1]
	if E and E.GetModule then
		local ok, module = pcall(E.GetModule, E, 'UnitFrames', true)
		UF = ok and module or nil
	end

	if not UF then
		Print('ElvUI UnitFrames module not found - addon inactive.')
		return
	end

	-- installed before ElvUI builds its headers (it initializes at PLAYER_LOGIN)
	InstallHooks()

	_G.SLASH_ELVUIBGHIDER1 = '/bghider'
	_G.SlashCmdList.ELVUIBGHIDER = SlashHandler

	frame:RegisterEvent('PLAYER_ENTERING_WORLD')
	frame:RegisterEvent('ZONE_CHANGED_NEW_AREA')
	frame:RegisterEvent('PLAYER_REGEN_ENABLED')
end

frame:SetScript('OnEvent', function(self, event, arg1)
	if event == 'ADDON_LOADED' then
		if arg1 == ADDON_NAME then
			self:UnregisterEvent('ADDON_LOADED')
			OnAddonLoaded()
		end
	elseif event == 'PLAYER_REGEN_ENABLED' then
		if pendingCombat then
			Reconcile('combat ended') -- instance type is evaluated again here
		end
	else -- PLAYER_ENTERING_WORLD / ZONE_CHANGED_NEW_AREA
		Reconcile(event)
		ScheduleRecheck()

		if event == 'PLAYER_ENTERING_WORLD' then
			WarnStale()
		end
	end
end)

frame:RegisterEvent('ADDON_LOADED')
