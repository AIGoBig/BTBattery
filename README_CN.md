# BTBattery

<p align="center">
  <strong>轻量级纯原生 macOS 菜单栏蓝牙外设与 MacBook 电量监视器</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&amp;logoColor=white" alt="macOS 13.0+" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&amp;logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/License-MIT-2ea44f" alt="MIT License" />
  <a href="https://github.com/AIGoBig/BTBattery/actions/workflows/ci.yml"><img src="https://github.com/AIGoBig/BTBattery/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
</p>

<p align="center">
  <a href="./README.md">English</a> | <strong>简体中文</strong>
</p>

<p align="center">
  <img src="./docs/assets/menubar-dropdown.png" alt="BTBattery macOS 菜单栏状态项与展开电量面板" width="680" />
</p>
<p align="center">
  <sub>纯原生 AppKit 菜单栏指示与下拉面板 —— 支持 AirPods 左/右/充电盒电量、充电态标识与低电量红色预警</sub>
</p>

---

**BTBattery** 是一款零外部依赖、纯 **Swift 6 + AppKit + IOKit** 编写的 macOS 菜单栏原生电量监视工具。它可以在顶部菜单栏与下拉面板中实时显示蓝牙外设（AirPods、妙控键盘、妙控板、鼠标、游戏手柄及第三方 BLE 设备）与 MacBook 内置电池的电量和充电状态 —— 零 Electron、超低内存占用、无任何联网行为。

## 菜单栏紧凑指示预览

<p align="center">
  <img src="./docs/assets/menubar-strip.png" alt="BTBattery 浅色与深色模式菜单栏状态指示对比" width="680" />
</p>
<p align="center">
  <sub>自动适配 macOS 浅色与深色外观 —— 默认优先展示电量最低的 2 台关键外设，低电量自动标红，充电中显示绿色闪电图标</sub>
</p>

## 核心特性

- **纯原生 Swift + AppKit + IOKit**：使用 `swiftc` 直接编译为独立 `.app`，无 Dock 图标（`LSUIElement`）、零 Electron、超低 CPU 与内存开销。
- **多数据源融合采集**：
  - `system_profiler SPBluetoothDataType`：读取已连接与已配对蓝牙设备，完整解析 **AirPods 左耳 / 右耳 / 充电盒** 独立电量；
  - **IOKit**（`AppleDeviceManagementHIDEventService` 与 `IOPSCopyPowerSourcesInfo`）：读取蓝牙 HID 外设实时电量与**充电状态**（妙控键盘/鼠标/触控板、手柄及 MacBook 内置电池）；
  - `bluetoothd` `CBPowerSource` 日志流兜底：覆盖部分 `system_profiler` 未上报电量的第三方 BLE 键鼠外设；
  - 本地状态缓存（`state.json`）：外设休眠或短时未上报时自动展示上次读数与采集时间。
- **智能菜单栏排序与低电量提醒**：按电量升序优先展示关键外设；低于阈值（默认 `20%`）自动标红并归入「Low Battery」预警分组。
- **清晰现代的下拉面板**：点击菜单栏图标展开原生 Popover 面板，一目了然查看电量百分比、进度条、AirPods 三舱电量条、充电标识，并支持一键刷新、打开配置文件与开机自启指引；右键支持快捷菜单。
- **隐私优先的可选配置**：默认空配置（`aliases: {}`、`ignoredDevices: []`、`foreignKeywords: []`），不硬编码任何个人设备名；可随时通过 `~/.config/btbattery/config.json` 自定义设备别名、忽略清单与低电量阈值。

## 架构简述

