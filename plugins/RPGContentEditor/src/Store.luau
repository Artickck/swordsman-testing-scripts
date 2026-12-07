--[[ Reads and writes the game's existing config modules (ReplicatedStorage.Shared.Config). Writes are surgical
	(Source module), verified by loading the patched text and comparing it with the expected data, backed up to
	ServerStorage.Backups.ContentEditor_<date>, and recorded as one undoable Studio change. Nothing here touches
	DataStores, player data or publishing. ]]
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ScriptEditorService = game:GetService("ScriptEditorService")
local ServerStorage = game:GetService("ServerStorage")

local U = require(script.Parent.Util)
local Source = require(script.Parent.Source)

local Store = {}
local cache = {}
local listeners = {}

function Store.module(name: string): ModuleScript?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local config = shared and shared:FindFirstChild("Config")
	return config and config:FindFirstChild(name) :: ModuleScript?
end

local function loadText(module: ModuleScript, text: string?)
	local clone = module:Clone()
	if text then clone.Source = text end
	local ok, data = pcall(require, clone)
	clone:Destroy()
	return ok, data
end

-- Fresh copy of a config module's data (cached until the module changes). Returns nil, err on failure.
function Store.get(name: string): (any, string?)
	local module = Store.module(name)
	if not module then return nil, "ReplicatedStorage.Shared.Config." .. name .. " not found" end
	local entry = cache[name]
	if entry and entry.source == module.Source then return entry.data end
	local ok, data = loadText(module)
	if not ok then return nil, name .. " failed to load: " .. tostring(data) end
	cache[name] = { source = module.Source, data = data }
	return data
end

function Store.invalidate(name: string?)
	if name then cache[name] = nil else table.clear(cache) end
	for _, fn in listeners do task.spawn(fn, name) end
end

function Store.onChanged(fn) table.insert(listeners, fn) end

function Store.backupFolder(): Folder
	local day = U.stamp()
	local backups = ServerStorage:FindFirstChild("Backups")
	if not backups then
		backups = Instance.new("Folder")
		backups.Name = "Backups"
		backups.Parent = ServerStorage
	end
	local name = "ContentEditor_" .. day
	local folder = backups:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = backups
	end
	return folder :: Folder
end

function Store.backupModule(module: ModuleScript): ModuleScript
	local _, time = U.stamp()
	local copy = module:Clone()
	copy.Name = module.Name .. "_" .. time
	copy:SetAttribute("BackupOf", module:GetFullName())
	copy.Parent = Store.backupFolder()
	return copy
end

--[[ Applies ops ({ op = "set"|"delete"|"rename"|"statement", path, value, to }) to a module.
	opts.ignore = list of paths whose loaded value may differ from the plain expectation (entries derived from an
	edited one, e.g. EnemyConfig's Dummy cloned from Brute). Returns (true, backup) or (false, message); on failure
	the module is untouched. ]]
function Store.write(name: string, ops, label: string, opts: { ignore: { { any } }? }?): (boolean, any)
	local module = Store.module(name)
	if not module then return false, name .. " not found" end
	local before = module.Source
	local okLoad, data = loadText(module)
	if not okLoad then return false, name .. " doesn't load right now: " .. tostring(data) end
	local okPatch, patched = pcall(function()
		local text = before
		for _, op in ops do text = Source.apply(text, op) end
		return text
	end)
	if not okPatch then return false, "Couldn't edit the source: " .. tostring(patched) end
	if patched == before then return true, nil end
	local okNew, got = loadText(module, patched)
	if not okNew then return false, "The edited module wouldn't load (nothing saved): " .. tostring(got) end
	local expected = U.deepCopy(data)
	for _, op in ops do
		if op.op == "statement" then
			U.applyOp(expected, { op = "set", path = table.move(op.anchor, 1, #op.anchor, 1, { [#op.anchor + 1] = op.field }), value = op.value })
		else
			U.applyOp(expected, op)
		end
	end
	for _, path in (opts and opts.ignore) or {} do
		local a, b = U.get(expected, table.move(path, 1, #path - 1, 1, {})), U.get(got, table.move(path, 1, #path - 1, 1, {}))
		if type(a) == "table" and type(b) == "table" then a[path[#path]], b[path[#path]] = nil, nil end
	end
	local same, at = U.deepEqual(expected, got)
	if not same then return false, "Verification failed at " .. tostring(at) .. " (nothing saved)" end
	local backup = Store.backupModule(module)
	local recording = ChangeHistoryService:TryBeginRecording("ContentEditor: " .. label)
	local okWrite, err = pcall(function()
		ScriptEditorService:UpdateSourceAsync(module, function() return patched end)
	end)
	if not okWrite then
		local okDirect = pcall(function() module.Source = patched end)
		if not okDirect then
			if recording then ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Cancel) end
			return false, "Studio refused the write: " .. tostring(err)
		end
	end
	if recording then ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit) end
	Store.invalidate(name)
	return true, backup
end

-- Raw source text of a config (for read-only checks such as "is this entry derived").
function Store.source(name: string): string?
	local module = Store.module(name)
	return module and module.Source
end

return Store
