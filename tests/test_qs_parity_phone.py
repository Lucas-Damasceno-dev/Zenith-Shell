#!/usr/bin/env python3
"""Automated anti-regression tests for Quickshell Parity: Phone & ErrorLog (AREA=phone).

Validates parity of Zenith overlays and bar widgets with Quickshell equivalents:
1. Phone.luau:
   - Hero Device Card with phone icon, status indicator dot, device name, and connection state.
   - Real-time battery status card with percentage, charging indicator, and meter.
   - Standby card for disconnected states.
   - 6 Quick Actions (Ring device, Send clipboard, SMS messages, Send ping, Files & storage, KDE Connect app).
   - Quick text and URL sharing field with inline submit.
   - Escape shortcut handling via Keys.on("phone", ...).
   - Safe execution of kdeconnect-cli with argument list via Zenith.spawn.
   - Preview mode isolation with mock smartphone data and inert actions.
2. ErrorLog.luau:
   - Header with error icon, title, and count badge.
   - Header action buttons: "AI Explain", "Copiar logs" (wl-copy integration), and "Atualizar".
   - Scrollable log view with highlighted error/warning lines.
   - Escape shortcut handling via Keys.on("errorlog", ...).
   - Retrieval of user journal errors (-p warning) via Zenith.spawn without shell injection.
   - Preview mode isolation with mock log entries and inert actions.
3. bar/kdeconnect.luau:
   - Queries real KDE Connect status (reachability, device name, battery, charging).
   - Opens popup:toggle:Phone on click.
   - Ring shortcut on right click, Ping shortcut on middle click.
4. bar/degraded.luau:
   - Real degradation state inspection (systemctl --user --failed).
   - Opens popup:toggle:ErrorLog on click.
   - Displays issue count when active.
5. Strict adherence to design tokens:
   - Strict typing (--!strict).
   - Zero hardcoded hex color literals (#[0-9a-fA-F]{6}).
   - Zero font sizes below 10px.
"""

import os
import re
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(ROOT, "config", "zenith")
OVERLAYS_DIR = os.path.join(ZENITH_DIR, "overlays")
BAR_DIR = os.path.join(ZENITH_DIR, "bar")


