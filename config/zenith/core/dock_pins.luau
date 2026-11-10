--!strict
-- Zenith Desktop Shell — Utilitários de Fixação do Dock (dock_pins)
-- Gerencia aplicativos fixados no dock (leitura, escrita, alternância e resolução via Launcher).
-- Sem estado próprio; lê e persiste via core/store.

local Store = Zenith.import("core/store")

export type PinnedApp = {
	name: string,
	exec: string,
	class: string,
	icon: string?,
}

export type DockPinsApi = {
	pinned_list: () -> { PinnedApp },
	is_pinned_class: (class: string) -> boolean,
	is_pinned: (class: string) -> boolean,
	toggle_pin: (class: string, name: string?, exec: string?, icon: string?) -> (),
	resolve_desktop_app: (class: string, name: string) -> (string?, string?, string?),
	set_pinned: (list: { PinnedApp }) -> (),
	DEFAULT_PINNED: { PinnedApp },
}

local DEFAULT_PINNED: { PinnedApp } = {
	{ name = "Terminal", exec = "foot", class = "foot", icon = "foot" },
	{ name = "Navegador", exec = "brave", class = "brave-browser", icon = "brave-browser" },
}

local function pinned_list(): { PinnedApp }
	local stored = Store.get("dock.pinned", nil)
	if stored == nil then
		return DEFAULT_PINNED
	end
	if type(stored) == "table" then
		local out: { PinnedApp } = {}
		for _, p in ipairs(stored) do
			if type(p) == "table" and type(p.class) == "string" and p.class ~= "" then
				table.insert(out, {
					name = tostring(p.name or p.class),
					exec = tostring(p.exec or p.class),
					class = p.class,
					icon = p.icon,
				})
			end
		end
		return out
	end
	return DEFAULT_PINNED
end

local function clean_exec(raw: string): string
	local tokens: { string } = {}
	for part in string.gmatch(raw, "%S+") do
		if not string.match(part, "^%%") then
			table.insert(tokens, part)
		end
	end
	local res = table.concat(tokens, " ")
	return if res ~= "" then res else raw
end

local function get_exec_basename(exec_str: string): string
	local first = string.match(exec_str, "^(%S+)") or exec_str
	local base = string.match(first, "([^/]+)$") or first
	return base
end

local function resolve_desktop_app(class: string, name: string): (string?, string?, string?)
	local get_apps = if Zenith.Services and type(Zenith.Services.Launcher) == "function" then Zenith.Services.Launcher else nil
	if not get_apps then
		return nil, nil, nil
	end

	local ok, apps = pcall(function()
		return get_apps("", 2000)
	end)
	if not ok or type(apps) ~= "table" then
		return nil, nil, nil
	end

	local class_low = string.lower(class)
	local name_low = string.lower(name)

	-- Passada 1: correspondência forte por StartupWMClass / classe / id / exec basename
	for _, app in ipairs(apps) do
		if type(app) == "table" then
			local wm_class = (app :: any).StartupWMClass or (app :: any).startup_wm_class or (app :: any).class
			if type(wm_class) == "string" and string.lower(wm_class) == class_low then
				local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
				local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
				local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
				return exec, icon, resolved_name
			end

			local app_id = (app :: any).id
			if type(app_id) == "string" and app_id ~= "" then
				local id_low = string.lower(app_id)
				local id_stripped = string.gsub(id_low, "%.desktop$", "")
				if id_low == class_low or id_stripped == class_low then
					local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
					local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
					local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
					return exec, icon, resolved_name
				end
			end

			if type(app.exec) == "string" and app.exec ~= "" then
				local base_low = string.lower(get_exec_basename(app.exec))
				if base_low == class_low then
					local exec = clean_exec(app.exec)
					local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
					local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
					return exec, icon, resolved_name
				end
			end
		end
	end

	-- Passada 2: correspondência por nome
	for _, app in ipairs(apps) do
		if type(app) == "table" and type(app.name) == "string" and app.name ~= "" then
			local app_name_low = string.lower(app.name)
			if app_name_low == class_low or (name_low ~= "" and app_name_low == name_low) then
				local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
				local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
				local resolved_name = app.name
				return exec, icon, resolved_name
			end
		end
	end

	return nil, nil, nil
end

local function set_pinned(list: { PinnedApp })
	Store.set("dock.pinned", list)
end

local function is_pinned_class(class: string): boolean
	local class_low = string.lower(class)
	for _, p in ipairs(pinned_list()) do
		if string.lower(p.class) == class_low then
			return true
		end
	end
	return false
end

local function toggle_pin(class: string, name: string?, exec: string?, icon: string?)
	local list = table.clone(pinned_list())
	if is_pinned_class(class) then
		for i = #list, 1, -1 do
			if string.lower(list[i].class) == string.lower(class) then
				table.remove(list, i)
			end
		end
	else
		local res_exec, res_icon, res_name = resolve_desktop_app(class, name or class)
		table.insert(list, {
			name = res_name or name or class,
			exec = res_exec or exec or class,
			class = class,
			icon = res_icon or icon or class,
		})
	end
	set_pinned(list)
end

local dock_pins: DockPinsApi = {
	pinned_list = pinned_list,
	is_pinned_class = is_pinned_class,
	is_pinned = is_pinned_class,
	toggle_pin = toggle_pin,
	resolve_desktop_app = resolve_desktop_app,
	set_pinned = set_pinned,
	DEFAULT_PINNED = DEFAULT_PINNED,
}

return dock_pins
