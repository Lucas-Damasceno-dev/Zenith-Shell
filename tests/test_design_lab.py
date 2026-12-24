#!/usr/bin/env python3
"""Validação determinística do Zenith Design Lab (docs/design-lab/).

Sempre valida os módulos presentes de forma obrigatória para este worker:
- docs/design-lab/data/pillars-launcher-settings.js
  - sintaxe JS válida (quando `node` está disponível)
  - 5 variações de launcher + 5 de settings com os 5 refKeys distintos
  - ganchos interativos (data-launcher-search, data-search-item, data-toggle-active,
    data-subtab/data-subpanel, data-accordion-trigger/data-accordion-body)
  - aderência Anti-VGA (zero #fff/#ffffff, zero rgb/rgba(255,255,255))
  - ícones SVG Rounded 2.0px, zero emoji, zero PUA Nerd Font

E valida condicionalmente os arquivos irmãos quando estiverem presentes:
- docs/design-lab/index.html, styles.css, app.js
- docs/design-lab/data/pillars-bar-cc.js
- scripts/serve-design-lab.py
"""

from __future__ import annotations

import json
import py_compile
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LAB = ROOT / "docs" / "design-lab"
PILLARS_LS = LAB / "data" / "pillars-launcher-settings.js"
PILLARS_BAR_CC = LAB / "data" / "pillars-bar-cc.js"
SERVE_SCRIPT = ROOT / "scripts" / "serve-design-lab.py"

EXPECTED_REFS = {"ios", "gnome", "kde", "windows", "wayland"}
EXPECTED_LAUNCHER_IDS = [
    "launcher_ios",
    "launcher_gnome",
    "launcher_kde",
    "launcher_windows",
    "launcher_wayland",
]
EXPECTED_SETTINGS_IDS = [
    "settings_gnome",
    "settings_ios",
    "settings_kde",
    "settings_windows",
    "settings_wayland",
]
REQUIRED_LAUNCHER_TERMS = [
    "neovim",
    "brave",
    "foot",
    "yazi",
    "spotify",
    "configurações",
    "24 * 60",
]
ALLOWED_Z_TOKENS = {
    "--z-bg",
    "--z-surface",
    "--z-surface-low",
    "--z-surface-var",
    "--z-surface-high",
    "--z-primary",
    "--z-on-primary",
    "--z-primary-container",
    "--z-text",
    "--z-text-muted",
    "--z-border",
    "--z-hairline",
    "--z-error",
    "--z-warning",
    "--z-success",
    "--z-font-ui",
    "--z-font-mono",
}
HEX_WHITE_RE = re.compile(r"#(?:[fF]{6}|[fF]{3})(?![0-9a-fA-F])")
RGB_WHITE_RE = re.compile(r"rgba?\(\s*255\s*,\s*255\s*,\s*255\b")
PUA_RE = re.compile(r"[\uE000-\uF8FF\U000F0000-\U000FFFFD\U00100000-\U0010FFFD]")
EMOJI_RE = re.compile(r"[\u2600-\u27BF\U0001F300-\U0001FAFF]")


def check_clean_text(label: str, text: str) -> None:
    m_hex = HEX_WHITE_RE.search(text)
    assert not m_hex, f"{label}: contém branco puro proibido (Anti-VGA): {m_hex.group(0)}"
    m_rgb = RGB_WHITE_RE.search(text)
    assert not m_rgb, f"{label}: contém rgb/rgba(255,255,255) proibido (Anti-VGA): {m_rgb.group(0)}"
    m_pua = PUA_RE.search(text)
    assert not m_pua, f"{label}: contém glifo PUA U+{ord(m_pua.group(0)):04X}"
    m_emoji = EMOJI_RE.search(text)
    assert not m_emoji, f"{label}: contém emoji/pictograma U+{ord(m_emoji.group(0)):04X}"


def check_paired_attr(item_id: str, html: str, attr_a: str, attr_b: str) -> tuple[set[str], set[str]]:
    set_a = set(re.findall(rf'{attr_a}="([^"]+)"', html))
    set_b = set(re.findall(rf'{attr_b}="([^"]+)"', html))
    assert set_a == set_b, f"{item_id}: pares {attr_a} ({sorted(set_a)}) != {attr_b} ({sorted(set_b)})"
    return set_a, set_b


def check_js_syntax(path: Path, node_bin: str | None) -> None:
    if not node_bin:
        return
    proc = subprocess.run([node_bin, "--check", str(path)], capture_output=True, text=True)
    assert proc.returncode == 0, f"Erro de sintaxe em {path.relative_to(ROOT)}: {proc.stderr}"


