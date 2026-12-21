#!/usr/bin/env bash
set -euo pipefail

REPO="moyuziya/gemini-composer-hud"
APP_NAME="GeminiComposerHUD.app"
INSTALL_DIR="/Applications"
PLUGIN_DIR="$HOME/.gemini/config/plugins/gemini-composer-hud"
TMP_DIR="$(mktemp -d)"

cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "ERROR: Gemini Composer HUD is built exclusively for macOS (Gemini.app + Antigravity-in-Gemini)." >&2
  exit 1
fi

echo "==> Fetching latest release metadata from github.com/${REPO} ..."
API_JSON="$(curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com/repos/${REPO}/releases/latest")"

ZIP_URL="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
for a in d.get("assets", []):
    if a.get("name", "").endswith(".zip"):
        print(a["browser_download_url"])
        break
' <<< "$API_JSON")"

SUMS_URL="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
for a in d.get("assets", []):
    if a.get("name", "") == "SHA256SUMS.txt":
        print(a["browser_download_url"])
        break
' <<< "$API_JSON")"

if [[ -z "$ZIP_URL" ]]; then
  echo "ERROR: Could not find release .zip asset. Please download manually from https://github.com/${REPO}/releases" >&2
  exit 1
fi

ZIP_FILE="$TMP_DIR/$(basename "$ZIP_URL")"
echo "==> Downloading $(basename "$ZIP_URL") ..."
curl -fL --progress-bar "$ZIP_URL" -o "$ZIP_FILE"

if [[ -n "$SUMS_URL" ]]; then
  curl -fsSL "$SUMS_URL" -o "$TMP_DIR/SHA256SUMS.txt"
  EXPECTED="$(awk -v name="$(basename "$ZIP_URL")" '$2 == name {print $1}' "$TMP_DIR/SHA256SUMS.txt")"
  ACTUAL="$(shasum -a 256 "$ZIP_FILE" | awk '{print $1}')"
  if [[ -n "$EXPECTED" && "$EXPECTED" != "$ACTUAL" ]]; then
    echo "ERROR: SHA-256 verification failed! Expected $EXPECTED, got $ACTUAL" >&2
    exit 1
  fi
  echo "==> SHA-256 checksum verified."
fi

echo "==> Extracting and installing to ${INSTALL_DIR}/${APP_NAME} ..."
ditto -x -k "$ZIP_FILE" "$TMP_DIR/extracted"

pkill -f "GeminiComposerHUD.app/Contents/MacOS/GeminiComposerHUD" 2>/dev/null || true
rm -rf "${INSTALL_DIR}/${APP_NAME}"
cp -R "$TMP_DIR/extracted/${APP_NAME}" "${INSTALL_DIR}/${APP_NAME}"

# Remove macOS quarantine attribute for user-initiated CLI install of ad-hoc signed open-source binary
xattr -dr com.apple.quarantine "${INSTALL_DIR}/${APP_NAME}" 2>/dev/null || true

# Install bundled official Antigravity quota sidecar plugin
if [[ -d "${INSTALL_DIR}/${APP_NAME}/Contents/Resources/plugin" ]]; then
  NODE_BIN="$(command -v node || true)"
  if [[ -z "$NODE_BIN" ]]; then
    for cand in /opt/homebrew/bin/node /usr/local/bin/node "$HOME/.volta/bin/node"; do
      [[ -x "$cand" ]] && NODE_BIN="$cand" && break
    done
  fi
  mkdir -p "$PLUGIN_DIR"
  rsync -a --delete "${INSTALL_DIR}/${APP_NAME}/Contents/Resources/plugin/" "$PLUGIN_DIR/"
  if [[ -n "$NODE_BIN" ]]; then
    python3 - "$PLUGIN_DIR/sidecars/composer_hud/sidecar.json" "$NODE_BIN" <<'PY'
import json, sys
p, n = sys.argv[1], sys.argv[2]
with open(p, 'r', encoding='utf-8') as f:
    cfg = json.load(f)
cfg['command'] = n
with open(p, 'w', encoding='utf-8') as f:
    json.dump(cfg, f, indent=2, ensure_ascii=False)
    f.write('\n')
PY
  fi
  echo "==> Installed official Antigravity quota bridge plugin to ${PLUGIN_DIR}"
fi

echo "==> Launching Gemini Composer HUD..."
nohup "${INSTALL_DIR}/${APP_NAME}/Contents/MacOS/GeminiComposerHUD" >/tmp/gemini-composer-hud.log 2>&1 &

echo ""
echo "Installed & launched! Look for the ✨ icon in your macOS menu bar."
echo "First time tips:"
echo "  1. Click ✨ -> Grant Accessibility permission so the HUD attaches to Gemini.app."
echo "  2. Restart Gemini.app once so the official quota plugin streams live 5h / weekly quota rings."
