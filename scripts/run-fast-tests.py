#!/usr/bin/env python3
"""Runner paralelo para os testes estáticos rápidos (`tests/test_*.py`)."""

from __future__ import annotations

import concurrent.futures
import os
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def _run_test(path: Path) -> tuple[Path, int, str, str]:
    try:
        proc = subprocess.run(
            [sys.executable, str(path)],
            cwd=ROOT,
            capture_output=True,
            text=True,
        )
        return path, proc.returncode, proc.stdout, proc.stderr
    except Exception as exc:
        return path, 1, "", f"Erro ao executar {path}: {exc!r}\n"


def main() -> int:
    test_files = sorted((ROOT / "tests").glob("test_*.py"))
    if not test_files:
        print("FALHOU: nenhum arquivo tests/test_*.py encontrado", file=sys.stderr)
        return 1

    max_workers = min(8, (os.cpu_count() or 4) * 2)
    start = time.monotonic()

    with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
        results = list(pool.map(_run_test, test_files))

    elapsed = time.monotonic() - start
    failed = [res for res in results if res[1] != 0]

    if not failed:
        print(f"test-fast: {len(test_files)} arquivos ok em {elapsed:.2f}s")
        return 0

    for path, code, stdout, stderr in failed:
        rel = path.relative_to(ROOT)
        print("=" * 72, file=sys.stderr)
        print(f"FALHOU ({code}): {rel}", file=sys.stderr)
        if stdout.strip():
            print("--- stdout ---", file=sys.stderr)
            print(stdout.rstrip(), file=sys.stderr)
        if stderr.strip():
            print("--- stderr ---", file=sys.stderr)
            print(stderr.rstrip(), file=sys.stderr)

    print("=" * 72, file=sys.stderr)
    print(
        f"test-fast: {len(failed)}/{len(test_files)} arquivos falharam em {elapsed:.2f}s",
        file=sys.stderr,
    )
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
