--[[ RPG Content Editor (Studio plugin). Toolbar button opens a dockable window for enemy spawns, encounters, loot,
	enemy levels, NPCs, dialogue, quests, zones and validation. Development tool only: it edits the existing config
	modules and Workspace content in Edit mode, keeps backups, and never touches DataStores or publishes. ]]
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")
local CollectionService = game:GetService("CollectionService")

if not plugin or RunService:IsRunning() then return end

local Shell = require(script.Shell)
local Markers = require(script.Markers)
local World = require(script.World)

local toolbar = plugin:CreateToolbar("RPG Content")
local button = toolbar:CreateButton("ContentEditor", "Enemies, encounters, loot, NPCs, dialogue, quests and zones", "", "Content Editor")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("RPGContentEditor", DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 1000, 640, 760, 420))
widget.Title = "RPG Content Editor"
widget.Name = "RPGContentEditor"

local built = false
local selectionConn

local function tabs()
	local T = script.Tabs
	return {
		require(T.World), require(T.Spawns), require(T.Encounters), require(T.Loot), require(T.Levels),
		require(T.Npcs), require(T.Dialogue), require(T.Quests), require(T.Validation),
	}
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

local function ensureBuilt()
	if not built then
		built = true
		Shell.build(widget, tabs())
	end
end

local function setOpen(open: boolean)
	widget.Enabled = open
end

local function onEnabled()
	button:SetActive(widget.Enabled)
	if widget.Enabled then
		ensureBuilt()
		Markers.start()
		selectionConn = selectionConn or Selection.SelectionChanged:Connect(onSelection)
	else
		Markers.stop()
		if selectionConn then selectionConn:Disconnect() selectionConn = nil end
	end
end

local function resolve(path)
	if type(path) ~= "string" or not path:find("^game%.") then return path end
	local node = game
	for part in path:sub(6):gmatch("[^%.]+") do node = node and node:FindFirstChild(part) end
	return node
end

require(script.DevHook).start({
	open = function(tabName, id)
		setOpen(true)
		ensureBuilt()
		Shell.reveal(tabName, resolve(id))
		return "opened " .. tostring(tabName)
	end,
	validate = function()
		local list = require(script.Validate).run(tabs())
		local counts, lines = { Error = 0, Warning = 0, Info = 0 }, {}
		for _, r in list do
			counts[r.level] += 1
			if #lines < 60 then table.insert(lines, r.level .. ": " .. r.text) end
		end
		return ("%d errors, %d warnings, %d info\n"):format(counts.Error, counts.Warning, counts.Info) .. table.concat(lines, "\n")
	end,
	status = function() return if Shell.isDirty() then "dirty" else "clean" end,
})

widget:GetPropertyChangedSignal("Enabled"):Connect(onEnabled)
button.Click:Connect(function() setOpen(not widget.Enabled) end)
plugin.Unloading:Connect(function()
	Markers.stop()
	if selectionConn then selectionConn:Disconnect() end
end)
onEnabled()
