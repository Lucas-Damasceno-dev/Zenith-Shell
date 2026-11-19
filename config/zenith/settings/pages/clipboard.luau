--!strict
-- Zenith Desktop Shell — Settings: Clipboard
-- Histórico do cliphist (serviço zenith-cliphist) com overlay de cópia rápida.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local C = Zenith.import("settings/components")

local STATUS_KEY = "ephemeral:clipboard.status"

local function wipe_history()
    Store.set(STATUS_KEY, "")
    if Overlay.is_preview and Overlay.is_preview() then
        Store.set(STATUS_KEY, "Ação desativada no modo prévia.")
        return
    end
    local spawn_fn = (Zenith :: any).spawn
    if type(spawn_fn) ~= "function" then
        Store.set(STATUS_KEY, "cliphist indisponível.")
        return
    end
    local ok, p = pcall(function()
        return Zenith.spawn("cliphist", { "wipe" }, 3000)
    end)
    if not ok or not p then
        Store.set(STATUS_KEY, "cliphist indisponível ou erro ao invocar.")
        return
    end
    if type(p.andThen) == "function" then
        p:andThen(function(res: any)
            if res and res.code == 0 then
                Store.set(STATUS_KEY, "Histórico limpo com sucesso.")
            else
                local code_str = if res and res.code ~= nil then tostring(res.code) else "desconhecido"
                Store.set(STATUS_KEY, "Falha ao limpar histórico (código " .. code_str .. ").")
            end
            return nil
        end, function(_err: any)
            Store.set(STATUS_KEY, "Falha ao limpar histórico (cliphist ausente).")
            return nil
        end)
    end
    if type(p.catch) == "function" then
        p:catch(function(_err: any)
            Store.set(STATUS_KEY, "Falha ao limpar histórico (cliphist ausente).")
            return nil
        end)
    end
end

local function ClipboardPage()
    local function num(key: string, default: number): number
        return tonumber(Store.get(key, default)) or default
    end

    local status_msg = tostring(Store.get(STATUS_KEY, "") or "")
    local mgmt_children: { any } = {
        C.row({
            C.confirm_button("btn_clipboard_wipe", "󰆴", "Limpar histórico", wipe_history),
        }),
    }
    if status_msg ~= "" then
        local is_err = string.find(status_msg, "Falha") ~= nil or string.find(status_msg, "indisponível") ~= nil
        table.insert(mgmt_children, Zenith.Text({
            id = "clipboard_wipe_status_text",
            text = status_msg,
            font_size = Theme.font.caption,
            color = if is_err then Theme.error else Theme.primary,
        }))
    end

    return C.page("settings_page_clipboard", "Área de Transferência", "Histórico de cópias e recortes recentes.", {
        C.preview("clipboard_showcase_banner", "clipboard"),
        C.section("Menu ao clicar", "Prévia do histórico de cópia aberto ao clicar no widget.", {
            C.overlay_preview("preview_clipboard", "Clipboard"),
        }),
        C.enable_card("clipboard", "Habilita ou oculta o atalho da área de transferência."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({ C.toggle("toggle_clipboard_count", "bar.clipboard.show_count", false, "󰎤", "Contagem", "Exibe a quantidade de itens salvos") }),
        }),
        C.section("Janela e Histórico", "Dimensões e capacidade do menu de histórico.", {
            C.grid({
                C.stepper("stepper_clipboard_max_items", "Itens visíveis (itens)", "󰅍", num("overlays.clipboard.max_items", 8), 5, 25, 1, { 5, 8, 12, 16, 20 }, function(v: number)
                    Store.set("overlays.clipboard.max_items", v)
                end),
                C.stepper("stepper_clipboard_width", "Largura da janela (px)", "󰹑", num("overlays.clipboard.width", 400), 320, 600, 20, { 360, 400, 460, 520 }, function(v: number)
                    Store.set("overlays.clipboard.width", v)
                end),
            }, 2),
        }),
        C.section("Gerenciamento", "Limpeza e manutenção do banco de histórico.", mgmt_children),
        C.section("Ações Rápidas", "Acesso direto à área de transferência e redefinição.", {
            C.grid({
                C.button("btn_clipboard_open_overlay", "󰅌", "Abrir Histórico de Cópia", function()
                    Zenith.action("popup:toggle:Clipboard")
                end, true),
                C.confirm_button("btn_clipboard_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.clipboard")
                end),
            }, 2),
        }),
    })
end

return ClipboardPage
