# 反重力桌宠 (AgyPet)

专为 **Google Antigravity** 打造的极简 macOS 透明悬浮桌面宠物。

## 核心特点
- **无边框透明悬浮**：常驻桌面角落（`LSUIElement`，不占 Dock 栏），支持鼠标任意拖拽并记住位置。
- **多场景智能监测 Antigravity**：每秒以 `SQLITE_OPEN_READONLY` 只读扫描本机 `~/.gemini/antigravity/`，不仅捕获标准 `CORTEX_STEP_STATUS_WAITING (status = 9)` 授权拦截，还覆盖 **`ask_question` 选项提问**、`webview_browser` **`setInputFiles` 文件上传待点 `Submit`（停顿 ≥4s）** 以及 **浏览器子代理卡住等待放行（停顿 ≥20s）**，子代理自动归并回父对话标题，零联网、零侵入。
- **双行智能全息提醒气泡**：亮橙渐变双行卡片 + 向下三角指针 `▾`，第一行直说待办动作（如 `📤 等你点 Submit 传文件`、`🔒 终端命令等你点允许`、`💬 AI 提了个问题等你选`），第二行标注来源对话标题，点击直达 `/Applications/Antigravity.app`。
- **菜单栏与右键菜单**：支持预览授权提醒、查看活跃对话、开关提示音/运行中气泡/完成气泡、调整桌宠大小（`0.82x` / `1.0x` / `1.22x`）以及一键回到右下角。

## 目录结构
- `Sources/Core/AntigravityMonitor.swift`：只读 SQLite 状态监测引擎
- `Sources/App/`：`PetViewModel`、`PetFloatingView`、`FloatingPetPanel`、`AgyPetApp`
- `Resources/`：`pet_idle.png`、`pet_alert.png` 透明立绘
- `Tests/main.swift`：6 项 SQLite 监测单元测试
- `scripts/process_sprites.swift`：绿幕抠图与溢色抑制脚本
- `scripts/build_release.sh`：一键测试、生成图标、编译打包 `.app` 与 `.dmg`

## 构建
```bash
bash scripts/build_release.sh
open "release/反重力桌宠.app"
```

## 测试预览
启动后右键点击桌宠或点击菜单栏 `🤖` 图标，选择 **「🧡 预览『AI 等你授权』提醒」** 即可随时测试。
