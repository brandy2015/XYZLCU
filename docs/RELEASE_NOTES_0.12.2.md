# XYZLCU 0.12.2

XYZLCU can keep working in one macOS window while you use another app. This patch fixes window selection and makes two background-control failures easier to recover from.

- **Window selection.** Run `xyzlcu windows --app TextEdit` to see that app's visible windows. The command line and MCP accept a process ID, exact app name or bundle identifier. A filter for an absent process now returns an empty list.
- **Focus border.** Starting or switching focus keeps the selected window usable if the optional border cannot start. `xyzlcu focus status` reports the window and the border state separately.
- **Permissions.** A background operation that needs access names the responsible host and its System Settings pane. After granting access, run `check --permission accessibility` or `check --permission screen-recording` in the same client to verify it.
- **Test cleanup.** The integration tests wait for their test app to exit before removing its workspace. The test app also exits if its runner is forcibly stopped.

## Install on macOS 13 or later

Download `xyzlcu-v0.12.2-macos-universal.zip` and `SHA256SUMS` into the same directory. The package includes both Apple Silicon and Intel executables. With Python 3 available, run these commands from that directory.

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v0.12.2-macos-universal.zip
cd xyzlcu-v0.12.2-macos-universal
python3 install_pair.py --from-build .
~/.local/bin/xyzlcu --client-version
```

Reconnect an existing MCP session to load the new executable. When upgrading an existing installation, the installer keeps the preceding executable pair. To restore it, run `python3 install_pair.py --rollback` from the unpacked directory.

## Existing clones

The published repository starts with a new 0.12.2 source snapshot. Save any local work in your existing checkout, then clone the repository into a new directory.

## 本版变化

在命令行或 MCP 中可以只列出指定应用的窗口。切换专注窗口时，跑边启动失败也可以继续操作目标窗口。后台操作缺少权限时，提示会写明应授权的应用和系统设置位置，授权后可在原会话复查。下载压缩包和校验文件后，按上面的命令校验并安装。已有 MCP 会话重新连接后生效。

公开仓库以 0.12.2 源码快照作为新的起点。已有本地克隆的用户，请先保存自己的改动，再将仓库克隆到新目录。
