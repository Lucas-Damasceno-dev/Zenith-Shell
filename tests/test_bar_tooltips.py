#!/usr/bin/env python3
"""
Validação estática de tooltips da barra desativados por padrão (`bar.tooltips = false`).

Verifica:
1. `bar/common.luau` define `Common.tooltip(widget_id, text)` com default `false`
   (`Store.get("bar.tooltips", false)`), mantém `bar.<id>.style.tooltip` e é usado em `Common.frame`.
2. `bar/workspaces.luau`, `bar/tray.luau` e `bar/taskbar.luau` (bem como todos os demais
   widgets em `bar/*.luau`) não emitem `tooltip = ...` cru fora de `Common.frame` / `Common.tooltip`.
3. `settings/pages/bar.luau` (aba Comportamento) declara `toggle_bar_tooltips` ligado a
   `bar.tooltips` (default `false`) e `settings/registry.luau` inclui `"bar.tooltips"` em `prefixes`.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
BAR_DIR = ZENITH_DIR / "bar"


def _strip_comments_preserve_strings_and_scan_tooltips(src: str) -> list[tuple[str, str]]:
    """
    Percorre o fonte Luau rastreando chamadas envolventes (`Common.frame`, `Zenith.Box`, etc.)
    e retorna pares `(enclosing_call, rhs_prefix)` para cada campo `tooltip = <rhs>` em tabelas.
    """
    results: list[tuple[str, str]] = []
    n = len(src)
    i = 0
    # Stack de delimitadores: ('(', call_name_or_None) ou ('{', enclosing_call_or_None)
    stack: list[tuple[str, str | None]] = []
    last_ident: str | None = None

    def inside_table() -> bool:
        return any(kind == "{" for kind, _ in stack)

    def current_call() -> str | None:
        for kind, name in reversed(stack):
            if kind == "(":
                return name
        return None

    while i < n:
        ch = src[i]

        # Comentários
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            if i + 3 < n and src[i + 2] == "[" and src[i + 3] == "[":
                end = src.find("]]", i + 4)
                i = n if end == -1 else end + 2
            else:
                end = src.find("\n", i + 2)
                i = n if end == -1 else end + 1
            continue

        # Strings com aspas simples ou duplas
        if ch in ('"', "'"):
            quote = ch
            i += 1
            while i < n:
                if src[i] == "\\":
                    i += 2
                    continue
                if src[i] == quote:
                    i += 1
                    break
                i += 1
            last_ident = None
            continue

        # String longa [[ ... ]]
        if ch == "[" and i + 1 < n and src[i + 1] == "[":
            end = src.find("]]", i + 2)
            i = n if end == -1 else end + 2
            last_ident = None
            continue

        # Identificadores (incluindo a.b ou a:b)
        if ch.isalpha() or ch == "_":
            start = i
            i += 1
            while i < n and (src[i].isalnum() or src[i] in "._:"):
                i += 1
            ident = src[start:i]

            # Verifica se é campo de tabela `tooltip = ...` (e não `tooltip == ...` ou `tooltip: string?`)
            j = i
            while j < n and src[j] in " \t\r\n":
                j += 1
            if ident == "tooltip" and inside_table() and j < n and src[j] == "=" and (j + 1 >= n or src[j + 1] != "="):
                k = j + 1
                while k < n and src[k] in " \t\r\n":
                    k += 1
                rhs = src[k : min(n, k + 64)]
                results.append((current_call() or "<top>", rhs))

            last_ident = ident
            continue

        if ch in ("(", "{"):
            stack.append((ch, last_ident if ch == "(" else None))
            last_ident = None
            i += 1
            continue

        if ch in (")", "}"):
            if stack:
                stack.pop()
            last_ident = None
            i += 1
            continue

        if not ch.isspace():
            last_ident = None
        i += 1

    return results


class TestBarTooltipsDisabledByDefault(unittest.TestCase):
    def test_common_tooltip_helper_and_default_false(self):
        common_src = (BAR_DIR / "common.luau").read_text(encoding="utf-8")
        self.assertRegex(
            common_src,
            r"function Common\.tooltip\(\s*widget_id:\s*string\?,\s*text:\s*string\?\s*\):\s*string\?",
            "bar/common.luau deve declarar Common.tooltip com assinatura tipada",
        )
        self.assertIn(
            'Store.get("bar.tooltips", false) ~= true',
            common_src,
            "Common.tooltip deve usar default false para bar.tooltips",
        )
        self.assertIn(
            'Store.get("bar." .. widget_id .. ".style.tooltip", true) == false',
            common_src,
            "Common.tooltip deve continuar respeitando bar.<id>.style.tooltip",
        )
        self.assertIn(
            "tooltip = Common.tooltip(widget_id, opts.tooltip)",
            common_src,
            "Common.frame deve filtrar opts.tooltip via Common.tooltip(widget_id, opts.tooltip)",
        )

    def test_workspaces_tray_taskbar_wrap_child_tooltips(self):
        expected = {
            "workspaces.luau": "workspaces",
            "tray.luau": "tray",
            "taskbar.luau": "taskbar",
        }
        for filename, widget_id in expected.items():
            src = (BAR_DIR / filename).read_text(encoding="utf-8")
            self.assertIn(
                f'Common.tooltip("{widget_id}",',
                src,
                f"bar/{filename} deve usar Common.tooltip(\"{widget_id}\", ...) nos nós filhos",
            )
            occurrences = _strip_comments_preserve_strings_and_scan_tooltips(src)
            self.assertTrue(occurrences, f"bar/{filename} deveria conter campos tooltip esperados")
            for call_name, rhs in occurrences:
                if call_name == "Common.frame":
                    continue
                self.assertTrue(
                    rhs.startswith(f'Common.tooltip("{widget_id}",'),
                    f"bar/{filename} emite tooltip cru em {call_name}: {rhs!r}",
                )

    def test_no_bar_widget_emits_raw_tooltip_outside_frame_or_helper(self):
        for path in sorted(BAR_DIR.glob("*.luau")):
            if path.name == "common.luau":
                continue
            src = path.read_text(encoding="utf-8")
            for call_name, rhs in _strip_comments_preserve_strings_and_scan_tooltips(src):
                if call_name == "Common.frame":
                    continue
                self.assertTrue(
                    rhs.startswith("Common.tooltip("),
                    f"bar/{path.name} emite tooltip cru em {call_name}: {rhs!r}",
                )

    def test_settings_toggle_and_registry_prefix(self):
        bar_page = (ZENITH_DIR / "settings" / "pages" / "bar.luau").read_text(encoding="utf-8")
        self.assertIn("toggle_bar_tooltips", bar_page)
        self.assertIn(
            'C.toggle("toggle_bar_tooltips", "bar.tooltips", false,',
            bar_page,
            "settings/pages/bar.luau deve ligar toggle_bar_tooltips a bar.tooltips com default false",
        )
        self.assertIn('"Dicas ao passar o mouse"', bar_page)
        self.assertIn('"Exibe balões de texto sobre os widgets da barra"', bar_page)

        registry = (ZENITH_DIR / "settings" / "registry.luau").read_text(encoding="utf-8")
        bar_cat = re.search(
            r'id\s*=\s*"bar"[\s\S]*?prefixes\s*=\s*\{([^}]+)\}',
            registry,
        )
        self.assertIsNotNone(bar_cat, "Categoria 'bar' com prefixes não encontrada em settings/registry.luau")
        self.assertIn('"bar.tooltips"', bar_cat.group(1), "prefixes da categoria 'bar' deve incluir 'bar.tooltips'")


if __name__ == "__main__":
    unittest.main()
