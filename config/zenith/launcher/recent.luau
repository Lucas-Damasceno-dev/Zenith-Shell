--!strict
-- Zenith Launcher — Leitor de arquivos recentes, projetos e busca em disco
-- Paridade com launcher_recent_files.sh e launcher_recent_projects.sh da Quickshell via Zenith.spawn

local Store = Zenith.import("core/store")

local Recent = {}

local SAMPLE_FILES = {
    "/etc/nixos/flake.nix",
    "/etc/nixos/configuration.nix",
    "/home/lucas/Documents/dev/zenith/crates/zenith-core",
    "/home/lucas/Documents/dev/zenith/config/zenith/init.luau",
    "/home/lucas/.local/share/recently-used.xbel",
}
Recent.SAMPLE_FILES = SAMPLE_FILES

local SAMPLE_PROJECTS = {
    "/etc/nixos",
    "/home/lucas/Documents/03_Desenvolvimento/projects",
}
Recent.SAMPLE_PROJECTS = SAMPLE_PROJECTS

local function split_lines(raw: string): { string }
    local lines: { string } = {}
    for line in string.gmatch(raw, "[^\r\n]+") do
        local trimmed = string.match(line, "^%s*(.-)%s*$") or ""
        if #trimmed > 0 then
            table.insert(lines, trimmed)
        end
    end
    return lines
end

function Recent.get_recent_files(query: string, is_preview: boolean): { string }
    if is_preview then
        return SAMPLE_FILES
    end

    local cached = Store.get("ephemeral:launcher.recent_files", nil)
    local last_query = tostring(Store.get("ephemeral:launcher.rf_query", nil) or "")
    local is_fetching = Store.get("ephemeral:launcher.rf_fetching", false) == true

    if cached == nil or last_query ~= query then
        if not is_fetching then
            Store.set("ephemeral:launcher.rf_fetching", true)
            Store.set("ephemeral:launcher.rf_query", query)

            local native_rf = (Zenith.Services :: any).RecentFiles
            if type(native_rf) == "function" then
                native_rf(query, 30):andThen(function(list: any): any
                    Store.set("ephemeral:launcher.rf_fetching", false)
                    Store.set("ephemeral:launcher.recent_files", if type(list) == "table" then list else {})
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:launcher.rf_fetching", false)
                    return nil
                end)
            else
                Store.set("ephemeral:launcher.rf_fetching", false)
                Store.set("ephemeral:launcher.recent_files", {})
            end
        end
    end

    if type(cached) == "table" then
        return cached :: { string }
    end
    return {}
end

function Recent.get_files(query: string, is_preview: boolean): { string }
    if is_preview then
        return SAMPLE_FILES
    end

    local cached = Store.get("ephemeral:launcher.fd_files", nil)
    local last_query = tostring(Store.get("ephemeral:launcher.fd_query", nil) or "")
    local is_fetching = Store.get("ephemeral:launcher.fd_fetching", false) == true

    if cached == nil or last_query ~= query then
        if not is_fetching then
            Store.set("ephemeral:launcher.fd_fetching", true)
            Store.set("ephemeral:launcher.fd_query", query)

            local search_term = if #query > 0 then query else "."

            local p = Zenith.spawn("fd", { "--hidden", "--exclude", ".git", "--max-results", "40", search_term }, 2500)
            p:andThen(function(res: any): any
                Store.set("ephemeral:launcher.fd_fetching", false)
                if res and type(res.stdout) == "string" then
                    local parsed = split_lines(res.stdout)
                    Store.set("ephemeral:launcher.fd_files", parsed)
                else
                    Store.set("ephemeral:launcher.fd_files", {})
                end
                return nil
            end):catch(function(_err: any): any
                Store.set("ephemeral:launcher.fd_fetching", false)
                return nil
            end)
        end
    end

    if type(cached) == "table" then
        return cached :: { string }
    end
    return {}
end

function Recent.get_recent_projects(query: string, is_preview: boolean): { string }
    if is_preview then
        return SAMPLE_PROJECTS
    end

    local cached = Store.get("ephemeral:launcher.recent_projects", nil)
    local last_query = tostring(Store.get("ephemeral:launcher.rp_query", nil) or "")
    local is_fetching = Store.get("ephemeral:launcher.rp_fetching", false) == true

    if cached == nil or last_query ~= query then
        if not is_fetching then
            Store.set("ephemeral:launcher.rp_fetching", true)
            Store.set("ephemeral:launcher.rp_query", query)

            local native_rp = (Zenith.Services :: any).RecentProjects
            if type(native_rp) == "function" then
                native_rp(query, 30):andThen(function(list: any): any
                    Store.set("ephemeral:launcher.rp_fetching", false)
                    Store.set("ephemeral:launcher.recent_projects", if type(list) == "table" then list else {})
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:launcher.rp_fetching", false)
                    return nil
                end)
            else
                Store.set("ephemeral:launcher.rp_fetching", false)
                Store.set("ephemeral:launcher.recent_projects", {})
            end
        end
    end

    if type(cached) == "table" then
        return cached :: { string }
    end
    return {}
end

return Recent
