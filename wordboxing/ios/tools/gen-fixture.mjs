#!/usr/bin/env node
// Makes the iPhone app's word file and its parity fixture from the website's own game file, so the app and
// gameshelf.co/wordboxing can never disagree about the rules. Generated files are never edited by hand
// (servicehouse docs/services/phone-apps.md 1).
//
//   node wordboxing/ios/tools/gen-fixture.mjs           write App/App/wordboxing-words.json and App/AppTests/parity-fixture.json
//   node wordboxing/ios/tools/gen-fixture.mjs --check   make them again in memory; exit 1 if either differs from the file
//
// wordboxing-words.json: the accepted words (VALID_WORDS), the words a player may not pick as their secret word
// (BLOCKED_WORDS: slurs and crude words the other boxer would see) and letter points (LETTER_VALUES) as the site has them,
// plus the computer's word pool: the words that are both in Word Boxing's list and in Slate's everyday-word list
// (slate/index.html WORD_DATABASE), less the blocked ones, so the computer never picks an obscure or rude word.
//
// parity-fixture.json: the answers of the site's OWN functions, run here with a stand-in page:
//   scores     calculateWordScore for every accepted word
//   picks      validateWord (Beginner mode's word): the message under the boxes and whether Submit is on
//   plans      validatePlan (Advanced mode's three words) on made-up plans: its message and whether Submit is on
//   firstTurn  triggerBattleStart: which corner swings first for pairs of words
//   elo        calculateNewRating over a grid of ratings, results and games played
//   ranks      getRankTier
//   battles    setupBattleUI's free reveals and guessLetter's reveals, guess by guess
//
// database.rules.json (wordboxing/, a copy of the live rules): a .validate rule on each corner's word and planned
// words in games/, so the database itself refuses a blocked word, or anything but five capital letters, from a
// changed app or an old cached copy of the site. Only those two keys are written; the rest of the file is kept.
// Writing the file changes nothing live: a rules deploy does that (docs/health-check.md, "The rules file is shared").
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '../../index.html');
const slate = path.resolve(here, '../../../slate/index.html');
const out = {
  words: path.resolve(here, '../App/App/wordboxing-words.json'),
  fixture: path.resolve(here, '../App/AppTests/parity-fixture.json'),
  rules: path.resolve(here, '../../database.rules.json'),
};

const html = fs.readFileSync(site, 'utf8');
const slateHtml = fs.readFileSync(slate, 'utf8');

function grab(src, re, what) {
  const m = src.match(re);
  if (!m) { console.error(`gen-fixture: can't find ${what}`); process.exit(1); }
  return m[0];
}
const fn = (name) => grab(html, new RegExp(`function ${name}\\([\\s\\S]*?\\n        }\\n`), name);

// A stand-in page: every element accepts whatever the site's code does to it, and remembers text and disabled.
function fakeElement() {
  const el = {
    textContent: '', innerHTML: '', className: '', disabled: false, value: '', children: [], style: {}, dataset: {},
    classList: { add() {}, remove() {}, contains() { return false; }, toggle() {} },
    appendChild(c) { el.children.push(c); return c; }, cloneNode() { return fakeElement(); },
    querySelectorAll() { return []; }, querySelector() { return null; }, addEventListener() {}, focus() {},
  };
  return el;
}
const page = {};
const document = {
  getElementById(id) { return (page[id] ||= fakeElement()); },
  createElement() { return fakeElement(); },
  querySelectorAll() { return []; },
};

const code = [
  grab(html, /const VALID_WORDS = new Set\("[A-Z,]+"\.split\(','\)\);/, 'VALID_WORDS'),
  grab(html, /const BLOCKED_WORDS = new Set\("[A-Z,]+"\.split\(','\)\);/, 'BLOCKED_WORDS'),
  grab(html, /const LETTER_VALUES = \{[\s\S]*?\};/, 'LETTER_VALUES'),
  grab(html, /const ELO_K_FACTOR[\s\S]*?const STARTING_RATING = \d+;/, 'Elo constants'),
  grab(html, /const RANK_TIERS = \[[\s\S]*?\];/, 'RANK_TIERS'),
  fn('getRankTier'), fn('calculateExpectedScore'), fn('calculateNewRating'), fn('calculateWordScore'),
  fn('secretWordProblem'), fn('validateWord'), fn('validatePlan'), fn('triggerBattleStart'), fn('setupBattleUI'), fn('guessLetter'),
].join('\n');

