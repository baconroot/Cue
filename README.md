# Cue

一款极简、原生 macOS 的 Prompt 浮窗启动器：按下全局快捷键呼出悬浮窗，点击或回车即可将常用 Prompt 自动填入当前输入框，并无损还原原剪贴板内容。

## 特性

- **原生轻量**：Swift 6 + AppKit (`NSPanel`) + SwiftUI 构建，纯菜单栏驻留（无 Dock 图标），可浮于全屏应用之上且不抢占桌面空间。
- **零摩擦呼出与填入**：
  - 默认全局快捷键 `⌥ Space`（基于 Carbon `RegisterEventHotKey`，无需输入监控权限，支持自定义录制）。
  - 点击任意条目、`↑/↓` + `Enter` 或 `⌘1`–`⌘9` 自动填入当前输入框；按住 `Shift` 点击或 `Shift + Enter` 仅复制不粘贴。
  - 自动快照并延迟还原剪贴板（保留图片与富文本），未授权辅助功能时自动降级为复制模式并给出轻提示。
- **内置本地存储**：数据保存在 `~/Library/Application Support/Cue/prompts.json`，支持置顶、按使用频次排序、中英文模糊搜索、JSON 导入/导出，以及正文中的 `{{clipboard}}` 动态替换。
- **克制极简界面**：跟随系统浅色/深色模式，所有新建、编辑与设置均在同一悬浮窗内完成。

## 环境要求

- macOS 14.0+（已在 macOS 26.2 Apple Silicon + Swift 6.2.4 验证）
- Xcode 或 macOS Command Line Tools（Swift 6.2+）

## 构建与运行

```bash
# 构建并打包签名 build/Cue.app
./scripts/build-app.sh

# 直接启动
open build/Cue.app
```

将 `build/Cue.app` 拖入 `/Applications` 后，可在设置中开启「开机自动启动」。首次使用自动填入功能时，在浮窗底部或设置页点击「去授权」，在「系统设置 → 隐私与安全性 → 辅助功能」中允许 **Cue** 即可。

## 运行单元测试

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

## 目录结构

```text
Sources/
├── CueCore/          # 纯值类型核心层（模型、搜索排序、本地 JSON 持久化、快捷键配置）
└── CueApp/           # macOS 原生应用层（Carbon 热键、NSPanel 浮窗、自动粘贴引擎、SwiftUI 视图）
Tests/
└── CueCoreTests/     # Swift Testing 单元测试
assets/
└── icon-source.png   # 应用图标原图
scripts/
├── build-app.sh      # Release 构建、图标裁切与 .app 打包脚本
└── generate-icon.swift
```
