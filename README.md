<p align="center">
  <img src="docs/images/app-icon.png" alt="Gemini Composer HUD Icon" width="112" height="112" />
</p>

<h1 align="center">Gemini Composer HUD · 四季流光伴侣</h1>

<p align="center">
  <strong>The first native macOS visual &amp; telemetry composer plugin built specifically for <code>Gemini.app</code> on Mac and Antigravity inside <code>Gemini.app</code>.</strong>
</p>

<p align="center">
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="https://github.com/moyuziya/gemini-composer-hud/releases/latest">Download DMG / ZIP</a> ·
  <a href="#one-line-install">10-Second Install</a> ·
  <a href="#16-living-four-season--time-of-day-atmospheres">16 Seasonal Moods</a> ·
  <a href="#privacy--zero-modification-architecture">Security</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15.0%2B-000000?logo=apple&logoColor=white" alt="macOS 15+" />
  <img src="https://img.shields.io/badge/Host-Gemini.app%20%2B%20Antigravity-2563EB" alt="Gemini.app + Antigravity" />
  <img src="https://img.shields.io/badge/Swift-6%20Native-F05138?logo=swift&logoColor=white" alt="Swift 6 Native" />
  <img src="https://img.shields.io/badge/License-MIT-22C55E" alt="MIT License" />
</p>

---

## Why This Exists

Existing Antigravity composer power-tools rely on Electron CDP DOM injection and **cannot run on macOS `/Applications/Gemini.app`** (which is a native Swift + WKWebView host, not Electron).

**Gemini Composer HUD** fills that exact macOS market gap — built from the ground up in native Swift + CoreGraphics + AppKit:
- **Works natively with `Gemini.app` (`com.google.GeminiMacOS`)** — **both regular Gemini Chat and Antigravity inside `Gemini.app`**!
- **Zero modification** to `/Applications/Gemini.app` — never breaks Apple code signing, never needs Electron debug flags, and survives every `Gemini.app` update.
- **100% mouse click-through** outside the interactive pills — never steals keyboard focus from your typing.

<p align="center">
  <img src="docs/images/hero-composer-popovers.png" alt="Gemini Composer HUD with Inline Metrics, Snow Ridge, Quota Halo, Git Bar & 3 Click Popovers" width="100%" />
</p>

---

## 16 Living Four-Season × Time-of-Day Atmospheres

Your composer breathes with the calendar and the sun — shifting smoothly across **4 Seasons** (`Spring` / `Summer` / `Autumn` / `Winter`) × **4 Dayparts** (`Dawn` / `Daylight` / `Dusk` / `Night`) = **16 bespoke procedural visual states**, with an **Even-Odd safe-area mask** so text and buttons inside the input box stay 100% razor-sharp.

<p align="center">
  <img src="docs/images/16-seasons-gallery.png" alt="16 Living Four-Season × Time-of-Day Composer Atmospheres" width="100%" />
</p>

| Season | Months | Top Sculpted Ridge | Outer Bezel Corner Art | Living Micro-Particles |
| :--- | :--- | :--- | :--- | :--- |
| **Spring · Blossom Breeze** | Mar – May | Layered pastel sakura mist + slender cherry twigs | Translucent 5-petal blossoms & green buds | Gently drifting notched cherry petals |
| **Summer · Lotus & Fireflies** | Jun – Aug | Crystal jade water ripples + glistening dew beads | Bamboo leaf filigree & water caustics | Sunlit sparkles by day → **glowing golden fireflies at dusk & night** |
| **Autumn · Maple & Ginkgo** | Sep – Nov | Warm amber cloud drift + ginkgo fans & crimson maples | Etched golden leaf venation | Slowly tumbling ginkgo & maple silhouettes |
| **Winter · Snow & Frost** | Dec – Feb | Dual-layer sculpted snowdrift ridge + rim light | Procedural fractal frost crystal ferns | Floating icy snow motes & starlight glints |

Every season adapts its sky glow, rim lighting, and ambiance across **Dawn (`05:00–08:59`)**, **Daylight (`09:00–16:59`)**, **Dusk (`17:00–19:59`)**, and **Night (`20:00–04:59`)** — plus 1-click live preview of all 16 moods and **Subtle / Balanced / Lush** intensity right from the `✨` menu bar popover!

