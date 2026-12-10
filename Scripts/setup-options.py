#!/usr/bin/python3
"""Configure optional features for the current macOS account only."""
import argparse
import os
from pathlib import Path
import re
import secrets
import runpy

ROOT = Path(__file__).resolve().parent
SUPPORT = Path.home() / "Library/Application Support/MC Download Manager 简体中文"

def reserve(path, content):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    except FileExistsError:
        if path.is_symlink() or not path.is_file():
            raise SystemExit("设置路径不是普通文件，已停止。")
        return False
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(content)
    return True

def safari():
    path = SUPPORT / "safari-one-click.key"
    reserve(path, secrets.token_hex(16) + "\n")
    if path.stat().st_size > 65:
        raise SystemExit("Safari 设置文件格式不正确。")
    key = path.read_text(encoding="utf-8").strip()
    if not re.fullmatch("[0-9a-f]{32}", key):
        raise SystemExit("Safari 设置文件格式不正确。")
    print((ROOT / "safari-bookmarklet.txt").read_text(encoding="utf-8").strip().replace("__LOCAL_KEY__", key))

def agy():
    bridge = runpy.run_path(str(ROOT / "mcdm-caption-bridge"))
    path = bridge["AGENT_FILE"]
    agent = bridge["AGENT"]
    if not reserve(path, agent) and path.read_bytes() != agent.encode("utf-8"):
        raise SystemExit("发现同名 AGY 代理配置，未覆盖。")
    print("AGY 字幕代理已就绪。AGY CLI 和登录需你自行配置。")

if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("feature", choices=["safari", "agy"])
    opt = p.parse_args()
    {"safari": safari, "agy": agy}[opt.feature]()
