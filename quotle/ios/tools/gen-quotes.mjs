#!/usr/bin/env node
// Makes the iPhone app's quote data from the website's own game file, so the app and gameshelf.co/quotle can never
// disagree about a day's quote. Generated files are never edited by hand (servicehouse docs/services/phone-apps.md 1).
//
//   node quotle/ios/tools/gen-quotes.mjs                 rewrite the data file and the fixture (keeps the feed copy)
//   node quotle/ios/tools/gen-quotes.mjs --refresh-feed  also fetch quotle.info's schedule feed fresh into the app's copy
//   node quotle/ios/tools/gen-quotes.mjs --check         make them again in memory; exit 1 if either differs from the file
//
// App/App/quotle-data.json:
//   builtIn   the site's own quote list (allQuotes, verified only, in file order): what the site plays without a feed
//   feed      a copy of https://quotle.info/data/game/feed.json, the schedule the site reads. The app fetches it fresh
//             when online, so this copy only matters with no connection. Past days and the next 60 are locked there.
//   contexts  the site's built-in "historical context" per author, shown after a game when quotle.info's story can't be had
// App/AppTests/parity-fixture.json: for every day from Quotle's launch (2026-01-26) to 2032-06-30, in two time zones,
//   the quote the site plays with this feed and with none, computed by running the site's OWN schedule functions.
//   The time zones matter: the site's old rule (days before 2026-10-12) counts days with floor(), which runs a day
//   behind during daylight saving, and the app must do the same.
import fs from 'node:fs';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '../../index.html');
const out = {
  data: path.resolve(here, '../App/App/quotle-data.json'),
  fixture: path.resolve(here, '../App/AppTests/parity-fixture.json'),
};
const FEED_URL = 'https://quotle.info/data/game/feed.json';
const ZONES = ['America/New_York', 'Australia/Sydney'];
const FIRST = [2026, 0, 26];
const LAST = [2032, 5, 30];

const html = fs.readFileSync(site, 'utf8');
function grab(re, what) {
  const m = html.match(re);
  if (!m) { console.error(`gen-quotes: can't find ${what} in quotle/index.html`); process.exit(1); }
  return m[0];
}
const fn = (name) => grab(new RegExp(`function ${name}\\([\\s\\S]*?\\n        }\\n`), name);
const konst = (name) => grab(new RegExp(`const ${name} = [^\\n]*;`), name);

// The site's own code, run as written.
const code = [
  grab(/const allQuotes = \[[\s\S]*?\n\s*\}\];/, 'allQuotes'),
  'const quotes = allQuotes.filter(q => q.verified);',
  'const BASE_QUOTE_COUNT = quotes.length;',
  'const authors = [...new Set(quotes.map(q => q.author))].sort();',
  konst('LAUNCH_DATE'), konst('SPREAD_FROM'), konst('SPREAD_FROM_POSITION'), konst('AUTHOR_GAP'),
  'let spreadPlan = null;',
  konst('FEED_FROM'),
  'let gameFeed = null;',
  'const feedPosition = new Map();',
  fn('legacyQuoteIndex'), fn('calendarDaysBetween'), fn('spreadOrder'), fn('applyGameFeed'),
  fn('feedQuoteIndexForDate'), fn('quoteIndexForDate'),
  // Only the authors the site wrote a context for; its generic paragraph isn't worth carrying.
  fn('generateHistoricalContext').replace("return contexts[author] || contexts['default'];", 'return contexts[author] || null;'),
].join('\n');
const make = () => new Function(`${code}
return { allQuotes, quotes, authors, applyGameFeed, quoteIndexForDate, generateHistoricalContext };`)();

// --- the child: one time zone, prints its days -------------------------------------------------------------------
if (process.argv[2] === '--zone') {
  const feed = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
  const withFeed = make(), noFeed = make();
  if (!withFeed.applyGameFeed(feed)) { console.error('gen-quotes: the feed was refused'); process.exit(1); }
  const pad = (n) => String(n).padStart(2, '0');
  const days = [];
  for (let d = new Date(...FIRST); d <= new Date(...LAST); d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)) {
    const a = withFeed.quotes[withFeed.quoteIndexForDate(d)];
    const b = noFeed.quotes[noFeed.quoteIndexForDate(d)];
    days.push([`${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`, a.index, b.index]);
  }
  process.stdout.write(JSON.stringify(days));
  process.exit(0);
}

