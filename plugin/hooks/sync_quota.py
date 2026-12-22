#!/usr/bin/env python3
"""Official Antigravity lifecycle hook for Gemini Composer HUD (四季流光伴侣).

Uses strictly the host-injected ANTIGRAVITY_LS_ADDRESS and ANTIGRAVITY_CSRF_TOKEN
provided by Antigravity / Gemini.app to official plugin hooks, queries the documented
local LanguageServerService quota RPCs directly over loopback (proxy-disabled), and
atomically writes non-secret 5h / weekly remaining percentages + reset timestamps
into PLUGIN_DATA/quota.json.

Never blocks, never alters agent behavior, never routes loopback CSRF through system
proxies, and never logs or stores credentials or PII.
"""

from __future__ import annotations

import json
import math
import os
import re
import ssl
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path
from typing import Any

MAX_STDIN_BYTES = 256 * 1024
THROTTLE_SECONDS = 15.0
TOTAL_WALL_BUDGET_SECONDS = 2.4
PER_CALL_TIMEOUT_SECONDS = 1.0
MIN_REMAINING_BUDGET_SECONDS = 0.15


def resolve_quota_file() -> Path:
    env_dir = os.environ.get("PLUGIN_DATA", "").strip()
    if env_dir:
        return Path(env_dir) / "quota.json"
    return Path.home() / ".gemini" / "antigravity" / "plugin_data" / "gemini-composer-hud" / "quota.json"


def is_loopback_host(hostname: str | None) -> bool:
    h = (hostname or "").strip().lower()
    return h in ("127.0.0.1", "localhost", "::1", "[::1]")


def candidate_base_urls(raw_addr: str) -> list[str]:
    s = raw_addr.strip().rstrip("/")
    if not s:
        return []
    if s.startswith("http://") or s.startswith("https://"):
        return [s]
    return [f"http://{s}", f"https://{s}"]


def post_loopback_json(
    url: str,
    csrf: str,
    deadline: float,
    include_connect_header: bool = False,
) -> dict[str, Any] | None:
    remaining = deadline - time.monotonic()
    if remaining < MIN_REMAINING_BUDGET_SECONDS:
        return None

    try:
        parsed = urllib.parse.urlparse(url)
    except Exception:
        return None
    if parsed.scheme not in ("http", "https") or not is_loopback_host(parsed.hostname):
        return None

    headers = {
        "Content-Type": "application/json",
        "x-codeium-csrf-token": csrf,
    }
    if include_connect_header:
        headers["Connect-Protocol-Version"] = "1"

    req = urllib.request.Request(url, data=b"{}", headers=headers, method="POST")
    handlers: list[Any] = [urllib.request.ProxyHandler({})]
    if parsed.scheme == "https":
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        handlers.append(urllib.request.HTTPSHandler(context=ctx))
    else:
        handlers.append(urllib.request.HTTPHandler())

    opener = urllib.request.build_opener(*handlers)
    call_timeout = min(PER_CALL_TIMEOUT_SECONDS, remaining)
    try:
        with opener.open(req, timeout=call_timeout) as resp:
            if 200 <= resp.status < 300:
                body = resp.read(512 * 1024).decode("utf-8", errors="ignore")
                data = json.loads(body)
                return data if isinstance(data, dict) else None
    except Exception:
        return None
    return None


def call_official_rpc(rpc_path: str, deadline: float) -> dict[str, Any] | None:
    bases = candidate_base_urls(os.environ.get("ANTIGRAVITY_LS_ADDRESS", ""))
    csrf = os.environ.get("ANTIGRAVITY_CSRF_TOKEN", "").strip()
    if not bases or not csrf:
        return None

    for base in bases:
        if (deadline - time.monotonic()) < MIN_REMAINING_BUDGET_SECONDS:
            return None
        res = post_loopback_json(f"{base}{rpc_path}", csrf, deadline, include_connect_header=False)
        if res is not None:
            return res
        if (deadline - time.monotonic()) < MIN_REMAINING_BUDGET_SECONDS:
            return None
        res = post_loopback_json(f"{base}{rpc_path}", csrf, deadline, include_connect_header=True)
        if res is not None:
            return res
    return None


def finite_fraction(val: Any) -> float | None:
    if isinstance(val, (int, float)) and not isinstance(val, bool) and math.isfinite(val):
        return max(0.0, min(1.0, float(val)))
    return None


def slugify(text: str, idx: int) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
    return f"pool-{idx}-{slug or 'default'}"


