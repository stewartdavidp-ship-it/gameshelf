#!/usr/bin/env node
// Rewrites names stored before ring names (typed nicknames, Google account names) to the ring name the game gives that
// player's id, and clears stored photo URLs, in the word-boxing Realtime Database.
//
// Not needed for safety: every client already shows any stored name that isn't a ring name as the given one. This only
// tidies the data. Running it with --apply changes production data, so it needs David's yes first.
//
//   node wordboxing/tools/rewrite-stored-names.mjs           read only: say what would change (counts, no names)
//   node wordboxing/tools/rewrite-stored-names.mjs --list    the same, and each path with old -> new
//   node wordboxing/tools/rewrite-stored-names.mjs --apply   make the changes (PATCH, one top-level node at a time)
//
// Reads and writes with `gcloud auth print-access-token` (an account with database access on project word-boxing).
// The new names are the ones the website and the app already show, so nobody's name changes on screen.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const DB = process.env.WB_DB_URL || 'https://word-boxing-default-rtdb.firebaseio.com';
const apply = process.argv.includes('--apply');
const list = process.argv.includes('--list');

const here = path.dirname(fileURLToPath(import.meta.url));
const html = fs.readFileSync(path.resolve(here, '../index.html'), 'utf8');
const block = html.match(/\/\/ RING-NAMES-BEGIN([\s\S]*?)\/\/ RING-NAMES-END/)[1];
const { isRingName, ringNameFor } = new Function(`${block}; return { isRingName, ringNameFor };`)();

const token = execFileSync('gcloud', ['auth', 'print-access-token'], { encoding: 'utf8' }).trim();
async function rest(method, p, body) {
  const r = await fetch(`${DB}/${p}.json`, {
    method, headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`${method} ${p}: ${r.status} ${await r.text()}`);
  return r.json();
}

// Every change, as { top, path (under top), from, to }.
const changes = [];
const counts = {};
function want(top, p, from, to, kind) {
  changes.push({ top, path: p, from, to });
  counts[kind] = (counts[kind] || 0) + 1;
}
const fixName = (top, p, stored, id, kind) => { if (!isRingName(stored)) want(top, p, stored ?? null, ringNameFor(id), kind); };
const dropPhoto = (top, p, v, kind) => { if (v != null && v !== '') want(top, p, v, null, kind); };

const leaderboard = (await rest('GET', 'leaderboard')) || {};
for (const [uid, row] of Object.entries(leaderboard)) {
  if (!row || typeof row !== 'object') continue; // the oldest rows are a bare rating number, with no name
  fixName('leaderboard', `${uid}/displayName`, row.displayName, uid, 'leaderboard names');
  dropPhoto('leaderboard', `${uid}/photoURL`, row.photoURL, 'leaderboard photos');
}
const users = (await rest('GET', 'users')) || {};
for (const [uid, rec] of Object.entries(users)) {
  if (!rec || typeof rec !== 'object') continue;
  fixName('users', `${uid}/displayName`, rec.displayName, uid, 'own-record names');
  dropPhoto('users', `${uid}/photoURL`, rec.photoURL, 'own-record photos');
  (Array.isArray(rec.matchHistory) ? rec.matchHistory : Object.values(rec.matchHistory || {})).forEach((m, i) => {
    if (m && typeof m === 'object') fixName('users', `${uid}/matchHistory/${i}/opponentName`, m.opponentName, m.odponentId || '', 'match-history opponent names');
  });
  for (const [fid, f] of Object.entries(rec.friends || {})) if (f && typeof f === 'object') fixName('users', `${uid}/friends/${fid}/displayName`, f.displayName, fid, 'friend names');
}
const friends = (await rest('GET', 'friends')) || {};
for (const [uid, list2] of Object.entries(friends)) {
  for (const [fid, f] of Object.entries(list2 || {})) if (f && typeof f === 'object') fixName('friends', `${uid}/${fid}/displayName`, f.displayName, fid, 'friend names');
}
const lobby = (await rest('GET', 'lobby')) || {};
for (const [code, e] of Object.entries(lobby)) {
  if (!e || typeof e !== 'object') continue;
  fixName('lobby', `${code}/hostName`, e.hostName, e.hostId || code, 'lobby host names');
  dropPhoto('lobby', `${code}/hostPhotoURL`, e.hostPhotoURL, 'lobby photos');
}
const games = (await rest('GET', 'games')) || {};
for (const [code, g] of Object.entries(games)) {
  if (!g || typeof g !== 'object') continue;
  for (const side of ['red', 'blue']) {
    const s = g[side];
    if (!s || typeof s !== 'object') continue;
    const id = s.odid || s.deviceId || '';
    if (!(s.displayName === 'Waiting...' && !id)) fixName('games', `${code}/${side}/displayName`, s.displayName, id, 'game corner names');
    dropPhoto('games', `${code}/${side}/photoURL`, s.photoURL, 'game corner photos');
  }
}

console.log(`${changes.length} values would change${apply ? '' : ' (read only: nothing written)'}`);
for (const [k, n] of Object.entries(counts)) console.log(`  ${k}: ${n}`);
if (list) for (const c of changes) console.log(`  ${c.top}/${c.path}: ${JSON.stringify(c.from)} -> ${JSON.stringify(c.to)}`);

if (apply && changes.length) {
  // One PATCH per top-level node, in batches (the REST write limit is far below the documented size).
  const byTop = {};
  for (const c of changes) (byTop[c.top] ||= []).push(c);
  for (const [top, cs] of Object.entries(byTop)) {
    for (let i = 0; i < cs.length; i += 500) {
      const patch = Object.fromEntries(cs.slice(i, i + 500).map(c => [c.path, c.to]));
      await rest('PATCH', top, patch);
    }
    console.log(`patched ${cs.length} values under ${top}/`);
  }
}
