--[[ Surgical edits to Luau config module source. Only the edited value's text changes; comments, ordering and every
	other entry stay byte-identical. Paths are key lists from the module's returned table, e.g. { "Tables", "Brute" }.
	Supports tables built as constructors (Key = { ... }) and as top-level assignment statements
	(Root.Types.X = { ... }), and plain field statements on a derived local (dummy.Health = 150). ]]
local U = require(script.Parent.Util)

local Source = {}

local OPS3 = { ["..."] = true, ["..="] = true, ["//="] = true }
local OPS2 = {
	["=="] = true, ["~="] = true, ["<="] = true, [">="] = true, [".."] = true, ["::"] = true, ["->"] = true,
	["+="] = true, ["-="] = true, ["*="] = true, ["/="] = true, ["%="] = true, ["^="] = true, ["//"] = true,
}

function Source.tokens(src: string)
	local toks = {}
	local i, n = 1, #src
	local line = 1
	local function push(kind, s, e)
		table.insert(toks, { t = kind, v = src:sub(s, e), s = s, e = e, line = line })
		local _, nl = src:sub(s, e):gsub("\n", "")
		line += nl
	end
	while i <= n do
		local c = src:sub(i, i)
		if c == "\n" then
			line += 1
			i += 1
		elseif c:match("%s") then
			i += 1
		elseif src:sub(i, i + 1) == "--" then
			local lvl = src:match("^%[(=*)%[", i + 2)
			local e
			if lvl then
				local _, ce = src:find("]" .. lvl .. "]", i + 2, true)
				e = ce or n
			else
				local nl = src:find("\n", i, true)
				e = if nl then nl - 1 else n
			end
			local _, nl = src:sub(i, e):gsub("\n", "")
			line += nl
			i = e + 1
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n do
				local d = src:sub(j, j)
				if d == "\\" then
					j += 2
				elseif d == c then
					break
				else
					j += 1
				end
			end
			push("string", i, math.min(j, n))
			i = j + 1
		elseif c == "[" and src:match("^%[=*%[", i) then
			local lvl = src:match("^%[(=*)%[", i)
			local _, e = src:find("]" .. lvl .. "]", i, true)
			push("string", i, e or n)
			i = (e or n) + 1
		elseif c:match("[%a_]") then
			local _, e = src:find("^[%w_]+", i)
			push("name", i, e)
			i = e + 1
		elseif c:match("%d") or (c == "." and src:sub(i + 1, i + 1):match("%d")) then
			local _, e = src:find("^0[xXbB][%x_]+", i)
			if not e then _, e = src:find("^[%d_]*%.?[%d_]*[eE][%+%-]?%d+", i) end
			if not e then _, e = src:find("^[%d_]*%.?[%d_]*", i) end
			push("number", i, e)
			i = e + 1
		else
			local three, two = src:sub(i, i + 2), src:sub(i, i + 1)
			if OPS3[three] then
				push("op", i, i + 2)
				i += 3
			elseif OPS2[two] then
				push("op", i, i + 1)
				i += 2
			else
				push("op", i, i)
				i += 1
			end
		end
	end
	return toks
end

local function isOp(tok, v) return tok ~= nil and tok.t == "op" and tok.v == v end

local OPEN = { ["{"] = "}", ["("] = ")", ["["] = "]" }
local CLOSE = { ["}"] = true, [")"] = true, ["]"] = true }

local function matching(toks, k)
	local depth = 0
	for j = k, #toks do
		local t = toks[j]
		if t.t == "op" then
			if OPEN[t.v] then
				depth += 1
			elseif CLOSE[t.v] then
				depth -= 1
				if depth == 0 then return j end
			end
		end
	end
	error("Unbalanced brackets in source")
end

-- Last token index of the expression starting at k inside a constructor (stops before , ; or the closing brace).
local function exprEnd(toks, k)
	local depth = 0
	for j = k, #toks do
		local t = toks[j]
		if t.t == "op" then
			if OPEN[t.v] then
				depth += 1
			elseif CLOSE[t.v] then
				if depth == 0 then return j - 1 end
				depth -= 1
			elseif (t.v == "," or t.v == ";") and depth == 0 then
				return j - 1
			end
		end
	end
	return #toks