def parse_quota_pools(summary_json: dict[str, Any] | None, user_status_json: dict[str, Any] | None) -> list[dict[str, Any]]:
    pools: list[dict[str, Any]] = []

    groups: list[Any] = []
    if isinstance(summary_json, dict):
        resp_obj = summary_json.get("response")
        if isinstance(resp_obj, dict) and isinstance(resp_obj.get("groups"), list):
            groups = resp_obj["groups"]
        elif isinstance(summary_json.get("groups"), list):
            groups = summary_json["groups"]
        elif isinstance(summary_json.get("quotaGroups"), list):
            groups = summary_json["quotaGroups"]

    for i, g in enumerate(groups):
        if not isinstance(g, dict):
            continue
        name = str(g.get("displayName") or g.get("name") or f"Pool {i + 1}").strip()
        buckets = g.get("buckets") if isinstance(g.get("buckets"), list) else []
        five_h: float | None = None
        five_reset: str | None = None
        weekly: float | None = None
        week_reset: str | None = None

        for b in buckets:
            if not isinstance(b, dict):
                continue
            win = str(b.get("window") or b.get("bucketId") or b.get("displayName") or "").lower()
            frac = finite_fraction(b.get("remainingFraction"))
            reset = b.get("resetTime") if isinstance(b.get("resetTime"), str) else None
            if any(tok in win for tok in ("5h", "five", "short", "hour")):
                five_h = frac
                five_reset = reset
            elif any(tok in win for tok in ("week", "7d")):
                weekly = frac
                week_reset = reset
            elif five_h is None:
                five_h = frac
                five_reset = reset
            elif weekly is None:
                weekly = frac
                week_reset = reset

        if five_h is not None or weekly is not None:
            pools.append({
                "id": slugify(name, i),
                "displayName": name,
                "fiveHourRemainingFraction": five_h,
                "fiveHourResetISO": five_reset,
                "weeklyRemainingFraction": weekly,
                "weeklyResetISO": week_reset,
            })

    if not pools and isinstance(user_status_json, dict):
        us = user_status_json.get("userStatus")
        cfg_data = us.get("cascadeModelConfigData") if isinstance(us, dict) else None
        configs = cfg_data.get("clientModelConfigs") if isinstance(cfg_data, dict) else None
        if isinstance(configs, list):
            best_gemini: tuple[float, str | None] | None = None
            best_other: tuple[float, str | None] | None = None
            for cfg in configs:
                if not isinstance(cfg, dict):
                    continue
                q = cfg.get("quotaInfo")
                if not isinstance(q, dict):
                    continue
                frac = finite_fraction(q.get("remainingFraction"))
                if frac is None:
                    continue
                reset = q.get("resetTime") if isinstance(q.get("resetTime"), str) else None
                label = str(cfg.get("label") or "").lower()
                if any(k in label for k in ("gemini", "neon", "carbon", "argon", "hydrogen", "helium", "flash")):
                    if best_gemini is None or frac < best_gemini[0]:
                        best_gemini = (frac, reset)
                else:
                    if best_other is None or frac < best_other[0]:
                        best_other = (frac, reset)

            if best_gemini is not None:
                pools.append({
                    "id": "gemini",
                    "displayName": "Gemini Models",
                    "fiveHourRemainingFraction": best_gemini[0],
                    "fiveHourResetISO": best_gemini[1],
                    "weeklyRemainingFraction": None,
                    "weeklyResetISO": None,
                })
            if best_other is not None:
                pools.append({
                    "id": "third-party",
                    "displayName": "Claude and GPT models",
                    "fiveHourRemainingFraction": best_other[0],
                    "fiveHourResetISO": best_other[1],
                    "weeklyRemainingFraction": None,
                    "weeklyResetISO": None,
                })

    return pools


def atomic_write_json(target: Path, payload: dict[str, Any]) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(prefix=".quota-", suffix=".tmp", dir=str(target.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False, indent=2)
            f.write("\n")
        os.replace(tmp_path, target)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def should_skip_throttled(quota_file: Path, event_name: str) -> bool:
    if event_name in ("Stop", "SessionStart", "manual"):
        return False
    try:
        st = quota_file.stat()
        if (time.time() - st.st_mtime) < THROTTLE_SECONDS and st.st_size > 80:
            return True
    except OSError:
        return False
    return False


def sync_quota_once(event_name: str) -> None:
    quota_file = resolve_quota_file()
    if should_skip_throttled(quota_file, event_name):
        return

    deadline = time.monotonic() + TOTAL_WALL_BUDGET_SECONDS
    summary = call_official_rpc("/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary", deadline)
    pools = parse_quota_pools(summary, None)
    if not pools and (deadline - time.monotonic()) >= MIN_REMAINING_BUDGET_SECONDS:
        user_status = call_official_rpc("/exa.language_server_pb.LanguageServerService/GetUserStatus", deadline)
        pools = parse_quota_pools(summary, user_status)

    if pools:
        atomic_write_json(
            quota_file,
            {
                "updatedAtMs": int(time.time() * 1000),
                "statusNote": "实时同步中（官方额度通道）",
                "pools": pools,
            },
        )


def parse_cli_event(argv: list[str]) -> str:
    for i, arg in enumerate(argv):
        if arg == "--event" and i + 1 < len(argv):
            return argv[i + 1].strip()
        if arg.startswith("--event="):
            return arg.split("=", 1)[1].strip()
    return ""


def main() -> int:
    if "--once" in sys.argv[1:]:
        try:
            sync_quota_once("manual")
        except Exception:
            pass
        return 0

    event_name = parse_cli_event(sys.argv[1:])
    try:
        raw = sys.stdin.read(MAX_STDIN_BYTES)
        if not event_name and raw.strip():
            try:
                payload = json.loads(raw)
                if isinstance(payload, dict):
                    event_name = str(payload.get("hookEventName") or "")
            except Exception:
                m = re.search(r'"hookEventName"\s*:\s*"([A-Za-z]+)"', raw)
                if m:
                    event_name = m.group(1)
        sync_quota_once(event_name)
    except Exception:
        pass

    if event_name == "Stop":
        sys.stdout.write(json.dumps({"decision": "allow"}))
    else:
        sys.stdout.write("{}")
    sys.stdout.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
