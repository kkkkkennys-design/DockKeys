# DockKeys Scene · Blender 模式识别

同一个快捷键，在不同模式下可能执行不同操作。使用 Blender 默认键位时，按住 **Control**，物体模式下的 **B** 提示为「设置渲染框」，网格编辑下会变成「边倒角」。

## 手动选择

无需安装插件，也无需授予辅助功能或输入监控权限。

1. 点击 Mac 菜单栏的 DockKeys 图标，勾选「显示快捷键提示」和「根据当前应用切换」。
2. 打开「应用场景 → Blender」，选择「物体模式」「网格编辑」或「雕刻模式」。选择「综合」会固定显示混合列表。
3. 回到 Blender，按住 ⌘、⌥ 或 ⌃ 查看提示。

DockKeys 会记住手动选择。它只影响提示条，不会切换 Blender 的实际模式。要恢复跟随，请改选「自动识别」。

## 安装可选插件

适用于 Mac 上带图形界面的 Blender 4.2 及以上版本。插件使用 Blender 的[单文件插件安装方式](https://docs.blender.org/manual/zh-hans/5.3/editors/preferences/addons.html)。

1. 下载 [DockKeysScene.py](./DockKeysScene.py)。在 GitHub 文件页可用 **Download raw file** 保存原始文件。如果下载了整个仓库，请先解压，再找到 `Integrations/Blender/DockKeysScene.py`。
2. 在 Blender 打开「编辑 → 偏好设置 → 插件」，从右上角菜单选择「从磁盘安装」（Install from Disk），选中这个 `.py` 文件。
3. 搜索 **DockKeys Scene** 并勾选启用。
4. 在 DockKeys 中勾选「根据当前应用切换」，选择「应用场景 → Blender → 自动识别」。

**验证方法**　在 3D 视图中选中一个网格物体，按住 Control 查看 B 的提示。松开 Control，按 Tab 切换到网格编辑，稍等片刻，再次按住 Control。确认 B 已变为「边倒角」即可，无需按下 B。再按一次 Tab 可以返回物体模式。

如果一直显示综合列表，请确认插件已启用、场景选择为「自动识别」，并检查当前 Blender 模式。插件支持物体、网格编辑和雕刻三种模式。其他模式、无有效报告或报告超过 10 秒时，DockKeys 使用综合列表。插件只识别工作模式，无法判断鼠标所在编辑器、工具状态或用户自定义键位。

## 本地数据与停用

- 插件每隔约 0.2 秒检查一次 Blender 模式。模式变化时更新本机缓存，模式不变时约每 4 秒更新一次时间戳。
- 缓存路径为 `~/Library/Caches/DockKeys/blender-<进程号>.json`。每个 Blender 进程使用独立文件，内容仅含进程号、模式代号和时间戳。DockKeys 只使用前台 Blender 进程对应的报告。
- 插件不联网，不读取快捷键输入、模型、脚本或工程文件名，不修改工程或键位。即使退出 DockKeys，已启用的插件仍会在 Blender 运行期间更新缓存。
- 若要停止更新，在 Blender「偏好设置 → 插件」中取消勾选 **DockKeys Scene**。插件会尝试移除本进程的缓存文件。若 Blender 异常退出，残留报告会在 10 秒后失效。