end

local function unquote(s: string): string?
	local q = s:sub(1, 1)
	if (q == '"' or q == "'") and not s:find("\\", 1, true) then return s:sub(2, -2) end
	return nil
end

local function parseTable(toks, open)
	assert(isOp(toks[open], "{"), "Expected a table constructor")
	local close = matching(toks, open)
	local fields, index = {}, 0
	local j = open + 1
	while j < close do
		local f = { keyStart = j }
		local t = toks[j]
		if t.t == "name" and isOp(toks[j + 1], "=") then
			f.key, f.valStart = t.v, j + 2
		elseif isOp(t, "[") then
			local kc = matching(toks, j)
			if kc == j + 2 then
				local kt = toks[j + 1]
				f.key = if kt.t == "string" then unquote(kt.v) elseif kt.t == "number" then tonumber(kt.v) else nil
			end
			f.valStart = kc + 2
		else
			index += 1
			f.key, f.valStart, f.positional = index, j, true
		end
		f.valEnd = exprEnd(toks, f.valStart)
		local sep = toks[f.valEnd + 1]
		if sep and (isOp(sep, ",") or isOp(sep, ";")) and f.valEnd + 1 < close then
			f.sep = f.valEnd + 1
			j = f.valEnd + 2
		else
			j = f.valEnd + 1
		end
		table.insert(fields, f)
	end
	return { open = open, close = close, fields = fields }
end

local function fieldOf(node, key)
	for _, f in node.fields do
		if f.key == key then return f end
	end
	return nil
end

local function isTableValue(toks, f)
	return isOp(toks[f.valStart], "{") and matching(toks, f.valStart) == f.valEnd
end

-- The table constructor the module returns, and the local it is stored in (if any).
local function root(toks)
	for k = #toks, 1, -1 do
		local t = toks[k]
		if t.t == "name" and t.v == "return" then
			local nxt = toks[k + 1]
			if isOp(nxt, "{") then return k + 1, nil end
			if nxt and nxt.t == "name" then
				for j = 1, k do
					if toks[j].t == "name" and toks[j].v == "local" and toks[j + 1] and toks[j + 1].v == nxt.v and isOp(toks[j + 2], "=") and isOp(toks[j + 3], "{") then
						return j + 3, nxt.v
					end
				end
			end
			break
		end
	end
	error("Can't find the module's returned table")
end

-- Statement "Root.a.b = {" whose dotted path equals path; returns the "{" token index.
local function assignedTable(toks, var, path)
	for k = 1, #toks do
		local t = toks[k]
		if t.t == "name" and t.v == var and (k == 1 or toks[k - 1].line < t.line) then
			local j, ok = k + 1, true
			for _, key in path do
				if isOp(toks[j], ".") and toks[j + 1] and toks[j + 1].t == "name" and toks[j + 1].v == key then
					j += 2
				else
					ok = false
					break
				end
			end
			if ok and isOp(toks[j], "=") and isOp(toks[j + 1], "{") then return j + 1 end
		end
	end
	return nil
end

-- Finds the table node at path (constructor nesting first, then assignment statements on the root local).
local function tableAt(toks, path)
	local open, var = root(toks)
	local node = parseTable(toks, open)
	for i, key in path do
		local f = fieldOf(node, key)
		if f and isTableValue(toks, f) then
			node = parseTable(toks, f.valStart)
		else
			local stmt = var and assignedTable(toks, var, table.move(path, 1, i, 1, {}))
			if not stmt then return nil end
			node = parseTable(toks, stmt)
		end
	end
	return node
end

local function lineStart(src, pos)
	local s = pos
	while s > 1 and src:sub(s - 1, s - 1) ~= "\n" do s -= 1 end
	return s
end

local function indentAt(src, pos)
	local s = lineStart(src, pos)
	return src:sub(s, pos - 1):match("^([ \t]*)") or ""
end

local function keyText(key)
	if U.isIdent(key) then return key end
	if type(key) == "number" then return "[" .. key .. "]" end
	return "[" .. Source.literal(key, "") .. "]"
end

