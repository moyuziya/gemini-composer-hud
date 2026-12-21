# Gemini Composer HUD (`四季流光伴侣`) Architecture

## 1. Goal & Boundaries
- **Target Host**: macOS `/Applications/Gemini.app` (`com.google.GeminiMacOS`) hosting Antigravity.
- **Zero-Modification Guarantee**: Never modifies `/Applications/Gemini.app`, never breaks code signing, never uses Electron CDP, never reads credentials/secrets, never probes undocumented local host endpoints.
- **Sanctioned Channels Only**:
  1. **Window & Composer Geometry**: Standard macOS Accessibility (`AXUIElement`) + `CGWindowListCopyWindowInfo`. Extracts active `conversation_id` from `AXWebArea` `AXURL`, composer outer card rect, and the empty middle toolbar slot between `Select model` and `Agent permissions`.
  2. **Context, Speed, Cache & Timing Telemetry**: Read-only SQLite access (`SQLITE_OPEN_READONLY`, `busy_timeout=3000`) to `~/.gemini/antigravity/conversations/<cid>.db` (`steps`, `gen_metadata`, `trajectory_meta`) and `~/.gemini/antigravity/conversation_summaries.db` (`workspace_uris`, `not_fully_idle`).
  3. **Git Workspace & Branch Switcher**: Standard local `git` CLI queries on the resolved workspace root.
  4. **Account Quota (5h / 7-day)**: Official Antigravity plugin sidecar (`plugin/sidecars/composer_hud/main.mjs`) using `sidecar_sdk` and host-injected `ANTIGRAVITY_LS_ADDRESS` / `ANTIGRAVITY_CSRF_TOKEN` to write non-secret percentage & reset timestamps into `~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json`. Gracefully falls back to local 5h/7d usage stats when quota sidecar is not yet active.

## 2. Visual System: 4 Seasons × 4 Dayparts (16 Living States)
- **Seasons** (auto by local month, manually previewable from Menu Bar):
  - **Spring (`3–5月`, 落樱微风)**: Watercolor sakura mist ridge, delicate five-petal cherry blossoms & tender buds along top bevel, translucent corner petal/leaf filigree, drifting soft petals.
  - **Summer (`6–8月`, 清荷萤露)**: Translucent jade-mint water-ripple ridge with glistening dew beads, crisp corner bamboo/lotus vein caustics; daylight shimmering caustics transform into warm golden fireflies at dusk/night.
  - **Autumn (`9–11月`, 霜枫银杏)**: Warm amber cloud ridge with hand-crafted ginkgo fan & crimson maple silhouettes perched along the top rim, fine amber-veined corner frost-leaf etchings, slowly tumbling autumn leaves.
  - **Winter (`12–2月`, 晴雪冰晶)**: Sculpted dual-layer snowdrift ridge (shaded snow shadow + sunlit crisp crest) plus procedural fractal frost crystal corners & drifting crystalline snow motes.
- **Dayparts** (auto by local hour, manually previewable from Menu Bar):
  - **Dawn (`05:00–08:59`, 晨曦)**: Rose-gold & soft peach rim highlights, cool morning mist shadows.
  - **Daylight (`09:00–16:59`, 白昼)**: High-clarity crisp natural daylight tuned for light/dark readability.
  - **Dusk (`17:00–19:59`, 暮霞)**: Amber-apricot sunset specular rim with lavender-violet atmospheric twilight tint.
  - **Night (`20:00–04:59`, 星夜)**: Deep indigo moonlight rim glow, subtle starlight glint (and warm firefly luminescence in summer).

## 3. Interactive Surfaces
1. **Composer Overlay Panel (`NSPanel`, `.nonactivatingPanel`)**:
   - Full-bleed click-through canvas for seasonal atmosphere + perimeter quota halo (`composerQuotaHalo`) + rotating active working beam (`composerWorkingBeam`).
   - Interactive hotzones only on: Top Git Branch Bar (`本机 · project · branch v`) and Bottom Inline 3 Pills (`◔ XX.X%` · `⏱ XXX.X tok/s` · `◎ XX% / XX%`).
   - Automatic narrow-window fallback: compacts text labels when slot `< 260pt`, elevates above composer when `< 160pt`.
2. **Floating Click Popover Panel (`NSPanel`)**:
   - Anchored cleanly above the clicked trigger, clamped to screen visible frame, dismissed on outside click or `Esc`.
   - 4 popovers: `ContextPopoverView`, `SessionStatsPopoverView`, `QuotaPopoverView`, and `GitBranchPopoverView`.
3. **Menu Bar Control Center (`NSStatusItem` + Popover)**:
   - Season × Daypart auto/preview controls, feature toggles, live diagnostics, version & update check (`v1.0.0`), and quit.
