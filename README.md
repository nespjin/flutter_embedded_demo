# RV1126B 系统监控

针对 70cda24084a538fe 的 Buildroot ARM64 环境。使用 Flutter 3.35.1（Dart 3.9.0，Engine 1e9a811bf8e70466596bcf0ea3a8b5adb5f17f7f） 的 dart:ui 和 flutter-ci 调试引擎，通过 C Embedder 软件渲染到 /dev/fb0。依赖板载思源黑体和 720×1280 XR24 屏幕。

在 Windows PowerShell 7 下从本目录运行。首次、从旧版本升级或清空 build 后运行 ./setup.ps1 下载编译工具及引擎。运行 ./deploy.ps1 交叉编译、更新并启动程序。需要 adb、curl.exe、tar。仅后台运行，重启后需重新启动。

同名 .py 脚本为跨平台 Python 版（自动按 Windows / Linux 选择对应工具链与下载链接），在本目录运行 `python3 setup.py` 下载工具链、`python3 deploy.py` 交叉编译并部署启动；需要 adb、curl、tar。

CPU 根据 /proc/stat 两次采样计算，空闲包含 iowait。内存按 MemTotal 减 MemAvailable 计算。分区按 statvfs 总块数减空闲块数计算，包含保留块在分母内，因此与 df 的百分比可能有差异。温度来自 thermal_zone0。监控程序自身也计入资源消耗。

本板的 hand_dev 使用底层 DRM 平面。部署时 overlay 将 fb0 显示在 CRTC 73 的上层平面 74。此配置仅适用于当前固件。监控显示时独占 event1 和 event2，隐藏后约一秒释放。点击底栏、左右滑动均可切页，点击总览卡片可进入详情。向 monitor 发送 USR1 / USR2 可切至下一页或上一页。

隐藏监控并恢复原画面：
    adb -s 70cda24084a538fe shell /userdata/flutter-monitor/overlay off
再次显示：
    adb -s 70cda24084a538fe shell /userdata/flutter-monitor/overlay



## GPIO 按键
左右循环切换四页。上下在总览选择卡片，在详情循环切换三项指标。确认在所选详情和总览间切换，返回键回到总览。按住不连发。电源键由系统处理。