----------------------------------------------------------------------------------------------------------------------
-- Serializer (Luau literal text). indent = indentation of the line the value starts on.

local ORDER = {
	"T", "Do", "Actor", "Id", "Name", "Template", "Dialogue", "Palette", "Skin", "Anchored", "Category", "MaxDistance", "Item", "Type", "Target",
	"Count", "Group", "Chance", "Min", "Max", "Rarity", "Level", "Text", "If", "Node", "Lines", "Actions", "Next", "Options",
	"Close", "Fail", "Start", "Nodes", "Description", "RecommendedLevel", "Repeatable", "Abandonable", "Prerequisites",
	"TurnIn", "Objectives", "Rewards", "XP", "Items", "Flags", "CompletionFlag", "Guaranteed", "Drops",
	"Quest", "State", "Flag", "Value", "NotFlag", "Discovered", "StartQuest", "CompleteQuest", "AbandonQuest", "SetFlag", "ClearFlag", "Discover",
	"Enabled", "Duration", "Fps", "Origin", "Actors", "Npc", "Camera", "Events", "Position", "LookAt", "Fov", "Ease", "Cut",
	"Animation", "Loop", "Speed", "Wait", "Speaker", "Sound", "Volume", "Vfx", "At", "Scale", "Shake", "Frequency", "Decay", "OnComplete",
}
local RANK = {}
for i, k in ORDER do RANK[k] = i end

local function escape(s: string): string
	return '"' .. s:gsub('[\\"\n\r\t%c]', function(c)
		if c == "\\" then return "\\\\" end
		if c == '"' then return '\\"' end
		if c == "\n" then return "\\n" end
		if c == "\r" then return "\\r" end
		if c == "\t" then return "\\t" end
		return ("\\%03d"):format(c:byte())
	end) .. '"'
end

local function num(n: number): string
	if n == math.huge then return "math.huge" end
	if n == -math.huge then return "-math.huge" end
	if n ~= n then return "0 / 0" end
	if n == math.floor(n) and math.abs(n) < 1e15 then return ("%d"):format(n) end
	local s = ("%.10g"):format(n)
	if tonumber(s) ~= n then s = ("%.17g"):format(n) end
	return s
end

-- Shortest text that loads back to the same single-precision value (Vector3 components are float32).
local function f32(n: number): string
	if n == math.floor(n) and math.abs(n) < 1e7 then return ("%d"):format(n) end
	for digits = 1, 9 do
		local s = ("%." .. digits .. "g"):format(n)
		if Vector3.new(tonumber(s), 0, 0).X == n then return s end
	end
	return num(n)
end

function Source.literal(v: any, indent: string): string
	local kind = typeof(v)
	if kind == "nil" then return "nil" end
	if kind == "boolean" then return tostring(v) end
	if kind == "number" then return num(v) end
	if kind == "string" then return escape(v) end
	if kind == "Color3" then
		return ("Color3.fromRGB(%d, %d, %d)"):format(math.round(v.R * 255), math.round(v.G * 255), math.round(v.B * 255))
	end
	if kind == "Vector3" then return ("Vector3.new(%s, %s, %s)"):format(f32(v.X), f32(v.Y), f32(v.Z)) end
	if kind == "Vector2" then return ("Vector2.new(%s, %s)"):format(num(v.X), num(v.Y)) end
	if kind == "UDim2" then
		return ("UDim2.new(%s, %s, %s, %s)"):format(num(v.X.Scale), num(v.X.Offset), num(v.Y.Scale), num(v.Y.Offset))
	end
	if kind == "EnumItem" then return tostring(v) end
	if kind == "CFrame" then
		local c = { v:GetComponents() }
		if v.Rotation == CFrame.identity then return ("CFrame.new(%s, %s, %s)"):format(num(c[1]), num(c[2]), num(c[3])) end
		for i, x in c do c[i] = num(x) end
		return "CFrame.new(" .. table.concat(c, ", ") .. ")"
	end
	if kind ~= "table" then error("Can't write a " .. kind .. " value to a config module") end
	local n = #v
	local keys = {}
	for k in v do
		if not (type(k) == "number" and k >= 1 and k <= n and k == math.floor(k)) then table.insert(keys, k) end
	end
	table.sort(keys, function(a, b)
		local ra, rb = RANK[a] or 1000, RANK[b] or 1000
		if ra ~= rb then return ra < rb end
		return tostring(a) < tostring(b)
	end)
	if n == 0 and #keys == 0 then return "{}" end
	local inner = indent .. "\t"
	local items, multiline = {}, false
	for i = 1, n do
		local s = Source.literal(v[i], inner)
		if s:find("\n") then multiline = true end
		table.insert(items, s)
	end
	for _, k in keys do
		local s = keyText(k) .. " = " .. Source.literal(v[k], inner)
		if s:find("\n") then multiline = true end
		table.insert(items, s)
	end
	local flat = "{ " .. table.concat(items, ", ") .. " }"
	if not multiline and #flat + #indent * 4 <= 118 then return flat end
	return "{\n" .. inner .. table.concat(items, ",\n" .. inner) .. ",\n" .. indent .. "}"
