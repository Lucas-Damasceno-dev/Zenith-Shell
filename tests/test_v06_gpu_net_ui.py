#!/usr/bin/env python3
"""Anti-regression tests for Onda B1 (v0.6.0): real GPU telemetry & Network RX/TX sparkline."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"


def read_overlay(name: str) -> str:
    return (OVERLAYS_DIR / f"{name}.luau").read_text(encoding="utf-8")


def strip_comments(src: str) -> str:
    return "\n".join(line for line in src.splitlines() if not line.lstrip().startswith("--"))


class TestV06GpuAndNetUI(unittest.TestCase):
    def setUp(self) -> None:
        self.sysmon = read_overlay("SystemMonitor")
        self.network = read_overlay("Network")

    def test_strict_no_hex_and_no_literal_font_size(self) -> None:
        hex_re = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        font_re = re.compile(r"\bfont_size\s*=\s*\d+")
        for name, src in (("SystemMonitor", self.sysmon), ("Network", self.network)):
            self.assertTrue(src.startswith("--!strict"), f"{name}.luau deve iniciar com --!strict")
            code = strip_comments(src)
            self.assertEqual(hex_re.findall(code), [], f"{name}.luau contém hex literal")
            self.assertEqual(font_re.findall(code), [], f"{name}.luau contém font_size literal")

    def test_system_monitor_consumes_real_gpu_service(self) -> None:
        code = strip_comments(self.sysmon)
        self.assertIn('Common.service("Gpu")', code)
        self.assertIn("gpu_srv.available == true", code)
        self.assertIn("gpu_srv.percent", code)
        self.assertIn("gpu_srv.name", code)
        self.assertIn("vram_used_mb", code)
        self.assertIn("vram_total_mb", code)
        self.assertIn("gpu_srv.temp", code)
        # Fallback preserved without fake values outside preview
        self.assertIn('Common.service("SystemMonitor")', code)
        self.assertIn("local has_gpu = is_prev", code)
        self.assertIn("local gpu_pct = if is_prev then 15 else 0", code)
        self.assertIn("local vram_used_mb = if is_prev then 1536 else 0", code)
        self.assertIn("local vram_total_mb = if is_prev then 8192 else 0", code)
        self.assertIn("local gpu_temp: number? = if is_prev then 52 else nil", code)
        # Formatting for MB, GB, and temperature
        self.assertIn("vram_total_mb >= 1024", code)
        self.assertIn("%d%% • %.1f/%.1f GB", code)
        self.assertIn("%d%% • %d/%d MB", code)
        self.assertIn(" • %d°C", code)
        # Existing layout contracts preserved
        self.assertIn("width = 360", code)
        self.assertIn("Overlay.meter(gpu_pct, 320, gpu_color)", code)
        self.assertIn("sysmon_gpu_section", code)
        self.assertIn("Processador Gráfico (", code)
        self.assertIn("sparkline_bars", code)
        self.assertIn("sysmon_sparklines_card", code)
        self.assertIn('else "Temp: --"', code)

    def test_network_consumes_netstats_and_renders_sparkline(self) -> None:
        code = strip_comments(self.network)
        self.assertIn('Zenith.import("core/charts")', code)
        self.assertIn('Common.service("NetStats")', code)
        self.assertIn("net_stats.rx_kbps", code)
        self.assertIn("net_stats.tx_kbps", code)
        self.assertIn("net_stats.rx_history", code)
        self.assertIn("local TRAFFIC_H = 52", code)
        self.assertIn("local EMPTY_H = 92", code)
        self.assertIn("local PAD_Y = 28", code)
        self.assertIn("local GAP = 10", code)
        # Card and sparkline IDs / tokens
        self.assertIn('id = "network_traffic_card"', code)
        self.assertIn("height = TRAFFIC_H", code)
        self.assertIn("Theme.success", code)
        self.assertIn("Theme.secondary", code)
        self.assertIn("Theme.mono", code)
        self.assertIn("Charts.sparkline(316, 22, rx_hist,", code)
        self.assertIn('id = "network_rx_sparkline"', code)
        # Speed formatting thresholds
        self.assertIn("kb >= 1024", code)
        self.assertIn("%.1f MB/s", code)
        self.assertIn("kb < 10", code)
        self.assertIn("%.1f KB/s", code)
        self.assertIn("%.0f KB/s", code)
        # Preview realistic sample and height accounting
        self.assertIn("rx_kbps = 1420", code)
        self.assertIn("tx_kbps = 280", code)
        self.assertIn("local has_traffic = connected and type(net_stats) == \"table\"", code)
        self.assertIn("if has_traffic then TRAFFIC_H + GAP else 0", code)
        # Zero subprocesses / nmcli
        self.assertNotIn("nmcli", code)
        self.assertNotIn("python3", code)


if __name__ == "__main__":
    unittest.main()
