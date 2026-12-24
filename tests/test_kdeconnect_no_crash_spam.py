#!/usr/bin/env python3
"""Anti-regressão: evita crash-loop de `kdeconnect-cli` em `bar/kdeconnect.luau`.

Valida:
1. Header `--!strict`.
2. Leitura/atualização de `ephemeral:kdeconnect.fail_count` (reset em sucesso, teto em falha).
3. Backoff exponencial (20s -> 60s -> 180s -> 300s com `math.min(300, ...)`).
4. Atualização de `ephemeral:kdeconnect.last_sync` antes do spawn e nos callbacks de sucesso e erro.
5. Checagem de `res.code` antes de invocar `busctl`, limpando estado de dispositivo e sem propagar erro.
"""

from pathlib import Path
import re
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent
KDECONNECT_LUAU = REPO_ROOT / "config" / "zenith" / "bar" / "kdeconnect.luau"


class TestKdeConnectNoCrashSpam(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.src = KDECONNECT_LUAU.read_text(encoding="utf-8")

    def test_strict_header(self):
        self.assertTrue(self.src.startswith("--!strict\n"), "kdeconnect.luau deve manter --!strict")

    def test_fail_count_and_exponential_backoff(self):
        self.assertIn('ephemeral:kdeconnect.fail_count', self.src)
        self.assertIn("math.min(5,", self.src, "fail_count deve ser limitado no máximo a 5")
        self.assertIn('Store.set("ephemeral:kdeconnect.fail_count", 0)', self.src, "Sucesso deve resetar fail_count")
        for interval in ("20", "60", "180", "300"):
            self.assertRegex(
                self.src,
                rf"\breturn\s+{interval}\b|\b{interval}\b",
                f"Backoff deve contemplar intervalo de {interval}s",
            )
        self.assertIn("math.min(300,", self.src, "Backoff máximo deve ter teto de 300s")
        self.assertIn("now - last_sync < min_interval", self.src, "Poll deve respeitar min_interval calculado")

    def test_last_sync_updated_on_spawn_success_and_reject(self):
        # Antes do spawn
        spawn_pos = self.src.find('pcall(spawn, "kdeconnect-cli"')
        self.assertGreater(spawn_pos, 0, "Deve executar kdeconnect-cli via pcall(spawn, ...)")
        before_spawn = self.src[:spawn_pos]
        self.assertIn(
            'Store.set("ephemeral:kdeconnect.last_sync", now)',
            before_spawn,
            "last_sync deve ser gravado antes do spawn para impedir retry no frame seguinte",
        )

        # Falha síncrona no pcall(spawn, ...)
        and_then_pos = self.src.find("promise:andThen(", spawn_pos)
        self.assertGreater(and_then_pos, spawn_pos)
        spawn_fail_block = self.src[spawn_pos:and_then_pos]
        self.assertIn('Store.set("ephemeral:kdeconnect.last_sync", os.time())', spawn_fail_block)
        self.assertIn('Store.set("ephemeral:kdeconnect.syncing", false)', spawn_fail_block)
        self.assertIn("bump_fail_count()", spawn_fail_block)

        # Split resolve vs reject callbacks of the outer promise:andThen
        match = re.search(r"end,\s*function\(_\):\s*any\s*(.*?)end\)\s*end\s*\n\s*local function KdeConnect", self.src[and_then_pos:], re.S)
        self.assertIsNotNone(match, "Deve possuir callback de rejeição em promise:andThen")
        reject_block = match.group(1)
        resolve_block = self.src[and_then_pos : and_then_pos + match.start()]

        self.assertIn('Store.set("ephemeral:kdeconnect.last_sync", os.time())', resolve_block)
        self.assertIn('Store.set("ephemeral:kdeconnect.last_sync", os.time())', reject_block)
        self.assertIn("bump_fail_count()", reject_block)
        self.assertIn('Store.set("ephemeral:kdeconnect.syncing", false)', reject_block)

    def test_exit_code_guard_before_busctl(self):
        and_then_pos = self.src.find("promise:andThen(")
        resolve_src = self.src[and_then_pos:]
        self.assertRegex(resolve_src, r"tonumber\(\s*res\.code\s*\)")
        code_guard_pos = resolve_src.find("exit_code ~= nil and exit_code ~= 0")
        busctl_pos = resolve_src.find('"busctl"')
        self.assertGreater(code_guard_pos, 0, "Deve checar exit_code ~= nil e exit_code ~= 0")
        self.assertGreater(busctl_pos, code_guard_pos, "Checagem de res.code deve ocorrer antes de chamar busctl")

        guard_block = resolve_src[code_guard_pos:busctl_pos]
        self.assertIn("bump_fail_count()", guard_block)
        self.assertIn("clear_device_state()", guard_block)
        self.assertIn('Store.set("ephemeral:kdeconnect.syncing", false)', guard_block)
        self.assertIn("return nil", guard_block)

        # Garantir que clear_device_state limpa todas as chaves esperadas
        clear_match = re.search(r"local function clear_device_state\(\)(.*?)end", self.src, re.S)
        self.assertIsNotNone(clear_match)
        clear_body = clear_match.group(1)
        for key, value in (
            ("ephemeral:kdeconnect.connected", "false"),
            ("ephemeral:kdeconnect.paired", "false"),
            ("ephemeral:kdeconnect.battery", "-1"),
            ("ephemeral:kdeconnect.charging", "false"),
        ):
            self.assertIn(f'Store.set("{key}", {value})', clear_body)

    def test_existing_state_keys_preserved(self):
        for key in (
            "ephemeral:kdeconnect.device_name",
            "ephemeral:kdeconnect.device_id",
            "ephemeral:kdeconnect.connected",
            "ephemeral:kdeconnect.paired",
            "ephemeral:kdeconnect.battery",
            "ephemeral:kdeconnect.charging",
            "ephemeral:kdeconnect.last_sync",
            "ephemeral:kdeconnect.syncing",
            "ephemeral:kdeconnect.fail_count",
        ):
            self.assertIn(key, self.src, f"Chave de estado ausente: {key}")


if __name__ == "__main__":
    unittest.main()