```mermaid
flowchart LR
    subgraph Sources["macOS 电量数据源"]
        SP["system_profiler SPBluetoothDataType"]
        IOK["IOKit HID 与 PowerSources"]
        LOG["bluetoothd CBPowerSource 日志流"]
        PM["pmset -g batt（兜底）"]
    end

    subgraph Core["BTBattery 核心层（Swift 6）"]
        PAR["DataParsers 解析层"]
        AGG["BatteryAggregator 聚合排序"]
        CFG["~/.config/btbattery/config.json"]
        CACHE["CacheStore (state.json)"]
    end

    subgraph UI["原生 AppKit 界面"]
        BAR["NSStatusItem（菜单栏标题）"]
        POP["NSPopover（BatteryPanelView）"]
    end

    SP --> PAR
    IOK --> PAR
    LOG --> PAR
    PM --> PAR
    PAR --> AGG
    CFG --> AGG
    CACHE <--> AGG
    AGG --> BAR
    AGG --> POP
```

## 3 步快速开始

### 环境要求
- macOS 13.0+（Apple Silicon 或 Intel）
- Xcode Command Line Tools（`xcode-select --install`）

### 1. 克隆仓库

```bash
git clone https://github.com/AIGoBig/BTBattery.git
cd BTBattery
```

### 2. 编译应用

```bash
chmod +x Scripts/build.sh Scripts/test.sh
./Scripts/build.sh
```

编译完成后将生成独立应用包：`./build/BTBattery.app`。

### 3. 启动运行（可选安装至 `/Applications`）

```bash
open ./build/BTBattery.app
# 可选：永久安装到应用程序目录
cp -R ./build/BTBattery.app /Applications/
```

## 可选：开机自启（LaunchAgent）

你可以直接在 **系统设置 → 通用 → 登录项** 中添加 `BTBattery.app`，或使用仓库内置的 `launchd` 模板：

```bash
sed "s|__APP_PATH__|/Applications/BTBattery.app|g" \
  Resources/launchd/io.github.aigobig.btbattery.plist.template \
  > ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist

launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist
```

如需取消自启：

```bash
launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/io.github.aigobig.btbattery.plist
```

## 配置文件说明

BTBattery 运行时按当前用户目录动态解析文件路径，开箱即用、无需预先配置：

| 路径 | 用途 |
| --- | --- |
| `~/.config/btbattery/config.json` | 自定义低电量阈值、设备别名、忽略清单与刷新频率（默认空规则）。 |
| `~/Library/Caches/io.github.aigobig.btbattery/state.json` | 蓝牙外设休眠时的上次电量缓存（默认保留 7 天）。 |
| `~/Library/Logs/io.github.aigobig.btbattery.log` | 轻量级本地运行日志（超过 1 MB 自动截断）。 |

### `~/.config/btbattery/config.json` 示例

```json
{
  "schemaVersion": 1,
  "lowBatteryThreshold": 20,
  "chargeReminderThreshold": 50,
  "maxMenuBarItems": 2,
  "refreshIntervalSeconds": 60,
  "cacheRetentionDays": 7,
  "showInternalBattery": true,
  "aliases": {
    "AA:BB:CC:DD:EE:02": "桌面键盘",
    "Wireless Mouse": "便携鼠标"
  },
  "ignoredDevices": [
    "Demo Speaker"
  ],
  "foreignKeywords": []
}
```

## CLI 调试与自动化验证

```bash
# 运行内置自测（解析、充电态归一、低电量阈值、别名/忽略/排序、空设备状态与隔离持久化）
./build/BTBattery.app/Contents/MacOS/BTBattery --self-test

# 使用离线样例测试解析输出（不触碰真实配置路径）
./build/BTBattery.app/Contents/MacOS/BTBattery --dump-fixture Tests/sample-bluetooth-fixture.txt

# 只读输出本机实时电量摘要
./build/BTBattery.app/Contents/MacOS/BTBattery --dump

# 执行完整构建与测试套件
./Scripts/test.sh
```

支持参数：`--self-test`、`--dump`、`--dump-fixture <path>`、`--config <path>`、`--cache <path>`、`--log <path>`、`--version`。

## 参与贡献

欢迎提交 Issue、蓝牙设备解析样例与 Pull Request！请先阅读 [CONTRIBUTING.md](./CONTRIBUTING.md)。

## 开源协议

基于 MIT License 开源 —— 详见 [LICENSE](./LICENSE)。