end

----------------------------------------------------------------------------------------------------------------------
-- Edits. Each returns the new source text.

local function splice(src, s, e, text)
	return src:sub(1, s - 1) .. text .. src:sub(e + 1)
end

local function insertField(src, toks, node, key, value)
	local closeTok = toks[node.close]
	local last = toks[node.close - 1]
	local needComma = not (isOp(last, "{") or isOp(last, ",") or isOp(last, ";"))
	local sameLine = toks[node.open].line == closeTok.line
	if sameLine then
		local text = keyText(key) .. " = " .. Source.literal(value, indentAt(src, closeTok.s))
		if isOp(last, "{") then return splice(src, last.e + 1, closeTok.s - 1, " " .. text .. " ") end
		return splice(src, last.e + 1, last.e, (if needComma then ", " else " ") .. text)
	end
	local closeIndent = indentAt(src, closeTok.s)
	local inner = closeIndent .. "\t"
	local text = inner .. keyText(key) .. " = " .. Source.literal(value, inner) .. ",\n"
	local result = src
	if needComma then
		result = splice(result, last.e + 1, last.e, ",")
	end
	local offset = if needComma then 1 else 0
	local ls = lineStart(result, closeTok.s + offset)
	if U.trim(result:sub(ls, closeTok.s + offset - 1)) == "" then
		return result:sub(1, ls - 1) .. text .. result:sub(ls)
	end
	return splice(result, closeTok.s + offset, closeTok.s + offset - 1, "\n" .. text .. closeIndent)
end

