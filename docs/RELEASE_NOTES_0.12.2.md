# XYZLCU 0.12.2

XYZLCU can keep working in one macOS window while you use another app. This patch fixes window selection and makes two background-control failures easier to recover from.

- **Window selection.** Open a blank TextEdit document and run `xyzlcu windows --app com.apple.TextEdit` to see that app's visible windows. The CLI and MCP accept a process ID, exact app name or bundle identifier. A positive PID with no matching window returns an empty list. An app selector must match one running process. If the name matches multiple processes, choose the intended PID.
- **Focus border.** Starting or switching focus keeps the selected window usable if the optional border cannot start. `xyzlcu focus status` reports the window and the border state separately.
- **Permissions.** A background operation that needs access names the responsible host and its System Settings pane. For a terminal session, run `xyzlcu check --permission accessibility` for controls or `xyzlcu check --permission screen-recording` for screenshots. In an MCP session, call `check` with the same permission name, for example `{"permission":"accessibility"}`.
- **Test cleanup.** The integration tests wait for their test app to exit before removing its workspace. The test app also exits if its runner is forcibly stopped.

## Install on macOS 13 or later

Open **Releases → 0.12.2 → Assets** on the repository page. Download `xyzlcu-v0.12.2-macos-universal.zip` and `SHA256SUMS` into the same folder. The ZIP includes both Apple Silicon and Intel executables. With Python 3 available, open Terminal in that folder and verify the download.

```sh
shasum -a 256 -c SHA256SUMS
```

Continue when the ZIP reports `OK`. If the check fails, download both files again before installing.

```sh
unzip xyzlcu-v0.12.2-macos-universal.zip
cd xyzlcu-v0.12.2-macos-universal
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --client-version
xyzlcu --version
```

Expect `xyzlcu-client 0.12.2` and `xyzlcu 0.12.2`. The `export` applies to the current terminal. Reconnect existing MCP sessions to load the new executable. When upgrading a complete installation, the installer keeps the preceding executable pair. To restore that pair, run `python3 install_pair.py --rollback` from the unpacked directory. For a first window session, see the [user guide](USER_GUIDE.md).

## Existing clones

The published repository starts with a new 0.12.2 source snapshot. Save any local work in your existing checkout, then clone the repository into a new directory.

## 本版变化

在命令行或 MCP 中可以只列出指定应用的窗口。切换专注窗口时，跑边启动失败也可以继续操作目标窗口。后台操作缺少权限时，提示会写明应授权的应用和系统设置位置，授权后可在原会话复查。在仓库的 **Releases → 0.12.2 → Assets** 下载通用 ZIP 和 `SHA256SUMS`。两者放在同一文件夹，按上方命令校验，看到 `OK` 再安装。已有 MCP 会话重新连接后生效。第一次使用可跟着[中文操作指南](USER_GUIDE.zh-CN.md)选择一个窗口并检查结果。

公开仓库以 0.12.2 源码快照作为新的起点。已有本地克隆的用户，请先保存自己的改动，再将仓库克隆到新目录。
