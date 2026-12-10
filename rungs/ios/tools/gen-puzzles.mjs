#!/usr/bin/env node
// Makes the iPhone app's puzzle files from the website's own game file, so the app and gameshelf.co/rungs can never
// disagree about a day's puzzle. Generated files are never edited by hand (servicehouse docs/services/phone-apps.md 1).
//
//   node rungs/ios/tools/gen-puzzles.mjs           write App/App/rungs-puzzles.json and App/AppTests/parity-fixture.json
//   node rungs/ios/tools/gen-puzzles.mjs --check   make them again in memory; exit 1 if either differs from the file
//
// rungs-puzzles.json: the puzzle list (PUZZLES), the tutorial puzzle and the schedule's constants, as the site has them.
// parity-fixture.json: for every day from 2026-01-10 to 2029-12-31, in several time zones, the puzzle number, which
// puzzle plays, the order its 8 tiles are dealt and the order of the ladder question's 4 choices, computed by running
// the site's OWN functions with the clock set to that day. The app's tests must match every day in every zone.
//
// Why time zones: the site counts days from `new Date('2026-01-15')`, which is midnight UTC, then moves it to local
// midnight. So the count depends on the zone, and in zones with daylight saving it repeats a puzzle the day after
// the clocks spring forward and skips one the day after they fall back. The app copies that exactly, so a player sees
// the same puzzle on the website and in the app on the same phone.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '../../index.html');
const out = {
  puzzles: path.resolve(here, '../App/App/rungs-puzzles.json'),
  fixture: path.resolve(here, '../App/AppTests/parity-fixture.json'),
};
const ZONES = ['America/New_York', 'America/Los_Angeles', 'Europe/London', 'Australia/Sydney', 'Asia/Tokyo'];

const html = fs.readFileSync(site, 'utf8');

function grab(re, what) {
  const m = html.match(re);
  if (!m) { console.error(`gen-puzzles: can't find ${what} in rungs/index.html`); process.exit(1); }
  return m[0];
}

// The site's own code, run as written. `Date` is swapped for one whose "now" is the day being computed.
const code = [
  grab(/const TUTORIAL_PUZZLE = \{[\s\S]*?\n        \};/, 'TUTORIAL_PUZZLE'),
  grab(/const PUZZLES = \[[\s\S]*?\n        \];/, 'PUZZLES'),
  grab(/function getDailySeed\(\)[\s\S]*?\n        }\n/, 'getDailySeed'),
  grab(/function getPuzzleNumber\(\)[\s\S]*?\n        }\n/, 'getPuzzleNumber'),
  grab(/const LAUNCH_DATE = new Date\('[0-9-]+'\);/, 'LAUNCH_DATE'),
  grab(/const SCHEDULE_ANCHOR_DAY = \d+;/, 'SCHEDULE_ANCHOR_DAY'),
  grab(/const PRACTICE_START = new Date\(\d+, \d+, \d+\);/, 'PRACTICE_START'),
  grab(/function puzzleIndexForDay\(day\)[\s\S]*?\n        }\n/, 'puzzleIndexForDay'),
  grab(/function shuffleWithSeed\(array, seed\)[\s\S]*?\n        }\n/, 'shuffleWithSeed'),
].join('\n');
const launchText = grab(/const LAUNCH_DATE = new Date\('[0-9-]+'\);/, 'LAUNCH_DATE').match(/'([0-9-]+)'/)[1];
const practiceText = grab(/const PRACTICE_START = new Date\(\d+, \d+, \d+\);/, 'PRACTICE_START').match(/\((\d+), (\d+), (\d+)\)/);

function load(FakeDate) {
  return new Function('Date', `${code}
return { TUTORIAL_PUZZLE, PUZZLES, SCHEDULE_ANCHOR_DAY, getDailySeed, getPuzzleNumber, puzzleIndexForDay, shuffleWithSeed };`)(FakeDate);
}

const pad = (n) => String(n).padStart(2, '0');

// Child mode: one time zone (set by the parent through TZ), every day, printed as JSON.
if (process.argv[2] === '--zone') {
  const Real = Date;
  let now = new Real();
  class FakeDate extends Real {
    constructor(...a) { if (a.length === 0) super(now.getTime()); else super(...a); }
    static now() { return now.getTime(); }
  }
  const api = load(FakeDate);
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

const api = load(Date);
if (api.PUZZLES.length < 30 || !api.PUZZLES.every((p) => p.items.length === 8 && p.pairs.length === 4 && p.order.length === 4)) {
  console.error(`gen-puzzles: the puzzle list looks wrong (${api.PUZZLES.length} puzzles)`);
  process.exit(1);
}

const puzzles = JSON.stringify({
  note: 'Generated by rungs/ios/tools/gen-puzzles.mjs from rungs/index.html. Do not edit.',
  launch: launchText,
  anchorDay: api.SCHEDULE_ANCHOR_DAY,
  practiceStart: `${practiceText[1]}-${pad(Number(practiceText[2]) + 1)}-${pad(practiceText[3])}`,
  tutorial: api.TUTORIAL_PUZZLE,
  puzzles: api.PUZZLES,
}) + '\n';

const zones = {};
for (const zone of ZONES) {
  zones[zone] = JSON.parse(execFileSync(process.execPath, [fileURLToPath(import.meta.url), '--zone'],
    { env: { ...process.env, TZ: zone }, maxBuffer: 64 << 20 }).toString());
}
const fixture = JSON.stringify({
  note: 'Generated by rungs/ios/tools/gen-puzzles.mjs by running the website\'s own functions. Do not edit. ' +
        'Per time zone, each day: [date, puzzle number, puzzle index, tile ids in dealt order, ladder choices in shown ' +
        'order (0 = the answer, 1-3 = decoys), tutorial tile ids in dealt order].',
  zones,
}) + '\n';

const check = process.argv.includes('--check');
let bad = 0;
for (const [file, body] of [[out.puzzles, puzzles], [out.fixture, fixture]]) {
  const rel = path.relative(process.cwd(), file);
  if (check) {
    const have = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
    if (have !== body) { console.error(`gen-puzzles: ${rel} is out of date with rungs/index.html (run without --check)`); bad++; }
    else console.log(`ok ${rel}`);
  } else {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, body);
    console.log(`wrote ${rel}`);
  }
}
console.log(`${api.PUZZLES.length} puzzles, ${ZONES.length} time zones, ${zones[ZONES[0]].length} days each`);
process.exit(bad ? 1 : 0);
