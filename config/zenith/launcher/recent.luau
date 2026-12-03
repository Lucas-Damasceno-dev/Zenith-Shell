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

local PYTHON_RECENT_FILES = [[
import os, sys, urllib.parse, xml.etree.ElementTree as ET
xbel = os.path.expanduser('~/.local/share/recently-used.xbel')
term = sys.argv[1].lower() if len(sys.argv) > 1 else ''
max_items = 30
if not os.path.exists(xbel): sys.exit(0)
try:
    tree = ET.parse(xbel)
    items = []
    for bm in tree.getroot().findall('bookmark'):
        href = bm.get('href', '')
        v = bm.get('visited', bm.get('modified', ''))
        if href.startswith('file:///'):
            p = urllib.parse.unquote(href[7:])
            items.append((v, p))
    items.sort(key=lambda x: x[0], reverse=True)
    c = 0
    for _, p in items:
        if not os.path.exists(p): continue
        if term and term not in os.path.basename(p).lower(): continue
        print(p)
        c += 1
        if c >= max_items: break
except Exception: pass
]]

local PYTHON_RECENT_PROJECTS = [[
import os, sys
term = sys.argv[1].lower() if len(sys.argv) > 1 else ''
home = os.path.expanduser('~')
roots = [os.path.join(home, 'Documents'), '/etc/nixos', os.path.join(home, '.local/state/agy-delegate/worktrees')]
projs = []
seen = set()
def check(p):
    if p in seen: return
    g = os.path.join(p, '.git')
    if os.path.isdir(g) or os.path.isfile(g):
        seen.add(p)
        if not term or term in p.lower():
            try: m = os.stat(p).st_mtime
            except OSError: m = 0
            projs.append((m, p))
for r in roots:
    if not os.path.isdir(r): continue
    check(r)
    for root, dirs, _ in os.walk(r, followlinks=False):
        rel = os.path.relpath(root, r)
        d = 0 if rel == '.' else rel.count(os.sep) + 1
        if d >= 4:
            dirs.clear()
            continue
        if '.git' in dirs:
            check(root)
            dirs.remove('.git')
projs.sort(key=lambda x: x[0], reverse=True)
for _, p in projs[:30]:
    print(p)
]]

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
                local p = Zenith.spawn("python3", { "-c", PYTHON_RECENT_FILES, query }, 3000)
                p:andThen(function(res: any): any
                    Store.set("ephemeral:launcher.rf_fetching", false)
                    if res and type(res.stdout) == "string" then
                        local parsed = split_lines(res.stdout)
                        Store.set("ephemeral:launcher.recent_files", parsed)
                    else
                        Store.set("ephemeral:launcher.recent_files", {})
                    end
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:launcher.rf_fetching", false)
                    return nil
                end)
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
                local p = Zenith.spawn("python3", { "-c", PYTHON_RECENT_PROJECTS, query }, 3000)
                p:andThen(function(res: any): any
                    Store.set("ephemeral:launcher.rp_fetching", false)
                    if res and type(res.stdout) == "string" then
                        local parsed = split_lines(res.stdout)
                        Store.set("ephemeral:launcher.recent_projects", parsed)
                    else
                        Store.set("ephemeral:launcher.recent_projects", {})
                    end
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:launcher.rp_fetching", false)
                    return nil
                end)
            end
        end
    end

    if type(cached) == "table" then
        return cached :: { string }
    end
    return {}
end

return Recent
