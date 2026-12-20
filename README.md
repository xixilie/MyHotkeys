# MyHotkeys

Windows 上的两个小工具，共用一个 AutoHotkey v2 脚本和一个托盘图标。选中文字时不用先移动光标，切换 ChatGPT 对话时也不用把手移到鼠标上。

[下载 MyHotkeys.ahk](https://github.com/xixilie/MyHotkeys/releases/download/v1.1.0/MyHotkeys.ahk) · [English](#english) · [MIT](LICENSE)

| 快捷键 | 范围 | 功能 |
| --- | --- | --- |
| `Alt + A` | 全局 | 从光标处向左选到行首，等同于 `Shift + Home` |
| `Alt + D` | 全局 | 从光标处向右选到行尾，等同于 `Shift + End` |
| `Ctrl + ↑` | ChatGPT 桌面主窗口 | 上一条对话，第一条向上回到最后一条 |
| `Ctrl + ↓` | ChatGPT 桌面主窗口 | 下一条对话，最后一条向下回到第一条 |

以 `abc│def` 为例，竖线代表光标。从这个位置按 `Alt + A` 会选中 `abc`，按 `Alt + D` 会选中 `def`。缩进、自动换行和已有选区的处理遵循当前编辑器的 `Shift + Home` 或 `Shift + End` 行为。

脚本运行时会接管其他应用的 `Alt + A` 和 `Alt + D`。在浏览器中可改用 `Ctrl + L` 聚焦地址栏。

## 使用方法

1. 安装 [AutoHotkey v2](https://www.autohotkey.com/) 的 64 位版本，将 `MyHotkeys.ahk` 放到一个固定文件夹。
2. 退出其他使用相同快捷键的脚本，双击 `MyHotkeys.ahk`。右键托盘图标可以暂停、恢复或退出。
3. 需要登录自启时，按 `Win + R`，输入 `shell:startup`，将脚本快捷方式放入打开的文件夹。删除该快捷方式即可取消自启。脚本自身不会注册启动项。

## 对话顺序

正常视图只遍历最近列表。活动视图会跨越优先事项、今天、昨天等分组，优先事项为空时也能使用。脚本会跳过项目文件夹、分组标题、归档和菜单按钮。

按键时，脚本通过 Windows UI Automation 读取当前侧边栏，按聊天行的垂直位置排序，用 `current=page` 识别选中项，再调用目标行的操作。只处理客户端已加载的对话。请保持侧边栏展开，并选中列表中的一条对话。如果列表正在重排或没有唯一选中项，脚本会停止本次切换并显示提示。

脚本在本地处理控件信息，无需网络连接，也不会写入对话标题或消息日志。ChatGPT 客户端的界面结构变更可能需要适配。

## 验证

在脚本目录中运行以下 PowerShell 命令。请使用独立的测试副本，避免同路径的单实例机制替换正在运行的脚本。

```powershell
$ahk = Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'
& $ahk /ErrorStdOut=UTF-8 .\MyHotkeys.ahk --test | Out-Host
```

`--test` 使用模拟列表检查双视图筛选、上下切换及首尾循环。另一个选项 `--check` 需要 ChatGPT 位于前台，它只读取当前视图、行数和上下目标序号，不切换聊天。

## English

A single script for 64-bit AutoHotkey v2 on Windows. Download [MyHotkeys.ahk](https://github.com/xixilie/MyHotkeys/releases/download/v1.1.0/MyHotkeys.ahk) and double-click it to run. The tray menu lets you pause, resume or exit. To start at sign-in, place a shortcut in `shell:startup`.

- **Alt + A** sends **Shift + Home** globally. It selects from the caret to the beginning of the line using the active editor’s rules.
- **Alt + D** sends **Shift + End** globally to select from the caret to the end of the line. Use **Ctrl + L** to focus the browser address bar while the script is running.
- **Ctrl + Up / Down** move through loaded chats in visual order in the ChatGPT desktop window. Navigation wraps at either end. Normal view uses Recents. Activity view includes Priority and date groups.

The sidebar must be open and a chat must be selected. The script uses Windows UI Automation without moving the mouse. It recognizes Chinese and English sidebar labels. Changes to the desktop app’s interface may affect compatibility.

Independent community project. [MIT License](LICENSE).
