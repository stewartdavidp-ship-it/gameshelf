#!/usr/bin/env node
// Makes the iPhone app's word file and its parity fixture from the website's own game file, so the app and
// gameshelf.co/wordboxing can never disagree about the rules. Generated files are never edited by hand
// (servicehouse docs/services/phone-apps.md 1).
//
//   node wordboxing/ios/tools/gen-fixture.mjs           write App/App/wordboxing-words.json and App/AppTests/parity-fixture.json
//   node wordboxing/ios/tools/gen-fixture.mjs --check   make them again in memory; exit 1 if either differs from the file
//
// wordboxing-words.json: the accepted words (VALID_WORDS) and letter points (LETTER_VALUES) as the site has them, plus the
// computer's word pool: the words that are both in Word Boxing's list and in Slate's everyday-word list (slate/index.html
// WORD_DATABASE), so the computer never picks an obscure or rude word.
//
// parity-fixture.json: the answers of the site's OWN functions, run here with a stand-in page:
//   scores     calculateWordScore for every accepted word
//   plans      validatePlan (Advanced mode's three words) on made-up plans: its message and whether Submit is on
//   firstTurn  triggerBattleStart: which corner swings first for pairs of words
//   elo        calculateNewRating over a grid of ratings, results and games played
//   ranks      getRankTier
//   battles    setupBattleUI's free reveals and guessLetter's reveals, guess by guess
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const site = path.resolve(here, '../../index.html');
const slate = path.resolve(here, '../../../slate/index.html');
const out = {
  words: path.resolve(here, '../App/App/wordboxing-words.json'),
  fixture: path.resolve(here, '../App/AppTests/parity-fixture.json'),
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
  grab(html, /const LETTER_VALUES = \{[\s\S]*?\};/, 'LETTER_VALUES'),
  grab(html, /const ELO_K_FACTOR[\s\S]*?const STARTING_RATING = \d+;/, 'Elo constants'),
  grab(html, /const RANK_TIERS = \[[\s\S]*?\];/, 'RANK_TIERS'),
  fn('getRankTier'), fn('calculateExpectedScore'), fn('calculateNewRating'), fn('calculateWordScore'),
  fn('validatePlan'), fn('triggerBattleStart'), fn('setupBattleUI'), fn('guessLetter'),
].join('\n');

const quiet = { log() {}, warn() {}, error() {} };
const api = new Function('document', 'console', `
let gameState = {};
let gameRef = null;
let planned = ['', '', ''];
function getPlannedWords() { return planned; }
function updateRevealedCount() {} function setupKeyboard() {} function setupSolveInput() {} function updateBattleStatus() {}
function showMessage() {} function endTurn() {}
const SoundManager = { letterFound() {}, letterMiss() {} };
${code}
return {
  VALID_WORDS: [...VALID_WORDS], LETTER_VALUES, calculateWordScore, calculateNewRating, getRankTier,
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
const bot = [...new Set(slateWords)].filter((w) => validSet.has(w)).sort();
if (valid.length < 4000 || bot.length < 400) {
  console.error(`gen-fixture: lists look wrong (${valid.length} valid, ${bot.length} for the computer)`);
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
const battles = [];
for (let i = 0; i < 400; i++) {
  const mine = pick(i % 2 ? bot : valid), theirs = pick(i % 3 ? bot : valid);
  const guesses = [];
  for (let n = 0; n < 4 + Math.floor(rand() * 8); n++) {
    const c = rand() < 0.5 ? pick([...theirs]) : pick([...letters]);
    if (!guesses.includes(c)) guesses.push(c);
  }
  battles.push([mine, theirs, guesses.join(''), api.battle(mine, theirs, guesses)]);
}

const scores = Object.fromEntries(valid.map((w) => [w, api.calculateWordScore(w)]));

const files = {
  words: JSON.stringify({
    note: 'Generated by wordboxing/ios/tools/gen-fixture.mjs from wordboxing/index.html (and Slate\'s everyday words). Do not edit.',
    values: api.LETTER_VALUES, valid, bot,
  }) + '\n',
  fixture: JSON.stringify({
    note: 'Generated by wordboxing/ios/tools/gen-fixture.mjs by running the website\'s own functions. Do not edit.',
    scores, plans, firstTurn, elo, ranks, battles,
  }) + '\n',
};

if (process.argv.includes('--check')) {
  let drift = false;
  for (const [k, text] of Object.entries(files)) {
    const now = fs.existsSync(out[k]) ? fs.readFileSync(out[k], 'utf8') : '';
    if (now !== text) { console.error(`gen-fixture: ${path.relative(process.cwd(), out[k])} is out of date with the website`); drift = true; }
  }
  if (drift) process.exit(1);
  console.log('gen-fixture: the app matches the website');
} else {
  for (const [k, text] of Object.entries(files)) fs.writeFileSync(out[k], text);
  console.log(`gen-fixture: ${valid.length} words, ${bot.length} for the computer; ${plans.length} plans, ${firstTurn.length} first turns, ${elo.length} ratings, ${battles.length} battles`);
}
