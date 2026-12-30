#!/usr/bin/env node
// Tries the database rule on a corner's word against the Realtime Database emulator, the way the clients write it.
// The rule itself is made by wordboxing/ios/tools/gen-fixture.mjs from the website's BLOCKED_WORDS.
//
//   cd wordboxing && npx firebase-tools emulators:exec --only database --project demo-wordboxing \
//     "node tools/word-rule-test.mjs"
//
// (firebase.json in the folder you run it from must point database.rules at wordboxing/database.rules.json, and the
// emulator needs Java.) Exits 1 if any write is let through or refused against what the website would allow.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const words = JSON.parse(fs.readFileSync(path.resolve(here, '../ios/App/App/wordboxing-words.json'), 'utf8'));
const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const ns = 'demo-wordboxing-default-rtdb';

// The emulator takes an unsigned token as a signed-in player.
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const token = `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
  iss: `https://securetoken.google.com/${ns}`, aud: ns, sub: 'player1', user_id: 'player1', iat: now, exp: now + 3600,
  auth_time: now, firebase: { sign_in_provider: 'anonymous', identities: {} },
})}.`;

async function write(method, at, body, signedIn = true) {
  const auth = signedIn ? `&auth=${token}` : '';
  const res = await fetch(`http://${host}/${at}.json?ns=${ns}${auth}`, { method, body: JSON.stringify(body) });
  return res.ok;
}

const problems = [];
let tried = 0;
async function expect(ok, what, method, at, body, signedIn) {
  tried++;
  const got = await write(method, at, body, signedIn);
  if (got !== ok) problems.push(`${what}: ${ok ? 'refused' : 'let through'}`);
}

// Only a game's players may write it (games/$gameId/.write), so player1 holds both corners of one game, made first.
const fresh = { odid: 'player1', word: '', score: 0, wins: 0, revealed: [false, false, false, false, false], guessedLetters: [],
  ready: false, plannedWords: ['', '', ''], displayName: 'Swift Fox 42' };
await expect(true, 'a new game', 'PUT', 'games/ABCDE', { status: 'waiting', round: 1, red: fresh, blue: fresh });

for (const side of ['red', 'blue']) {
  const at = `games/ABCDE/${side}`;
  // What every client does.
  await expect(true, `${side}: a new game's corner`, 'PUT', at, fresh);
  await expect(true, `${side}: Beginner word CRANE`, 'PATCH', at, { word: 'CRANE', score: 7, ready: true });
  await expect(true, `${side}: Advanced plan`, 'PATCH', at, { plannedWords: ['CRANE', 'SLATE', 'BRICK'], word: 'CRANE', score: 7, ready: true });
  await expect(true, `${side}: next round's word`, 'PATCH', at, { word: 'SLATE', ready: true });
  await expect(true, `${side}: a rematch clears the words`, 'PATCH', at, { word: '', plannedWords: ['', '', ''], ready: false });
  await expect(true, `${side}: a rematch clears the words`, 'PUT', `${at}/word`, '');
  // Blocked words, wherever they go.
  for (const w of words.blocked) {
    await expect(false, `${side}: word ${w}`, 'PATCH', at, { word: w, ready: true });
  }
  await expect(false, `${side}: a plan with a blocked word`, 'PATCH', at, { plannedWords: ['CRANE', 'SLATE', 'WHORE'], word: 'CRANE' });
  await expect(false, `${side}: one planned word set alone`, 'PUT', `${at}/plannedWords/2`, 'NEGRO');
  await expect(false, `${side}: the word set alone`, 'PUT', `${at}/word`, 'NEGRO');
  await expect(false, `${side}: a corner written whole`, 'PUT', at, { ...fresh, word: 'WHORE' });
  await expect(false, `${side}: a game written whole`, 'PATCH', 'games/ABCDE', { [side]: { ...fresh, word: 'WHORE' } });
  // Anything but five capital letters.
  for (const w of ['whore', 'Whore', 'WHORE ', ' WHORE', 'WHORES', 'CRAN', 'CRANES', 'CRAN3', 'any text at all']) {
    await expect(false, `${side}: word "${w}"`, 'PATCH', at, { word: w });
  }
  await expect(false, `${side}: a word that is a number`, 'PATCH', at, { word: 12345 });
  // The ring-name rule is still there.
  await expect(false, `${side}: a typed name`, 'PATCH', at, { displayName: 'Anything I like' });
}
await expect(false, 'signed out', 'PATCH', 'games/ABCDE/red', { word: 'CRANE' }, false);

console.log(`word rule: ${tried} writes tried, ${words.blocked.length} blocked words`);
if (problems.length) { for (const p of problems) console.error(`word rule: ${p}`); process.exit(1); }
console.log('word rule: the database allows exactly what the website does');
