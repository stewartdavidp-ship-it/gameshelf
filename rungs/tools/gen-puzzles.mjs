#!/usr/bin/env node
// Rungs' puzzles live in one file, rungs/puzzles.json (gameshelf.co/rungs/puzzles.json). The website reads it, and the
// iPhone and Android apps download it and keep a copy built in for when they're offline. This tool checks the file,
// makes the apps' built-in copy and the parity fixture from it, and puts new puzzles on the schedule.
// Generated files are never edited by hand (servicehouse docs/services/phone-apps.md 1).
//
//   node rungs/tools/gen-puzzles.mjs                  check puzzles.json, then write the apps' copy and the fixture
//   node rungs/tools/gen-puzzles.mjs --schedule-new   first put puzzles added at the end on the schedule (see below)
//   node rungs/tools/gen-puzzles.mjs --check          make them again in memory; exit 1 if either differs from the file
//
// The schedule: a list of parts. Each starts on a Rungs number (`from`, the day's #N) and plays puzzles[start], then
// the next, going round the first `count` puzzles. The latest part that has started is the one in play. Puzzles are
// never reordered or removed, because a puzzle's position is part of how its day is dealt.
//
// --schedule-new adds a part for puzzles past the last part's `count`: it starts two days out (later than "tomorrow"
// in every time zone), plays the new puzzles first, then goes round all of them. So no day anyone has played changes.
//
// Writing refuses to change any day up to tomorrow: it compares the new fixture with the one already in the app's
// tests. Pass --allow-past-change only to fix a mistake on purpose.
//
// rungs-puzzles.json (iPhone app; the Android build copies puzzles.json itself): byte for byte puzzles.json.
// parity-fixture.json: for every day from 2026-01-10 to 2029-12-31, in several time zones, the puzzle number, which
// puzzle plays, the order its 8 tiles are dealt and the order of the ladder question's 4 choices, computed by running
// the site's OWN functions with the clock set to that day. The apps' tests must match every day in every zone.
//
// Why time zones: the site counts days from `new Date('2026-01-15')`, which is midnight UTC, then moves it to local
// midnight. So the count depends on the zone, and in zones with daylight saving it repeats a puzzle the day after
// the clocks spring forward and skips one the day after they fall back. The apps copy that exactly, so a player sees
// the same puzzle on the website and in the app on the same phone.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '../index.html');
const source = path.resolve(here, '../puzzles.json');
const out = {
  puzzles: path.resolve(here, '../ios/App/App/rungs-puzzles.json'),
  fixture: path.resolve(here, '../ios/App/AppTests/parity-fixture.json'),
};
const ZONES = ['America/New_York', 'America/Los_Angeles', 'Europe/London', 'Australia/Sydney', 'Asia/Tokyo'];
const args = process.argv.slice(2);
const fail = (msg) => { console.error(`gen-puzzles: ${msg}`); process.exit(1); };

const html = fs.readFileSync(site, 'utf8');

function grab(re, what) {
  const m = html.match(re);
  if (!m) fail(`can't find ${what} in rungs/index.html`);
  return m[0];
}

// The site's own code, run as written. `Date` is swapped for one whose "now" is the day being computed.
const code = [
  'let TUTORIAL_PUZZLE, PUZZLES, SCHEDULE, LAUNCH_DATE, PRACTICE_START;',
  grab(/function usePuzzleBook\(book\)[\s\S]*?\n        }\n/, 'usePuzzleBook'),
  grab(/function getDailySeed\(\)[\s\S]*?\n        }\n/, 'getDailySeed'),
  grab(/function getPuzzleNumber\(\)[\s\S]*?\n        }\n/, 'getPuzzleNumber'),
  grab(/function puzzleIndexForDay\(day\)[\s\S]*?\n        }\n/, 'puzzleIndexForDay'),
  grab(/function shuffleWithSeed\(array, seed\)[\s\S]*?\n        }\n/, 'shuffleWithSeed'),
].join('\n');

function load(FakeDate, book) {
  return new Function('Date', 'book', `${code}
usePuzzleBook(book);
return { TUTORIAL_PUZZLE, PUZZLES, getDailySeed, getPuzzleNumber, puzzleIndexForDay, shuffleWithSeed };`)(FakeDate, book);
}

// The file, laid out for people: one puzzle per line.
function flat(v) {
  if (Array.isArray(v)) return `[${v.map(flat).join(', ')}]`;
  if (v && typeof v === 'object') return `{${Object.entries(v).map(([k, x]) => `${JSON.stringify(k)}: ${flat(x)}`).join(', ')}}`;
  return JSON.stringify(v);
}
function layout(book) {
  const list = (items) => `[\n${items.map((x) => `    ${typeof x === 'string' ? JSON.stringify(x) : flat(x)}`).join(',\n')}\n  ]`;
  const parts = Object.entries(book).map(([k, v]) =>
    `  ${JSON.stringify(k)}: ${Array.isArray(v) ? list(v) : flat(v)}`);
  return `{\n${parts.join(',\n')}\n}\n`;
}

