#!/usr/bin/env python3
"""Turn a Godot log into bounded, public CI annotations without renderer noise."""

from __future__ import annotations

import base64
from pathlib import Path
import sys


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: ci_log.py LOG_FILE")
    raw = Path(sys.argv[1]).read_bytes().decode("utf-8", "replace")
    lines = raw.splitlines()
    # Godot 4.3's dummy renderer can emit a harmless but very large pair of
    # mesh_storage errors when a headless scene is replaced.  They hide the
    # actual test diagnostics, so leave them out of the public annotation.
    relevant = [
        line
        for line in lines
        if "mesh_get_surface_count" not in line
        and 'Parameter "m" is null' not in line
    ]
    text = "\n".join(relevant[-120:])[-7000:]
    Path(sys.argv[1] + ".clean").write_text(text + "\n", encoding="utf-8")
    encoded = base64.b64encode(text.encode("utf-8")).decode("ascii")
    # Keep the annotation count below GitHub's public ten-error display limit.
    for index in range(0, len(encoded), 1100):
        chunk = encoded[index : index + 1100]
        print(f"::error::GAMEPLAY_LOG_{index // 1100:02d}:{chunk}")
    if not encoded:
        print("::error::GAMEPLAY_LOG_EMPTY:no log output")


if __name__ == "__main__":
    main()
