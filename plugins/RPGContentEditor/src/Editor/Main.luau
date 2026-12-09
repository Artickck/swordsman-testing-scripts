--[[ Editor entry point, started by the plugin loader with (plugin, widget). Returns a handle the loader uses to
	toggle, test and unload it: { onEnabled(enabled), stop(), api = { command = fn } }. ]]
local Selection = game:GetService("Selection")
local CollectionService = game:GetService("CollectionService")

local Main = {}

function Main.start(_plugin: Plugin, widget: DockWidgetPluginGui)
	local root = script.Parent
	local Shell = require(root.Shell)
	local Markers = require(root.Markers)
	local World = require(root.World)
	local T = root.Tabs
	local tabs = {
		require(T.World), require(T.Spawns), require(T.Encounters), require(T.Loot), require(T.Levels),
		require(T.Npcs), require(T.Dialogue), require(T.Quests), require(T.Stages), require(T.Cutscenes), require(T.Validation),
	}
	local built = false
	local selectionConn

	local function ensureBuilt()
		if not built then
			built = true
			Shell.build(widget, tabs)
		end
	end

	local function onSelection()
		if Shell.isDirty() then return end
		local s = Selection:Get()[1]
		if not s then return end
		if s:IsA("BasePart") and s:GetAttribute("Enemy") ~= nil then
			Shell.reveal("Enemy Spawns", s)
		elseif s:IsA("Folder") and CollectionService:HasTag(s, "Encounter") then
			Shell.reveal("Encounters", s)
		elseif s:IsA("BasePart") and s:GetAttribute("NpcId") ~= nil and s:IsDescendantOf(workspace) and not s.Parent:IsA("Model") then
			Shell.reveal("NPCs", s:GetAttribute("NpcId"))
		elseif s:IsA("BasePart") and (CollectionService:HasTag(s, "Checkpoint") or table.find(World.zones(), s)) then
			Shell.reveal("World & Zones", s)
		end
	end

	local handle = {}

	function handle.onEnabled(enabled: boolean)
		if enabled then
			if built then Shell.rerender() end
			ensureBuilt()
			Markers.start()
			selectionConn = selectionConn or Selection.SelectionChanged:Connect(onSelection)
		else
			Shell.leave()
			Markers.stop()
			if selectionConn then selectionConn:Disconnect() selectionConn = nil end
		end
	end

	function handle.stop()
		Shell.leave()
		Markers.stop()
		if selectionConn then selectionConn:Disconnect() selectionConn = nil end
	end

	local function resolve(path)
		if type(path) ~= "string" or not path:find("^game%.") then return path end
		local node = game
		for part in path:sub(6):gmatch("[^%.]+") do node = node and node:FindFirstChild(part) end
		return node
	end

	local Hook = require(root.DevHook)
	handle.api = {
		patchtest = Hook.patchtest,
		writetest = Hook.writetest,
		open = function(tabName, id)
			widget.Enabled = true
			ensureBuilt()
			Shell.reveal(tabName, resolve(id))
			return "opened " .. tostring(tabName)
		end,
		validate = function()
			local list = require(root.Validate).run(tabs)
			local counts, lines = { Error = 0, Warning = 0, Info = 0 }, {}
			for _, r in list do
				counts[r.level] += 1
				if #lines < 60 then table.insert(lines, r.level .. ": " .. r.text) end
			end
			return ("%d errors, %d warnings, %d info\n"):format(counts.Error, counts.Warning, counts.Info) .. table.concat(lines, "\n")
		end,
		status = function() return if Shell.isDirty() then "dirty" else "clean" end,
		-- Runs fn(env) with the editor's modules, for scripted UI/flow tests.
		run = function(fn) return fn({ Shell = Shell, Markers = Markers, World = World, tabs = tabs, root = root }) end,
	}

	if widget.Enabled then handle.onEnabled(true) end
	return handle
end

return Main
