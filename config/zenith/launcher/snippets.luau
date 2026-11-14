--!strict
-- Zenith Launcher — Snippets e comandos rápidos de manutenção do sistema
-- Paridade com LauncherData.js da Quickshell

local Snippets = {}

export type SnippetItem = {
    name: string,
    cmd: string,
    tags: string,
    icon: string,
}

local SNIPPETS: { SnippetItem } = {
    { name = "NixOS Rebuild", cmd = "nh os switch /etc/nixos", tags = "nix nixos rebuild switch system", icon = "󱄅" },
    { name = "Home Manager Switch", cmd = "nh home switch /etc/nixos/home/lucas", tags = "nix home-manager switch deploy", icon = "󱄅" },
    { name = "Flake Check", cmd = "nix flake check --no-build /etc/nixos", tags = "nix flake check validate lint", icon = "󰄬" },
    { name = "Flake Update", cmd = "nix flake update --flake /etc/nixos", tags = "nix flake update inputs", icon = "󰑐" },
    { name = "Garbage Collect", cmd = "nix-collect-garbage -d && sudo nix-collect-garbage -d", tags = "nix garbage collect gc cleanup space", icon = "󰆴" },
    { name = "Store Optimize", cmd = "nix store optimise", tags = "nix store optimise deduplicate", icon = "󰆦" },
    { name = "Hyprland Reload", cmd = "hyprctl reload", tags = "hyprland reload config wm", icon = "󰑐" },
    { name = "Hyprland Clients", cmd = "hyprctl clients -j | jq '.[].title'", tags = "hyprland windows clients list", icon = "󰖲" },
    { name = "Git Status (/etc/nixos)", cmd = "cd /etc/nixos && git status --short", tags = "git status nixos changes", icon = "󰊢" },
    { name = "Git Diff (/etc/nixos)", cmd = "cd /etc/nixos && git diff --stat", tags = "git diff nixos changes", icon = "󰊢" },
    { name = "System Generations", cmd = "sudo nix-env --list-generations -p /nix/var/nix/profiles/system | tail -10", tags = "nix generations system list history", icon = "󰋚" },
    { name = "Disk Usage", cmd = "df -h / /nix/store /home | column -t", tags = "disk usage space storage df", icon = "󰋊" },
    { name = "Network Status", cmd = "nmcli device status && echo '---' && ip -brief addr", tags = "network wifi nmcli ip status", icon = "󰖩" },
    { name = "PipeWire Status", cmd = "wpctl status", tags = "audio pipewire wireplumber status", icon = "󰕾" },
    { name = "Systemd Failed", cmd = "systemctl --user --failed && systemctl --failed", tags = "systemd failed services errors", icon = "󰅚" },
    { name = "Journal Errors", cmd = "journalctl -p err -b --no-pager -n 30", tags = "journal errors log boot current", icon = "󰅙" },
    { name = "Kill by Name", cmd = "pkill -f ", tags = "kill process pkill terminate", icon = "󰅚" },
    { name = "Monitor Htop", cmd = "foot -e htop", tags = "htop top cpu ram monitor", icon = "󰒓" },
}

Snippets.SNIPPETS = SNIPPETS

function Snippets.search(term: string, limit: number?): { SnippetItem }
    local max_items = limit or 30
    local raw_term = string.match(term or "", "^%s*(.-)%s*$") or ""
    local clean_term = string.lower(raw_term)

    if #clean_term == 0 then
        local res: { SnippetItem } = {}
        for i = 1, math.min(#SNIPPETS, max_items) do
            table.insert(res, SNIPPETS[i])
        end
        return res
    end

    local results: { SnippetItem } = {}
    for _, item in ipairs(SNIPPETS) do
        local name_match = string.find(string.lower(item.name), clean_term, 1, true)
        local cmd_match = string.find(string.lower(item.cmd), clean_term, 1, true)
        local tag_match = string.find(string.lower(item.tags), clean_term, 1, true)
        if name_match or cmd_match or tag_match then
            table.insert(results, item)
            if #results >= max_items then
                break
            end
        end
    end

    return results
end

return Snippets