// What every copy of the file must be, on all three platforms (the apps check the same before using a download).
function problems(book) {
  const bad = [];
  const isInt = Number.isInteger;
  const puzzle = (p, name) => {
    if (!p || !Array.isArray(p.items) || p.items.length !== 8) return bad.push(`${name}: needs 8 items`);
    const ids = p.items.map((it) => it.id);
    if (new Set(ids).size !== 8 || !p.items.every((it) => isInt(it.id) && typeof it.display === 'string' && it.display))
      bad.push(`${name}: items need 8 different ids and a display word each`);
    if (!Array.isArray(p.pairs) || p.pairs.length !== 4 || !p.pairs.every((q) => q.length === 2 && q.every((id) => ids.includes(id))))
      bad.push(`${name}: needs 4 pairs of its item ids`);
    else if (new Set(p.pairs.flat()).size !== 8) bad.push(`${name}: every item must be in exactly one pair`);
    if (!Array.isArray(p.order) || [...p.order].sort().join() !== '0,1,2,3') bad.push(`${name}: order must be 0-3, each once`);
    if (!Array.isArray(p.keys) || p.keys.length !== 4) bad.push(`${name}: needs 4 keys (null where the step isn't one word)`);
    if (!Array.isArray(p.decoys) || p.decoys.length !== 3) bad.push(`${name}: needs 3 decoys`);
    if (!p.stackName) bad.push(`${name}: needs a stackName`);
  };
  if (!/^\d{4}-\d\d-\d\d$/.test(book.launch || '')) bad.push('launch must be a YYYY-MM-DD date');
  if (!/^\d{4}-\d\d-\d\d$/.test(book.practiceStart || '')) bad.push('practiceStart must be a YYYY-MM-DD date');
  puzzle(book.tutorial, 'tutorial');
  if (!Array.isArray(book.puzzles) || book.puzzles.length === 0) bad.push('puzzles is empty');
  else book.puzzles.forEach((p, i) => puzzle(p, `puzzle ${i + 1} (${p && p.stackName})`));
  const n = Array.isArray(book.puzzles) ? book.puzzles.length : 0;
  if (!Array.isArray(book.schedule) || book.schedule.length === 0) bad.push('schedule is empty');
  else book.schedule.forEach((s, i) => {
    const name = `schedule part ${i + 1}`;
    if (!isInt(s.from) || s.from < 1) bad.push(`${name}: from must be a Rungs number`);
    if (i > 0 && !(s.from > book.schedule[i - 1].from)) bad.push(`${name}: must start after the part before it`);
    if (!isInt(s.count) || s.count < 1 || s.count > n) bad.push(`${name}: count must be 1 to ${n}`);
    if (!isInt(s.start) || s.start < 0 || s.start >= s.count) bad.push(`${name}: start must be 0 to count - 1`);
  });
  return bad;
}

const pad = (n) => String(n).padStart(2, '0');

// Child mode: one time zone (set by the parent through TZ), every day, printed as JSON.
if (args[0] === '--zone') {
  const book = JSON.parse(fs.readFileSync(args[1], 'utf8'));
  const Real = Date;
  let now = new Real();
  class FakeDate extends Real {
    constructor(...a) { if (a.length === 0) super(now.getTime()); else super(...a); }
    static now() { return now.getTime(); }
  }
  const api = load(FakeDate, book);
  const rows = [];
  for (let d = new Real(2026, 0, 10, 12); d <= new Real(2029, 11, 31, 12); d = new Real(d.getFullYear(), d.getMonth(), d.getDate() + 1, 12)) {
    now = new Real(d.getFullYear(), d.getMonth(), d.getDate(), 12, 0, 0);
    const number = api.getPuzzleNumber();
    const index = api.puzzleIndexForDay(number - 1);
    const p = api.PUZZLES[index];
    const seed = api.getDailySeed();
    const tiles = api.shuffleWithSeed(p.items, seed + index).map((it) => it.id).join('');
    const names = [p.stackName, ...p.decoys];
    const choices = api.shuffleWithSeed(names, seed + 3).map((n) => names.indexOf(n)).join('');
    const tutorial = api.shuffleWithSeed(api.TUTORIAL_PUZZLE.items, seed - 1).map((it) => it.id).join('');
    rows.push([`${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`, number, index, tiles, choices, tutorial]);
  }
  fs.writeSync(1, JSON.stringify(rows));  // synchronous: exit() would cut off an async pipe write
  process.exit(0);
}

let text = fs.readFileSync(source, 'utf8');
let book;
try { book = JSON.parse(text); } catch (e) { fail(`rungs/puzzles.json isn't valid JSON: ${e.message}`); }

// Today in UTC, as YYYY-MM-DD and as days from the launch day.
const utcToday = new Date(new Date().toISOString().slice(0, 10));
const dayString = (d) => d.toISOString().slice(0, 10);
const scheduled = () => book.schedule[book.schedule.length - 1].count;

