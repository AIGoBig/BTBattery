# BTBattery v1.0.0 Launch Kit

Ready-to-publish release notes, community posts, and a 30-second demo storyboard for **BTBattery v1.0.0**.

---

## 1. GitHub Release Notes (`v1.0.0`)

```markdown
## BTBattery v1.0.0 — Initial Open-Source Release

A lightweight, zero-dependency macOS menu bar battery monitor written in pure **Swift 6 + AppKit + IOKit**.

### Highlights
- **Native Menu Bar Indicator**: Automatically surfaces your lowest-battery key Bluetooth peripherals in the macOS menu bar with low-battery red highlights (`≤20%` default) and green charging indicators.
- **Modern AppKit Popover Panel**: View grouped **Low Battery** and **Connected Devices** cards, **AirPods Left / Right / Case** split mini-gauges, charging badges, and MacBook internal battery status at a glance.
- **Multi-Source Telemetry Fusion**: Combines `system_profiler SPBluetoothDataType`, live **IOKit** HID & PowerSources APIs, and `bluetoothd` `CBPowerSource` log fallback with local caching for sleeping devices.
- **Privacy-First Customization**: Configure custom aliases, ignored devices, and thresholds in `~/.config/btbattery/config.json` (defaults are empty — zero hardcoded device names, zero telemetry).
- **CI-Verified Build & Tests**: Built-in `--self-test`, `--dump-fixture`, and Swift 6 fixture test suite.

### Installation
1. Download `BTBattery-v1.0.0-macos.zip` and verify against `BTBattery-v1.0.0-macos.zip.sha256`.
2. Unzip and drag `BTBattery.app` to `/Applications`.
3. Launch `BTBattery.app` (or build from source in 3 commands — see `README.md`).

> **Note**: Because this open-source build is ad-hoc signed rather than notarized with a paid Apple Developer ID, macOS Gatekeeper may ask you to confirm on first launch (Right-click → Open, or `xattr -dr com.apple.quarantine /Applications/BTBattery.app`).
```

---

## 2. Reddit (`r/macapps`) Post Draft

**Title**: `[Free & Open Source] BTBattery — A pure Swift 6 + AppKit menu bar battery monitor for AirPods, Magic Keyboard/Trackpad, gamepads & MacBook`

**Body**:
> Hey r/macapps!
>
> I got tired of my Magic Trackpad or AirPods dying mid-call because macOS hides peripheral battery levels two clicks deep in Control Center (and completely misses battery telemetry for several third-party BLE keyboards).
>
> So I built **BTBattery** — a tiny, MIT-licensed macOS menu bar utility written in pure **Swift 6 + AppKit + IOKit** (zero Electron, zero external dependencies, no Dock icon, no network access).
>
> **What it does:**
> - **Smart menu bar summary**: Shows your 2 lowest-battery peripherals directly in the menu bar; turns red when any device drops below your threshold (default `20%`) and shows a green bolt while charging.
> - **Clean dropdown panel**: Grouped **Low Battery** vs **Connected Devices** cards, **AirPods L / R / Case** split progress gauges, charging pills, and MacBook internal battery.
> - **Multi-source telemetry**: Fuses `system_profiler`, live `IOKit` HID power/charging properties, and `bluetoothd` `CBPowerSource` log fallback (plus local caching when a mouse or keyboard goes to sleep).
> - **Customizable & private**: Rename devices with custom aliases, hide unwanted devices, or tweak thresholds via `~/.config/btbattery/config.json`.
>
> **GitHub (MIT License)**: `https://github.com/AIGoBig/BTBattery`
>
> Would love feedback on peripheral compatibility — if you have a third-party mouse/keyboard/gamepad with unusual telemetry, PRs and sanitized fixtures are very welcome!

---

## 3. Show HN Draft

**Title**: `Show HN: BTBattery – Pure Swift 6 + IOKit macOS menu bar monitor for Bluetooth battery`

**Text**:
> Hi HN,
>
> I open-sourced BTBattery, a tiny native macOS menu bar app (~0 external dependencies, compiled directly with `swiftc`) that monitors Bluetooth peripheral battery and charging states alongside the MacBook internal battery.
>
> A few technical details that made it reliable in daily use:
> 1. `system_profiler SPBluetoothDataType` gives AirPods L/R/Case levels cleanly, but omits charging status for Apple HID peripherals and misses some third-party BLE keyboards.
> 2. Combining `IOKit` (`AppleDeviceManagementHIDEventService` + `IOPSCopyPowerSourcesInfo`) fills in real-time charging flags (`BatteryCharging`), while streaming `bluetoothd` `CBPowerSource` log events acts as a fallback for third-party BLE peripherals.
> 3. A lightweight local cache preserves last-known readings when keyboards/mice sleep, tagged with relative age so stale values are never confused with live telemetry.
> 4. The binary ships with `--self-test` and `--dump-fixture` for deterministic parser, threshold, and sorting verification in GitHub Actions without needing physical Bluetooth hardware attached.
>
> Repo (MIT): https://github.com/AIGoBig/BTBattery
>
> Happy to hear thoughts on IOKit quirks across macOS versions or additional HID devices to support.

---

## 4. V2EX (`/go/macos`) Post Draft

