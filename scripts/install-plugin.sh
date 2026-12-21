#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TARGET_DIR="$HOME/.gemini/config/plugins/gemini-composer-hud"
NODE_BIN="$(command -v node || echo /usr/local/bin/node)"

mkdir -p "$TARGET_DIR"
rsync -a --delete "$ROOT_DIR/plugin/" "$TARGET_DIR/"

# Resolve the host machine's absolute node path (works on both Intel/usr-local and Apple Silicon Homebrew)
python3 - "$TARGET_DIR/sidecars/composer_hud/sidecar.json" "$NODE_BIN" <<'PY'
import json, sys
path, node_bin = sys.argv[1], sys.argv[2]
with open(path, 'r', encoding='utf-8') as f:
    cfg = json.load(f)
cfg['command'] = node_bin
with open(path, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write('\n')
PY

echo "Installed official sidecar plugin to: $TARGET_DIR (node: $NODE_BIN)"
echo "Restart Gemini.app once so the sidecar starts publishing real-time 5h / weekly quotas."
