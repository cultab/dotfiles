local wezterm = require("wezterm") ---@type Wezterm
local act = wezterm.action

local M = {}

---WezTerm passes both data snapshots (PaneInformation/TabInformation, where
---values are fields) and live objects (Pane/MuxTab, where they are methods).
---Reads `field` from the snapshot, or calls `method` on the live object.
---@return any
local function read(obj, field, method)
	local v = obj[field]
	if v ~= nil and type(v) ~= "function" then
		return v
	end
	local m = obj[method]
	if m ~= nil then
		return m(obj)
	end
	return nil
end

---@param pane PaneInformation|Pane
---@return table<string, string>
M.get_user_vars = function(pane)
	return read(pane, "user_vars", "get_user_vars") or {}
end

---Strips `--listen <socket>` out of a command string. nvim is launched with one
---and the socket path is pure noise in a tab name.
---@param s string
---@return string
local function strip_listen_socket(s)
	return (s:gsub("%s+%-%-listen[%s=]+%S+", ""))
end

---Fish-style path shortening: abbreviates intermediate dirs, except the first,
---to their first letter (keeping the dot of dot-dirs) when there are 2 or more
---of them.
---Given "~/ws/something/else" returns "~/ws/s/else".
---Anything that doesn't look like a bare path is returned unchanged.
---@param s string
---@return string
function M.shorten_path(s)
	if not s:match("^[~/]") or s:find("%s") then
		return s
	end
	local parts = {}
	for p in s:gmatch("[^/]+") do
		table.insert(parts, p)
	end
	-- "~" is kept as-is; for absolute paths the root is implicit
	local first = parts[1] == "~" and 2 or 1
	if #parts - first < 2 then
		return s
	end
	for i = first + 1, #parts - 1 do
		parts[i] = parts[i]:match("^%.?" .. utf8.charpattern) or parts[i]
	end
	local prefix = s:sub(1, 1) == "/" and "/" or ""
	return prefix .. table.concat(parts, "/")
end

---argv[0] of the command the shell is running, from the WEZTERM_PROG user var.
---Returns nil when sitting at the prompt (var empty or unset).
---@param pane PaneInformation|Pane
---@return string?
M.get_prog = function(pane)
	local prog = M.get_user_vars(pane)["WEZTERM_PROG"]
	if not prog or prog == "" then
		return nil
	end
	return (prog:gsub("^%s*(%S+).*", "%1"))
end

---Display name for a tab, first non-empty of: the explicit tab title, the
---active pane's title (set by the shell or by the running program, e.g.
---claude's session name; shortened and truncated), argv[0] of the running
---command, "shell".
---@param tab TabInformation|MuxTab
---@return string
M.get_tab_name = function(tab)
	local tab_title = read(tab, "tab_title", "get_title")
	if tab_title and #tab_title > 0 then
		return tab_title
	end
	local pane = read(tab, "active_pane", "active_pane")
	local title = read(pane, "title", "get_title")
	if title and #title > 0 then
		return wezterm.truncate_right(M.shorten_path(strip_listen_socket(title)), 40)
	end
	return M.get_prog(pane) or "shell"
end

local vi_patterns = {
	"^n?vim",
	"^git", -- from `git commit`
	"^gc", -- also covers gca
}

---Whether the pane runs something that handles Alt+hjkl itself (vim, or git
---opening an editor).
---@param pane PaneInformation|Pane
---@return boolean
M.isViProcess = function(pane)
	local prog = M.get_prog(pane)
	if not prog then
		return false
	end
	for _, ptrn in ipairs(vi_patterns) do
		if prog:find(ptrn) ~= nil then
			return true
		end
	end
	return false
end

---returns wezterm's config dir, respecting XDG_CONFIG_HOME and falling back to HOME/.config (Linux/macOS) or %USERPROFILE%/.config (Windows)
---@return string
function M.get_config_dir()
	local dir = os.getenv("XDG_CONFIG_HOME")
	if dir then
		return dir .. "/wezterm"
	end

	local home = os.getenv("HOME")
	if home then
		dir = home .. "/.config"
		return dir .. "/wezterm"
	end

	-- Try Windows fallback
	local userprofile = os.getenv("USERPROFILE")
	if userprofile then
		dir = userprofile .. "\\.config"
		return dir .. "\\wezterm"
	end

	-- Last resort: current directory
	return ".wezterm"
end

M.conditionalActivatePane = function(window, pane, pane_direction, vim_direction)
	if M.isViProcess(pane) then
		window:perform_action(
			-- This should match the keybinds you set in Neovim.
			act.SendKey({ key = vim_direction, mods = "ALT" }),
			pane
		)
	else
		window:perform_action(act.ActivatePaneDirection(pane_direction), pane)
	end
end

return M
