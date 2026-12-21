/**
 * Official Antigravity Plugin Sidecar for Gemini Composer HUD (四季流光伴侣).
 *
 * Uses strictly the host-injected official `ANTIGRAVITY_LS_ADDRESS` & `ANTIGRAVITY_CSRF_TOKEN`
 * provided by Antigravity / Gemini.app to registered plugins via `sidecar_sdk`, and writes
 * non-secret quota percentages + reset timestamps atomically to:
 *   ~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json
 */

import { mkdirSync, renameSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import { homedir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { SidecarApp, Response } from 'sidecar_sdk';

function resolveAppDataDir() {
  const raw = process.env.ANTIGRAVITY_EXECUTABLE_DATA_DIR;
  if (raw) {
    for (let d = raw; d !== dirname(d); d = dirname(d)) {
      if (basename(d) === 'sidecar_data') return dirname(d);
    }
  }
  return join(homedir(), '.gemini', 'antigravity');
}

const APP_DATA_DIR = resolveAppDataDir();
const DATA_DIR = join(APP_DATA_DIR, 'plugin_data', 'gemini-composer-hud');
const QUOTA_FILE = join(DATA_DIR, 'quota.json');
mkdirSync(DATA_DIR, { recursive: true });

let latestSnapshot = {
  updatedAtMs: Date.now(),
  statusNote: '正在连接官方额度接口...',
  pools: []
};

function writeJsonAtomic(filePath, obj) {
  mkdirSync(dirname(filePath), { recursive: true });
  const tmp = `${filePath}.${process.pid}.${Date.now()}.tmp`;
  writeFileSync(tmp, JSON.stringify(obj, null, 2), 'utf8');
  renameSync(tmp, filePath);
}

function escapeHtml(text) {
  return String(text ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function candidateBaseUrls(rawAddr) {
  const s = String(rawAddr || '').trim().replace(/\/+$/, '');
  if (!s) return [];
  if (s.startsWith('http://') || s.startsWith('https://')) return [s];
  // Try HTTP first, then loopback HTTPS (local LS may serve either depending on version)
  return [`http://${s}`, `https://${s}`];
}

function isLoopbackHost(hostname) {
  const h = String(hostname || '').toLowerCase();
  return h === '127.0.0.1' || h === 'localhost' || h === '::1' || h === '[::1]';
}

function postLoopbackJson(urlStr, csrf, timeoutMs = 3200) {
  return new Promise((resolve) => {
    let parsed;
    try {
      parsed = new URL(urlStr);
    } catch {
      resolve(null);
      return;
    }
    if (!isLoopbackHost(parsed.hostname)) {
      resolve(null);
      return;
    }
    const isHttps = parsed.protocol === 'https:';
    const transport = isHttps ? https : http;
    const payload = Buffer.from('{}', 'utf8');

    const req = transport.request(
      {
        hostname: parsed.hostname,
        port: parsed.port,
        path: parsed.pathname + parsed.search,
        method: 'POST',
        timeout: timeoutMs,
        ...(isHttps ? { rejectUnauthorized: false } : {}),
        headers: {
          'Content-Type': 'application/json',
          'Content-Length': payload.length,
          'Connect-Protocol-Version': '1',
          'X-Codeium-Csrf-Token': csrf
        }
      },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          if ((res.statusCode || 500) >= 200 && (res.statusCode || 500) < 300) {
            try {
              resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
            } catch {
              resolve(null);
            }
          } else {
            resolve(null);
          }
        });
      }
    );
    req.on('timeout', () => {
      req.destroy();
      resolve(null);
    });
    req.on('error', () => resolve(null));
    req.write(payload);
    req.end();
  });
}

async function callOfficialRPC(rpcPath) {
  const bases = candidateBaseUrls(process.env.ANTIGRAVITY_LS_ADDRESS);
  const csrf = String(process.env.ANTIGRAVITY_CSRF_TOKEN || '').trim();
  if (!bases.length || !csrf) return null;

  for (const base of bases) {
    const res = await postLoopbackJson(`${base}${rpcPath}`, csrf);
    if (res && typeof res === 'object') return res;
  }
  return null;
}

function parseQuotaGroups(summaryJson, userStatusJson) {
  const pools = [];
  const groups = summaryJson?.groups || summaryJson?.quotaGroups || [];
  if (Array.isArray(groups) && groups.length > 0) {
    for (let i = 0; i < groups.length; i++) {
      const g = groups[i] || {};
      const name = String(g.displayName || g.name || `Pool ${i + 1}`).trim();
      const buckets = Array.isArray(g.buckets) ? g.buckets : [];
      let fiveH = null;
      let fiveReset = null;
      let weekly = null;
      let weekReset = null;
      for (const b of buckets) {
        const win = String(b?.window || b?.bucketId || '').toLowerCase();
        const frac = typeof b?.remainingFraction === 'number' && Number.isFinite(b.remainingFraction)
          ? b.remainingFraction : null;
        const reset = typeof b?.resetTime === 'string' ? b.resetTime : null;
        if (win.includes('5h') || win.includes('five') || win.includes('short') || win.includes('hour')) {
          fiveH = frac;
          fiveReset = reset;
        } else if (win.includes('week') || win.includes('7d')) {
          weekly = frac;
          weekReset = reset;
        } else if (fiveH === null) {
          fiveH = frac;
          fiveReset = reset;
        } else if (weekly === null) {
          weekly = frac;
          weekReset = reset;
        }
      }
      if (fiveH !== null || weekly !== null) {
        pools.push({
          id: `pool-${i}-${name.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`,
          displayName: name,
          fiveHourRemainingFraction: fiveH,
          fiveHourResetISO: fiveReset,
          weeklyRemainingFraction: weekly,
          weeklyResetISO: weekReset
        });
      }
    }
  }

  if (pools.length === 0) {
    const configs = userStatusJson?.userStatus?.cascadeModelConfigData?.clientModelConfigs || [];
    let bestGemini = null;
    let bestOther = null;
    for (const cfg of configs) {
      const q = cfg?.quotaInfo;
      if (!q || typeof q.remainingFraction !== 'number' || !Number.isFinite(q.remainingFraction)) continue;
      const label = String(cfg?.label || '').toLowerCase();
      const entry = { frac: q.remainingFraction, reset: q.resetTime || null };
      if (label.includes('gemini') || label.includes('neon') || label.includes('carbon')) {
        if (!bestGemini || entry.frac < bestGemini.frac) bestGemini = entry;
      } else {
        if (!bestOther || entry.frac < bestOther.frac) bestOther = entry;
      }
    }
    if (bestGemini) {
      pools.push({
        id: 'gemini',
        displayName: 'Gemini',
        fiveHourRemainingFraction: bestGemini.frac,
        fiveHourResetISO: bestGemini.reset,
        weeklyRemainingFraction: null,
        weeklyResetISO: null
      });
    }
    if (bestOther) {
      pools.push({
        id: 'third-party',
        displayName: 'Claude / Third-Party',
        fiveHourRemainingFraction: bestOther.frac,
        fiveHourResetISO: bestOther.reset,
        weeklyRemainingFraction: null,
        weeklyResetISO: null
      });
    }
  }
  return pools;
}

async function pollQuotaOnce() {
  const [summaryJson, userStatusJson] = await Promise.all([
    callOfficialRPC('/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary'),
    callOfficialRPC('/exa.language_server_pb.LanguageServerService/GetUserStatus')
  ]);

  const pools = parseQuotaGroups(summaryJson, userStatusJson);
  latestSnapshot = {
    updatedAtMs: Date.now(),
    statusNote: pools.length > 0 ? '实时同步中' : '当前宿主未返回额度分桶，已自动降级为本地用量统计',
    pools
  };
  writeJsonAtomic(QUOTA_FILE, latestSnapshot);
}

function main() {
  const app = new SidecarApp();

  app.api('/api/quota', async () => {
    await pollQuotaOnce().catch(() => {});
    return new Response(JSON.stringify(latestSnapshot), {
      contentType: 'application/json; charset=utf-8',
      status: 200
    });
  }, 'GET');

  app.page('/', () => {
    const safeJson = escapeHtml(JSON.stringify(latestSnapshot, null, 2));
    const html = `<!doctype html>
<html lang="zh-CN">
<head><meta charset="utf-8"><title>四季流光伴侣</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; padding: 18px; color: #1f2430; background: #f8fafc; margin: 0; }
  .card { background: #fff; border: 1px solid rgba(0,0,0,0.08); border-radius: 12px; padding: 14px 16px; }
  h2 { font-size: 15px; margin: 0 0 6px; }
  p { font-size: 12.5px; color: #64748b; margin: 0 0 10px; line-height: 1.5; }
  pre { font-size: 11.5px; background: #f1f5f9; padding: 10px; border-radius: 8px; overflow-x: auto; }
</style></head>
<body>
  <div class="card">
    <h2>Gemini Composer HUD · 四季流光伴侣</h2>
    <p>官方额度数据桥正在运行，实时向 macOS 原生输入框悬浮层同步 5h / 周额度。</p>
    <pre>${safeJson}</pre>
  </div>
</body></html>`;
    return new Response(html, {
      contentType: 'text/html; charset=utf-8',
      status: 200
    });
  });

  // Start HTTP server immediately without blocking on initial RPC timeout
  app.run();

  pollQuotaOnce().catch(() => {});
  const pollTimer = setInterval(() => {
    pollQuotaOnce().catch(() => {});
  }, 20_000);

  const cleanup = () => {
    clearInterval(pollTimer);
    try { app.close?.(); } catch {}
    process.exit(0);
  };
  process.once('SIGINT', cleanup);
  process.once('SIGTERM', cleanup);
}

try {
  main();
} catch (err) {
  console.error('[gemini-composer-hud sidecar] fatal:', err?.message || err);
  process.exit(1);
}
