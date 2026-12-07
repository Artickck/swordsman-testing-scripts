--[[ RPG Content Editor plugin loader. Owns the toolbar button and dock widget, then starts the editor modules in
	script.Editor. Development override: if ServerStorage.RPGContentEditorDev exists, the editor runs from that copy
	instead, and the "reload" command restarts it from fresh clones (no Studio restart). The test hook is a
	BindableFunction in CoreGui (never saved): Invoke("reload"), Invoke("export"), Invoke("unexport") or any editor
	api command. The editor never touches DataStores or publishes anything. ]]
local RunService = game:GetService("RunService")
if not plugin or RunService:IsRunning() then return end

local CoreGui = game:GetService("CoreGui")
local ServerStorage = game:GetService("ServerStorage")
local DEV = "RPGContentEditorDev"

local toolbar = plugin:CreateToolbar("RPG Content")
local button = toolbar:CreateButton("ContentEditor", "Enemies, encounters, loot, NPCs, dialogue, quests and zones", "", "Content Editor")
button.ClickableWhenViewportHidden = true

local widget = plugin:CreateDockWidgetPluginGui("RPGContentEditor", DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 1000, 640, 760, 420))
widget.Title = "RPG Content Editor"
widget.Name = "RPGContentEditor"

local current = nil
local lastError = nil

local function load(): (boolean, string?)
	if current then pcall(current.stop) end
	current = nil
	for _, c in widget:GetChildren() do c:Destroy() end
	local source = ServerStorage:FindFirstChild(DEV) or script.Editor
	local copy = source:Clone()
	local ok, res = pcall(function() return require(copy.Main).start(plugin, widget) end)
	if ok then
		current, lastError = res, nil
		return true, if source == script.Editor then "bundled" else "dev copy"
	end
	lastError = tostring(res)
	warn("[RPG Content Editor] failed to start: " .. lastError)
	return false, lastError
end

widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	button:SetActive(widget.Enabled)
	if current then pcall(current.onEnabled, widget.Enabled) end
end)
button.Click:Connect(function() widget.Enabled = not widget.Enabled end)

local hook = CoreGui:FindFirstChild("RPGContentEditorTest")
if hook then hook:Destroy() end
hook = Instance.new("BindableFunction")
hook.Name = "RPGContentEditorTest"
hook.Archivable = false
hook.OnInvoke = function(cmd, ...)
	if cmd == "reload" then
		local ok, msg = load()
		return (if ok then "loaded " else "FAILED ") .. tostring(msg)
	elseif cmd == "export" then
		local old = ServerStorage:FindFirstChild(DEV)
		if old then old:Destroy() end
		local copy = script.Editor:Clone()
		copy.Name = DEV
		copy.Parent = ServerStorage
		return "exported to ServerStorage." .. DEV
	elseif cmd == "unexport" then
		local old = ServerStorage:FindFirstChild(DEV)
		if old then old:Destroy() end
		return "dev copy removed"
	elseif cmd == "compile" then
		local src = ServerStorage:FindFirstChild(DEV) or script.Editor
		local copy = src:Clone()
		local out = {}
		for _, m in copy:GetDescendants() do
			if m:IsA("ModuleScript") then
				local ok, err = pcall(require, m)
				if not ok then table.insert(out, m:GetFullName() .. ": " .. tostring(err)) end
			end
		end
		return if #out == 0 then "all modules load" else table.concat(out, "\n")
	end
	if not current then return "editor not running: " .. tostring(lastError) end
	local fn = current.api[cmd]
	if not fn then return "unknown command " .. tostring(cmd) end
	local ok, res = pcall(fn, ...)
	return if ok then res else "ERROR " .. tostring(res)
end
hook.Parent = CoreGui

plugin.Unloading:Connect(function()
	if current then pcall(current.stop) end
	if hook then hook:Destroy() end
end)

load()
