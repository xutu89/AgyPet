<div align="center">

# 🤖 反重力桌宠 · AgyPet

**专为 Google Antigravity 打造的极简原生 macOS 赛博僚机——放心切走干别的，卡权限 / 卡 `Submit` / 弹选择题时立刻亮橙灯喊你回来。**

<sub>*Native macOS (`arm64`, SwiftUI) desktop pet & menu bar notifier for **Google Antigravity** — 100% offline read-only SQLite watcher that alerts on terminal `WAITING`, Browser `Submit` uploads, and `ask_question` prompts. 2.7 MB app, ~26 MB RAM.*</sub>

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-0F172A?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/App%20Size-2.7%20MB-0284C7?style=flat-square" alt="2.7 MB App">
  <img src="https://img.shields.io/badge/RAM-~26%20MB-0284C7?style=flat-square" alt="~26 MB RAM">
  <img src="https://img.shields.io/badge/Network-0%20Telemetry%20%2F%20Offline-059669?style=flat-square" alt="0 Network">
  <img src="https://img.shields.io/badge/Tests-14%2F14%20PASS-2563EB?style=flat-square" alt="14/14 Tests">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-slate?style=flat-square" alt="MIT License"></a>
</p>

<p>
  <a href="https://github.com/xutu89/AgyPet/releases/latest"><strong>⬇️ 下载 v1.0.1 安装包 (.dmg)</strong></a> ·
  <a href="#-点击动态效果演示">动态演示</a> ·
  <a href="#-8-款造型每-10-分钟随机换装">8 款造型</a> ·
  <a href="#-30-秒上手">快速安装</a> ·
  <a href="#-english-summary">English</a>
</p>

<img src="docs/screenshots/hero_banner.png" alt="反重力桌宠 AgyPet 三态展示" width="100%">

</div>

---

## 🎬 点击动态效果演示

内置 **18 套点击专属互动动作**（连点必不重复），仅在点击播放动画的 1–1.8 秒内运行 `30Hz`，动作结束立刻退回 `1Hz` 零重绘静息态：

<div align="center">
  <img src="docs/screenshots/click_effects_demo.gif" alt="AgyPet 点击动态效果演示" width="380">
  <br>
  <sub>▶️ <a href="docs/screenshots/click_effects_demo.mp4"><strong>观看高清 MP4 演示视频 (640×640 · 30fps · 675 KB)</strong></a></sub>
</div>

- **新增 8 套动作**：🚀 火箭冲天 / 🫧 Q 弹果冻 / 🛸 ∞ 字巡航 / 🌪️ 1080° 龙卷陀螺 / 🫡 优雅鞠躬 / 🫣 害羞躲闪 / 🎉 礼花爆发 / 💫 晃晕星星
- **经典动作库**：后空翻 / 前空翻 / 720° 二连翻 / 360° 转身 / 三连跳应援 / 欢乐热舞 / 挥手致意 / 爱心雨 / 巡航滑行 / 探头张望 / 犯困打盹

---

## ✨ 为什么需要它？

用 **Google Antigravity** 跑长任务时，你肯定切出去回消息或看文档过——等切回来才发现它早在 5 分钟前卡在某个授权按钮、浏览器上传 `Submit` 或选项提问上。

| 对比维度 | 盯着 IDE 窗口死等 | 普通 Electron 桌宠 | **反重力桌宠 AgyPet** |
| :--- | :---: | :---: | :---: |
| **授权卡点检测** | 肉眼轮询 | 仅装饰 / 无感知 | **✅ 覆盖终端 `WAITING`、`Submit` 上传、`ask_question`** |
| **假完成误报** | — | — | **✅ WAL 只读防丢帧 + 连续 5 秒空闲防抖** |
| **体积 / 内存** | — | 150–300 MB / 300 MB+ | **✅ `.app` 2.7 MB / 内存 ~26 MB（`.dmg` 2.4 MB）** |
| **联网与隐私** | — | 常带统计或云资源 | **✅ 100% 纯本地零联网（无后台请求）** |
| **陪伴感** | 无 | 固定呆板循环 | **✅ 8 款造型 10 分钟随机轮换 + 18 套点击动作 + 175 条台词** |

### 三个硬核亮点

- **不漏报任何隐蔽卡点**：不仅捕获标准 `status=9 (WAITING)` 终端命令拦截，还精准识别运行态（`status=2`）下的 `ask_question` 选项提问、Browser 子代理 `setInputFiles` 待点 `Submit` 上传确认及浏览器阻塞，并自动溯源显示父对话标题。
- **零闪断、零假报完成**：针对 SQLite WAL 并发写设计的 `PRAGMA query_only = ON` 安全只读引擎 + mtime 缓存 + 瞬态丢帧保护 + **连续 5 秒空闲防抖**，彻底告别长任务编译途中的假「已完成」弹窗。
- **极轻原生 & 克制低占用**：纯 Swift / SwiftUI 原生编译（零 Electron）；单实例防重复启动、透明区域点击穿透、锁屏自动停表、静息 `1Hz` 零重绘（单图按需解码，切走立刻释放上一张）。

---

## 🎭 8 款造型（每 10 分钟随机换装）

原独立「天气皮肤」已全部融入统一的 **8 款桌宠造型池**，启动时随机登场，之后每 **10 分钟** 自动随机切换且**必不连庄**；右键菜单 → **`🎭 桌宠造型`** 可随时 `🔀 立即随机换一款` 或手动锁定任意一款：

