/**
 * Official Antigravity Plugin Sidecar for Gemini Composer HUD (四季流光伴侣).
 *
 * Uses strictly the host-injected official `ANTIGRAVITY_LS_ADDRESS` & `ANTIGRAVITY_CSRF_TOKEN`
 * provided by Antigravity / Gemini.app to registered plugins via `sidecar_sdk`, and writes
 * non-secret quota percentages + reset timestamps atomically to:
 *   ~/.gemini/antigravity/plugin_data/gemini-composer-hud/quota.json
 */

import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, renameSync, unlinkSync, writeFileSync } from 'node:fs';
import http from 'node:http';
import https from 'node:https';
import { homedir } from 'node:os';
import { basename, dirname, join } from 'node:path';
import { pathToFileURL } from 'node:url';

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
const DATA_DIR = process.env.PLUGIN_DATA || join(APP_DATA_DIR, 'plugin_data', 'gemini-composer-hud');
const QUOTA_FILE = join(DATA_DIR, 'quota.json');
mkdirSync(DATA_DIR, { recursive: true });

function loadExistingSnapshot() {
  try {
    if (existsSync(QUOTA_FILE)) {
      const parsed = JSON.parse(readFileSync(QUOTA_FILE, 'utf8'));
      if (parsed && Array.isArray(parsed.pools) && parsed.pools.length > 0) {
        return parsed;
      }
    }
  } catch {}
  return {
    updatedAtMs: Date.now(),
    statusNote: '正在连接官方额度接口...',
    pools: []
  };
}

let latestSnapshot = loadExistingSnapshot();

async function loadSidecarSdk() {
  try {
    return await import('sidecar_sdk');
  } catch {
    const fallbackSdk = join(APP_DATA_DIR, 'lib', 'node_modules', 'sidecar_sdk', 'index.mjs');
    if (existsSync(fallbackSdk)) {
      return await import(pathToFileURL(fallbackSdk).href);
    }
    throw new Error(`Unable to locate sidecar_sdk (checked bare specifier and ${fallbackSdk})`);
  }
}

function writeJsonAtomic(filePath, obj) {
  mkdirSync(dirname(filePath), { recursive: true });
  const suffix = randomBytes(4).toString('hex');
  const tmp = `${filePath}.${process.pid}.${Date.now()}.${suffix}.tmp`;
  try {
    writeFileSync(tmp, JSON.stringify(obj, null, 2) + '\n', 'utf8');
    renameSync(tmp, filePath);
  } catch (err) {
    try { unlinkSync(tmp); } catch {}
    throw err;
  }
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
  return [`http://${s}`, `https://${s}`];
}

function isLoopbackHost(hostname) {
  const h = String(hostname || '').toLowerCase();
  return h === '127.0.0.1' || h === 'localhost' || h === '::1' || h === '[::1]';
}

