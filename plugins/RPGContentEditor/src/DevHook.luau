--[[ Self-test hook for automated checks: a BindableFunction in CoreGui (never saved with the place).
	Invoke(command, ...) -> string. Dry-run commands change nothing; "writetest" writes a temporary loot table, checks
	LootConfig loads it, deletes it again and confirms the source is byte-identical, then removes its own backups. ]]
local CoreGui = game:GetService("CoreGui")

local Store = require(script.Parent.Store)
local Source = require(script.Parent.Source)
local U = require(script.Parent.Util)

local Hook = {}

local function loadText(module, text)
	local c = module:Clone()
	c.Source = text
	local ok, data = pcall(require, c)
	c:Destroy()
	return ok, data
end

local CASES = {
	{ "LootConfig", { "Tables" } },
	{ "QuestConfig", { "Quests" } },
	{ "DialogueConfig", { "Dialogues" } },
	{ "NPCConfig", { "Npcs" } },
	{ "EnemyConfig", { "Types" } },
}

-- For every entry of each config map: rewrite it with its own value, insert + delete a probe entry, rename there and
-- back. Each result must load to exactly the original data.
function Hook.patchtest(): string
	local lines = {}
	for _, case in CASES do
		local name, path = case[1], case[2]
		local module = Store.module(name)
		local original = module.Source
		local _, data = loadText(module, original)
		local fails, n = {}, 0
		for key, value in U.get(data, path) do
			local kind = Source.locate(original, table.move(path, 1, #path, 1, { [#path + 1] = key }))
			if kind ~= "table" then continue end
			n += 1
			local ok, err = pcall(function()
				local text = Source.set(original, table.move(path, 1, #path, 1, { [#path + 1] = key }), value)
				local okL, got = loadText(module, text)
				assert(okL, "rewrite doesn't load: " .. tostring(got))
				local same, at = U.deepEqual(data, got)
				assert(same, "rewrite differs at " .. tostring(at))
			end)
			if not ok then table.insert(fails, tostring(key) .. ": " .. tostring(err)) end
		end
		local probePath = table.move(path, 1, #path, 1, { [#path + 1] = "ZzEditorProbe" })
		local ok, err = pcall(function()
			local added = Source.set(original, probePath, { Name = "probe", List = { 1, 2 }, Flag = true })
			local okL, got = loadText(module, added)
			assert(okL, "insert doesn't load: " .. tostring(got))
			assert(U.get(got, probePath) and U.get(got, probePath).Name == "probe", "probe missing after insert")
			local removed = Source.delete(added, probePath)
			assert(removed == original, "delete didn't restore the exact source")
			local first = U.keys(U.get(data, path))[1]
			local fp = table.move(path, 1, #path, 1, { [#path + 1] = first })
			if Source.locate(original, fp) == "table" then
				local renamed = Source.rename(original, fp, "ZzRenamed")
				local back = Source.rename(renamed, table.move(path, 1, #path, 1, { [#path + 1] = "ZzRenamed" }), first)
				assert(back == original, "rename round trip changed the source")
			end
		end)
		if not ok then table.insert(fails, "probe: " .. tostring(err)) end
		table.insert(lines, ("%s: %d entries rewritten, %s"):format(name, n, if #fails == 0 then "all identical" else "FAILED " .. table.concat(fails, " | ")))
	end
	-- derived (statement) edit on EnemyConfig: Dummy override round trip
	local ok, err = pcall(function()
		local module = Store.module("EnemyConfig")
		local src = module.Source
		local kind, var = Source.locate(src, { "Types", "Dummy" })
		assert(kind == "derived", "Dummy not detected as derived (" .. tostring(kind) .. ")")
		local _, data = loadText(module, src)
		local t = Source.setStatement(src, var, "XP", data.Types.Dummy.XP + 1, { "Types", "Dummy" })
		local okL, got = loadText(module, t)
		assert(okL and got.Types.Dummy.XP == data.Types.Dummy.XP + 1, "statement edit didn't apply")
		local t2 = Source.setStatement(src, var, "AggroRange", 61, { "Types", "Dummy" })
		local okL2, got2 = loadText(module, t2)
		assert(okL2 and got2.Types.Dummy.AggroRange == 61 and got2.Types.Brute.AggroRange == data.Types.Brute.AggroRange, "new statement edit wrong")
		local t3 = Source.set(src, { "Types", "Shieldbearer", "XP" }, 46)
		local okL3, got3 = loadText(module, t3)
		assert(okL3 and got3.Types.Shieldbearer.XP == 46, "assignment-statement table edit failed")
		local t4 = Source.set(src, { "Types", "Brute", "Attributes" }, { Strength = 11, Defense = 14 })
		local okL4, got4 = loadText(module, t4)
		assert(okL4 and got4.Types.Brute.Attributes.Strength == 11, "nested constructor edit failed")
	end)
	table.insert(lines, "EnemyConfig derived/statement edits: " .. (if ok then "ok" else "FAILED " .. tostring(err)))
	local ok2, err2 = pcall(function()
		local module = Store.module("EnemyLevelConfig")
		local src = module.Source
		local t = Source.set(src, { "Elite", "XP" }, 3)
		local okL, got = loadText(module, t)
		assert(okL and got.Elite.XP == 3 and got.Elite.Health == 1.6, "Elite.XP edit failed")
		assert(Source.set(t, { "Elite", "XP" }, 2.5) == src, "Elite.XP round trip changed the source")
	end)
	table.insert(lines, "EnemyLevelConfig inline edit round trip: " .. (if ok2 then "ok" else "FAILED " .. tostring(err2)))
	return table.concat(lines, "\n")
end

function Hook.writetest(): string
	local module = Store.module("LootConfig")
	local before = module.Source
	local folder = Store.backupFolder()
	local existing = {}
	for _, c in folder:GetChildren() do existing[c] = true end
	local out = {}
	local ok, b = Store.write("LootConfig", { { op = "set", path = { "Tables", "ZzEditorTest" }, value = { Drops = { { Item = "HealthPotion", Chance = 0.5, Min = 1, Max = 2 } } } } }, "write test")
	table.insert(out, "write: " .. tostring(ok) .. " " .. (if typeof(b) == "Instance" then "backup " .. b.Name else tostring(b)))
	local data = Store.get("LootConfig")
	table.insert(out, "reads back: " .. tostring(data and data.Tables.ZzEditorTest and data.Tables.ZzEditorTest.Drops[1].Chance == 0.5))
	local ok2, b2 = Store.write("LootConfig", { { op = "delete", path = { "Tables", "ZzEditorTest" } } }, "write test cleanup")
	table.insert(out, "delete: " .. tostring(ok2) .. " " .. (if typeof(b2) == "Instance" then "" else tostring(b2)))
	table.insert(out, "source identical after round trip: " .. tostring(module.Source == before))
	local bad = Store.write("LootConfig", { { op = "set", path = { "Tables", "Dummy", "Drops" }, value = { { Item = "HealthPotion", Chance = 0.2, Fn = print } } } }, "bad write")
	table.insert(out, "unserializable value refused: " .. tostring(bad == false) .. ", source unchanged: " .. tostring(module.Source == before))
	for _, c in folder:GetChildren() do
		if not existing[c] and c.Name:find("^LootConfig_") then c:Destroy() end
	end
	if #folder:GetChildren() == 0 then folder:Destroy() end
	return table.concat(out, "\n")
end

function Hook.start(api)
	local old = CoreGui:FindFirstChild("RPGContentEditorTest")
	if old then old:Destroy() end
	local f = Instance.new("BindableFunction")
	f.Name = "RPGContentEditorTest"
	f.Archivable = false
	f.OnInvoke = function(cmd, ...)
		local fn = Hook[cmd] or api[cmd]
		if not fn then return "unknown command " .. tostring(cmd) end
		local ok, res = pcall(fn, ...)
		return if ok then res else "ERROR " .. tostring(res)
	end
	f.Parent = CoreGui
	return f
end

return Hook
