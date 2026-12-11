#!/usr/bin/python3
"""Configure optional features for the current macOS account only."""
import argparse
import os
from pathlib import Path
import platform
import re
import runpy
import secrets
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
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


def atomic_install_file(src_bytes, dest, mode=0o755):
    dest.parent.mkdir(mode=0o755, parents=True, exist_ok=True)
    if dest.is_symlink() or (dest.exists() and not dest.is_file()):
        raise SystemExit(f"目标路径不是普通文件，已停止：{dest}")
    fd, tmp = tempfile.mkstemp(prefix=".mc-install-", dir=dest.parent)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(src_bytes)
        os.chmod(tmp, mode)
        os.replace(tmp, dest)
    finally:
        if os.path.lexists(tmp):
            os.unlink(tmp)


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


def speech(prepare=True):
    if platform.machine() != "arm64":
        raise SystemExit("本机听写组件目前仅验证了 Apple Silicon。")
    src = REPO / "Tools/LocalSpeech/main.swift"
    if not src.is_file():
        raise SystemExit(f"找不到本机听写组件源码：{src}")
    sdk_out = subprocess.run(["/usr/bin/xcrun", "--show-sdk-version"], capture_output=True, text=True)
    sdk_ver = (sdk_out.stdout or "").strip()
    try:
        sdk_major = int(sdk_ver.split(".")[0])
    except ValueError:
        sdk_major = 0
    if sdk_major < 26:
        raise SystemExit(f"编译本机听写组件需要 macOS 26+ SDK（当前检测到：{sdk_ver or '未知'}）。")

    mac_ver = platform.mac_ver()[0]
    try:
        mac_major = int(mac_ver.split(".")[0])
    except ValueError:
        mac_major = 0

    dest = SUPPORT / "bin/mcdm-local-speech"
    dest.parent.mkdir(mode=0o755, parents=True, exist_ok=True)
    if dest.is_symlink() or (dest.exists() and not dest.is_file()):
        raise SystemExit(f"目标路径不是普通文件，已停止：{dest}")

    with tempfile.TemporaryDirectory(prefix="mc-local-speech-build-") as td:
        stage = Path(td)
        out = stage / "mcdm-local-speech"
        res = subprocess.run(
            ["/usr/bin/swiftc", "-O", "-target", "arm64-apple-macos26.0",
             "-module-cache-path", str(stage / "module-cache"), str(src), "-o", str(out)],
            capture_output=True, text=True,
        )
        if res.returncode != 0:
            raise SystemExit(f"编译 mcdm-local-speech 失败：\n{res.stderr.strip()}")
        os.chmod(out, 0o755)
        subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", str(out)], check=True)
        atomic_install_file(out.read_bytes(), dest, mode=0o755)

    print(f"已构建并安装本机听写组件：{dest}")
    if prepare:
        if mac_major < 26:
            print(f"提示：当前 macOS 版本为 {mac_ver or '未知'}，需 macOS 26+ 才可运行 Apple 本机语音模型准备。")
            return
        res = subprocess.run([str(dest), "--prepare"])
        if res.returncode != 0:
            raise SystemExit("本机英语语音模型准备失败，请检查网络连接与系统语言模型设置后重试。")


def helper():
    src = ROOT / "mcdm-caption-bridge"
    dest = SUPPORT / "字幕助手/yt-dlp"
    atomic_install_file(src.read_bytes(), dest, mode=0o755)
    print(f"已安装独立字幕助手：{dest}")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("feature", choices=["safari", "agy", "speech", "helper"])
    p.add_argument("--no-prepare", action="store_true", help="Build speech binary without running --prepare.")
    opt = p.parse_args()
    if opt.feature == "speech":
        speech(prepare=not opt.no_prepare)
    else:
        {"safari": safari, "agy": agy, "helper": helper}[opt.feature]()