**标题**：`开源了一个纯 Swift 6 + AppKit 写的 macOS 菜单栏蓝牙外设电量监视器 BTBattery（支持 AirPods 三舱电量 / 充电态 / 低电量标红）`

**正文**：
> 平时主力用 MacBook + 妙控键盘 + 妙控板 + AirPods Pro，系统自带的蓝牙电量藏在控制中心二级菜单里，经常用到一半妙控板突然没电，而且部分第三方 BLE 键盘在 `system_profiler` 里根本不报电量。
>
> 干脆把自用了一段时间的脚本重构成了一个干净的原生开源小工具 **BTBattery**（MIT 协议，纯 Swift 6 + AppKit + IOKit，零 Electron、零第三方依赖、不联网）：
>
> - **顶部菜单栏常驻**：自动挑电量最低的 1~2 台关键外设展示，低于 20% 自动标红，充电中带绿色闪电标识，自动适配浅色/深色模式；
> - **原生下拉面板**：区分「低电量预警」和「已连接设备」，AirPods Pro 直接显示 `L / R / Case` 独立电量条，同时展示 MacBook 内置电池与充电态；
> - **多源融合采集**：`system_profiler` + `IOKit` HID 充电状态 + `bluetoothd` `CBPowerSource` 日志兜底 + 休眠外设本地缓存；
> - **支持自定义配置**：通过 `~/.config/btbattery/config.json` 配置设备别名、忽略清单和低电量阈值；
> - **3 步本地编译**（只需要 Xcode Command Line Tools），也带了 LaunchAgent 自启模板和 GitHub Actions 自动化测试。
>
> GitHub 仓库：`https://github.com/AIGoBig/BTBattery`
>
> 欢迎 V 友试用和提 Issue，如果遇到特殊型号的蓝牙键鼠/手柄不显示电量，也欢迎贴脱敏后的测试数据一起适配！

---

## 5. 小红书图文笔记文案

**标题**：`Mac 党救星！我开源了一个超轻量菜单栏蓝牙电量神器 🔋✨`

**正文**：
> 有没有人和我一样，妙控板和 AirPods 每次都要等彻底没电断连才发现？😭
> macOS 自带的电量小组件既占桌面又要翻二级菜单，市面上的工具不是收费就是套壳 Electron 占几百兆内存……
>
> 所以我用纯原生 **Swift 6 + AppKit** 写了一个极简开源工具 **BTBattery**，今天正式开源啦！🎉
>
> ✨ **核心亮点**：
> 1️⃣ **菜单栏一眼看清**：自动显示电量最低的 2 台外设，低于 20% 自动标红提醒，充电中亮起绿色小闪电 ⚡
> 2️⃣ **AirPods 三舱分开看**：左耳 / 右耳 / 充电盒独立电量进度条，不用再开盖猜电量 🎧
> 3️⃣ **极简高颜值面板**：深浅色模式自适应，MacBook、妙控键盘、触控板、蓝牙手柄全支持
> 4️⃣ **超省资源 + 零隐私焦虑**：纯原生 Swift 编译，完全本地运行、不联网、不收集任何数据，还支持自定义设备别名！
>
> 💻 完全免费开源（MIT 协议），GitHub 搜 `AIGoBig/BTBattery` 即可下载或 3 行命令自己编译～
>
> `#macOS效率神器` `#Mac装机必备` `#开源软件` `#独立开发` `#Swift开发` `#AirPods` `#数码好物`

---

## 6. 30-Second Product Demo Storyboard

| Time | Visual / Shot | On-Screen Callout | Voiceover / Caption |
| --- | --- | --- | --- |
| `0:00–0:05` | Close-up zoom on the macOS top-right menu bar showing Magic Trackpad `18%` in crisp red beside AirPods `60%`. | **Never get caught with a dead trackpad.** | "macOS hides Bluetooth battery two clicks deep. BTBattery puts low-battery alerts right in your menu bar." |
| `0:05–0:13` | Cursor clicks the menu bar pill; the translucent native popover opens smoothly showing Low Battery (`Magic Trackpad 18%`), `MacBook Pro 92%`, `AirPods Pro (L 85% / R 90% / Case 60%)`, and `Magic Keyboard 74% Charging`. | **AirPods L / R / Case · Charging · Low Alerts** | "One click shows every peripheral, AirPods left, right, and case gauges, and real-time IOKit charging status." |
| `0:13–0:20` | Smooth cross-fade toggling macOS Light Mode ↔ Dark Mode menu bar strips while plugging in a USB-C cable so the green charging bolt appears live. | **Light & Dark Native · Pure Swift 6** | "Built in pure Swift 6 and AppKit—zero Electron, instant dark-mode adaptation, and tiny memory footprint." |
| `0:20–0:26` | Quick split showing `~/.config/btbattery/config.json` with custom alias + threshold, then terminal running `./Scripts/build.sh` cleanly. | **Customizable · Open Source (MIT)** | "Rename devices, tune thresholds, or build from source in seconds." |
| `0:26–0:30` | End card with `BTBattery` hero shot and GitHub URL `github.com/AIGoBig/BTBattery`. | **BTBattery v1.0.0 — Free & MIT Licensed** | "Star and download BTBattery on GitHub." |