- **3D 潮玩系列（3 款，Vision 精细去背）**：
  - `☀️ 晨光胶囊机`（白瓷暖金 · 同时也是新版浅色 macOS App 图标）
  - `❄️ 薄荷机甲猫`（透壳银铝）
  - `⚡ 夜航悬浮球`（暗钛光环）
- **经典特工装甲系列（5 款，按需单款渲染）**：
  - `☁️ 原版特工`（极地陶瓷白）/ `☀️ 曜金特工`（晴空香槟金）/ `🌧️ 深海特工`（雨雾冰川蓝）/ `❄️ 极光特工`（霜晶极光青）/ `⚡ 星河特工`（雷暴星河紫）

> 每种氛围均配有静态高辨识度光环与角标（☀️ 日冕小太阳 / ☁️ 冰蓝云章 / 🌧️ 能量雨盾 / ❄️ 六角冰晶 / ⚡ 闪电角标），**0 额外帧动画开销**。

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

---

## ⚡ 30 秒上手

1. 前往 [Releases](https://github.com/xutu89/AgyPet/releases/latest) 下载 `AgyPet-v1.0.1-macOS-arm64.dmg`（适用 macOS 14+ Apple Silicon）。
2. 将 `反重力桌宠.app` 拖入 **应用程序 (`Applications`)** 并双击启动（常驻桌角与顶部菜单栏 `🤖`，不占 Dock 栏）。
3. *（若 macOS 首次提示未签名开发者：右键打开或在「系统设置 → 隐私与安全性」点「仍要打开」。）*

> **没装 Google Antigravity 也能玩！** 应用会自动进入**独立陪伴模式**（自动降频巡检、更省电），8 款造型 10 分钟随机换装、18 套点击互动动作、175 条台词、拖拽/多屏记忆与橙灯演示全部照常可用，不报错也不弹窗。

### 交互速览

- **左键单击**：触发随机互动动作 / 刷台词（18 套动作防连庄；连点 3 次触发彩蛋；有橙色提醒时单击**直达 Antigravity**）
- **左键拖拽**：随意摆放到多显示器任意角落，自动记住屏幕与位置（透明空白区域鼠标直接穿透，不遮挡底层 IDE 操作）
- **右键 / 菜单栏 `🤖`**：**8 款造型切换 / 立即随机换装**、预览授权提醒、**忽略当前提醒 / 暂停提醒 30 分钟**、切换互动频率（**轻量搭子 约5分钟 / 沉稳僚机 约10分钟 / 静默值守**）、**开机自启动**、可选**系统通知提醒**、调整大小（`0.75x` / `1.0x` / `1.3x`）

---

## 🛠️ 源码一键编译与自测

只需 macOS Command Line Tools（无需完整 Xcode）：

```bash
git clone https://github.com/xutu89/AgyPet.git && cd AgyPet
bash scripts/build_release.sh   # 自动跑完 14 项回归测试并产出 .app + .dmg（打包后清理散落 .app）
open "release/AgyPet-v1.0.1-macOS-arm64.dmg"
```

### 零联网自证

```bash
lsof -i -a -p "$(pgrep -x AgyPet)"   # 输出为空，0 端口监听 / 0 外联
```

---

## 🌏 English Summary

**AgyPet** is an ultra-lightweight native macOS (`arm64`, SwiftUI) floating desktop pet built exclusively for **Google Antigravity**.

- **Read-only WAL watcher**: Monitors `~/.gemini/antigravity/` via WAL-safe SQLite (`PRAGMA query_only = ON`) with mtime caching, catching `WAITING` shell gates, `ask_question` prompts, and stalled browser `setInputFiles` / `Submit` uploads—with parent-conversation attribution and a 5-second idle debounce.
- **100% offline & ultra-low overhead**: Native `arm64` bundle (`2.7 MB`, `~26 MB` RAM, zero network connections), single-instance guard, smart transparent click-through (flipped-coordinate safe), multi-monitor position memory, screen-sleep pause, and `1Hz` zero-redraw resting cadence (30Hz only during active clicks/alerts).
- **8 unified styles, rotating every 10 minutes**: 3 custom 3D designer-toy robots (Morning Capsule Bot, Mint Mecha Cat, Night Orbit Sphere) + 5 lazily-rendered classic armor skins, paired with crisp static ambient aura badges and 18 non-repeating interactive click animations ([watch demo video](docs/screenshots/click_effects_demo.mp4)).
- **Verified**: `bash scripts/build_release.sh` runs `14/14` isolated SQLite/WAL, weather-mapping, and rotation-pool tests before packaging. MIT licensed.

---

## ❓ FAQ

- **Does AgyPet send any data to the internet? / 会联网或上传数据吗？**
  No. It is 100% offline with zero network code or telemetry. Verify anytime with `lsof -i -a -p "$(pgrep -x AgyPet)"` (empty output).
- **How does it detect Google Antigravity approval prompts? / 如何检测授权卡点？**
  It reads `~/.gemini/antigravity/` via WAL-safe SQLite (`PRAGMA query_only = ON`) with mtime caching, catching terminal `WAITING` (`status=9`), `ask_question`, and stalled browser `setInputFiles` / `Submit` uploads, with a 5-second idle debounce to avoid false "done" alerts.
- **Can I use it without Google Antigravity installed? / 没装 Antigravity 能用吗？**
  Yes. It automatically enters standalone companion mode with lower polling frequency—all 8 styles (10-min random rotation), 18 click animations, and 175 lines still work.
- **Which macOS versions are supported? / 支持哪些系统？**
  macOS 14+ on Apple Silicon (`arm64`).