function postLoopbackJson(urlStr, csrf, includeConnectHeader = false, timeoutMs = 3000) {
  return new Promise((resolve) => {
    let parsed;
    try {
      parsed = new URL(urlStr);
    } catch {
      resolve(null);
      return;
    }
    if ((parsed.protocol !== 'http:' && parsed.protocol !== 'https:') || !isLoopbackHost(parsed.hostname)) {
      resolve(null);
      return;
    }
    const isHttps = parsed.protocol === 'https:';
    const transport = isHttps ? https : http;
    const payload = Buffer.from('{}', 'utf8');
    const headers = {
      'Content-Type': 'application/json',
      'Content-Length': payload.length,
      'x-codeium-csrf-token': csrf
    };
    if (includeConnectHeader) {
      headers['Connect-Protocol-Version'] = '1';
    }

    const req = transport.request(
      {
        hostname: parsed.hostname,
        port: parsed.port,
        path: parsed.pathname + parsed.search,
        method: 'POST',
        timeout: timeoutMs,
        ...(isHttps ? { rejectUnauthorized: false } : {}),
        headers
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
    const first = await postLoopbackJson(`${base}${rpcPath}`, csrf, false);
    if (first && typeof first === 'object') return first;
    const second = await postLoopbackJson(`${base}${rpcPath}`, csrf, true);
    if (second && typeof second === 'object') return second;
  }
  return null;
}

export function parseQuotaGroups(summaryJson, userStatusJson) {
  const pools = [];
  const groups =
    summaryJson?.response?.groups ||
    summaryJson?.groups ||
    summaryJson?.quotaGroups ||
    [];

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
        const win = String(b?.window || b?.bucketId || b?.displayName || '').toLowerCase();
        const frac = typeof b?.remainingFraction === 'number' && Number.isFinite(b.remainingFraction)
          ? Math.max(0, Math.min(1, b.remainingFraction))
          : null;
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
          id: `pool-${i}-${name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '') || 'default'}`,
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
      const clamped = Math.max(0, Math.min(1, q.remainingFraction));
      const label = String(cfg?.label || '').toLowerCase();
      const entry = { frac: clamped, reset: q.resetTime || null };
      if (
        label.includes('gemini') ||
        label.includes('neon') ||
        label.includes('carbon') ||
        label.includes('argon') ||
        label.includes('hydrogen') ||
        label.includes('helium') ||
        label.includes('flash')
      ) {
        if (!bestGemini || entry.frac < bestGemini.frac) bestGemini = entry;
      } else {
        if (!bestOther || entry.frac < bestOther.frac) bestOther = entry;
      }
    }
    if (bestGemini) {
      pools.push({
        id: 'gemini',
        displayName: 'Gemini Models',
        fiveHourRemainingFraction: bestGemini.frac,
        fiveHourResetISO: bestGemini.reset,
        weeklyRemainingFraction: null,
        weeklyResetISO: null
      });
    }
    if (bestOther) {
      pools.push({
        id: 'third-party',
        displayName: 'Claude and GPT models',
        fiveHourRemainingFraction: bestOther.frac,
        fiveHourResetISO: bestOther.reset,
        weeklyRemainingFraction: null,
        weeklyResetISO: null
      });
    }
  }
  return pools;
}

export async function pollQuotaOnce() {
  const summaryJson = await callOfficialRPC('/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary');
  let pools = parseQuotaGroups(summaryJson, null);
  if (pools.length === 0) {
    const userStatusJson = await callOfficialRPC('/exa.language_server_pb.LanguageServerService/GetUserStatus');
    pools = parseQuotaGroups(summaryJson, userStatusJson);
  }

  if (pools.length > 0) {
    latestSnapshot = {
      updatedAtMs: Date.now(),
      statusNote: '实时同步中（官方额度通道）',
      pools
    };
    writeJsonAtomic(QUOTA_FILE, latestSnapshot);
  } else {
    // Preserve valid hook-written or previous snapshot on transient RPC failures; never clobber valid quota.json!
    const existing = loadExistingSnapshot();
    if (existing.pools.length > 0) {
      latestSnapshot = existing;
    } else {
      latestSnapshot = {
        updatedAtMs: Date.now(),
        statusNote: '当前宿主未返回额度分桶，已自动降级为本地用量统计',
        pools: []
      };
      if (!existsSync(QUOTA_FILE)) {
        writeJsonAtomic(QUOTA_FILE, latestSnapshot);
      }
    }
  }
  return latestSnapshot;
}

function renderQuotaCardsHtml(snapshot) {
  if (!Array.isArray(snapshot.pools) || snapshot.pools.length === 0) {
    return `<p class="muted">${escapeHtml(snapshot.statusNote || '等待额度同步...')}</p>`;
  }
  return snapshot.pools.map((p) => {
    const fPct = typeof p.fiveHourRemainingFraction === 'number' ? Math.round(p.fiveHourRemainingFraction * 100) : null;
    const wPct = typeof p.weeklyRemainingFraction === 'number' ? Math.round(p.weeklyRemainingFraction * 100) : null;
    const bar = (label, pct) => pct === null ? '' : `
      <div class="row">
        <div class="row-head"><span>${escapeHtml(label)}</span><strong>${pct}%</strong></div>
        <div class="track"><div class="fill" style="width:${pct}%"></div></div>
      </div>`;
    return `
      <div class="pool">
        <div class="pool-title">${escapeHtml(p.displayName)}</div>
        ${bar('5 小时剩余', fPct)}
        ${bar('周额度剩余', wPct)}
      </div>`;
  }).join('');
}

async function main() {
  if (process.argv.includes('--once')) {
    const snap = await pollQuotaOnce();
    console.log(JSON.stringify({ ok: true, poolCount: snap.pools.length }));
    return;
  }

  const { SidecarApp, Response } = await loadSidecarSdk();
  const app = new SidecarApp();

  app.api('/api/quota', async () => {
    await pollQuotaOnce().catch(() => {});
    return new Response(JSON.stringify(latestSnapshot), {
      contentType: 'application/json; charset=utf-8',
      status: 200
    });
  }, 'GET');

  app.page('/', () => {
    const updatedStr = new Date(latestSnapshot.updatedAtMs).toLocaleTimeString();
    const html = `<!doctype html>
<html lang="zh-CN">
<head><meta charset="utf-8"><title>四季流光伴侣</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; padding: 16px; color: #1f2430; background: #f8fafc; margin: 0; }
  .card { background: #fff; border: 1px solid rgba(0,0,0,0.08); border-radius: 14px; padding: 14px 16px; box-shadow: 0 4px 14px rgba(0,0,0,0.04); }
  .head { display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; }
  h2 { font-size: 14.5px; margin: 0; }
  button { font-size: 12px; padding: 4px 10px; border-radius: 8px; border: 1px solid rgba(37,99,235,0.25); background: #eff6ff; color: #1d4ed8; cursor: pointer; }
  .sub { font-size: 12px; color: #64748b; margin: 0 0 12px; line-height: 1.5; }
  .pool { padding: 10px 0; border-top: 1px solid rgba(0,0,0,0.06); }
  .pool-title { font-size: 13px; font-weight: 600; margin-bottom: 8px; }
  .row { margin-bottom: 8px; }
  .row-head { display: flex; justify-content: space-between; font-size: 12px; color: #475569; margin-bottom: 4px; }
  .track { height: 6px; background: #e2e8f0; border-radius: 99px; overflow: hidden; }
  .fill { height: 100%; background: linear-gradient(90deg, #22b573, #2563eb); border-radius: 99px; }
  .muted { font-size: 12px; color: #64748b; }
  .foot { font-size: 11px; color: #94a3b8; margin-top: 8px; }
</style></head>
<body>
  <div class="card">
    <div class="head">
      <h2>✨ 四季流光伴侣 · 官方额度桥</h2>
      <button onclick="fetch('/api/quota').then(()=>location.reload())">立即刷新</button>
    </div>
    <p class="sub">已实时连接 Antigravity 官方额度接口，自动同步 5h / 周剩余百分比到 macOS 输入框悬浮层。</p>
    ${renderQuotaCardsHtml(latestSnapshot)}
    <div class="foot">状态：${escapeHtml(latestSnapshot.statusNote)} · 更新于 ${escapeHtml(updatedStr)}</div>
  </div>
</body></html>`;
    return new Response(html, {
      contentType: 'text/html; charset=utf-8',
      status: 200
    });
  });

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

main().catch((err) => {
  console.error('[gemini-composer-hud sidecar] fatal:', err?.message || err);
  process.exit(1);
});
