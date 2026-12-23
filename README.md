<div align="center">

# 🤖 反重力桌宠 · AgyPet

**专为 Google Antigravity 打造的极简原生 macOS 赛博僚机——放心切走干别的，卡权限 / 卡 `Submit` / 弹选择题时立刻亮橙灯喊你回来。**

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-0F172A?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Native%20Binary-556%20KB-0284C7?style=flat-square" alt="556 KB Native Binary">
  <img src="https://img.shields.io/badge/RAM-~31%20MB-0284C7?style=flat-square" alt="~31 MB RAM">
  <img src="https://img.shields.io/badge/Network-0%20Connections-059669?style=flat-square" alt="0 Network Connections">
  <img src="https://img.shields.io/badge/Tests-10%2F10%20PASS-2563EB?style=flat-square" alt="10/10 Tests">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-slate?style=flat-square" alt="MIT License"></a>
</p>

<p>
  <a href="https://github.com/xutu89/AgyPet/releases/latest"><strong>⬇️ 下载 v1.0.0 安装包 (.dmg)</strong></a> ·
  <a href="#-桌面实机效果">效果预览</a> ·
  <a href="#-30-秒上手">快速安装</a> ·
  <a href="#-english-summary">English</a>
</p>

<img src="docs/screenshots/hero_banner.png" alt="反重力桌宠 AgyPet 三态展示" width="100%">

</div>

---

## ✨ 为什么需要它？

用 **Google Antigravity** 跑长任务时，你肯定切出去回消息或看文档过——等切回来才发现它早在 5 分钟前卡在某个授权按钮、浏览器上传 `Submit` 或选项提问上。

| 对比维度 | 盯着 IDE 窗口死等 | 普通 Electron 桌宠 | **反重力桌宠 AgyPet** |
| :--- | :---: | :---: | :---: |
| **授权卡点检测** | 肉眼轮询 | 仅装饰 / 无感知 | **✅ 覆盖终端 `WAITING`、`Submit` 上传、`ask_question`** |
| **假完成误报** | — | — | **✅ WAL 只读防丢帧 + 连续 5 秒空闲防抖** |
| **体积 / 内存** | — | 150–300 MB / 300 MB+ | **✅ 原生 556 KB / 内存 ~31 MB（`.dmg` 2.1 MB）** |
| **联网与隐私** | — | 常带统计或云资源 | **✅ 核心监测 0 联网（手动锁肤零网络；自动天气 30 分钟查一次）** |
| **陪伴感** | 无 | 固定呆板循环 | **✅ 5 款天气自适应皮肤 + 360°/720° 空翻 + 175 条僚机台词** |

### 三个硬核亮点

- **不漏报任何隐蔽卡点**：不仅捕获标准 `status=9 (WAITING)` 终端命令拦截，还精准识别运行态（`status=2`）下的 `ask_question` 选项提问、Browser 子代理 `setInputFiles` 待点 `Submit` 上传确认及浏览器阻塞，并自动溯源显示父对话标题。
- **零闪断、零假报完成**：针对 SQLite WAL 并发写设计的 `PRAGMA query_only = ON` 安全只读引擎 + 瞬态丢帧保护 + **连续 5 秒空闲防抖**，彻底告别长任务编译途中的假「已完成」弹窗。
- **极轻原生 & 克制不油腻**：纯 Swift / SwiftUI 原生编译（零 Electron）；内置 **5 款天气自适应阳极氧化皮肤**（晴空香槟金 / 极地陶瓷白 / 雨雾冰川蓝 / 霜晶极光青 / 雷暴星河紫）与 **175 条不重复老搭子台词**（不撒娇、不油腻，随时可一键切到「静默值守」或离线锁定皮肤）。

---

## 🌤️ 天气自适应皮肤

默认自动按本机所在城市实时天气换装（内置国内 IP 定位绕开海外代理误判，每 30 分钟静默刷新一次）；右键菜单 → **`🌤️ 天气皮肤`** 可随时一键预览或离线锁定任意一款（锁定时零网络请求）。

