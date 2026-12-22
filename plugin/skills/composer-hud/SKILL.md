---
name: composer-hud
description: Refresh live 5h / weekly account quota for the Gemini Composer HUD (四季流光伴侣) macOS overlay or inspect its status inside Gemini.app & Antigravity-in-Gemini.
---

# Gemini Composer HUD (`四季流光伴侣`)

Use this skill whenever the user invokes `/composer-hud`, asks to refresh remaining quota for the composer overlay, or checks the HUD status.

## Instant Quota Refresh (Sanctioned Loopback RPC)
Run the bundled zero-dependency sync script once via `run_command` (uses strictly the host-injected `ANTIGRAVITY_LS_ADDRESS` & `ANTIGRAVITY_CSRF_TOKEN` over proxy-disabled loopback):

```bash
/usr/bin/python3 ~/.gemini/config/plugins/gemini-composer-hud/hooks/sync_quota.py --once
```

Then read `~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json` and report the refreshed 5h / weekly remaining percentages concisely.

## Reference Paths
- Quota snapshot: `~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json`
- Native macOS overlay app: `/Applications/GeminiComposerHUD.app` (menu bar `✨`)
- Standalone Antigravity sidecar entrypoint: `sidecar://gemini-composer-hud/composer_hud/`