const quiet = { log() {}, warn() {}, error() {} };
const api = new Function('document', 'console', `
let gameState = {};
let gameRef = null;
let planned = ['', '', ''];
let entered = '';
function getPlannedWords() { return planned; }
function getEnteredWord() { return entered; }
function updateRevealedCount() {} function setupKeyboard() {} function setupSolveInput() {} function updateBattleStatus() {}
function showMessage() {} function endTurn() {}
const SoundManager = { letterFound() {}, letterMiss() {} };
${code}
return {
  VALID_WORDS: [...VALID_WORDS], BLOCKED_WORDS: [...BLOCKED_WORDS], LETTER_VALUES,
  pick(word) {
    entered = word;
    validateWord();
    return [document.getElementById('word-status').textContent, document.getElementById('submit-word-btn').disabled];
  }, calculateWordScore, calculateNewRating, getRankTier,
  plan(words) {
    planned = words;
    validatePlan();
    return [document.getElementById('plan-status').textContent, document.getElementById('submit-plan-btn').disabled];
  },
  firstTurn(red, blue) {
    let wrote = null;
    gameRef = { update(v) { wrote = v; } };
    triggerBattleStart({ red: { score: calculateWordScore(red) }, blue: { score: calculateWordScore(blue) } });
    return wrote.currentTurn;
  },
  battle(myWord, opponentWord, guesses) {
    gameState = { myWord, opponentWord, myRevealed: [false, false, false, false, false],
      opponentRevealed: [false, false, false, false, false], myGuessedLetters: new Set(), isMyTurn: true };
    setupBattleUI();
    const steps = [[gameState.myRevealed.map(Number).join(''), gameState.opponentRevealed.map(Number).join('')]];
    for (const g of guesses) {
      gameState.isMyTurn = true;
      guessLetter(g);
      steps.push(gameState.myRevealed.map(Number).join(''));
    }
    return steps;
  },
};`)(document, quiet);

const slateWords = new Function(`${grab(slateHtml, /const WORD_DATABASE = \[[\s\S]*?\];/, 'Slate WORD_DATABASE')}
return WORD_DATABASE;`)();

const valid = api.VALID_WORDS;
const validSet = new Set(valid);
const blocked = [...api.BLOCKED_WORDS].sort();
const blockedSet = new Set(blocked);
const bot = [...new Set(slateWords)].filter((w) => validSet.has(w) && !blockedSet.has(w)).sort();
if (valid.length < 4000 || bot.length < 400 || blocked.length < 30) {
  console.error(`gen-fixture: lists look wrong (${valid.length} valid, ${blocked.length} blocked, ${bot.length} for the computer)`);
  process.exit(1);
}
const strays = blocked.filter((w) => !validSet.has(w));
if (strays.length) {
  console.error(`gen-fixture: BLOCKED_WORDS has words that aren't in VALID_WORDS (a typo?): ${strays.join(', ')}`);
  process.exit(1);
}

// A fixed pseudo-random stream, so the fixture is the same on every run.
let seed = 20261209;
const rand = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
const pick = (list) => list[Math.floor(rand() * list.length)];
const junk = () => Array.from({ length: 5 }, () => String.fromCharCode(65 + Math.floor(rand() * 26))).join('');

const plans = [];
for (let i = 0; i < 600; i++) {
  const words = [0, 1, 2].map(() => {
    const r = rand();
    if (r < 0.06) return junk();                       // not a word
    if (r < 0.10) return pick(valid).slice(0, 3 + Math.floor(rand() * 2)); // not finished
    return pick(r < 0.55 ? bot : valid);
  });
  plans.push([words, ...api.plan(words)]);
}
// Plans built to pass: three words with no letter in common.
for (let i = 0, made = 0; i < 20000 && made < 120; i++) {
  const words = [pick(bot), pick(valid), pick(valid)];
  const sets = words.map((w) => new Set(w));
  if ([...sets[0]].some((c) => sets[1].has(c) || sets[2].has(c)) || [...sets[1]].some((c) => sets[2].has(c))) continue;
  plans.push([words, ...api.plan(words)]);
  made++;
}

// Plans with a blocked word in each place, alone and alongside other problems.
for (let i = 0; i < blocked.length; i++) {
  const words = [pick(bot), pick(valid), pick(valid)];
  words[i % 3] = blocked[i];
  if (i % 4 === 1) words[(i + 1) % 3] = junk();
  if (i % 4 === 2) words[(i + 1) % 3] = pick(blocked);
  if (i % 4 === 3) words[(i + 2) % 3] = pick(valid).slice(0, 4);
  plans.push([words, ...api.plan(words)]);
}

// Beginner's word: every blocked word, everyday and other words, non-words and unfinished words.
const picks = [];
for (const w of [...blocked, ...Array.from({ length: 60 }, () => pick(bot)), ...Array.from({ length: 60 }, () => pick(valid)),
  ...Array.from({ length: 30 }, junk), ...Array.from({ length: 10 }, () => pick(valid).slice(0, 1 + Math.floor(rand() * 4))), '']) {
  picks.push([w, ...api.pick(w)]);
}

