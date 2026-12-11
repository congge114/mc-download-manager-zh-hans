# MC 下载管理器 · 简体中文版

> 这是非官方改版。原作 **[MC Download Manager](https://github.com/mstcvk/mc-download-manager)** 由 **[Mesut Çevik (@mstcvk)](https://github.com/mstcvk)** 开发。本版基于上游 [v1.5.0（7ff7250）](https://github.com/mstcvk/mc-download-manager/tree/7ff7250e28de17864db7aa06586e9fb399b33f79)，保留原作版权声明及 [MIT 许可](LICENSE)。

## 主要特性

- **简体中文独立版**：使用独立 App 标识（`local.mcdm.zh-hans`）与独立下载目录（`~/Downloads/MC Download Manager 简体中文`），不依赖也不覆盖英文原版，不注册浏览器扩展或本地 HTTP 桥接端口。
- **Safari 收藏栏一键下载**：可选配置 Safari 收藏栏「下载 YouTube」书签，仅在手动点击时将当前 YouTube 视频 ID 交给中文版。书签密钥在本机随机生成并保存在当前账号的 Application Support 中，仓库不包含任何密钥。
- **按视频独立建文件夹**：每条视频自动创建 `标题 [视频 ID]` 独立文件夹，原片、三份 SRT 字幕、带硬字幕的新 MP4 与状态文件全部存放在同一文件夹中，**绝不覆盖原片**。
- **本机听写 + 纯文本翻译字幕流程**：
  - 公开 YouTube 视频下载完成后，**不再请求 YouTube 的英文字幕**。
  - **20 分钟（1200 秒）以内**的英语视频由 Mac 本机听写组件（`mcdm-local-speech`，基于 Apple `Speech` 框架）完全离线生成英文字幕，**音视频不上传**。
  - AGY CLI 仅接收英文字幕文本与编号（JSON）用于翻译简体中文，不发送音频、视频、Cookie 或下载链接。
  - 自动保留三份时间轴一致的 SRT（`.en.srt`、`.zh-Hans.srt`、`.bilingual.srt`），并用本机 FFmpeg 压制硬字幕版 `.中英字幕.mp4`。
- **进度状态、失败分批重试与无重复下载补做**：
  - 同一视频目录中的 `.字幕状态.txt` 记录听写、翻译、压制进度和失败原因。
  - AGY 单批（32 条字幕）超时时，仅将该失败批次拆分为两半重试，不重跑已成功批次。
  - 听写完成即保存 `.en.srt`；后续翻译或压制失败后补做时，直接复用已生成的 `.en.srt`（以及时间轴一致的 `.zh-Hans.srt`），无需重新下载视频。

## 系统与依赖要求

### macOS 版本与架构

- **架构**：Apple Silicon（`arm64`，当前已验证环境）。
- **主应用（`MCDownloadManagerZh`）**：需 **macOS 13.0+**，编译需安装 Apple Command Line Tools（`xcode-select --install`）。
- **本机听写组件（`mcdm-local-speech`）**：需 **macOS 26.0+** 及 **macOS 26+ SDK**（调用 Apple `Speech` 框架的 `SpeechTranscriber` / `SpeechAnalyzer` / `AssetInventory` 离线语音识别能力）。在 macOS 13–15 上仍可正常编译和运行主应用下载视频；若未安装 `mcdm-local-speech`，字幕助手也会检查用户自行放置在 `~/Library/Application Support/MC Download Manager 简体中文/bin/whisper-local/` 的可选本地 `whisper-cli` + `ggml-base.en-q5_1.bin`。

### 外部下载与压制依赖

本仓库仅提供源码与脚本，**不分发** `yt-dlp`、`FFmpeg` 或 `Deno` 二进制。请自行安装（例如通过 Homebrew）：

```sh
brew install yt-dlp ffmpeg-full deno
```

- 字幕压制需要支持 `subtitles` 滤镜与 `libx264` 的 FFmpeg，字幕助手会优先查找 `ffmpeg-full` 的标准路径（`/opt/homebrew/opt/ffmpeg-full/bin/ffmpeg` 或 `/usr/local/opt/ffmpeg-full/bin/ffmpeg`）及应用自有工具目录。
- `yt-dlp` 与 `deno` 也可在启动中文版后通过「设置 ▸ 视频」中的按钮下载到当前账号的 Application Support 目录。
- 不配置 AGY 也能正常下载视频。请仅下载你有权下载的内容。

### AGY CLI 依赖（用于字幕翻译）

按 AGY 官方流程安装并登录 AGY CLI，确保 `agy` 可在 `~/.local/bin/agy`、`/opt/homebrew/bin/agy`、`/usr/local/bin/agy` 或 `PATH` 中执行。翻译使用受限专用代理 `mcdm-subtitle-translation`（禁用全部工具、禁用命令执行、开启 `--sandbox`、仅收发字幕文本 JSON）。

## 首次构建与配置

### 1. 构建并安装应用、本机听写组件与 AGY 字幕代理

在仓库根目录执行一键安装脚本（会自动调用 `./Scripts/build-local.sh`）：

```sh
./Scripts/install-local.sh
```

脚本会依次完成：
1. 构建 `dist/MC Download Manager 简体中文.app`（内置 `Contents/Resources/mcdm-caption-bridge`；若当前为 macOS 26+ SDK，同时构建内置的 `Contents/Resources/mcdm-local-speech`），使用本地临时签名，不关闭 Gatekeeper。
2. 安装应用到 `~/Applications/MC Download Manager 简体中文.app`（若已存在旧版，不会直接覆盖；加 `--replace` 会先备份到 Application Support 再替换）。
3. 从源码 `Tools/LocalSpeech/main.swift` 编译 `mcdm-local-speech` 到 `~/Library/Application Support/MC Download Manager 简体中文/bin/mcdm-local-speech`，并运行 `--prepare` 下载 Apple 本机英语（`en-US`）离线语音模型。
4. 配置 AGY 专用翻译代理 `~/.gemini/config/agents/mcdm-subtitle-translation/agent.md`（若检测到同名不同内容则拒绝覆盖）。
5. 检查 `yt-dlp`、`ffmpeg`、`deno`、`agy` 依赖状态。

也可以按需分步运行：

```sh
# 仅构建到 dist/，不写入 ~/Applications 或 Application Support
./Scripts/build-local.sh

# 单独构建并准备本机听写组件（macOS 26+）
/usr/bin/python3 Scripts/setup-options.py speech

# 单独配置 AGY 字幕翻译代理
/usr/bin/python3 Scripts/setup-options.py agy

# 若应用设置中自定义了「字幕助手/yt-dlp」路径，同步更新独立字幕助手
/usr/bin/python3 Scripts/setup-options.py helper
```

### 2. 配置 Safari 收藏栏「下载 YouTube」一键入口（可选）

1. 先打开本机编译好的 `MC Download Manager 简体中文.app` 一次，使系统注册 `mcdmzh-download://` URL Scheme。
2. 运行：

```sh
/usr/bin/python3 Scripts/setup-options.py safari
```

3. 复制终端输出的完整一行（它会在本机 `~/Library/Application Support/MC Download Manager 简体中文/safari-one-click.key` 生成 32 位随机密钥，**请勿分享或提交到仓库**）。
4. 在 Safari「个人收藏」栏新增书签，命名为「下载 YouTube」，右键「编辑地址」粘贴刚才复制的那一行。
5. 在任意 YouTube 视频页（支持 `watch?v=`、`youtu.be/`、`shorts/`、`live/`）点击「下载 YouTube」，在弹窗中允许该站点打开中文版即可。

## 字幕流程说明与 20 分钟上限

每次通过中文版下载公开 YouTube 视频后，会在下载目录下生成独立文件夹：

```text
标题 [视频 ID]/
├── 标题 [视频 ID].mp4              # 原片（永不修改/覆盖）
├── 标题 [视频 ID].en.srt           # Mac 本机听写英文 SRT
├── 标题 [视频 ID].zh-Hans.srt      # AGY 纯文本翻译简体中文 SRT
├── 标题 [视频 ID].bilingual.srt    # 中英双语 SRT（三份时间轴严格一致）
├── 标题 [视频 ID].中英字幕.mp4      # FFmpeg 本机压制的硬字幕 MP4
└── 标题 [视频 ID].字幕状态.txt      # 听写 / 翻译 / 压制进度与报错记录
```

### 上限与边界规则

- **20 分钟上限**：本机自动听写仅处理 **0 < 时长 ≤ 20 分钟（1200 秒）** 的视频；超过 20 分钟时保留原片并在 `.字幕状态.txt` 中记录原因，不启动听写。
- **公开与语言限制**：仅对确认 `availability == "public"` 的视频自动听写与翻译；若音轨语言明确标记为非英语，不会用英语模型误听写。
- **翻译上限与分批重试**：单条视频翻译上限为 600 条字幕或 42,000 字符；每批 32 条字幕，某批 AGY 超时时仅将该失败批次一分为二重试，不影响已完成批次。
- **补做字幕（不重新下载视频）**：若此前因 AGY 未登录、超时或中断只保留了 `.en.srt`（或 `.bilingual.srt`），可直接补做翻译与压制：

```sh
/usr/bin/python3 Scripts/mcdm-caption-bridge --resume-subtitles \
  "/path/to/标题 [视频 ID]/标题 [视频 ID].mp4" \
  "https://www.youtube.com/watch?v=视频ID"
```

- **批量补压已有双语字幕**：

```sh
/usr/bin/python3 Scripts/mcdm-caption-bridge --burn-existing-folder \
  "$HOME/Downloads/MC Download Manager 简体中文/视频"
```

- **关闭 AI 字幕**：如只想纯下载视频，在应用「设置 ▸ 视频」中将自定义 `yt-dlp` 路径指向原版 `yt-dlp` 即可。

## 仓库目录结构

- `Sources/`：简体中文版主应用 Swift 源码（`MCDownloadManagerZh`）。
- `Tools/LocalSpeech/main.swift`：可复现构建的 Mac 本机听写组件源码（`mcdm-local-speech`，macOS 26+）。
- `Scripts/mcdm-caption-bridge`：字幕助手脚本（分目录保存、本机听写、AGY 纯文本翻译、FFmpeg 压制、`.字幕状态.txt`、超时分批重试与补做）。
- `Scripts/build-local.sh`：构建 `dist/MC Download Manager 简体中文.app`。
- `Scripts/install-local.sh`：安装应用、听写组件、AGY 代理并检查依赖。
- `Scripts/setup-options.py`：分项配置脚本（`safari` / `agy` / `speech` / `helper`）。
- `Scripts/safari-bookmarklet.txt`：Safari 书签模板（仅含 `__LOCAL_KEY__` 占位符）。
- `Resources/`：简体中文本地化字符串、图标及上游素材。

## 许可与署名

原项目版权：**Copyright (c) 2026 Mesut Çevik**（[mstcvk/mc-download-manager](https://github.com/mstcvk/mc-download-manager)），采用 [MIT 许可证](LICENSE)。保留的图标和菜单栏资源来自上游原作，原始图片位于 `Resources/UpstreamAssets`。本版并非上游官方发行版。
