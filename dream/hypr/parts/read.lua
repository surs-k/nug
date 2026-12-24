-- Reads the desktop's settings files, the same ones the shell reads.

local M = {}
local home = os.getenv("HOME")
M.home = home
M.root = os.getenv("DREAM_DIR") or home .. "/.local/share/dream"
M.mine = (os.getenv("XDG_CONFIG_HOME") or home .. "/.config") .. "/dream"
M.stage = os.getenv("DREAM_STAGE") ~= nil          -- a hidden test session

function M.read(path)
	local f = io.open(path)
	if not f then return nil end
	local s = f:read("a")
	f:close()
	return s
end

-- "~/x" or "/x": is it there?
function M.there(path)
	local f = io.open((path:gsub("^~", home)))
	if f then f:close() end
	return f ~= nil
end

function M.files(folder, pattern)
	local out, p = {}, io.popen("ls -1 '" .. folder:gsub("'", "'\\''") .. "' 2>/dev/null")
	if not p then return out end
	for name in p:lines() do if name:match(pattern) then out[#out + 1] = folder .. "/" .. name end end
	p:close()
	return out
end

-- a small reader for JSON
local lists = setmetatable({}, { __mode = "k" })
local function decode(s)
	local i, value = 1, nil
	local function skip() i = s:find("[^ \t\r\n]", i) or #s + 1 end
	local function fail(what) error(what .. " at character " .. i, 0) end
	local function text()
		local out = {}
		i = i + 1
		while true do
			local j = s:find('["\\]', i) or fail("a text without an end")
			out[#out + 1] = s:sub(i, j - 1)
			if s:sub(j, j) == '"' then i = j + 1 return table.concat(out) end
			local e = s:sub(j + 1, j + 1)
			if e == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(j + 2, j + 5), 16) or 63) i = j + 6
			else out[#out + 1] = ({ n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" })[e] or e i = j + 2 end
		end
	end
	local function list()
		local out = {}
		lists[out] = true
		i = i + 1 skip()
		if s:sub(i, i) == "]" then i = i + 1 return out end
		while true do
			out[#out + 1] = value() skip()
			local c = s:sub(i, i)
			i = i + 1
			if c == "]" then return out elseif c ~= "," then fail("a comma is missing") end
		end
	end
	local function object()
		local out = {}
		i = i + 1 skip()
		if s:sub(i, i) == "}" then i = i + 1 return out end
		while true do
			skip()
			if s:sub(i, i) ~= '"' then fail("a name is missing") end
			local k = text() skip()
			if s:sub(i, i) ~= ":" then fail("a colon is missing") end
			i = i + 1
			out[k] = value() skip()
			local c = s:sub(i, i)
			i = i + 1
			if c == "}" then return out elseif c ~= "," then fail("a comma is missing") end
		end
	end
	function value()
		skip()
		local c = s:sub(i, i)
		if c == "{" then return object() elseif c == "[" then return list() elseif c == '"' then return text() end
		for word, v in pairs({ ["true"] = true, ["false"] = false }) do if s:sub(i, i + #word - 1) == word then i = i + #word return v end end
		if s:sub(i, i + 3) == "null" then i = i + 4 return nil end
		local n = s:match("^-?[%d.eE+-]+", i) or fail("something unexpected")
		i = i + #n
		return tonumber(n) or fail("not a number")
	end
	return value()
end

function M.json(path)
	local s = M.read(path)
	if not s or not s:match("%S") then return {} end
	local ok, v = pcall(decode, s)
	if not ok then print("dream: " .. path .. ": " .. tostring(v)) end
	return ok and type(v) == "table" and v or {}
end

local function plain(t) return type(t) == "table" and not lists[t] end
local function merge(a, b)
	local out = {}
	for k, v in pairs(a or {}) do out[k] = v end
	for k, v in pairs(b or {}) do
		local was = out[k]
		if plain(was) and plain(v) then out[k] = merge(was, v)
		-- a value of the wrong kind is passed over, so a slip in your file can't take the desktop down
		elseif was == nil or (type(was) == type(v) and not plain(was) and (lists[was] == lists[v])) then out[k] = v end
	end
	return out
end

-- reads the files again
function M.fresh()
	M.set = merge(M.json(M.root .. "/shell/defaults.json"), M.json(M.mine .. "/settings.json"))
	local looks = merge(M.json(M.root .. "/shell/looks.json"), M.json(M.mine .. "/looks.json"))
	-- as core/Look.qml has it: no look without these three, and what else is missing is filled in
	local function colour(v) return type(v) == "string" and v:match("^#%x%x%x%x%x%x$") ~= nil end
	local style, least = looks[M.set.look.name], looks["Glass night"]
	if not (plain(style) and colour(style.base) and colour(style.text) and colour(style.accent)) then style = least end
	if type(style.dark) ~= "boolean" then
		local r, g, b = style.base:match("#(%x%x)(%x%x)(%x%x)")
		local function light(c) return (tonumber(c, 16) / 255) ^ 2.2 end
		style.dark = light(r) * 0.2126 + light(g) * 0.7152 + light(b) * 0.0722 < 0.2
	end
	M.style = merge(least, style)
	if not colour(M.set.look.accent) then M.set.look.accent = "" end
	for _, v in ipairs({ { M.set.look, "round" }, { M.set.windows, "gap" } }) do if type(v[1][v[2]]) ~= "number" then v[1][v[2]] = nil end end
end

-- a program gets a place of its own outside Hyprland's, so one that runs out of
-- memory can't take the desktop with it, and logging out is quick. bin/start does
-- that. A line that is more than a program and its words goes through a shell
function M.run(cmd)
	local words, quoted = cmd, "'" .. cmd:gsub("'", "'\\''") .. "'"
	if cmd:find("[;&|<>`$(){}\n]") or cmd:match("^%s*[%w_]+=") then words = "sh -c " .. quoted end
	local first = cmd:match("^%s*(%S+)") or "program"
	local name = (first:match("flatpak$") and cmd:match("run%s+([%w_.-]+)") or first:match("[^/]+$")):gsub("[^%w]+", "-")
	return ("'%s/bin/start' '%s' %s"):format(M.root:gsub("'", "'\\''"), name, words)
end

M.fresh()
return M
