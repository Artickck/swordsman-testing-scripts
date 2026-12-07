-- Validation & Testing: runs every cross-system check and links each result to its content.
local Kit = require(script.Parent.Parent.Kit)
local Store = require(script.Parent.Parent.Store)
local World = require(script.Parent.Parent.World)
local Markers = require(script.Parent.Parent.Markers)
local Validate = require(script.Parent.Parent.Validate)

local P = Kit.colors()
local Tab = { name = "Validation", key = "Validation", full = true }
local last = nil
local filter = { Error = true, Warning = true, Info = false }

function Tab.render(holder, ctx)
	local tabs = require(script.Parent.Parent.Shell).tabs
	local top = Kit.hrow(holder)
	Kit.button(top, "Run checks", function()
		Store.invalidate()
		last = Validate.run(tabs)
		ctx.status(("Checked: %d errors, %d warnings, %d notes"):format(
			#(function() local t = {} for _, r in last do if r.level == "Error" then table.insert(t, r) end end return t end)(),
			#(function() local t = {} for _, r in last do if r.level == "Warning" then table.insert(t, r) end end return t end)(),
			#(function() local t = {} for _, r in last do if r.level == "Info" then table.insert(t, r) end end return t end)()))
		Kit.clear(holder)
		Tab.render(holder, ctx)
	end, { kind = "primary" })
	for _, level in { "Error", "Warning", "Info" } do
		Kit.checkbox(top, filter[level], function(v)
			filter[level] = v
			Kit.clear(holder)
			Tab.render(holder, ctx)
		end, level .. "s")
	end
	Kit.note(holder, "Checks every config module, spawn point, encounter, loot table, NPC, dialogue, quest, zone, checkpoint and interactable for broken or missing references, invalid values, duplicates and orphans. Nothing is changed by running it.")
	if not last then
		Kit.note(holder, "Press Run checks.")
		return
	end
	local counts = { Error = 0, Warning = 0, Info = 0 }
	for _, r in last do counts[r.level] += 1 end
	Kit.label(holder, ("<font color='#c44038'><b>%d errors</b></font>   <font color='#e6a028'><b>%d warnings</b></font>   %d notes"):format(counts.Error, counts.Warning, counts.Info))
	if counts.Error == 0 and counts.Warning == 0 then Kit.label(holder, "No problems found.", { TextColor3 = P.ok }) end
	for _, r in last do
		if not filter[r.level] then continue end
		local row = Kit.hrow(holder, 6)
		local color = if r.level == "Error" then P.danger elseif r.level == "Warning" then P.warn else P.dim
		local l = Kit.label(row, ("<b>%s</b>  %s"):format(r.level:upper(), r.text), { TextColor3 = color, Size = UDim2.new(1, -150, 0, 0) })
		l.TextColor3 = color
		if r.tab and r.id ~= nil then
			Kit.button(row, "Open", function()
				local names = { Spawns = "Enemy Spawns", Encounters = "Encounters", Loot = "Loot Tables", Levels = "Enemy Levels", NPCs = "NPCs", Dialogue = "Dialogue", Quests = "Quests", World = "World & Zones" }
				ctx.openTab(names[r.tab] or r.tab, r.id)
			end)
		end
		if r.inst and r.inst.Parent then
			Kit.button(row, "Select", function()
				World.select(r.inst)
				Markers.select(r.inst)
				World.focus(r.inst)
			end)
		end
	end
end

return Tab
