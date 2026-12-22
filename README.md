<p align="center">
  <img src="assets/readme-cover.png" alt="Cue — Minimal native macOS prompt launcher" width="100%" />
</p>

<h1 align="center">Cue</h1>

<p align="center">
  极简、原生的 macOS Prompt 浮窗启动器。<br />
  按下快捷键呼出，点击或回车，常用 Prompt 直接落进当前输入框。
</p>

<p align="center">
  <a href="https://github.com/baconroot/Cue/releases/latest/download/Cue-macOS.dmg">
    <img src="assets/btn-download-macos.svg" alt="Download for macOS (.dmg)" height="46" />
  </a>
</p>

<p align="center">
  <sub>
    仅支持 macOS 14.0+（Apple Silicon &amp; Intel Universal） · 约 2.3 MB · 纯原生 Swift · 本地优先<br />
    <a href="https://github.com/baconroot/Cue/releases">查看全部版本 (Releases)</a> ·
    <a href="#安装与使用">安装说明</a> ·
    <a href="#快捷键一览">快捷键</a> ·
    <a href="#从源码构建">从源码构建</a>
  </sub>
</p>

---

## 为什么做 Cue

市面上不少 Prompt 工具把简单的复用需求做成了重型网页应用：要登录账号、绑大模型 API、带一堆发光卡片和侧边栏。

**Cue 只做一件事——让你在 2 秒内把常用 Prompt 填进任意输入框，然后立刻消失：**

- **不打断心流**：纯菜单栏驻留（无 Dock 图标），基于原生 `NSPanel` 非激活浮窗，可直接浮在全屏应用上方，不切桌面、不抢焦点。
- **填入并还原剪贴板**：点击或回车自动填入原输入框（兼容浏览器、Cursor、VS Code、终端、微信等），并在粘贴后自动无损还原你原本的剪贴板内容（含截图与富文本）。
- **克制、去 AI 味**：纯系统原生材质与中性灰阶配色，自动跟随浅色 / 深色模式；所有搜索、新建、编辑与设置均在同一浮窗内完成，不弹多余窗口。
- **本地优先，零依赖**：所有数据保存在本地 JSON 文件，不联网、不上传、不绑定任何平台。

---

## 安装与使用

### 1. 下载安装（macOS `.dmg`）

1. 点击上方 **[Download for macOS (.dmg)](https://github.com/baconroot/Cue/releases/latest/download/Cue-macOS.dmg)** 下载最新版安装包。
2. 双击打开 `Cue-macOS.dmg`，将 **`Cue.app`** 拖入右侧 **`Applications`** 文件夹。
3. 启动 Cue 后，应用会安静驻留在屏幕右上角菜单栏（不会出现在 Dock）。

> **首次打开提示**：当前版本为个人自签名构建，暂未购买 Apple 商业公证签名。如果 macOS 提示“无法验证开发者”，可执行以下任一操作放行：
> - 在访达中右键 `Cue.app` → 点击「打开」；或在「系统设置 → 隐私与安全性」底部点击「仍要打开」；
> - 或在终端执行一行命令移除隔离标记：
>   ```bash
>   xattr -dr com.apple.quarantine /Applications/Cue.app
>   ```

### 2. 开启自动填入权限

- 未授权时，点击条目会自动兜底为**复制到剪贴板**（保证核心功能始终可用）。
- 点击浮窗底部的 **`去授权`**（或在设置页点击「开启权限」），在 **系统设置 → 隐私与安全性 → 辅助功能** 中打开 **Cue** 开关，即可实现选中后自动填入当前输入框。

---

## 快捷键一览

| 快捷键 | 作用 |
| :--- | :--- |
| `⌥ Space` | 全局呼出 / 收起浮窗（可在设置中切换或自定义录制） |
| `点击` / `↵` | 选中并自动填入当前输入框 |
| `⇧ + 点击` / `⇧↵` | 仅复制到剪贴板，不自动粘贴 |
| `↑` / `↓` | 上下切换条目（完整兼容中文拼音输入法选词） |
| `⌘1` – `⌘9` | 直接填入第 1 – 9 条 Prompt（加 `⇧` 为仅复制） |
| `⌘N` | 新建 Prompt |
| `⌘E` | 编辑当前选中条目 |
| `⌘,` | 打开设置 |
| `Esc` | 返回上一层或收起浮窗 |

---

## 内置实用细节

- **动态剪贴板占位符**：正文里写入 `{{clipboard}}`，填入时会自动替换为当前剪贴板文本（例如把一段刚复制的报错或段落直接拼进 Prompt 模板）。
- **智能排序与模糊搜索**：空搜索时自动按「置顶 → 使用频次 → 最近使用」排序；支持中英文分词、标题前缀优先与英文首字母模糊匹配。
- **数据完全归你**：内置存储位于 `~/Library/Application Support/Cue/prompts.json`，设置页支持一键 **导入 / 导出 JSON** 及 **在访达中显示**。
- **开机自启**：将 `Cue.app` 放入 `/Applications` 后，可在设置中直接开启「开机自动启动」。

---

## 从源码构建

环境要求：**macOS 14.0+**、**Swift 6.2+**（安装 Xcode 或 macOS Command Line Tools 即可）。

```bash
# 仅打包本机架构的 build/Cue.app
./scripts/build-app.sh
open build/Cue.app

# 构建 Universal (Apple Silicon + Intel) 通用版并打包为 build/Cue-macOS.dmg
./scripts/build-dmg.sh 0.1.0
```

### 运行单元测试

```bash
# Xcode 环境
swift test

# 仅安装 Command Line Tools 时
swift test --disable-xctest \
  -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -F -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xlinker -rpath -Xlinker /Library/Developer/CommandLineTools/Library/Developer/Frameworks
```

---

## 项目结构

```text
Cue/
├── Package.swift
├── Sources/
│   ├── CueCore/            # 纯值类型核心层（模型、搜索排序、本地存储、快捷键定义）
│   └── CueApp/             # macOS 原生层（Carbon 热键、NSPanel 浮窗、自动粘贴引擎、SwiftUI 视图）
├── Tests/
│   └── CueCoreTests/       # Swift Testing 单元测试
├── assets/
│   ├── icon-source.png     # 应用图标原图
│   ├── readme-cover.png    # README 顶部封面图
│   └── btn-download-macos.svg
└── scripts/
    ├── build-app.sh        # 编译并打包 Cue.app
    ├── build-dmg.sh        # 编译 Universal 二进制并打包验证 Cue-macOS.dmg
    ├── generate-icon.swift # 生成标准 macOS 圆角 .icns 图标
    └── generate-cover.swift
```
