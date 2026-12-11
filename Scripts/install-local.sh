#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

APP_NAME="MC Download Manager 简体中文.app"
DEST_APP="$HOME/Applications/$APP_NAME"
SUPPORT_DIR="$HOME/Library/Application Support/MC Download Manager 简体中文"
DIST_APP="$ROOT/dist/$APP_NAME"

REPLACE=0
SPEECH_ONLY=0
HELPER_ONLY=0
SKIP_AGY=0
SKIP_PREPARE=0
SYNC_HELPER=0

usage() {
  cat <<'EOF'
用法: ./Scripts/install-local.sh [选项]

选项:
  --replace        如 ~/Applications 中已存在中文版，先备份再替换
  --speech-only    仅编译并安装本机听写组件 mcdm-local-speech
  --helper-only    仅更新独立字幕助手（Application Support/字幕助手/yt-dlp）
  --sync-helper    同时更新独立字幕助手（适合自定义 yt-dlp 路径的用户）
  --skip-agy       跳过 AGY 字幕代理配置
  --skip-prepare   构建本机听写组件后暂不执行 --prepare 下载英语模型
  -h, --help       显示此帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --replace) REPLACE=1 ;;
    --speech-only) SPEECH_ONLY=1 ;;
    --helper-only) HELPER_ONLY=1 ;;
    --sync-helper) SYNC_HELPER=1 ;;
    --skip-agy) SKIP_AGY=1 ;;
    --skip-prepare) SKIP_PREPARE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数：$1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [[ "$HELPER_ONLY" -eq 1 ]]; then
  /usr/bin/python3 Scripts/setup-options.py helper
  exit 0
fi

if [[ "$SPEECH_ONLY" -eq 1 ]]; then
  if [[ "$SKIP_PREPARE" -eq 1 ]]; then
    /usr/bin/python3 Scripts/setup-options.py speech --no-prepare
  else
    /usr/bin/python3 Scripts/setup-options.py speech
  fi
  exit 0
fi

if [[ ! -d "$DIST_APP" ]]; then
  ./Scripts/build-local.sh
fi

/bin/mkdir -p "$HOME/Applications"
if [[ -e "$DEST_APP" || -L "$DEST_APP" ]]; then
  if [[ "$REPLACE" -ne 1 ]]; then
    echo "检测到已安装：${DEST_APP}" >&2
    echo "为避免覆盖现有版本，已停止。如需先备份再替换，请加 --replace 参数。" >&2
    exit 1
  fi
  backup_dir="$SUPPORT_DIR/旧版备份.$(date +%Y%m%d-%H%M%S)"
  /bin/mkdir -p "$backup_dir"
  /bin/mv "$DEST_APP" "$backup_dir/$APP_NAME"
  echo "已将旧版备份至：${backup_dir}/${APP_NAME}"
fi

/usr/bin/ditto "$DIST_APP" "$DEST_APP"
echo "已安装应用：${DEST_APP}"

if [[ "$SYNC_HELPER" -eq 1 ]]; then
  /usr/bin/python3 Scripts/setup-options.py helper
fi

sdk_ver="$(/usr/bin/xcrun --show-sdk-version 2>/dev/null || echo 0)"
sdk_major="${sdk_ver%%.*}"
if [[ "$sdk_major" =~ ^[0-9]+$ && "$sdk_major" -ge 26 ]]; then
  if [[ "$SKIP_PREPARE" -eq 1 ]]; then
    /usr/bin/python3 Scripts/setup-options.py speech --no-prepare
  else
    /usr/bin/python3 Scripts/setup-options.py speech
  fi
else
  echo "提示：当前 macOS SDK 为 ${sdk_ver}（需要 26+），已跳过本机听写组件构建。"
fi

if [[ "$SKIP_AGY" -ne 1 ]]; then
  /usr/bin/python3 Scripts/setup-options.py agy
fi

echo ""
echo "=== 依赖检查 ==="
check_tool() {
  local label="$1"; shift
  for p in "$@"; do
    if [[ -x "$p" ]]; then
      echo "[OK] ${label}: ${p}"
      return 0
    fi
  done
  echo "[缺失] ${label}（可用 brew install yt-dlp ffmpeg-full deno 或在应用设置中安装）"
  return 1
}

check_tool "yt-dlp" \
  "$SUPPORT_DIR/bin/yt-dlp" \
  "$DEST_APP/Contents/Helpers/yt-dlp" \
  "/opt/homebrew/bin/yt-dlp" \
  "/usr/local/bin/yt-dlp" \
  "$HOME/.local/bin/yt-dlp" || true

check_tool "ffmpeg (建议 ffmpeg-full)" \
  "$SUPPORT_DIR/bin/ffmpeg" \
  "$DEST_APP/Contents/Helpers/ffmpeg" \
  "/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg" \
  "/usr/local/opt/ffmpeg-full/bin/ffmpeg" \
  "/opt/homebrew/bin/ffmpeg" \
  "/usr/local/bin/ffmpeg" || true

check_tool "deno" \
  "$SUPPORT_DIR/bin/deno" \
  "$DEST_APP/Contents/Helpers/deno" \
  "/opt/homebrew/bin/deno" \
  "/usr/local/bin/deno" \
  "$HOME/.deno/bin/deno" || true

check_tool "agy CLI" \
  "$HOME/.local/bin/agy" \
  "/opt/homebrew/bin/agy" \
  "/usr/local/bin/agy" || true

echo ""
echo "下一步：首次打开「${DEST_APP}」一次，然后运行："
echo "  /usr/bin/python3 Scripts/setup-options.py safari"
echo "将输出的一行书签代码粘贴到 Safari 收藏栏「下载 YouTube」的地址中。"