def validate_item_schema(item: dict, expected_id_set: set[str], seen_ids: set[str]) -> None:
    for key in ("id", "refKey", "refBadge", "title", "tagline", "pros", "tradeoffs", "html"):
        assert key in item, f"Campo obrigatório ausente ({key}) em {item.get('id')}"
    item_id = item["id"]
    assert item_id in expected_id_set, f"ID inesperado: {item_id}"
    assert item_id not in seen_ids, f"ID duplicado: {item_id}"
    seen_ids.add(item_id)
    assert item["refKey"] in EXPECTED_REFS, f"refKey inválido em {item_id}: {item['refKey']}"
    for text_field in ("refBadge", "title", "tagline", "html"):
        val = item[text_field]
        assert isinstance(val, str) and val.strip(), f"{item_id}.{text_field} vazio"
    for list_field in ("pros", "tradeoffs"):
        val = item[list_field]
        assert isinstance(val, list) and len(val) >= 1 and all(isinstance(x, str) and x.strip() for x in val), (
            f"{item_id}.{list_field} inválido"
        )
    html = item["html"]
    assert len(html) >= 300, f"HTML muito curto em {item_id}: {len(html)}"
    assert "undefined" not in html and "NaN" not in html, f"{item_id}: contém undefined/NaN no HTML"
    assert html.count("<svg") == html.count("</svg>"), f"{item_id}: tags <svg> desbalanceadas"
    assert 'viewBox="0 0 24 24"' in html, f"{item_id}: ausente SVG viewBox 0 0 24 24"
    check_paired_attr(item_id, html, "data-subtab", "data-subpanel")
    check_paired_attr(item_id, html, "data-accordion-trigger", "data-accordion-body")
    check_clean_text(item_id, html)


def validate_pillars_ls(node_bin: str | None) -> None:
    assert PILLARS_LS.is_file(), f"Arquivo ausente: {PILLARS_LS.relative_to(ROOT)}"
    src = PILLARS_LS.read_text(encoding="utf-8")
    check_clean_text(str(PILLARS_LS.relative_to(ROOT)), src)

    used_tokens = set(re.findall(r"--z-[a-z0-9-]+", src))
    unknown_tokens = used_tokens - ALLOWED_Z_TOKENS
    assert not unknown_tokens, f"Tokens --z-* não declarados usados em pillars-launcher-settings.js: {sorted(unknown_tokens)}"

    assert "window.ZENITH_LAB_DATA" in src, "Exportação window.ZENITH_LAB_DATA ausente"
    assert node_bin, "node é necessário para validar o objeto exportado por pillars-launcher-settings.js"
    check_js_syntax(PILLARS_LS, node_bin)

    node_script = (
        "global.window = {};\n"
        f"require({json.dumps(str(PILLARS_LS))});\n"
        "console.log(JSON.stringify(global.window.ZENITH_LAB_DATA));\n"
    )
    proc = subprocess.run([node_bin, "-e", node_script], cwd=ROOT, capture_output=True, text=True)
    assert proc.returncode == 0, f"Falha ao executar pillars-launcher-settings.js no Node: {proc.stderr}"
    data = json.loads(proc.stdout)

    assert "launcher" in data and "settings" in data, "ZENITH_LAB_DATA deve conter launcher e settings"
    launchers = data["launcher"]
    settings = data["settings"]
    assert len(launchers) == 5, f"Esperado 5 launchers, obtido {len(launchers)}"
    assert len(settings) == 5, f"Esperado 5 settings, obtido {len(settings)}"

    seen_ids: set[str] = set()
    for item in launchers:
        validate_item_schema(item, set(EXPECTED_LAUNCHER_IDS), seen_ids)
    for item in settings:
        validate_item_schema(item, set(EXPECTED_SETTINGS_IDS), seen_ids)

    assert {x["refKey"] for x in launchers} == EXPECTED_REFS, "Launchers não cobrem os 5 refKeys distintos"
    assert {x["refKey"] for x in settings} == EXPECTED_REFS, "Settings não cobrem os 5 refKeys distintos"

    by_id = {x["id"]: x for x in launchers + settings}

    # Requisitos específicos de Launcher
    for item in launchers:
        html = item["html"]
        assert re.search(r"<input\b[^>]*data-launcher-search\b", html), (
            f"{item['id']}: ausente <input data-launcher-search>"
        )
        search_items = re.findall(r"data-search-item\b", html)
        assert len(search_items) >= 7, f"{item['id']}: esperado >= 7 [data-search-item], obtido {len(search_items)}"
        lower = html.lower()
        for term in REQUIRED_LAUNCHER_TERMS:
            assert term in lower, f"{item['id']}: item obrigatório ausente ({term})"

    kde_tabs, _ = check_paired_attr("launcher_kde", by_id["launcher_kde"]["html"], "data-subtab", "data-subpanel")
    assert {"krunner", "kickoff"}.issubset(kde_tabs), f"launcher_kde sem abas krunner/kickoff: {kde_tabs}"
    assert "M10.4 6.8L4.9 15.4" in by_id["launcher_wayland"]["html"], (
        "launcher_wayland sem emblema Sextante Orgânico S2"
    )

    # Requisitos específicos de Settings
    for item in settings:
        html = item["html"]
        assert "data-toggle-active" in html, f"{item['id']}: ausente controle data-toggle-active"
        assert 'data-window-spec="960x580"' in html, f"{item['id']}: ausente proporção 960x580"

    skde_tabs, _ = check_paired_attr("settings_kde", by_id["settings_kde"]["html"], "data-subtab", "data-subpanel")
    assert len(skde_tabs) >= 2, f"settings_kde deve ter ao menos 2 abas internas: {skde_tabs}"
    win_acc, _ = check_paired_attr(
        "settings_windows",
        by_id["settings_windows"]["html"],
        "data-accordion-trigger",
        "data-accordion-body",
    )
    assert len(win_acc) >= 3, f"settings_windows deve ter expanders interativos: {win_acc}"
    for dom in ("Visual", "Barra", "Painéis", "Widgets", "Hypr", "Sistema"):
        assert dom in by_id["settings_wayland"]["html"], f"settings_wayland sem domínio {dom}"
    assert "M10.4 6.8L4.9 15.4" in by_id["settings_wayland"]["html"], (
        "settings_wayland sem emblema Sextante Orgânico S2"
    )


