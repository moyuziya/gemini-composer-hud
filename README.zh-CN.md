<p align="center">
  <img src="docs/images/app-icon.png" alt="Gemini Composer HUD 图标" width="112" height="112" />
</p>

<h1 align="center">Gemini Composer HUD · 四季流光伴侣</h1>

<p align="center">
  <strong>专为 macOS 版 <code>Gemini.app</code> 以及 <code>Gemini</code> 内置 Antigravity 打造的原生功能与动态特效插件，填补 Mac 原生端生态空白。</strong>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="https://github.com/moyuziya/gemini-composer-hud/releases/latest">下载 DMG / ZIP 安装包</a> ·
  <a href="#一行命令极速安装">10 秒一键安装</a> ·
  <a href="#16-种四季--晨昏动态输入氛围">16 种四季晨昏效果</a> ·
  <a href="#隐私与零侵入安全承诺">安全架构</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15.0%2B-000000?logo=apple&logoColor=white" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/适配对象-Mac%20Gemini%20%2B%20内置%20Antigravity-2563EB" alt="Mac Gemini + Antigravity" />
  <img src="https://img.shields.io/badge/纯原生-Swift%206%20%2B%20CoreGraphics-F05138?logo=swift&logoColor=white" alt="Swift 6 原生" />
  <img src="https://img.shields.io/badge/开源协议-MIT-22C55E" alt="MIT 开源" />
</p>

---

## 为什么做这个插件？

市面上的 Antigravity 输入框增强插件大多基于 Electron 调试端口注入 DOM，**在 macOS 官方 `/Applications/Gemini.app`（苹果原生 Swift + WKWebView 容器）上完全无法运行**。

**Gemini Composer HUD（四季流光伴侣）** 专为填补这一空白而生：
- **同时支持 Mac 版 `Gemini.app` 原生对话 & `Gemini` 内的 Antigravity 工作区**：
  - 在 **Gemini 原生对话**中：自动为输入框披上 **16 种随月份与早晚晨昏流转的四季动态氛围** + 柔和季节边框！
  - 在 **Gemini 内置 Antigravity** 中：完整解锁 **底栏 3 枚实时指标 + 3 套点击专业浮窗 + 环绕额度进度绿框 + AI 干活流光边框 + 顶部 Git 分支切换条**！
- **零侵入、不改 App 本体**：完全不修改 `/Applications/Gemini.app`，不破坏苹果签名，官方升级不失效。
- **空白区 100% 鼠标穿透**：绝不抢占打字焦点，不遮挡原文与按钮。

<p align="center">
  <img src="docs/images/hero-composer-popovers.png" alt="输入框三指标、立体积雪冰霜、额度绿框、Git 分支条与三套点击浮窗实机图" width="100%" />
</p>

---

## 16 种四季 × 晨昏动态输入氛围

不止是冬季积雪和冰霜——输入框随**自然月份（春夏秋冬）**与**每天时刻（晨曦 / 白昼 / 暮霞 / 星夜）**自动演绎 **16 种精致动态景致**，并采用外框安全区遮罩设计，让输入区文字与按钮始终 100% 清晰锐利。

<p align="center">
  <img src="docs/images/16-seasons-gallery.png" alt="春夏秋冬 × 晨曦白昼暮霞星夜 16 种氛围总览" width="100%" />
</p>

| 季节 | 自动月份 | 顶边立体景致 | 四角外缘微纹 | 呼吸微粒子动效 |
| :--- | :--- | :--- | :--- | :--- |
| **春 · 落樱微风** | 3 – 5 月 | 粉白樱雾层叠脊线 + 纤细樱枝花簇 | 水彩五瓣樱花与嫩绿新芽 | 轻缓斜飘的缺口樱瓣 |
| **夏 · 清荷萤露** | 6 – 8 月 | 清透翡翠水波涟漪 + 晶莹露珠 | 竹叶暗纹与水光焦散弧 | 白天水光微闪 → **黄昏/夜晚化作暖金流萤** |
| **秋 · 霜枫银杏** | 9 – 11 月 | 暖金秋云脊线 + 银杏扇叶与红枫 | 琥珀金蚀刻叶脉与银杏角花 | 缓缓旋转飘落的银杏与枫叶 |
| **冬 · 晴雪冰晶** | 12 – 2 月 | 双层立体蓝白雪丘 + 晨昏棱光 | 程序化分形冰霜窗花与冰晶 | 飘浮晶莹雪尘与极夜星芒 |

