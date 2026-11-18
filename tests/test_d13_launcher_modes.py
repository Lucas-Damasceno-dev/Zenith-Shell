#!/usr/bin/env python3
"""
Testes de verificação estática e funcional para a Tarefa D13:
Launcher: calculadora, busca web e atalhos Readline/Vim.

Requisitos verificados:
1. Ausência de loadstring/load( (parser próprio seguro) em Launcher.luau
2. Modo calculadora:
   - Avaliador seguro de expressões aritméticas (+, -, *, /, %, ^, parênteses, vírgula decimal)
   - Chave launcher.enable_calc_mode (default true)
   - Card de resultado com id 'launcher_calc_result' e ação 'copy:<valor>' sanitizada (wl-copy por argv)
   - Inclusão como 1º item e sincronização com actionable_indices
3. Busca web:
   - Fallback de busca na web (sem resultados ou último item)
   - Chaves launcher.web_search_fallback (default true) e launcher.web_search_engine (default 'https://duckduckgo.com/?q=')
   - Codificação percent-encoding (RFC 3986)
   - Card com id 'launcher_web_search' e ação 'open:<url>' (xdg-open por argv, sem shell)
4. Atalhos de teclado em Keys.on('launcher'):
   - Readline/Vim: Ctrl+N / Ctrl+J (baixo), Ctrl+P / Ctrl+K (cima)
   - Configuração launcher.tab_behavior ('categories' padrão vs 'items')
   - Preservação de Alt+1..N, Esc para limpar/fechar, e compatibilidade com o engine
"""