class TestQuickshellParityPhoneAndErrorLog(unittest.TestCase):
    def read_file(self, path: str) -> str:
        self.assertTrue(os.path.exists(path), f"Arquivo não encontrado: {path}")
        with open(path, "r", encoding="utf-8") as f:
            return f.read()

    def test_strict_typing_and_design_system_compliance(self):
        """Valida que todos os arquivos tocados cumprem --!strict, sem hex fixo e sem fontes < 10."""
        files = [
            os.path.join(OVERLAYS_DIR, "Phone.luau"),
            os.path.join(OVERLAYS_DIR, "ErrorLog.luau"),
            os.path.join(BAR_DIR, "kdeconnect.luau"),
            os.path.join(BAR_DIR, "degraded.luau"),
        ]
        for fpath in files:
            content = self.read_file(fpath)
            basename = os.path.basename(fpath)
            self.assertTrue(content.startswith("--!strict"), f"{basename} deve iniciar com --!strict")

            # Zero hex color literals
            hex_matches = re.findall(r"#[0-9a-fA-F]{6}", content)
            self.assertEqual(hex_matches, [], f"{basename} contém cores hexadecimais fixas: {hex_matches}")

            # Zero font sizes below 10px
            small_fonts = re.findall(r"font_size\s*=\s*([0-9]+)", content)
            for size_str in small_fonts:
                size = int(size_str)
                self.assertGreaterEqual(size, 10, f"{basename} possui font_size={size} (< 10px proíbido)")

    def test_phone_overlay_structure_and_parity(self):
        """Valida paridade estrutural do overlay Phone.luau com PhonePopup.qml."""
        src = self.read_file(os.path.join(OVERLAYS_DIR, "Phone.luau"))

        # Overlay primitives
        self.assertIn("Overlay.window", src, "Phone.luau deve utilizar Overlay.window")
        self.assertIn("Overlay.register", src, "Phone.luau deve registrar-se via Overlay.register")
        self.assertIn('Overlay.register("phone"', src, "Phone.luau deve registrar 'phone'")
        self.assertIn('Overlay.register("Phone"', src, "Phone.luau deve registrar 'Phone'")
        self.assertIn("Overlay.is_preview", src, "Phone.luau deve suportar modo de prévia")

        # Geometry & Focus
        self.assertIn("width = 380", src, "Phone.luau deve adotar largura padrão 380px")
        self.assertIn('focus = "phone_share_input"', src, "Phone.luau deve focar no campo de envio de texto")

        # Key handling
        self.assertIn('Keys.on("phone"', src, "Phone.luau deve capturar teclas com Keys.on('phone')")
        self.assertIn('"close"', src, "Phone.luau deve retornar 'close' ao pressionar Escape")

        # 6 Quick Actions
        actions = ["Tocar Celular", "Enviar Clipboard", "SMS", "Enviar Ping", "Arquivos e Fotos", "Ajustes"]
        for act in actions:
            self.assertTrue(
                re.search(re.escape(act), src, re.IGNORECASE),
                f"Phone.luau deve conter a ação rápida: {act}",
            )

        # Quick text/URL share
        self.assertIn("ENVIAR TEXTO OU LINK", src, "Phone.luau deve conter seção de envio de texto/link")
        self.assertIn("phone_share_input", src, "Phone.luau deve conter campo phone_share_input")
        self.assertIn("--share-text", src, "Phone.luau deve utilizar kdeconnect-cli --share-text")

        # Commands via Zenith.spawn with args
        self.assertIn("kdeconnect-cli", src, "Phone.luau deve invocar kdeconnect-cli")
        self.assertIn("busctl", src, "Phone.luau deve consultar telemetria via busctl")
        self.assertIn("--ring", src, "Phone.luau deve suportar comando --ring")
        self.assertIn("--send-clipboard", src, "Phone.luau deve suportar comando --send-clipboard")
        self.assertIn("--ping", src, "Phone.luau deve suportar comando --ping")
        self.assertIn("--mount", src, "Phone.luau deve suportar comando --mount")

    def test_error_log_overlay_structure_and_parity(self):
        """Valida paridade estrutural do overlay ErrorLog.luau com ErrorLogPopup.qml."""
        src = self.read_file(os.path.join(OVERLAYS_DIR, "ErrorLog.luau"))

        # Overlay primitives
        self.assertIn("Overlay.window", src, "ErrorLog.luau deve utilizar Overlay.window")
        self.assertIn("Overlay.register", src, "ErrorLog.luau deve registrar-se via Overlay.register")
        self.assertIn('Overlay.register("errorlog"', src, "ErrorLog.luau deve registrar 'errorlog'")
        self.assertIn('Overlay.register("ErrorLog"', src, "ErrorLog.luau deve registrar 'ErrorLog'")
        self.assertIn("Overlay.is_preview", src, "ErrorLog.luau deve suportar modo de prévia")

        # Geometry
        self.assertIn("width = 500", src, "ErrorLog.luau deve adotar largura padrão 500px")
        self.assertIn("height = 460", src, "ErrorLog.luau deve adotar altura padrão 460px")

        # Key handling
        self.assertIn('Keys.on("errorlog"', src, "ErrorLog.luau deve capturar teclas com Keys.on('errorlog')")

        # Header Actions
        self.assertIn("AI Explain", src, "ErrorLog.luau deve conter botão 'AI Explain'")
        self.assertIn("Copiar logs", src, "ErrorLog.luau deve conter botão 'Copiar logs'")
        self.assertIn("Atualizar", src, "ErrorLog.luau deve conter botão 'Atualizar'")

        # Log inspection & formatting
        self.assertIn("journalctl", src, "ErrorLog.luau deve inspecionar journalctl")
        self.assertIn("wl-copy", src, "ErrorLog.luau deve copiar logs via wl-copy")
        self.assertIn("format_diagnostic_prompt", src, "AI Explain deve formatar e copiar prompt diagnóstico real")
        self.assertNotIn("Analisando ocorrências do sistema com assistente inteligente", src)
        self.assertIn("is_issue_line", src, "ErrorLog.luau deve classificar linhas com is_issue_line")
        self.assertIn("Overlay.list", src, "ErrorLog.luau deve utilizar lista rolável Overlay.list")

    def test_bar_kdeconnect_parity(self):
        """Valida conformidade e paridade do widget bar/kdeconnect.luau."""
        src = self.read_file(os.path.join(BAR_DIR, "kdeconnect.luau"))

        self.assertIn('"zenith_kdeconnect_widget"', src, "Widget deve ter id raiz zenith_kdeconnect_widget")
        self.assertIn('Store.get("bar.kdeconnect.enabled"', src, "Widget deve verificar bar.kdeconnect.enabled")
        self.assertIn('popup:toggle:Phone', src, "Clique principal deve acionar popup:toggle:Phone")
        self.assertIn('--ring', src, "Botão direito deve acionar ring do celular")
        self.assertIn('--ping', src, "Botão do meio deve acionar ping no celular")
        self.assertIn('kdeconnect-cli', src, "Widget deve integrar-se ao kdeconnect-cli")

    def test_bar_degraded_parity(self):
        """Valida conformidade e paridade do widget bar/degraded.luau."""
        src = self.read_file(os.path.join(BAR_DIR, "degraded.luau"))

        self.assertIn('"zenith_degraded_widget"', src, "Widget deve ter id raiz zenith_degraded_widget")
        self.assertIn('Store.get("bar.degraded.enabled"', src, "Widget deve verificar bar.degraded.enabled")
        self.assertIn('popup:toggle:ErrorLog', src, "Clique principal deve acionar popup:toggle:ErrorLog")
        self.assertIn('systemctl', src, "Widget deve verificar falhas com systemctl")
        self.assertIn('--failed', src, "Widget deve filtrar unidades com --failed")


if __name__ == "__main__":
    unittest.main()
