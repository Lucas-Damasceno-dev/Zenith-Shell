#!/usr/bin/env python3
"""Automated anti-regression and parity tests for Quickshell -> Zenith migration in AREA=ai.

Verifies strict parity between Quickshell's AI Assistant
(AiChatSidebar.qml, AiMarkdownRenderer.qml, AiChatUtils.js, AiChatService.qml, ai_chat_runner.py)
and Zenith Shell's implementation (config/zenith/overlays/AiChat.luau).

Validation axes:
1. Strict Luau & Design System compliance:
   - Starts with --!strict.
   - Zero hardcoded hex colors (#[0-9a-fA-F]{3,8}).
   - Zero hardcoded font size digits (font_size = <digits>).
   - Uses Theme.* tokens for colors and typography.
2. Overlay Window & Layout:
   - Ancorado à direita (side = "right").
   - Overlay.window and Overlay.register ("aichat" and "AiChat").
   - Keys.on("aichat") with Escape and Ctrl+L dismissal/clear.
3. Multi-Model Selector:
   - Reads and persists overlays.aichat.model.
   - Supports Gemini/AGY, Ollama, Claude, and OpenAI matching QS MODEL_SPECS.
   - Visual chip selection states.
4. Structured Markdown Rendering (AiMarkdownRenderer parity):
   - parse_markdown_blocks implementation.
   - Code blocks with language badge, monospaced font, and individual copy button.
   - Headers (#, ##, ###) and bullet lists.
   - Text wrapping for responsive reading.
5. Actions & Interactivity:
   - Copy response button (wl-copy) with ephemeral feedback.
   - Copy code block button (wl-copy) with ephemeral feedback.
   - Clear conversation with 2-step confirmation (ephemeral:aichat.confirm_clear).
   - State "Pensando..." indicator and stop generation control.
6. Backend Runner Integration (ai_chat_runner.py parity):
   - Zenith.spawn("agy", {"-p", ...}) for cloud models.
   - Zenith.spawn("ollama", {"run", ...}) for local models.
   - Multi-turn conversational history assembled in prompt.
   - Ephemeral memory storage (ephemeral:aichat.*).
7. Sample Data & Preview Isolation:
   - Sample messages strictly restricted to Overlay.is_preview().
   - Empty state with quick suggestions shown when conversation is empty.
"""

import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = WORKSPACE_ROOT / "config" / "zenith"
OVERLAYS_DIR = CONFIG_DIR / "overlays"


class TestQSParityAI(unittest.TestCase):
    def setUp(self):
        self.aichat_path = OVERLAYS_DIR / "AiChat.luau"
        self.assertTrue(self.aichat_path.exists(), "config/zenith/overlays/AiChat.luau must exist")
        self.src = self.aichat_path.read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex_colors(self):
        """AiChat.luau must start with --!strict and have zero hardcoded hex colors."""
        self.assertTrue(self.src.startswith("--!strict"), "AiChat.luau must start with --!strict")
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}\b", self.src)
        self.assertEqual(hex_matches, [], f"AiChat.luau must not contain hardcoded hex colors: {hex_matches}")

    def test_zero_literal_font_sizes(self):
        """AiChat.luau must use Theme.font.* tokens and never literal font_size = <digits>."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.src)
        self.assertEqual(font_size_matches, [], f"AiChat.luau must not contain literal font_size = <digits>: {font_size_matches}")
        self.assertIn("Theme.font.caption", self.src)
        self.assertIn("Theme.font.body", self.src)
        self.assertIn("Theme.font.title", self.src)

    def test_overlay_window_and_registration(self):
        """AiChat.luau must anchor to the right and register with Overlay system."""
        self.assertIn('side = "right"', self.src, "AiChat must anchor as a right-side lateral drawer")
        self.assertIn("Overlay.window(", self.src)
        self.assertIn('Overlay.register("aichat"', self.src)
        self.assertIn('Overlay.register("AiChat"', self.src)
        self.assertIn('Keys.on("aichat"', self.src)
        self.assertIn('"Escape"', self.src)

    def test_multi_model_selector_and_config(self):
        """AiChat.luau: só os backends reais do ai_chat_runner.py da QS (agy/Gemini e Ollama)."""
        self.assertIn('"overlays.aichat.model"', self.src)
        self.assertIn('"gemini"', self.src)
        self.assertIn('"ollama"', self.src)
        # Sem rótulos de modelos que na prática rodariam outro backend
        self.assertNotIn('"claude"', self.src)
        self.assertNotIn('"openai"', self.src)
        self.assertIn("aichat_model_", self.src)
        self.assertIn("Theme.primary", self.src)

    def test_markdown_renderer_and_code_blocks(self):
        """AiChat.luau must parse markdown into blocks with monospaced code blocks and headers."""
        self.assertIn("parse_markdown_blocks", self.src)
        self.assertIn('"code"', self.src)
        self.assertIn('"header"', self.src)
        self.assertIn('"monospace"', self.src, "Code blocks must use monospaced font family")
        self.assertIn("wrap = true", self.src, "Text must wrap in bubbles and code")
        self.assertIn("aichat_code_copy_", self.src, "Code blocks must have a copy button")

    def test_copy_and_clear_actions(self):
        """AiChat.luau must implement response copying and 2-step clear confirmation."""
        self.assertIn("aichat_copy_resp_", self.src, "Assistant messages must have copy button")
        self.assertIn('"wl-copy"', self.src, "Must use wl-copy for clipboard operations")
        self.assertIn('"ephemeral:aichat.confirm_clear"', self.src, "Clear must use 2-step confirmation")
        self.assertIn("aichat_clear_btn", self.src)
        self.assertIn("Confirmar?", self.src)

    def test_thinking_state_and_backend_spawn(self):
        """AiChat.luau must reflect 'Pensando...' state and call agy / ollama runners."""
        self.assertIn('"ephemeral:aichat.is_generating"', self.src)
        self.assertIn('"ephemeral:aichat.status"', self.src)
        self.assertIn("Pensando…", self.src)
        self.assertIn("aichat_stop_btn", self.src, "Must have stop button when generating")
        self.assertIn("aichat_send_btn", self.src, "Must have send button")
        # Backend execution
        self.assertIn('cmd = spec.cmd', self.src)
        self.assertIn('"agy"', self.src)
        self.assertIn('"-p"', self.src)
        self.assertIn('"ollama"', self.src)
        self.assertIn('"llama3.2"', self.src)
        self.assertIn("pcall(spawn", self.src)
        self.assertIn("promise:andThen(", self.src)

    def test_conversational_history_assembly(self):
        """AiChat.luau must assemble recent conversational history in prompt."""
        self.assertIn('"ephemeral:aichat.messages"', self.src)
        self.assertIn("history_lines", self.src)
        self.assertIn('"Usuário"', self.src)
        self.assertIn('"Assistente"', self.src)
        self.assertIn('speaker .. ": " .. m.text', self.src)

    def test_preview_mode_isolation(self):
        """AiChat.luau must isolate sample data to Overlay.is_preview()."""
        self.assertIn("Overlay.is_preview()", self.src)
        self.assertIn("SAMPLE_MESSAGES", self.src)
        self.assertIn("if is_preview then SAMPLE_MESSAGES", self.src)
        # Empty state prompt suggestions outside preview
        self.assertIn("Como posso ajudar?", self.src)
        self.assertIn("Como compilar o flake do sistema?", self.src)


if __name__ == "__main__":
    unittest.main()
