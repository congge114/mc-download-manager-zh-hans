# MC 下载管理器 · 简体中文版

> 这是非官方改版。原作 **[MC Download Manager](https://github.com/mstcvk/mc-download-manager)** 由 **[Mesut Çevik (@mstcvk)](https://github.com/mstcvk)** 开发。本版基于上游 [v1.5.0（7ff7250）](https://github.com/mstcvk/mc-download-manager/tree/7ff7250e28de17864db7aa06586e9fb399b33f79)，保留原作版权声明及 [MIT 许可](LICENSE)。

- 简体中文界面，使用独立 App 标识与下载目录。
- 可选的 Safari 收藏栏按钮，仅在手动点击时把当前 YouTube 视频交给中文版。不接管浏览器下载、不启用扩展、不启动浏览器连接端口。
- 对有英文字幕或自动字幕的公开视频，可选用 AGY 生成简体中文与双语 SRT，再由本机 FFmpeg 另外生成 `原名.中英字幕.mp4`。无字幕、翻译失败或超出翻译上限时，不覆盖原片。

## 在 Mac 上构建

本仓库提供源码和本机构建脚本，不提供 Apple 公证的安装包。目前验证环境为 Apple Silicon。装好 Apple 命令行开发工具后，在仓库目录运行：

```sh
./Scripts/build-local.sh
```

打开 `dist/MC Download Manager 简体中文.app`，也可移到自己的「应用程序」文件夹。脚本使用本地临时签名，不关闭 Gatekeeper 或修改系统安全设置。

### YouTube 下载依赖

本仓库不分发 yt-dlp、FFmpeg 或 Deno 的二进制。自行安装。使用 Homebrew 时可运行：

```sh
brew install yt-dlp ffmpeg-full deno
```

字幕压制需要支持 `subtitles` 和 `libx264` 的 FFmpeg，本版会查找 [ffmpeg-full](https://formulae.brew.sh/formula/ffmpeg-full) 的标准安装路径。不配置 AGY 也能下载视频。仅下载你有权下载的内容。

### 可选：自动中英字幕

按 AGY 的官方流程安装并登录 AGY CLI，使 `agy` 可在 `~/.local/bin/agy` 或本机标准工具目录使用，然后运行：

```sh
/usr/bin/python3 Scripts/setup-options.py agy
```

它只配置一个用于字幕翻译的专用代理。下载公开视频时仅送交英文字幕文本及编号，不送交视频、浏览器 Cookie 或下载链接。转码和字幕压制在本机完成。没有英文字幕时不会自动听写。有冲突的已有文件不会被覆盖。不想用 AI 时，将应用设置的自定义 yt-dlp 路径指向自行安装的原版 yt-dlp，即可直接下载而不生成 AI 字幕。

### 可选：Safari 一键下载

1. 启动本机编译的中文版一次。
2. 运行 `/usr/bin/python3 Scripts/setup-options.py safari`，复制输出的完整一行。它包含本机随机标识，不要分享或提交到仓库。
3. 在 Safari「个人收藏」新增一项，命名为「下载 YouTube」，用「编辑地址」将地址换成复制的那一行。
4. 在 YouTube 视频页点击该收藏。仅对当前 YouTube 站点选择允许打开中文版。

## 许可与署名

原项目版权：**Copyright (c) 2026 Mesut Çevik**。保留的图标和菜单栏资源来自上游原作，原始图片在 `Resources/UpstreamAssets`。本版并非上游官方发行版。
