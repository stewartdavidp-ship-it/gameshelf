#!/usr/bin/env node
// Checks every Rungs puzzle in rungs/index.html is a fair, single-answer puzzle:
//   - eight different tiles, four pairs, one key per rung where the kind needs one;
//   - with the answer pairs plus the traps listed in rungs/tools/puzzle-traps.json (other real pairs on the board),
//     there is exactly ONE way to pair all eight tiles;
//   - enough traps: two for puzzles whose ladder sits on the board (word, phrase), one for hidden ladders
//     (letters, hidden, straddle, anagram, by-sound), unless an `exempt` reason is given;
//   - codes and marks agree with the tiles (initials, first letters, hidden inside a word, anagrams);
//   - three decoys, different from the ladder and from each other.
// A trap list can't prove no OTHER phrase exists: when you add a puzzle, read the board for pairs you didn't intend
// and list them as traps; the check then proves each one strands a tile.
//
//   node rungs/tools/check-puzzles.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const html = fs.readFileSync(path.resolve(here, '../index.html'), 'utf8');
const m = html.match(/const PUZZLES = (\[[\s\S]*?\n        \]);/);
if (!m) { console.error("check-puzzles: can't find PUZZLES in rungs/index.html"); process.exit(1); }
const PUZZLES = new Function(`return ${m[1]};`)();
const notes = JSON.parse(fs.readFileSync(path.resolve(here, 'puzzle-traps.json'), 'utf8')).puzzles;

const problems = [];
const say = (n, s) => problems.push(`#${n}: ${s}`);
const HIDDEN = ['letters', 'hidden', 'straddle', 'anagram'];

function pairings(ids, ok) {
  let count = 0;
  const go = (rest) => {
    if (!rest.length) { count++; return; }
    const [a, ...r] = rest;
    for (const b of r) if (ok(a, b)) go(r.filter((x) => x !== b));
  };
  go(ids);
  return count;
}

if (notes.length !== PUZZLES.length) say('-', `puzzle-traps.json has ${notes.length} entries for ${PUZZLES.length} puzzles`);
PUZZLES.forEach((p, i) => {
  const n = i + 1;
  const note = notes[i] || { traps: [] };
  if (note.stackName !== p.stackName) say(n, `puzzle-traps.json entry is for "${note.stackName}", the puzzle is "${p.stackName}"`);
  const kind = p.kind || 'word';
  const shown = (id) => p.items.find((x) => x.id === id)?.display;
  const ids = p.items.map((x) => x.id);
  const byShown = Object.fromEntries(p.items.map((x) => [x.display, x.id]));
  if (p.items.length !== 8 || new Set(p.items.map((x) => x.display)).size !== 8) say(n, 'needs eight different tiles');
  if (p.pairs.length !== 4 || new Set(p.pairs.flat()).size !== 8) say(n, 'needs four pairs using every tile once');
  if ([...p.order].sort().join() !== '0,1,2,3') say(n, 'order must use each rung once');
  if (!['easy', 'medium', 'hard'].includes(p.difficulty)) say(n, `difficulty "${p.difficulty}"`);

  const edges = new Set(p.pairs.map(([a, b]) => `${a}-${b}`));
  for (const [a, b] of note.traps || []) {
    const x = byShown[a], y = byShown[b];
    if (!x || !y) { say(n, `trap ${a} ${b} uses a tile not on the board`); continue; }
    if (edges.has(`${x}-${y}`) || edges.has(`${y}-${x}`)) say(n, `trap ${a} ${b} is an answer pair`);
    edges.add(`${x}-${y}`);
  }
  for (const [a, b] of note.lures || []) if (!byShown[a] || !byShown[b]) say(n, `lure ${a} ${b} uses a tile not on the board`);
  const ways = pairings(ids, (a, b) => edges.has(`${a}-${b}`) || edges.has(`${b}-${a}`));
  if (ways !== 1) say(n, `${ways} ways to pair the tiles with the listed traps`);
  const traps = (note.traps || []).length + (note.lures || []).length;
  const bySound = /SOUNDS/.test(p.hint || '');
  const need = HIDDEN.includes(kind) || bySound ? 1 : 2;
  if (traps < need && !note.exempt) say(n, `${traps} trap(s); needs ${need} or an exempt reason`);

  const keyed = ['word', 'anagram', 'hidden'].includes(kind);
  p.pairs.forEach((pair, r) => {
    const key = p.keys[r];
    if (keyed && !pair.includes(key)) say(n, `rung ${r + 1}: key must be one of its two tiles`);
    if (kind === 'phrase' && key !== null) say(n, `rung ${r + 1}: a phrase rung has no key`);
    const code = p.codes && p.codes[r];
    const [a, b] = pair.map(shown);
    if (kind === 'letters') {
      const got = key ? shown(key).slice(0, code.length) : a[0] + b[0];
      if (got.toUpperCase() !== code.toUpperCase()) say(n, `rung ${r + 1}: letters ${got} are not ${code}`);
    }
    if (kind === 'hidden' && !shown(key).includes(code)) say(n, `rung ${r + 1}: ${code} is not inside ${shown(key)}`);
    if (kind === 'straddle' && ![...Array(code.length - 1)].some((_, j) => a.endsWith(code.slice(0, j + 1)) && b.startsWith(code.slice(j + 1))))
      say(n, `rung ${r + 1}: ${code} does not run across ${a} ${b}`);
    if (kind === 'anagram') {
      const sort = (s) => [...s.toUpperCase()].sort().join('');
      if (!p.marks || sort(shown(key)) !== sort(p.marks[r])) say(n, `rung ${r + 1}: ${shown(key)} is not ${p.marks?.[r]} scrambled`);
    }
  });
  if (['letters', 'hidden', 'straddle'].includes(kind) && (!p.codes || p.codes.length !== 4)) say(n, `${kind} puzzles need four codes`);
  if (!Array.isArray(p.decoys) || p.decoys.length !== 3 || new Set([p.stackName, ...p.decoys]).size !== 4) say(n, 'needs three different decoys');
});

if (problems.length) { console.error(problems.join('\n')); process.exit(1); }
const tally = {};
PUZZLES.forEach((p) => { tally[p.difficulty] = (tally[p.difficulty] || 0) + 1; });
console.log(`ok: ${PUZZLES.length} puzzles, each with one way to pair the tiles (${Object.entries(tally).map(([k, v]) => `${v} ${k}`).join(', ')})`);