const firstTurn = [];
for (let i = 0; i < 800; i++) {
  const a = pick(valid), b = i % 9 === 0 ? a : pick(valid);
  firstTurn.push([a, b, api.firstTurn(a, b)]);
}

const elo = [];
for (const my of [100, 640, 990, 1200, 1234, 1399, 1600, 2210]) {
  for (const opp of [100, 800, 1150, 1200, 1265, 1500, 2400]) {
    for (const won of [true, false]) {
      for (const games of [0, 9, 10, 57]) elo.push([my, opp, won, games, api.calculateNewRating(my, opp, won, games)]);
    }
  }
}

const ranks = [0, 500, 999, 1000, 1199, 1200, 1399, 1400, 1599, 1600, 3000].map((r) => [r, api.getRankTier(r).name]);

const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
// Battles are between secret words, and a blocked word can't be one.
const pickable = valid.filter((w) => !blockedSet.has(w));
const battles = [];
for (let i = 0; i < 400; i++) {
  const mine = pick(i % 2 ? bot : pickable), theirs = pick(i % 3 ? bot : pickable);
  const guesses = [];
  for (let n = 0; n < 4 + Math.floor(rand() * 8); n++) {
    const c = rand() < 0.5 ? pick([...theirs]) : pick([...letters]);
    if (!guesses.includes(c)) guesses.push(c);
  }
  battles.push([mine, theirs, guesses.join(''), api.battle(mine, theirs, guesses)]);
}

const scores = Object.fromEntries(valid.map((w) => [w, api.calculateWordScore(w)]));

// The database rule. Every client writes a corner's word as '' (a new round) or five capital letters, and the
// Advanced plan as three of those, so the rule allows exactly that, less the blocked words.
const blockedRe = `/^(${blocked.join('|')})$/`;
const wordRule = `newData.isString() && newData.val().matches(/^([A-Z][A-Z][A-Z][A-Z][A-Z])?$/) && !newData.val().matches(${blockedRe})`;
for (const w of [...blocked, ...valid.slice(0, 50), '', 'whore', 'CRANE ']) {
  // The pattern, run here, must agree with secretWordProblem on real words (the database's regex is a subset of JS's).
  const allowed = /^([A-Z][A-Z][A-Z][A-Z][A-Z])?$/.test(w) && !new RegExp(blockedRe.slice(1, -1)).test(w);
  const expected = w === '' || (validSet.has(w) && !blockedSet.has(w));
  if (allowed !== expected) { console.error(`gen-fixture: the database rule and the website disagree on "${w}"`); process.exit(1); }
}
const rules = JSON.parse(fs.readFileSync(out.rules, 'utf8'));
const corners = rules.rules?.games?.$gameId;
if (!corners) { console.error('gen-fixture: database.rules.json has no games/$gameId'); process.exit(1); }
for (const side of ['red', 'blue']) {
  corners[side] = { ...(corners[side] || {}), word: { '.validate': wordRule }, plannedWords: { $i: { '.validate': wordRule } } };
}

const files = {
  words: JSON.stringify({
    note: 'Generated by wordboxing/ios/tools/gen-fixture.mjs from wordboxing/index.html (and Slate\'s everyday words). Do not edit.',
    values: api.LETTER_VALUES, valid, blocked, bot,
  }) + '\n',
  fixture: JSON.stringify({
    note: 'Generated by wordboxing/ios/tools/gen-fixture.mjs by running the website\'s own functions. Do not edit.',
    scores, picks, plans, firstTurn, elo, ranks, battles,
  }) + '\n',
  rules: JSON.stringify(rules, null, 2) + '\n',
};

if (process.argv.includes('--check')) {
  let drift = false;
  for (const [k, text] of Object.entries(files)) {
    const now = fs.existsSync(out[k]) ? fs.readFileSync(out[k], 'utf8') : '';
    if (now !== text) { console.error(`gen-fixture: ${path.relative(process.cwd(), out[k])} is out of date with the website: run node wordboxing/ios/tools/gen-fixture.mjs`); drift = true; }
  }
  if (drift) process.exit(1);
  console.log('gen-fixture: the app matches the website');
} else {
  for (const [k, text] of Object.entries(files)) fs.writeFileSync(out[k], text);
  console.log(`gen-fixture: ${valid.length} words, ${blocked.length} blocked, ${bot.length} for the computer; ${picks.length} picks, ${plans.length} plans, ${firstTurn.length} first turns, ${elo.length} ratings, ${battles.length} battles`);
}