def validate_optional_siblings(node_bin: str | None) -> list[str]:
    checked: list[str] = []

    index_html = LAB / "index.html"
    if index_html.is_file():
        html = index_html.read_text(encoding="utf-8")
        assert "pillars-launcher-settings.js" in html, "index.html não referencia pillars-launcher-settings.js"
        checked.append("index.html")

    styles_css = LAB / "styles.css"
    if styles_css.is_file():
        css = styles_css.read_text(encoding="utf-8")
        assert "--z-bg" in css and "--z-surface" in css, "styles.css sem tokens --z-*"
        checked.append("styles.css")

    app_js = LAB / "app.js"
    if app_js.is_file():
        check_js_syntax(app_js, node_bin)
        app_src = app_js.read_text(encoding="utf-8")
        assert "data-launcher-search" in app_src or "launcherSearch" in app_src, (
            "app.js sem handler de busca do launcher"
        )
        checked.append("app.js")

    if PILLARS_BAR_CC.is_file():
        check_js_syntax(PILLARS_BAR_CC, node_bin)
        if node_bin:
            node_script = (
                "global.window = {};\n"
                f"require({json.dumps(str(PILLARS_BAR_CC))});\n"
                f"require({json.dumps(str(PILLARS_LS))});\n"
                "const d = global.window.ZENITH_LAB_DATA;\n"
                "console.log(JSON.stringify({ keys: Object.keys(d), launcher: (d.launcher||[]).length, settings: (d.settings||[]).length }));\n"
            )
            proc = subprocess.run([node_bin, "-e", node_script], cwd=ROOT, capture_output=True, text=True)
            assert proc.returncode == 0, f"Conflito ao carregar módulos juntos no Node: {proc.stderr}"
            merged = json.loads(proc.stdout)
            assert merged["launcher"] == 5 and merged["settings"] == 5, (
                f"Carregamento combinado perdeu itens: {merged}"
            )
        checked.append("pillars-bar-cc.js")

    if SERVE_SCRIPT.is_file():
        py_compile.compile(str(SERVE_SCRIPT), doraise=True)
        checked.append("serve-design-lab.py")

    return checked


def main() -> int:
    node_bin = shutil.which("node")
    validate_pillars_ls(node_bin)
    extras = validate_optional_siblings(node_bin)
    extra_msg = f" + irmãos ({', '.join(extras)})" if extras else " (módulos irmãos ainda ausentes)"
    print(f"design-lab OK: 5 launchers + 5 settings (5 refKeys cada, Anti-VGA, SVG 2.0px){extra_msg}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