// --- the parent ---------------------------------------------------------------------------------------------------
const check = process.argv.includes('--check');
let feed;
if (process.argv.includes('--refresh-feed')) {
  const r = await fetch(FEED_URL, { cache: 'no-store' });
  if (!r.ok) { console.error(`gen-quotes: ${FEED_URL} answered ${r.status}`); process.exit(1); }
  feed = await r.json();
} else {
  if (!fs.existsSync(out.data)) { console.error('gen-quotes: no feed copy yet; run with --refresh-feed'); process.exit(1); }
  feed = JSON.parse(fs.readFileSync(out.data, 'utf8')).feed;
}
if (!feed || feed.version !== 1 || !Array.isArray(feed.quotes) || !Array.isArray(feed.days) || !feed.from) {
  console.error('gen-quotes: the feed is not the shape the site reads (version 1, from, days, quotes)');
  process.exit(1);
}

const api = make();
const builtIn = api.quotes.map((q) => {
  const o = {};
  for (const k of ['index', 'text', 'author', 'gender', 'category', 'period', 'difficulty', 'hint', 'location', 'year']) {
    if (q[k] != null) o[k] = q[k];
  }
  return o;
});
if (builtIn.length < 250) { console.error(`gen-quotes: only ${builtIn.length} verified quotes; the list looks wrong`); process.exit(1); }

const everyone = new Map();
for (const q of [...api.quotes, ...feed.quotes]) if (!everyone.has(q.author)) everyone.set(q.author, q);
const contexts = {};
for (const [author, q] of [...everyone].sort((a, b) => a[0].localeCompare(b[0]))) {
  const c = api.generateHistoricalContext(q);
  if (c) contexts[author] = c;
}

const data = JSON.stringify({
  note: 'Generated by quotle/ios/tools/gen-quotes.mjs from quotle/index.html and quotle.info\'s game feed. Do not edit.',
  builtIn, feed, contexts,
}) + '\n';

const tmp = path.join(fs.mkdtempSync(path.join(process.env.TMPDIR || '/tmp', 'gen-quotes-')), 'feed.json');
fs.writeFileSync(tmp, JSON.stringify(feed));
const zones = {};
for (const tz of ZONES) {
  zones[tz] = JSON.parse(execFileSync(process.execPath, [fileURLToPath(import.meta.url), '--zone', tmp], {
    env: { ...process.env, TZ: tz }, maxBuffer: 64 << 20, encoding: 'utf8' }));
}
fs.rmSync(path.dirname(tmp), { recursive: true, force: true });
const fixture = JSON.stringify({
  note: 'Generated by quotle/ios/tools/gen-quotes.mjs by running the website\'s own schedule functions. Do not edit. ' +
        'Per time zone, each day: [date, the quote number played with the feed in quotle-data.json, the quote number played with no feed].',
  feedFrom: feed.from, feedDays: feed.days.length, zones,
}) + '\n';

let bad = 0;
for (const [file, body] of [[out.data, data], [out.fixture, fixture]]) {
  const rel = path.relative(process.cwd(), file);
  if (check) {
    const have = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
    if (have !== body) { console.error(`gen-quotes: ${rel} is out of date with quotle/index.html (run without --check)`); bad++; }
    else console.log(`ok ${rel}`);
  } else {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, body);
    console.log(`wrote ${rel} (${(body.length / 1024).toFixed(0)} KB)`);
  }
}
if (!check) console.log(`${builtIn.length} built-in quotes, feed of ${feed.quotes.length} quotes and ${feed.days.length} days from ${feed.from} (locked through ${feed.lockedThrough}), ${Object.keys(contexts).length} author contexts`);
process.exit(bad ? 1 : 0);
