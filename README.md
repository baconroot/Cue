<p align="center">
  <img src="assets/readme-cover.png" alt="Cue" width="100%" />
</p>

<h1 align="center">Cue</h1>

<p align="center">
  macOS Prompt 快捷浮窗。<br />
  按快捷键呼出并直接填进当前输入框；选中任意文字按快捷键，起个标题即可存入。
</p>

<p align="center">
  <a href="https://github.com/baconroot/Cue/releases/latest/download/Cue-macOS.dmg">
    <img src="assets/btn-download-macos.svg" alt="Download for macOS (.dmg)" height="46" />
  </a>
</p>

<p align="center">
  <sub>
    仅支持 macOS 14.0+（Apple Silicon / Intel） ·
    <a href="https://github.com/baconroot/Cue/releases">全部版本</a> ·
    <a href="#安装">安装</a> ·
    <a href="#快捷键">快捷键</a>
  </sub>
</p>

---

## 功能

- **一键填入**：按 `⌥ Space` 呼出，点击或回车直接填进当前输入框（支持全屏窗口），粘贴后自动还原原剪贴板。
- **划词快速收藏**：在任意应用选中一段文字，按 `⌥⇧C` 弹出标题框，填好标题回车即可存入 Cue。
- **剪贴板模板**：正文里写 `{{clipboard}}`，填入时会自动拼入你刚复制的内容（例如把刚复制的文本直接拼进翻译或润色指令）。
- **搜索与排序**：支持中英文关键词和首字母搜索，默认按置顶、使用频次和最近使用排序。
- **导入导出**：支持 JSON 导入和导出，方便备份与迁移。

## 安装

1. 点击上方按钮下载 **`Cue-macOS.dmg`**，双击打开后将 **`Cue.app`** 拖进 **`Applications`**。
2. 启动后会常驻右上角菜单栏，可在设置里开启开机自启。
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 **Cue**，即可使用自动填入和划词收藏（未授权时点击条目会复制到剪贴板）。

> 首次打开若系统提示无法验证开发者，可右键 `Cue.app` 选择「打开」，或在终端运行：
> ```bash
> xattr -dr com.apple.quarantine /Applications/Cue.app
> ```

## 快捷键

| 快捷键 | 说明 |
| :--- | :--- |
| `⌥ Space` | 呼出 / 收起浮窗（可在设置中修改） |
| `⌥⇧C` | 收藏当前选中的文字（可在设置中修改） |
| `点击` / `↵` | 填入当前输入框 |
| `⇧ + 点击` / `⇧↵` | 仅复制到剪贴板 |
| `↑` / `↓` | 切换条目 |
| `⌘1` – `⌘9` | 直接填入第 1 – 9 条（加 `⇧` 为仅复制） |
| `⌘N` | 新建 Prompt |
| `⌘E` | 编辑当前条目 |
| `⌘,` | 打开设置 |
| `Esc` | 返回或关闭 |

## 从源码构建

需要 macOS 14.0+ 和 Swift 6.2+（安装 Xcode 或 Command Line Tools 即可）。

```bash
# 构建本机版 build/Cue.app
./scripts/build-app.sh

# 构建通用版 build/Cue-macOS.dmg
./scripts/build-dmg.sh 0.2.0
```
