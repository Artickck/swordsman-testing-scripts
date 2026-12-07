local U = {}

local KEYWORDS = {}
for _, k in { "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while", "continue", "type", "export" } do
	KEYWORDS[k] = true
end

function U.isIdent(s: any): boolean
	return type(s) == "string" and s:match("^[%a_][%w_]*$") ~= nil and not KEYWORDS[s]
end

function U.deepCopy(v: any): any
	if type(v) ~= "table" then return v end
	local t = {}
	for k, x in v do t[U.deepCopy(k)] = U.deepCopy(x) end
	return t
end

-- Structural equality. Functions only need to be functions on both sides (a re-required module makes new closures).
-- Returns (equal, firstDifferingPath).
function U.deepEqual(a: any, b: any, path: string?): (boolean, string?)
	path = path or ""
	if type(a) == "function" and type(b) == "function" then return true end
	if type(a) ~= "table" or type(b) ~= "table" then
		if a == b then return true end
		if typeof(a) == "number" and typeof(b) == "number" and math.abs(a - b) < 1e-9 then return true end
		return false, path
	end
	for k, v in a do
		local ok, at = U.deepEqual(v, b[k], path .. "." .. tostring(k))
		if not ok then return false, at end
	end
	for k in b do
		if a[k] == nil then return false, path .. "." .. tostring(k) end
	end
	return true
end

function U.keys(t: any, sorted: boolean?): { any }
	local out = {}
	if type(t) ~= "table" then return out end
	for k in t do table.insert(out, k) end
	if sorted ~= false then table.sort(out, function(a, b) return tostring(a):lower() < tostring(b):lower() end) end
	return out
end

function U.count(t: any): number
	local n = 0
	if type(t) == "table" then for _ in t do n += 1 end end
	return n
end

function U.stamp(): (string, string)
	local d = DateTime.now():ToLocalTime()
	return ("%04d%02d%02d"):format(d.Year, d.Month, d.Day), ("%02d%02d%02d"):format(d.Hour, d.Minute, d.Second)
end

function U.fmt(n: any, digits: number?): string
	if type(n) ~= "number" then return tostring(n) end
	if n == math.floor(n) then return tostring(n) end
	return (("%." .. (digits or 2) .. "f"):format(n):gsub("0+$", ""):gsub("%.$", ""))
end

function U.pct(p: number): string
	return U.fmt(p * 100, 2) .. "%"
end

-- Walk a path of keys; returns nil if any step is missing.
function U.get(t: any, path: { any }): any
	local node = t
	for _, k in path do
		if type(node) ~= "table" then return nil end
		node = node[k]
	end
	return node
end

-- Applies a Patch-style op to a plain table (used to compute what a patched module must load as).
function U.applyOp(root: any, op)
	local parent = root
	for i = 1, #op.path - 1 do
		local k = op.path[i]
		if type(parent[k]) ~= "table" then parent[k] = {} end
		parent = parent[k]
	end
	local last = op.path[#op.path]
	if op.op == "set" then
		parent[last] = U.deepCopy(op.value)
	elseif op.op == "delete" then
		parent[last] = nil
	elseif op.op == "rename" then
		parent[op.to] = parent[last]
		parent[last] = nil
	end
end

-- Drops empty tables the form created where the original had nothing (so untouched optional sections stay absent).
function U.pruneEmpty(draft: any, original: any)
	if type(draft) ~= "table" then return end
	for k, v in draft do
		if type(v) == "table" then
			local o = if type(original) == "table" then original[k] else nil
			U.pruneEmpty(v, o)
			if next(v) == nil and o == nil then draft[k] = nil end
		end
	end
end

function U.contains(list: { any }, v: any): boolean
	return table.find(list, v) ~= nil
end

function U.trim(s: string): string
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

return U