点击顶部菜单栏 **`✨`** 图标，即可**实时预览全部 16 种时光状态**，并自由切换 **轻盈 / 标准 / 浓郁** 氛围浓度！

---

## 完整核心能力一览

- **点击 `◔ XX.X%` → 【上下文窗口】浮窗**：已用/上限、多色分段占比条、**可展开 10 大类构成明细**（消息、系统提示、系统工具、技能、子智能体、插件、其他开销、MCP 工具、规则、剩余空间），以及底部**缓存复用 vs 本步新增**拆分条。
- **点击 `⏱ XXX.X tok/s` → 【会话统计】浮窗**：轮次/步数、实际返回模型、累计 Token、API 参考费用（支持人民币 `¥` / 美元 `$`）、加权平均/峰值/最近速度、**可悬停查看单步详情的「速度 × 缓存命中」双曲线图**、模型用时、工具用时与首字延迟（TTFT）。
- **点击 `◎ XX% / XX%` → 【账号额度】浮窗**：外圈 5h / 内圈 7 天双同心环、重置倒计时、**7 天匀速参考刻度线**、超前/节余占比、后续日均额度与预计可撑天数；通过内置官方 `sidecar_sdk` 插件合法同步（未连上时自动降级展示本地 5h/7 天真实 Token 统计，绝不造假数）。
- **绿色环绕额度光环 & AI 运行流光边框**：待机时以一圈发光进度环直观展示剩余额度，AI 思考/输出/调工具时自动切换为 60fps 旋转四季流光。
- **顶部 Git 工作区与分支切换条**：显示 `本机 · 项目名 · 分支 •未提交数`，点项目直达 Finder，点分支弹出搜索列表一键安全切分支（自动识别 Worktree 占用）。
- **原生 5 语言界面**：自动跟随或手动切换 **简体中文 / English / 繁體中文 / 日本語 / 한국어**。

---

## 一行命令极速安装

在 macOS（15.0 及以上）打开终端直接粘贴运行：

```bash
curl -fsSL https://raw.githubusercontent.com/moyuziya/gemini-composer-hud/main/install.sh | bash
```

或者直接前往 [GitHub Releases](https://github.com/moyuziya/gemini-composer-hud/releases/latest) 下载 **`.dmg`** 拖拽安装：
1. 把 **`GeminiComposerHUD.app`** 拖进 `应用程序 (Applications)` 并双击打开。
2. 点击 Mac 顶部菜单栏右上角的 **`✨`** 图标：
   - 点 **去授权** 打开辅助功能开关，悬浮层立即贴合 `Gemini.app` 输入框。
   - 若通过 DMG 安装，点面板里的 **一键安装** 部署官方额度桥接插件，随后**重启一次 `Gemini.app`** 即可开启 5h / 周实时双环。
   - 按需打开 **开机自动启动**。

> **首次打开提示**：本项目为 MIT 免费开源软件、采用本地自签名（未走付费 Apple 公证），通过浏览器直接下载 DMG 首次双击时 macOS 可能会拦截；使用上方一键安装命令，或右键点击 App → **打开**（或在终端执行 `xattr -dr com.apple.quarantine /Applications/GeminiComposerHUD.app`）即可正常启动。

---

## 从源码编译

```bash
git clone https://github.com/moyuziya/gemini-composer-hud.git
cd gemini-composer-hud
swift test
./scripts/build-app.sh
./scripts/install-plugin.sh
```

---

## 隐私与零侵入安全承诺

- **零修改宿主**：不改 `/Applications/Gemini.app` 任何文件，不注入网页脚本。
- **纯本地只读**：以只读模式读取 `~/.gemini/antigravity/` 对话数据库，不上传任何代码、对话或个人数据。
- **官方合规通道**：内置额度插件严格使用 `Gemini.app` 注入的官方 `sidecar_sdk` 通道，仅在本地写入非敏感剩余百分比与重置时间。
- **零埋点、零广告**：唯一的可选联网请求是点击「检查更新」时查询 GitHub Releases。

---

## 反馈与共创

如果你有新的季节特效灵感、界面建议或适配问题，欢迎直接提 [Issue](https://github.com/moyuziya/gemini-composer-hud/issues)，我们会持续高频跟进迭代！

## 开源协议

MIT © 2026 [moyuziya](https://github.com/moyuziya)
