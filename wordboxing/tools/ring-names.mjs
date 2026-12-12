#!/usr/bin/env node
// Ring names: online Word Boxing never takes a typed name. The game gives each player an adjective, an animal and a
// number ("Swift Fox 42") from fixed lists. The website (wordboxing/index.html, between RING-NAMES-BEGIN and
// RING-NAMES-END) is the source of truth; this tool keeps everything else in step with it.
//
//   node wordboxing/tools/ring-names.mjs          write the iPhone test fixture and the database rule
//   node wordboxing/tools/ring-names.mjs --check  change nothing; exit 1 if anything has drifted
//
// It checks, and in write mode makes:
//   ios/App/AppTests/ring-names-fixture.json  the lists, and the website's own answers: names given to sample ids,
//                                             names it accepts and refuses (RingNamesTests checks the app against it)
//   database.rules.json                       a .validate rule on every name other players can read (leaderboard,
//                                             lobby, the two corners of a game) that accepts only a given name, and
//                                             refuses any photo URL there
// It only checks:
//   ios/App/App/Online/RingNames.swift        the app's lists equal the website's
//   no client takes a typed name for online play: no prompt() for a name on the website, and no text field in the
//   app's online screens except the five-letter game code (Pass & Play's corner names stay on the phone)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const files = {
  site: path.join(root, 'index.html'),
  swift: path.join(root, 'ios/App/App/Online/RingNames.swift'),
  onlineViews: path.join(root, 'ios/App/App/Views/OnlineViews.swift'),
  onlineDir: path.join(root, 'ios/App/App/Online'),
  fixture: path.join(root, 'ios/App/AppTests/ring-names-fixture.json'),
  rules: path.join(root, 'database.rules.json'),
};
const check = process.argv.includes('--check');
const problems = [];

// The website's own code, run here.
const html = fs.readFileSync(files.site, 'utf8');
const block = html.match(/\/\/ RING-NAMES-BEGIN([\s\S]*?)\/\/ RING-NAMES-END/);
if (!block) { console.error('ring-names: no RING-NAMES-BEGIN ... RING-NAMES-END block in index.html'); process.exit(1); }
const web = new Function(`${block[1]}; return { RING_ADJECTIVES, RING_ANIMALS, RING_NUMBERS, ringNameHash, ringNameFor, isRingName, shownName, randomRingName };`)();

// Sanity of the lists themselves.
const words = [...web.RING_ADJECTIVES, ...web.RING_ANIMALS];
if (new Set(web.RING_ADJECTIVES).size !== web.RING_ADJECTIVES.length) problems.push('an adjective is listed twice');
if (new Set(web.RING_ANIMALS).size !== web.RING_ANIMALS.length) problems.push('an animal is listed twice');
for (const w of words) if (!/^[A-Z][a-z]+$/.test(w)) problems.push(`"${w}" is not one capitalised word of plain letters`);
const longest = Math.max(...web.RING_ADJECTIVES.map(w => w.length)) + Math.max(...web.RING_ANIMALS.map(w => w.length)) + 4;
if (longest > 20) problems.push(`the longest name is ${longest} characters; the screens allow 20`);
for (const n of [14, 18, 69, 88]) if (web.RING_NUMBERS.includes(n)) problems.push(`${n} must not be a ring number`);

// The fixture: the website's answers for the app to match.
const sampleIds = [
  '', 'a', 'abc', 'ios_0123456789abcdef', 'dev_1733851234567_x7k2p9q',
  'Xk3pQ9vL2mN8rT5wY1zA4bC6dE7f', 'yJ0fW2hK4lM6nP8qR0sT2uV4wX6y', 'GUEST', 'ünïcödé-ring',
];
for (let i = 0; i < 40; i++) sampleIds.push(`uid${i}_${(i * 7919).toString(36)}`);
const given = sampleIds.map(id => ({ id, hash: web.ringNameHash(id), name: web.ringNameFor(id) }));
const accepted = ['Swift Fox 42', 'Agile Alpaca 1', 'Zippy Zebra 99', 'Fearless Flamingo 87', ...given.slice(0, 5).map(g => g.name)];
const refused = [
  '', 'Player', 'Guest', 'Waiting...', 'swift fox 42', 'Swift Fox', 'Swift Fox 0', 'Swift Fox 042', 'Swift Fox 100',
  'Swift Fox 14', 'Swift Fox 18', 'Swift Fox 69', 'Swift Fox 88', 'Swift  Fox 42', ' Swift Fox 42', 'Swift Fox 42 ',
  'Swift Fox 4a', 'Fox Swift 42', 'Swift Dragon 42', 'Spicy Fox 42', 'Swift Fox 42 extra', 'Swift\tFox 42',
];
for (const n of accepted) if (!web.isRingName(n)) problems.push(`the website refuses "${n}"`);
for (const n of refused) if (web.isRingName(n)) problems.push(`the website accepts "${n}"`);
for (const g of given) if (!web.isRingName(g.name)) problems.push(`the website refuses its own name "${g.name}"`);
const fixture = {
  note: 'Made by wordboxing/tools/ring-names.mjs from wordboxing/index.html. Do not edit by hand.',
  adjectives: web.RING_ADJECTIVES, animals: web.RING_ANIMALS, numbers: web.RING_NUMBERS,
  given, accepted, refused,
};
const fixtureText = JSON.stringify(fixture, null, 2) + '\n';

