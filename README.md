# XEmulator CI

[![iOS 27](https://github.com/foxhank/xemulator-ci/actions/workflows/ios-ui.yml/badge.svg)](https://github.com/foxhank/xemulator-ci/actions/workflows/ios-ui.yml)
[![Windows](https://github.com/foxhank/xemulator-ci/actions/workflows/windows.yml/badge.svg)](https://github.com/foxhank/xemulator-ci/actions/workflows/windows.yml)
[![XNU](https://github.com/foxhank/xemulator-ci/actions/workflows/xnu.yml/badge.svg)](https://github.com/foxhank/xemulator-ci/actions/workflows/xnu.yml)

三项独立测试，均使用 GitHub Actions 的标准托管运行器。点击上方徽章可查看任务记录。在运行详情页底部的 Artifacts 下载测试结果，保留 5 天。

| 运行环境 | 实际执行内容 | 通过条件与输出 |
| --- | --- | --- |
| Apple Silicon，`xcode-27` | 使用 CoreSimulator 启动可用的 iOS 27 iPhone，优先 27.2，打开设置后返回 | `ios27-ui` 包含三张截图、系统版本、设置进程号和像素差异。C 程序解码图像，检查画面具有可见内容且发生变化 |
| Windows，`windows-2025` | 从源码构建 vphone-windows 的 QEMU、reims-vgpu 和 metal2vulkan，使用编译出的程序运行 HackiOS 的 ARM64 控制台 | `windows-xnu` 记录 QEMU 可用机型、构建摘要及串口中的 Darwin 22.5.0、PID 1 和控制台启动标记 |
| Linux，`ubuntu-24.04` | 编译 HackiOS 主线的 XNU 12377.121.6、EFI 加载器和 ARM64 控制台，使用 QEMU TCG 启动 | `xnu-mainline` 记录源码版本、内核哈希和客体报告的启动信息 |

**判断结果时要区分三种环境。** iOS 主屏幕截图只来自 Apple Simulator。两个 QEMU 任务测试开源 XNU 和控制台，均不包含 SpringBoard。Windows 任务会检查 `vresearch101` 和 `virt` 两种机型能否列出，实际启动的是 `virt`。这项测试无法验证 Apple 虚拟机镜像、Metal 渲染或 Windows 上的 iOS 主屏幕。

## 复现

进入 Actions，选择对应的工作流，点击 Run workflow。每个任务也会在对应代码变更时运行。工作流仅申请仓库内容读取权限，不需要自建服务器、密码或 Apple 账号。测试结束后不保留运行器，不上传系统卷、固件或整机快照。

* [vphone-windows 0.6.1](https://github.com/atomsprout/vphone-windows/tree/15fa01063cdf42b45aa45f2d96a8208c855b0494) 的三个子模块按上游指定版本检出。
* [HackiOS 主线](https://github.com/oosexgang/hxnu-mainline-kernel/tree/94eea72791a46ef45beed8cf144c044858704dd1) 提供源码和控制台。Windows 启动检查使用[已发布的开源内核及加载器](https://github.com/oosexgang/hxnu-mainline-kernel/tree/4ab189db1dbee0cf6e80a45d64f8dd41b2608eb0/prebuilt)和 [QEMU 的 EDK2](https://github.com/qemu/qemu/tree/v10.2.0/pc-bios)，下载后逐一核对 SHA-256。
* [Xcode 27 运行器清单](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) 列出可用的开发工具和模拟器。
