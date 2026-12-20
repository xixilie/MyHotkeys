# MyHotkeys 1.2.0

[下载脚本](https://github.com/xixilie/MyHotkeys/releases/download/v1.2.0/MyHotkeys.ahk) · [下载完整 ZIP](https://github.com/xixilie/MyHotkeys/releases/download/v1.2.0/MyHotkeys-v1.2.0.zip) · [更新记录](https://github.com/xixilie/MyHotkeys/releases/tag/v1.2.0) · [English](#english)

Windows 桌面快捷键工具，适用于 64 位 AutoHotkey v2。脚本在本机运行，无需联网。托盘菜单支持暂停、恢复和退出。

| 快捷键 | 功能 | 范围 |
| --- | --- | --- |
| `Alt + A` | 从光标选到行首，等同于 `Shift + Home` | 全局 |
| `Alt + D` | 从光标选到行尾，等同于 `Shift + End` | 全局 |
| `Ctrl + ↑` | 侧边栏上一条聊天 | ChatGPT 桌面主窗口 |
| `Ctrl + ↓` | 侧边栏下一条聊天 | ChatGPT 桌面主窗口 |

以 `abc│def` 为例，竖线代表光标。从这个位置按 `Alt + A` 会选中 `abc`，按 `Alt + D` 会选中 `def`。缩进、换行和已有选区由编辑器处理。脚本运行时会接管这两个全局组合键，浏览器地址栏可改用 `Ctrl + L`。

## 安装与更新

1. 安装 [AutoHotkey v2](https://www.autohotkey.com/) 64 位版。将 `MyHotkeys.ahk` 放入固定目录。升级前先用托盘菜单退出旧版，备份并替换脚本。
2. 双击脚本运行。若已有 1.2.0 实例，第二个实例会退出；更新时务必先退出原进程。需要自启时，按 `Win + R`，输入 `shell:startup`，放入指向脚本的快捷方式即可。
3. 建议在 ChatGPT 的键盘快捷键设置里移除原生的 `Ctrl + ↑` 和 `Ctrl + ↓` 对话绑定，保留 `Ctrl + Alt + [` 和 `Ctrl + Alt + ]`。脚本本身不会写入客户端配置或创建启动项。
4. 保持左侧栏展开，选中当前列表中的一条聊天。暂停脚本会同时暂停选行和切换功能。

## 1.2.0 的切换逻辑

- 正常视图使用最近列表。活动视图包含优先事项和日期分组。按屏幕纵坐标排序，跳过标题、文件夹、归档按钮和加载占位。
- 每次按键移动一条，长按不连跳。快速按键按顺序处理，最多排队 16 次。切换窗口、列表异常或无法确认选中结果时停止剩余操作。
- 在点击前核对每行和对应按钮，滚动后重新确认相邻关系。列表变化时有限重读。发出一次切换后等目标高亮，超时停止，避免重复触发。
- 首尾循环以客户端已加载且可识别的聊天为准。若末端检测到加载占位，向下切换前会给客户端一些时间加载下一页。长列表可能仍有未加载的历史聊天。
- 在客户端界面结构改变、侧边栏折叠、没有明确选中项或界面重排时，可能无法切换。请先展开侧边栏、选中一条对话，等列表稳定后再按。工作视图需提供可读的 Windows UI Automation 聊天控件。

## 自检

在脚本目录中运行以下 PowerShell 命令。1.2.0 的测试和诊断不注册热键，也不会替换运行中的 1.2.0 实例。

```powershell
$ahk = Join-Path $env:ProgramFiles 'AutoHotkey\v2\AutoHotkey64.exe'
& $ahk /ErrorStdOut=UTF-8 .\MyHotkeys.ahk --test | Out-Host
```

`--test` 使用模拟列表检查方向、行缺失、重排、队列、分页、焦点和超时。要读取真实列表而不打开其他对话，可以运行下面的命令，并在 3 秒内切回 ChatGPT 主窗口。结果只输出视图、行数、序号和耗时。

```powershell
Start-Sleep -Seconds 3
& $ahk /ErrorStdOut=UTF-8 .\MyHotkeys.ahk --check | Out-Host
```

## English

Run [MyHotkeys.ahk](https://github.com/xixilie/MyHotkeys/releases/download/v1.2.0/MyHotkeys.ahk) with 64-bit AutoHotkey v2 on Windows. Quit any previous copy from the tray before replacing the script. The tray also lets you suspend or resume all hotkeys. For startup, put a shortcut in `shell:startup`.

**Alt + A** and **Alt + D** send Shift + Home and Shift + End globally. In browsers, use Ctrl + L for the address bar.

**Ctrl + Up / Down** follow the visual order of loaded ChatGPT sidebar chats. Normal view uses Recents. Activity view spans Priority and date groups. Keep the sidebar expanded and select a chat. Remove conflicting native shortcuts if needed. The script checks row identity before moving, queues up to 16 steps, and waits for selection confirmation. Ambiguous lists, lost focus or a timeout stop the queue. The UI can change with app updates.

Independent project. [MIT License](LICENSE).