---

## Full Telemetry & Workflow Power-Ups (Antigravity inside `Gemini.app`)

| Feature | What You Get |
| :--- | :--- |
| **`◔ XX.X%` Context Window Popover** | Used vs max capacity, multi-color stacked bar, **expandable 10-category breakdown** (Messages, System Prompt, System Tools, Skills, Subagents, Plugins, Other Overhead, MCP Tools, Rules, Free Space), and **Cache Reuse vs New Input** split bar. |
| **`⏱ XXX.X tok/s` Session Stats Popover** | Turns/steps, actual response model, cumulative tokens, API reference cost (`¥` / `$`), weighted average / peak / latest speed, **interactive hoverable Speed × Prompt Cache dual-curve chart**, model time, tool time, and TTFT. |
| **`◎ XX% / XX%` Account Quota Popover** | Dual concentric ring (outer **5h** / inner **7-day weekly**), reset countdowns, **7-day linear pace reference tick**, ahead/saved percentage, sustainable daily allowance, and projected runway days — powered by our bundled official `sidecar_sdk` bridge (with honest local 5h/7d burn fallback when unavailable). |
| **Perimeter Quota Halo & Working Beam** | Continuous rounded perimeter progress border mapping live quota (emerald → amber → coral), morphing into a silky 60fps seasonal **Working Light Beam** whenever the agent is actively running. |
| **Top Git Workspace & Branch Switcher** | Compact `Local · 📁 Project · 🌿 Branch •dirty` pill above the composer — click project to open in Finder, click branch to search local branches, spot worktrees, and switch safely via `git switch --`. |
| **5-Language Native UI** | Automatic or manual switch across **English**, **简体中文**, **繁體中文**, **日本語**, and **한국어**. |

---

## One-Line Install

Open Terminal on macOS (15.0+) and run:

```bash
curl -fsSL https://raw.githubusercontent.com/moyuziya/gemini-composer-hud/main/install.sh | bash
```

Or download the ready-to-drag **`.dmg`** directly from [GitHub Releases](https://github.com/moyuziya/gemini-composer-hud/releases/latest):
1. Drag **`GeminiComposerHUD.app`** into `/Applications` and launch it.
2. Click the **`✨`** icon in your macOS menu bar:
   - Click **Grant** to allow Accessibility permission (`System Settings → Privacy & Security → Accessibility`) so the overlay aligns to `Gemini.app`.
   - Click **Install** (if using DMG) to install the bundled official Antigravity quota bridge plugin, then restart `Gemini.app` once to stream live 5h / weekly quota rings.
   - Toggle **Launch at Login** if you want it ready every morning.

> **macOS Gatekeeper note**: Because this is a free, open-source MIT project signed ad-hoc (not Apple-notarized), macOS may prompt on first double-click if downloaded via browser. Use the 1-line installer above, or right-click → **Open** (or `xattr -dr com.apple.quarantine /Applications/GeminiComposerHUD.app`).

---

## Build From Source

```bash
git clone https://github.com/moyuziya/gemini-composer-hud.git
cd gemini-composer-hud
swift test
./scripts/build-app.sh
./scripts/install-plugin.sh
```

---

## Privacy & Zero-Modification Architecture

- **Zero binary patching**: Never touches `/Applications/Gemini.app` or Electron internals.
- **Strictly read-only local data**: Reads `~/.gemini/antigravity/conversations/*.db` and `conversation_summaries.db` in read-only mode (`SQLITE_OPEN_READONLY` with immutable WAL fallback).
- **Official plugin channel for quotas**: The bundled Antigravity sidecar (`plugin/sidecars/composer_hud/main.mjs`) uses only the official `sidecar_sdk` environment variables injected by `Gemini.app` itself and writes non-secret percentages + reset timestamps locally.
- **Zero telemetry / zero analytics / zero cloud upload**: Everything stays 100% on your Mac. The only optional network request is checking GitHub Releases when you click **Updates**.

---

## Roadmap & Community

Have a visual theme idea, layout feedback, or bug report? Open an [Issue](https://github.com/moyuziya/gemini-composer-hud/issues) — we actively track feedback and iterate fast!

## License

MIT © 2026 [moyuziya](https://github.com/moyuziya)
