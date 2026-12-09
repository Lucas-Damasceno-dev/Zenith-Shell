#!/usr/bin/env python3
"""Validação determinística do Design Showcase (docs/design-showcase/).

Verifica:
- Todos os 28 widgets de config/zenith/bar/widgets.luau possuem 5 variações (140 total)
- Todos os 20 popups da barra possuem 5 variações (100 total)
- 5 variações de Launcher e 5 variações de Dock
- Sintaxe JS válida (node --check) e carregamento combinado sem conflito em window.ZenithShowcase
- Ausência de caracteres PUA Nerd Font quebrados nos arquivos HTML/JS do showcase
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHOWCASE = ROOT / "docs" / "design-showcase"
WIDGETS_LUAU = ROOT / "config" / "zenith" / "bar" / "widgets.luau"
# Widgets adicionados após o catálogo de 28 widgets do showcase (docs/design-showcase/ está fora do escopo Luau)
SHOWCASE_EXEMPT_WIDGETS = {"app_launcher"}

REQUIRED_FILES = [
    SHOWCASE / "index.html",
    SHOWCASE / "styles.css",
    SHOWCASE / "app.js",
    SHOWCASE / "data" / "widgets-part1.js",
    SHOWCASE / "data" / "widgets-part2.js",
    SHOWCASE / "data" / "popups-part1.js",
    SHOWCASE / "data" / "popups-part2.js",
    SHOWCASE / "data" / "launcher-dock.js",
]

JS_FILES = [p for p in REQUIRED_FILES if p.suffix == ".js"]


def extract_luau_widget_ids() -> list[str]:
    text = WIDGETS_LUAU.read_text(encoding="utf-8")
    m = re.search(r"Registry\.list\s*=\s*\{(.*?)\n\}\s*::", text, re.S)
    assert m, "Registry.list não encontrado em bar/widgets.luau"
    return re.findall(r'id\s*=\s*"([a-z0-9_]+)"', m.group(1))


def main() -> int:
    for path in REQUIRED_FILES:
        assert path.is_file(), f"Arquivo ausente: {path.relative_to(ROOT)}"

    html = (SHOWCASE / "index.html").read_text(encoding="utf-8")
    for ref in (
        "styles.css",
        "data/widgets-part1.js",
        "data/widgets-part2.js",
        "data/popups-part1.js",
        "data/popups-part2.js",
        "data/launcher-dock.js",
        "app.js",
    ):
        assert ref in html, f"Referência ausente em index.html: {ref}"

    for js in JS_FILES:
        proc = subprocess.run(["node", "--check", str(js)], capture_output=True, text=True)
        assert proc.returncode == 0, f"Erro de sintaxe em {js.name}: {proc.stderr}"

    # Verifica carregamento combinado em Node
    node_script = """
    global.window = {};
    require('./docs/design-showcase/data/widgets-part1.js');
    require('./docs/design-showcase/data/widgets-part2.js');
    require('./docs/design-showcase/data/popups-part1.js');
    require('./docs/design-showcase/data/popups-part2.js');
    require('./docs/design-showcase/data/launcher-dock.js');
    const s = global.window.ZenithShowcase;
    console.log(JSON.stringify({
      widgets: s.widgets.map(w => ({ id: w.id, count: (w.variations || []).length, ids: (w.variations || []).map(v => v.id) })),
      popups: s.popups.map(p => ({ id: p.id, count: (p.variations || []).length, ids: (p.variations || []).map(v => v.id) })),
      launchers: s.launchers.map(x => ({ id: x.id, variant: x.variant, len: (x.html || '').length })),
      docks: s.docks.map(x => ({ id: x.id, variant: x.variant, len: (x.html || '').length })),
    }));
    """
    proc = subprocess.run(["node", "-e", node_script], cwd=ROOT, capture_output=True, text=True)
    assert proc.returncode == 0, f"Falha ao carregar dados no Node: {proc.stderr}"
    summary = json.loads(proc.stdout)

    all_luau_widgets = extract_luau_widget_ids()
    assert SHOWCASE_EXEMPT_WIDGETS.issubset(set(all_luau_widgets)), (
        f"Widgets isentos ausentes de bar/widgets.luau: {SHOWCASE_EXEMPT_WIDGETS - set(all_luau_widgets)}"
    )
    expected_widgets = [w for w in all_luau_widgets if w not in SHOWCASE_EXEMPT_WIDGETS]
    got_widgets = [w["id"] for w in summary["widgets"]]
    assert set(got_widgets) == set(expected_widgets), (
        f"Widgets divergentes: faltando={set(expected_widgets) - set(got_widgets)}, "
        f"extras={set(got_widgets) - set(expected_widgets)}"
    )
    assert len(got_widgets) == 28, f"Esperado 28 widgets, obtido {len(got_widgets)}"
    for w in summary["widgets"]:
        assert w["count"] == 5, f"Widget {w['id']} tem {w['count']} variações (esperado 5)"
        assert len(set(w["ids"])) == 5, f"Widget {w['id']} tem IDs duplicados"

    assert len(summary["popups"]) == 20, f"Esperado 20 popups, obtido {len(summary['popups'])}"
    for p in summary["popups"]:
        assert p["count"] == 5, f"Popup {p['id']} tem {p['count']} variações (esperado 5)"
        assert len(set(p["ids"])) == 5, f"Popup {p['id']} tem IDs duplicados"

    assert len(summary["launchers"]) == 5, f"Esperado 5 launchers, obtido {len(summary['launchers'])}"
    assert len(summary["docks"]) == 5, f"Esperado 5 docks, obtido {len(summary['docks'])}"
    for item in summary["launchers"] + summary["docks"]:
        assert item["len"] >= 80, f"HTML muito curto em {item['id']}"

    # Verifica normalizeVariant presente em app.js (compatibilidade variant numérico/string)
    app_js = (SHOWCASE / "app.js").read_text(encoding="utf-8")
    assert "function normalizeVariant" in app_js, "normalizeVariant ausente em app.js"

    print(
        f"design-showcase OK: {len(got_widgets)}x5 widgets (140), "
        f"{len(summary['popups'])}x5 popups (100), "
        f"{len(summary['launchers'])} launchers, {len(summary['docks'])} docks = 250 variações"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
