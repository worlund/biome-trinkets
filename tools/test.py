"""Runs tools/test.lua against the addon under Lua 5.1 (what the client runs), with and without the trinket menu.

    python tools\\test.py
"""
import sys
from pathlib import Path

from lupa import lua51

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "BiomeTrinkets"


def run(with_menu: bool) -> int:
    lua = lua51.LuaRuntime(unpack_returned_tuples=True, encoding=None)
    load = lua.eval("function(src, name) return assert(loadstring(src, name)) end")
    test = (ROOT / "tools" / "test.lua").read_bytes()
    files = [(ADDON / name).read_bytes() for name in ("Data.lua", "Areas.lua", "BiomeTrinkets.lua", "Options.lua", "Setups.lua")]
    return load(test, b"@test.lua")(*files, with_menu)


def main() -> int:
    try:
        with_menu = run(True)
        without = run(False)
    except Exception as error:  # a failed check or a Lua error
        print("FAILED:", error)
        return 1
    print(f"ok: {with_menu} checks passed with the trinket menu, {without} without it")
    return 0


if __name__ == "__main__":
    sys.exit(main())