// The database rule: only a given name where other players can read it.
const nameRe = `/^(${web.RING_ADJECTIVES.join('|')}) (${web.RING_ANIMALS.join('|')}) (${web.RING_NUMBERS.join('|')})$/`;
for (const n of [...accepted, ...refused]) {
  // The same pattern, run here, must agree with the website's check (the database supports | ( ) ? and anchors).
  if (new RegExp(nameRe.slice(1, -1)).test(n) !== web.isRingName(n)) problems.push(`the rule's pattern and the website disagree on "${n}"`);
}
const nameRule = `newData.isString() && newData.val().matches(${nameRe})`;
const seatRule = `newData.isString() && (newData.val() === 'Waiting...' || newData.val().matches(${nameRe}))`;
const noPhoto = { '.validate': false };
const rulesText = fs.readFileSync(files.rules, 'utf8');
const rules = JSON.parse(rulesText);
const r = rules.rules;
r.leaderboard.$uid = { ...r.leaderboard.$uid, displayName: { '.validate': nameRule }, photoURL: noPhoto };
r.lobby.$gameCode = { ...(r.lobby.$gameCode || {}), hostName: { '.validate': nameRule }, hostPhotoURL: noPhoto };
const seat = (old) => ({ ...(old || {}), displayName: { '.validate': seatRule }, photoURL: noPhoto });
r.games.$gameId = { ...(r.games.$gameId || {}), red: seat(r.games.$gameId?.red), blue: seat(r.games.$gameId?.blue) };
const newRulesText = JSON.stringify(rules, null, 2) + '\n';

// The app's lists must be the website's.
const swift = fs.readFileSync(files.swift, 'utf8');
const swiftList = (name) => {
  const m = swift.match(new RegExp(`static let ${name}(?::[^=]+)? = \\[([\\s\\S]*?)\\]`));
  return m ? [...m[1].matchAll(/"([^"]*)"/g)].map(x => x[1]) : null;
};
if (JSON.stringify(swiftList('adjectives')) !== JSON.stringify(web.RING_ADJECTIVES)) problems.push('RingNames.swift adjectives differ from the website');
if (JSON.stringify(swiftList('animals')) !== JSON.stringify(web.RING_ANIMALS)) problems.push('RingNames.swift animals differ from the website');
if (!/excluded(?::[^=]+)?\s*=\s*\[14, 18, 69, 88\]/.test(swift)) problems.push('RingNames.swift must leave out 14, 18, 69 and 88');

// No typed names anywhere online.
if (/prompt\([^)]*name/i.test(html)) problems.push('index.html still prompts for a name');
if (/<input[^>]*(nick|ring-?name|display-?name)/i.test(html)) problems.push('index.html has a name input');
const views = fs.readFileSync(files.onlineViews, 'utf8');
const fields = [...views.matchAll(/(TextField|SecureField|TextEditor)\(\s*"?([^",)]*)/g)].map(m => m[2]);
if (fields.some(f => f !== 'CODE')) problems.push(`OnlineViews.swift has a text field other than the game code: ${fields.join(', ')}`);
for (const f of fs.readdirSync(files.onlineDir)) {
  const src = fs.readFileSync(path.join(files.onlineDir, f), 'utf8');
  if (/TextField|TextEditor/.test(src)) problems.push(`Online/${f} has a text field`);
}

// Write or compare.
const outputs = [[files.fixture, fixtureText], [files.rules, newRulesText]];
for (const [file, text] of outputs) {
  const now = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : '';
  if (now === text) continue;
  if (check) problems.push(`${path.relative(root, file)} is out of date: run node wordboxing/tools/ring-names.mjs`);
  else { fs.writeFileSync(file, text); console.log(`wrote ${path.relative(root, file)}`); }
}

const total = web.RING_ADJECTIVES.length * web.RING_ANIMALS.length * web.RING_NUMBERS.length;
console.log(`${web.RING_ADJECTIVES.length} adjectives x ${web.RING_ANIMALS.length} animals x ${web.RING_NUMBERS.length} numbers = ${total.toLocaleString('en-US')} ring names, longest ${longest} characters`);
if (problems.length) { for (const p of problems) console.error(`ring-names: ${p}`); process.exit(1); }
console.log(check ? 'ring-names: everything matches the website' : 'ring-names: done');
