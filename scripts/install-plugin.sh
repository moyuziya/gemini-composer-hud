#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TARGET_DIR="$HOME/.gemini/config/plugins/gemini-composer-hud"

find_node() {
  for cand in "$(command -v node 2>/dev/null || true)" /opt/homebrew/bin/node /usr/local/bin/node /usr/bin/node; do
    if [[ -n "$cand" && -x "$cand" ]]; then
      echo "$cand"
      return 0
    fi
  done
  echo "/usr/local/bin/node"
}

NODE_BIN="$(find_node)"

mkdir -p "$TARGET_DIR"
rsync -a --delete "$ROOT_DIR/plugin/" "$TARGET_DIR/"
chmod +x "$TARGET_DIR/hooks/sync_quota.py"

# Resolve the host machine's absolute node path (works on both Intel /usr/local and Apple Silicon Homebrew)
/usr/bin/python3 - "$TARGET_DIR/sidecars/composer_hud/sidecar.json" "$NODE_BIN" <<'PY'
import json, sys
path, node_bin = sys.argv[1], sys.argv[2]
with open(path, 'r', encoding='utf-8') as f:
    cfg = json.load(f)
cfg['command'] = node_bin
with open(path, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write('\n')
PY

echo "Installed official quota plugin (hooks + sidecar) to: $TARGET_DIR (node: $NODE_BIN)"
echo "Quota syncs automatically on every Antigravity turn and whenever the sidecar panel is opened."