import os
from pathlib import Path
import re
import subprocess
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Launcher.luau")
LAUNCHER_VIEW_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "view.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestD13LauncherModes(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(LAUNCHER_PATH), f"Arquivo não encontrado: {LAUNCHER_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_VIEW_PATH), f"Arquivo não encontrado: {LAUNCHER_VIEW_PATH}")
        self.src = read_file(LAUNCHER_PATH)
        self.view_src = read_file(LAUNCHER_VIEW_PATH)

    def test_strict_mode(self):
        """Garante que Launcher.luau mantém a diretiva --!strict no topo."""
        self.assertTrue(self.src.startswith("--!strict"), "Launcher.luau deve ser --!strict")

    def test_no_loadstring_or_load(self):
        """Garante que NÃO é utilizado loadstring ou load para avaliar expressões."""
        self.assertNotIn("loadstring", self.src, "Uso proibido de loadstring encontrado em Launcher.luau")
        # Checa load( como chamada de função
        self.assertIsNone(
            re.search(r"\bload\s*\(", self.src),
            "Chamada proibida de load(...) encontrada em Launcher.luau",
        )

    def test_calculator_configuration_and_keys(self):
        """Verifica leitura da chave launcher.enable_calc_mode com default true."""
        self.assertIn("enable_calc_mode", self.src, "Referência a enable_calc_mode ausente")
        pattern = r'Store\.get\(.*?"launcher\.enable_calc_mode",\s*true\)'
        self.assertRegex(
            self.src, pattern, "launcher.enable_calc_mode deve ser lido com default true"
        )

    def test_calculator_card_element(self):
        """Verifica a presença do card de calculadora com id launcher_calc_result e ação copy:."""
        self.assertIn('"launcher_calc_result"', self.view_src, "ID launcher_calc_result ausente")
        self.assertIn('"copy:"', self.view_src, "Ação copy: ausente no card de calculadora")
        self.assertNotIn("cmd:wl-copy", self.view_src, "texto copiado não passa por shell")
        self.assertIn("sanitize_copy_val", self.view_src, "Função sanitize_copy_val ausente")
        self.assertIn("Resultado: ", self.view_src, "Texto de resultado ausente no card")
        self.assertIn("↵ COPIAR", self.view_src, "Selo ↵ COPIAR ausente no card de calculadora")

    def test_calculator_actionable_indices_contract(self):
        """Card de calculadora usa copy: (wl-copy -- por argv), contado em actionable_indices (popup.rs)."""
        calc_action_pattern = r'on_click\s*=\s*copy_cmd'
        self.assertRegex(self.view_src, calc_action_pattern, "on_click do card de calculadora deve apontar para copy_cmd")
        self.assertIn('local copy_cmd = "copy:" .. sanitized_calc', self.view_src)
        popup_rs = (Path(__file__).resolve().parent.parent / "crates" / "zenith-wayland" / "src" / "popup.rs").read_text(encoding="utf-8")
        self.assertIn('"copy:", "open:"', popup_rs, "actionable_indices deve contar copy:/open:")

    def test_web_search_configuration_and_keys(self):
        """Verifica chaves launcher.web_search_fallback e launcher.web_search_engine."""
        fallback_pattern = r'Store\.get\(.*?"launcher\.web_search_fallback",\s*true\)'
        self.assertRegex(
            self.src, fallback_pattern, "launcher.web_search_fallback deve ser lido com default true"
        )

        engine_pattern = r'Store\.get\(.*?"launcher\.web_search_engine",\s*"https://duckduckgo\.com/\?q="\)'
        self.assertRegex(
            self.src, engine_pattern, "launcher.web_search_engine deve ter default 'https://duckduckgo.com/?q='"
        )

    def test_web_search_card_element(self):
        """Verifica o card de busca web com id launcher_web_search e ação open: (sem shell)."""
        self.assertIn('"launcher_web_search"', self.view_src, "ID launcher_web_search ausente")
        self.assertIn('on_click = "open:" .. search_url', self.view_src, "Ação open: ausente")
        self.assertNotIn("cmd:xdg-open '", self.view_src)
        self.assertIn("url_encode", self.src, "Função url_encode ausente")
        self.assertIn("Pesquisar na web: ", self.view_src, "Texto 'Pesquisar na web:' ausente")
        self.assertIn("↵ PESQUISAR", self.view_src, "Selo ↵ PESQUISAR ausente no card")

    def test_readline_vim_navigation_shortcuts(self):
        """Verifica atalhos Ctrl+N/Ctrl+J (baixo) e Ctrl+P/Ctrl+K (cima) em Keys.on('launcher')."""
        self.assertIn('Keys.on("launcher"', self.src)
        self.assertIn('lkey == "n" or lkey == "j"', self.src, "Atalho Ctrl+N/Ctrl+J ausente")
        self.assertIn('lkey == "p" or lkey == "k"', self.src, "Atalho Ctrl+P/Ctrl+K ausente")
        self.assertIn("math.min(cur + 1, max_count)", self.src, "Lógica de avanço para baixo ausente")
        self.assertIn("math.max(cur - 1, 1)", self.src, "Lógica de recuo para cima ausente")

    def test_tab_behavior_configuration(self):
        """Verifica suporte a launcher.tab_behavior ('categories' vs 'items')."""
        tab_pattern = r'Store\.get\(.*?"launcher\.tab_behavior",\s*"categories"\)'
        self.assertRegex(
            self.src, tab_pattern, "launcher.tab_behavior deve ter default 'categories'"
        )
        self.assertIn('tab_behavior == "categories"', self.src)
        self.assertIn("cycle_category(delta)", self.src)

    def test_preservation_of_existing_features(self):
        """Garante preservação de Escape para limpar query/fechar, Alt+1..N para categorias e preview."""
        self.assertIn('key == "Escape" or key == "Esc"', self.src)
        self.assertIn("mods.alt and not mods.ctrl", self.src)
        self.assertIn("Overlay.is_preview()", self.src)
        self.assertIn("SAMPLE_APPS", self.src)

    def test_safe_arithmetic_parser_replica(self):
        """Testa o algoritmo do avaliador aritmético contra múltiplos casos de borda em Python."""
        def evaluate_calc(raw_query: str):
            trimmed = raw_query.strip()
            if not trimmed:
                return None
            expr = trimmed
            if expr.startswith("="):
                expr = expr[1:].strip()
                if not expr:
                    return None
            else:
                if not any(c in expr for c in ["+", "-", "*", "/", "%", "^"]):
                    return None
                if not any(c.isdigit() for c in expr):
                    return None

            normalized = expr.replace(",", ".")
            if re.search(r"[^0-9\s+\-*/%^().]", normalized):
                return None

            tokens = []
            i = 0
            has_digit = False
            while i < len(normalized):
                c = normalized[i]
                if c.isspace():
                    i += 1
                elif c in "+-*/%^()":
                    tokens.append(c)
                    i += 1
                elif c.isdigit() or c == ".":
                    m = re.match(r"^\d*\.?\d+", normalized[i:])
                    if not m:
                        m = re.match(r"^\d+\.?", normalized[i:])
                    if not m:
                        return None
                    t = m.group(0)
                    if any(ch.isdigit() for ch in t):
                        has_digit = True
                    tokens.append(t)
                    i += len(t)
                else:
                    return None

            if not tokens or not has_digit:
                return None

            pos = 0
            def peek():
                return tokens[pos] if pos < len(tokens) else None
            def get():
                nonlocal pos
                t = peek()
                pos += 1
                return t

            def parse_expr():
                left = parse_term()
                if left is None: return None
                while peek() in ("+", "-"):
                    op = get()
                    right = parse_term()
                    if right is None: return None
                    left = (left + right) if op == "+" else (left - right)
                return left

            def parse_term():
                left = parse_power()
                if left is None: return None
                while peek() in ("*", "/", "%"):
                    op = get()
                    right = parse_power()
                    if right is None: return None
                    if op == "*":
                        left = left * right
                    elif op == "/":
                        if right == 0: return None
                        left = left / right
                    elif op == "%":
                        if right == 0: return None
                        left = left % right
                return left

            def parse_power():
                left = parse_unary()
                if left is None: return None
                if peek() == "^":
                    get()
                    right = parse_power()
                    if right is None: return None
                    left = left ** right
                return left

            def parse_unary():
                if peek() == "+":
                    get()
                    return parse_unary()
                elif peek() == "-":
                    get()
                    sub = parse_unary()
                    return -sub if sub is not None else None
                return parse_factor()

            def parse_factor():
                t = get()
                if t is None: return None
                if t == "(":
                    val = parse_expr()
                    if val is None or get() != ")": return None
                    return val
                try:
                    return float(t)
                except ValueError:
                    return None

            res = parse_expr()
            if res is None or pos != len(tokens):
                return None
            return res

        cases = [
            ("128*1024", 131072.0),
            ("25 + 30", 55.0),
            ("2,5 + 3,5", 6.0),
            ("2.5 + 3.5", 6.0),
            ("2 ^ 3 ^ 2", 512.0),
            ("(10 + 5) * 2", 30.0),
            ("10 - 3 - 2", 5.0),
            ("15 % 4", 3.0),
            ("= 42", 42.0),
            ("-5 + 10", 5.0),
            ("+3 * 4", 12.0),
            ("2 * -3", -6.0),
            ("-(4 + 5)", -9.0),
            ("= 2.5 * 4", 10.0),
            ("2+", None),
            ("(2+3", None),
            ("10/0", None),
            ("abc", None),
            ("firefox", None),
            ("gimp-2.10", None),
            ("1984", None),
        ]
        for query, expected in cases:
            actual = evaluate_calc(query)
            if expected is None:
                self.assertIsNone(actual, f"Esperado None para '{query}', obtido {actual}")
            else:
                self.assertIsNotNone(actual, f"Esperado {expected} para '{query}', obtido None")
                self.assertAlmostEqual(actual, expected, places=5, msg=f"Valor divergente para '{query}'")

    def test_url_encode_rfc3986(self):
        """Verifica a lógica de percent-encoding para busca web."""
        def url_encode(s: str) -> str:
            res = []
            for b in s.encode("utf-8"):
                ch = chr(b)
                if ch.isalnum() or ch in "-_.~":
                    res.append(ch)
                else:
                    res.append(f"%{b:02X}")
            return "".join(res)

        self.assertEqual(url_encode("duckduckgo search"), "duckduckgo%20search")
        self.assertEqual(url_encode("2+2"), "2%2B2")
        self.assertEqual(url_encode("c++ & wayland"), "c%2B%2B%20%26%20wayland")


if __name__ == "__main__":
    unittest.main()