function Source.set(src: string, path: { any }, value: any): string
	local toks = Source.tokens(src)
	local parentPath = table.move(path, 1, #path - 1, 1, {})
	local key = path[#path]
	local node = tableAt(toks, parentPath)
	if node then
		local f = fieldOf(node, key)
		if f then
			local s, e = toks[f.valStart].s, toks[f.valEnd].e
			if value == nil then return Source.delete(src, path) end
			return splice(src, s, e, Source.literal(value, indentAt(src, toks[f.keyStart].s)))
		end
		if value == nil then return src end
		return insertField(src, toks, node, key, value)
	end
	-- whole statement "Root.a.b = { ... }" (an entry defined outside its parent constructor)
	local _, var = root(toks)
	local stmt = var and assignedTable(toks, var, path)
	if stmt then
		local close = matching(toks, stmt)
		return splice(src, toks[stmt].s, toks[close].e, Source.literal(value, indentAt(src, toks[stmt].s)))
	end
	error("Can't find where " .. table.concat(path, ".") .. " is defined in the source")
end

function Source.delete(src: string, path: { any }): string
	local toks = Source.tokens(src)
	local node = tableAt(toks, table.move(path, 1, #path - 1, 1, {}))
	local f = node and fieldOf(node, path[#path])
	if not f then error("Can't delete " .. table.concat(path, ".") .. ": not a table field in the source") end
	local s = toks[f.keyStart].s
	local e = toks[f.sep or f.valEnd].e
	local ls = lineStart(src, s)
	local before = src:sub(ls, s - 1)
	local nl = src:find("\n", e + 1, true) or (#src + 1)
	local after = src:sub(e + 1, nl - 1)
	if U.trim(before) == "" and (U.trim(after) == "" or U.trim(after):sub(1, 2) == "--") then
		return src:sub(1, ls - 1) .. src:sub(nl + 1)
	end
	local stop = e
	while src:sub(stop + 1, stop + 1) == " " do stop += 1 end
	return splice(src, s, stop, "")
end

function Source.rename(src: string, path: { any }, newKey: any): string
	local toks = Source.tokens(src)
	local node = tableAt(toks, table.move(path, 1, #path - 1, 1, {}))
	local f = node and fieldOf(node, path[#path])
	if not f or f.positional then error("Can't rename " .. table.concat(path, ".")) end
	if fieldOf(node, newKey) then error(tostring(newKey) .. " already exists") end
	return splice(src, toks[f.keyStart].s, toks[f.valStart - 1].s - 1, keyText(newKey) .. " ")
end

-- Whether path is a table written as a constructor or assignment (editable), and the local a derived entry is built in.
function Source.locate(src: string, path: { any }): (string, string?)
	local toks = Source.tokens(src)
	if tableAt(toks, path) then return "table" end
	local _, var = root(toks)
	if not var then return "missing" end
	local k = assignedTable(toks, var, path)
	if k then return "table" end
	-- Root.a.b = localName
	for j = 1, #toks do
		local t = toks[j]
		if t.t == "name" and t.v == var then
			local i, ok = j + 1, true
			for _, key in path do
				if isOp(toks[i], ".") and toks[i + 1] and toks[i + 1].v == key then i += 2 else ok = false break end
			end
			if ok and isOp(toks[i], "=") and toks[i + 1] and toks[i + 1].t == "name" and toks[i + 2] and toks[i + 2].line > toks[i + 1].line then
				return "derived", toks[i + 1].v
			end
		end
	end
	return "missing"
end

-- "local.field = value" statements on a derived local. Replaces the statement's value, or adds a statement before the
-- line that publishes the local (anchorPath, e.g. { "Types", "Dummy" }).
function Source.setStatement(src: string, var: string, field: string, value: any, anchorPath: { any }): string
	local toks = Source.tokens(src)
	for k = 1, #toks - 3 do
		local t = toks[k]
		if t.t == "name" and t.v == var and (k == 1 or toks[k - 1].line < t.line) and isOp(toks[k + 1], ".")
			and toks[k + 2].v == field and isOp(toks[k + 3], "=") then
			local vs = k + 4
			local ve, depth = vs, 0
			for j = vs, #toks do
				local tj = toks[j]
				if j > vs and depth == 0 and tj.line > toks[j - 1].line then break end
				if tj.t == "op" then
					if OPEN[tj.v] then depth += 1 elseif CLOSE[tj.v] then depth -= 1 end
				end
				ve = j
			end
			return splice(src, toks[vs].s, toks[ve].e, Source.literal(value, indentAt(src, t.s)))
		end
	end
	local _, rootVar = root(toks)
	for k = 1, #toks do
		local t = toks[k]
		if t.t == "name" and t.v == rootVar and (k == 1 or toks[k - 1].line < t.line) then
			local i, ok = k + 1, true
			for _, key in anchorPath do
				if isOp(toks[i], ".") and toks[i + 1] and toks[i + 1].v == key then i += 2 else ok = false break end
			end
			if ok and isOp(toks[i], "=") and toks[i + 1] and toks[i + 1].v == var then
				local ls = lineStart(src, t.s)
				local ind = indentAt(src, t.s)
				return src:sub(1, ls - 1) .. ind .. var .. "." .. field .. " = " .. Source.literal(value, ind) .. "\n" .. src:sub(ls)
			end
		end
	end
	error("Can't find where " .. var .. " is defined")
end

function Source.apply(src: string, op): string
	if op.op == "set" then return Source.set(src, op.path, op.value) end
	if op.op == "delete" then return Source.delete(src, op.path) end
	if op.op == "rename" then return Source.rename(src, op.path, op.to) end
	if op.op == "statement" then return Source.setStatement(src, op.var, op.field, op.value, op.anchor) end
	error("Unknown op " .. tostring(op.op))
end

return Source
