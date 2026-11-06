--!strict
-- Zenith Desktop Shell — Settings: Clipboard
-- Histórico do cliphist (serviço zenith-cliphist) com overlay de cópia rápida.

local C = Zenith.import("settings/components")

local function ClipboardPage()
    return C.page("settings_page_clipboard", "Clipboard", "Histórico do cliphist. Requer o serviço zenith-cliphist (Home Manager: enableClipboardHistory; manual: just install).", {
        C.preview("clipboard_showcase_banner", "clipboard"),
        C.enable_card("clipboard", "Habilita ou oculta o atalho do histórico do clipboard."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({ C.toggle("toggle_clipboard_count", "bar.clipboard.show_count", false, "󰎤", "Contagem") }),
        }),
    })
end

return ClipboardPage