<img src="docs/screenshots/weather_skins.png" alt="AgyPet 5 款天气自适应皮肤" width="100%">

---

## 📸 桌面实机效果

<table>
  <tr>
    <td align="center" width="33.3%">
      <img src="docs/screenshots/alert_closeup.png" alt="橙灯授权提醒" width="100%">
      <br><sub><b>高优橙灯提醒</b> · 菜单栏同步变 <code>🤖⏸</code></sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/screenshots/wingman_stunt.png" alt="空翻与台词互动" width="100%">
      <br><sub><b>空翻整活 + 僚机台词</b> · 不腻歪、零粉红</sub>
    </td>
    <td align="center" width="33.3%">
      <img src="docs/screenshots/completed_closeup.png" alt="5 秒防抖完成绿灯" width="100%">
      <br><sub><b>防抖完成绿灯</b> · 连续空闲 5 秒才提示</sub>
    </td>
  </tr>
</table>

> 截图由项目内 [scripts/render_screenshots.swift](scripts/render_screenshots.swift) 直接渲染真实 `PetFloatingView` SwiftUI 视图并合成暗色代码编辑器背景，不含任何个人桌面数据。

---

## ⚡ 30 秒上手

1. 前往 [Releases](https://github.com/xutu89/AgyPet/releases/latest) 下载 `AgyPet-v1.0.0-macOS-arm64.dmg`（适用 macOS 14+ Apple Silicon）。
2. 将 `反重力桌宠.app` 拖入 **应用程序 (`Applications`)** 并双击启动（常驻桌角与顶部菜单栏 `🤖`，不占 Dock 栏）。
3. *（若 macOS 首次提示未签名开发者：右键打开或在「系统设置 → 隐私与安全性」点「仍要打开」。）*

### 交互速览

- **左键单击**：逗它翻跟头 / 刷台词（连点 3 次触发 QPS 压测彩蛋；有橙色提醒时单击**直达 Antigravity**）
- **左键拖拽**：随意摆放到屏幕任意角落，自动记住位置
- **右键 / 菜单栏 `🤖`**：预览授权提醒、呼叫僚机、切换互动频率（**高频搭子 / 沉稳僚机 / 静默值守**）、调整大小（`0.75x` / `1.0x` / `1.3x`）

---

## 🛠️ 源码一键编译与自测

只需 macOS Command Line Tools（无需完整 Xcode）：

```bash
git clone https://github.com/xutu89/AgyPet.git && cd AgyPet
bash scripts/build_release.sh   # 自动跑完 10 项监测/天气回归测试并产出 .app + .dmg
open "release/反重力桌宠.app"
```

### 零联网自证

```bash
lsof -i -a -p "$(pgrep -x AgyPet)"   # 输出为空，0 端口监听 / 0 外联
```

---

## 🌏 English Summary

**AgyPet** is an ultra-lightweight native macOS (`arm64`, SwiftUI) floating desktop pet built exclusively for **Google Antigravity**.

- **Zero-network read-only watcher**: Monitors `~/.gemini/antigravity/` via WAL-safe SQLite (`PRAGMA query_only = ON`), catching `WAITING` shell gates, `ask_question` prompts, and stalled browser `setInputFiles` / `Submit` uploads—with parent-conversation attribution and a 5-second idle debounce to prevent false completion alerts.
- **Tiny footprint**: **556 KB** native executable, **~31 MB** physical memory, **0** network connections, **2.1 MB** `.dmg` release.
- **Minimal cyber wingman**: Crisp pearl-white & ice-cyan industrial sprite switching to amber-orange on alerts, autonomous 360°/720° flips, and 150 non-repeating developer-friendly companion lines (plus a Quiet mode).
- **Verified**: `bash scripts/build_release.sh` runs 8/8 SQLite/WAL tests before packaging. MIT licensed.