if (args.includes('--schedule-new')) {
  const bad = problems(book);
  if (bad.length) fail(`fix rungs/puzzles.json first:\n  ${bad.join('\n  ')}`);
  const have = scheduled(), total = book.puzzles.length;
  if (total === have) fail(`every puzzle is already on the schedule (${total}). Add new ones at the end of "puzzles" first.`);
  // The highest Rungs number anywhere tomorrow is at most (UTC today + 1) - (2026-01-14) + 1, the 14th being the launch
  // day's local date west of UTC. One more than that is a day nobody has reached yet.
  const westLaunch = new Date(book.launch); westLaunch.setUTCDate(westLaunch.getUTCDate() - 1);
  const safe = Math.round((utcToday - westLaunch) / 86_400_000) + 3;
  const from = Math.max(safe, book.schedule[book.schedule.length - 1].from + 1);
  book.schedule.push({ from, start: have, count: total });
  text = layout(book);
  fs.writeFileSync(source, text);
  console.log(`scheduled puzzles ${have + 1}-${total}: they start on Rungs #${from}, then the rotation goes round all ${total}`);
}

{
  const bad = problems(book);
  if (bad.length) fail(`rungs/puzzles.json has problems:\n  ${bad.join('\n  ')}`);
  if (scheduled() < book.puzzles.length) {
    console.log(`note: puzzles ${scheduled() + 1}-${book.puzzles.length} aren't on the schedule yet, so they don't play. ` +
      'To start them: node rungs/tools/gen-puzzles.mjs --schedule-new');
  }
}

const tmp = path.join(fs.mkdtempSync(path.join((await import('node:os')).tmpdir(), 'rungs-')), 'puzzles.json');
fs.writeFileSync(tmp, text);
const zones = {};
for (const zone of ZONES) {
  zones[zone] = JSON.parse(execFileSync(process.execPath, [fileURLToPath(import.meta.url), '--zone', tmp],
    { env: { ...process.env, TZ: zone }, maxBuffer: 64 << 20 }).toString());
}
fs.rmSync(path.dirname(tmp), { recursive: true });
const fixture = JSON.stringify({
  note: 'Generated by rungs/tools/gen-puzzles.mjs by running the website\'s own functions on rungs/puzzles.json. Do not ' +
        'edit. Per time zone, each day: [date, puzzle number, puzzle index, tile ids in dealt order, ladder choices in ' +
        'shown order (0 = the answer, 1-3 = decoys), tutorial tile ids in dealt order].',
  zones,
}) + '\n';

const check = args.includes('--check');

// Days already played (and tomorrow, which some time zones have reached) must show the same puzzle, dealt the same
// way, as before: compared with the fixture and the apps' copy as they were. Every puzzle's tiles are ids 1-8, so the
// fixture alone can't tell two puzzles apart; the puzzle itself counts as the same when its name or at least 6 of its
// 8 words are unchanged, so fixing a word in place is fine and putting a different puzzle in a played slot is not.
const samePuzzle = (a, b) => !!a && !!b && (a.stackName === b.stackName ||
  a.items.filter((it) => b.items.some((x) => x.display === it.display)).length >= 6);
if (!check && !args.includes('--allow-past-change') && fs.existsSync(out.fixture) && fs.existsSync(out.puzzles)) {
  const old = JSON.parse(fs.readFileSync(out.fixture, 'utf8')).zones;
  const oldPuzzles = JSON.parse(fs.readFileSync(out.puzzles, 'utf8')).puzzles;
  const last = new Date(utcToday); last.setUTCDate(last.getUTCDate() + 1);
  const changed = [];
  for (const zone of ZONES) {
    const before = new Map((old[zone] || []).map((r) => [r[0], r]));
    for (const row of zones[zone]) {
      if (row[0] > dayString(last)) break;
      const was = before.get(row[0]);
      if (was && (JSON.stringify(was) !== JSON.stringify(row) || !samePuzzle(oldPuzzles[was[2]], book.puzzles[row[2]]))) {
        changed.push(`${zone} ${row[0]} (Rungs #${row[1]}): was "${oldPuzzles[was[2]]?.stackName}", ` +
          `would be "${book.puzzles[row[2]].stackName}"`);
      }
    }
  }
  if (changed.length) {
    fail(`this would change ${changed.length} day(s) already played or about to be, for example\n  ` +
      `${changed.slice(0, 5).join('\n  ')}\nNew puzzles go at the end of "puzzles" and start with --schedule-new; ` +
      'nothing was written. (--allow-past-change writes anyway.)');
  }
}

let bad = 0;
for (const [file, body] of [[out.puzzles, text], [out.fixture, fixture]]) {
  const rel = path.relative(process.cwd(), file);
  if (check) {
    const have = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
    if (have !== body) { console.error(`gen-puzzles: ${rel} is out of date with rungs/puzzles.json (run without --check)`); bad++; }
    else console.log(`ok ${rel}`);
  } else {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, body);
    console.log(`wrote ${rel}`);
  }
}
console.log(`${book.puzzles.length} puzzles, ${book.schedule.length} schedule part(s), ${ZONES.length} time zones, ${zones[ZONES[0]].length} days each`);
process.exit(bad ? 1 : 0);
