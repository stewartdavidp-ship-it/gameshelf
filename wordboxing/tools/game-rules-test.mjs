#!/usr/bin/env node
// Tries the database rules on games/, lobby/ and leaderboard/ against the Realtime Database emulator: every write the
// website and the iPhone app make in a two-player match must go through, and a stranger's writes must not (the
// one-request wipe of every game, taking over someone's game, script in a game code or a rating).
//
//   cd <a folder whose firebase.json points database.rules at wordboxing/database.rules.json>
//   npx firebase-tools emulators:exec --only database --project demo-wordboxing "node <path>/game-rules-test.mjs"
//
// Run it in an emulators:exec of its own: it clears the database first and leaves games behind, and
// word-rule-test.mjs uses the same game code. The emulator needs Java (on mini2: /opt/homebrew/opt/openjdk@21/bin). Exits 1 if any write is let through or refused against what is expected. Run it on the
// old rules too: the wipe must show up there as "let through", or this test can't see the hole it is for.
const host = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const ns = 'demo-wordboxing-default-rtdb';

// The emulator takes an unsigned token as a signed-in (anonymous) player.
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
const now = Math.floor(Date.now() / 1000);
const token = (uid) => `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
  iss: `https://securetoken.google.com/${ns}`, aud: ns, sub: uid, user_id: uid, iat: now, exp: now + 3600,
  auth_time: now, firebase: { sign_in_provider: 'anonymous', identities: {} },
})}.`;
const ALICE = 'aliceUid0000000000000000001';
const BOB = 'bobUid00000000000000000002';
const MAL = 'malloryUid0000000000000003';

async function call(method, at, body, uid) {
  const auth = uid ? `&auth=${token(uid)}` : '';
  const res = await fetch(`http://${host}/${at}.json?ns=${ns}${auth}`,
    { method, body: body === undefined ? undefined : JSON.stringify(body) });
  return { ok: res.ok, body: await res.text() };
}
// The owner's view, for setting up and checking state: an admin write bypasses the rules.
async function admin(method, at, body) {
  const res = await fetch(`http://${host}/${at}.json?ns=${ns}`,
    { method, headers: { Authorization: 'Bearer owner' }, body: body === undefined ? undefined : JSON.stringify(body) });
  return res.ok ? JSON.parse(await res.text()) : null;
}

const problems = [];
let tried = 0;
async function expect(ok, what, method, at, body, uid) {
  tried++;
  const got = await call(method, at, body, uid);
  const line = `${ok ? 'allow' : 'refuse'} ${got.ok === ok ? 'ok  ' : 'FAIL'} ${what}`;
  if (process.env.VERBOSE) console.log(line);
  if (got.ok !== ok) problems.push(`${what}: ${ok ? 'refused' : 'let through'}`);
}

const TS = { '.sv': 'timestamp' };
const fresh = (extra) => ({ word: '', score: 0, wins: 0, revealed: [false, false, false, false, false],
  guessedLetters: [], ready: false, ...extra });
// createGame / createPublicGame (website) and OnlineMatch.host (iPhone) write this.
const newGame = (uid, isPublic) => ({
  status: 'waiting', round: 1, createdAt: TS, isRated: true, ...(isPublic ? { isPublic: true } : {}),
  red: fresh({ deviceId: 'dev-red', odid: uid, displayName: 'Swift Fox 42', rating: 1200, connected: true, lastSeen: TS }),
  blue: fresh({ deviceId: '', displayName: 'Waiting...', rating: 1200, connected: false }),
});
const lobby = (code, uid, extra) => ({ gameCode: code, hostId: uid, hostName: 'Swift Fox 42', hostRating: 1200,
  isRated: true, createdAt: TS, ...extra });

await admin('PUT', '', null);

// ---------- A website match: Alice hosts in the public lobby, Bob joins from it ----------
await expect(true, 'web: host creates a public game', 'PUT', 'games/ABCDE', newGame(ALICE, true), ALICE);
await expect(true, 'web: host lists it in the lobby', 'PUT', 'lobby/ABCDE', lobby('ABCDE', ALICE), ALICE);
await expect(false, 'stranger removes a fresh listing of a waiting game', 'DELETE', 'lobby/ABCDE', undefined, MAL);
await expect(true, 'web: joiner takes blue', 'PATCH', 'games/ABCDE/blue',
  { deviceId: 'dev-blue', odid: BOB, displayName: 'Brave Owl 7', rating: 1250, connected: true, lastSeen: TS }, BOB);
await expect(true, 'web: joiner removes the listing', 'DELETE', 'lobby/ABCDE', undefined, BOB);
await expect(true, "web: host's page removes the listing again (already gone)", 'DELETE', 'lobby/ABCDE', undefined, ALICE);
await expect(true, 'web: joiner sets isRated', 'PUT', 'games/ABCDE/isRated', true, BOB);
await expect(true, 'web: joiner sets status setup', 'PUT', 'games/ABCDE/status', 'setup', BOB);
await expect(true, 'web: red picks the mode', 'PATCH', 'games/ABCDE', { mode: 'beginner', status: 'setup' }, ALICE);
await expect(true, 'web: red sets a word', 'PATCH', 'games/ABCDE/red', { word: 'CRANE', score: 7, ready: true }, ALICE);
await expect(true, 'web: blue sets a word', 'PATCH', 'games/ABCDE/blue', { word: 'SLATE', score: 5, ready: true }, BOB);
await expect(true, 'web: battle starts', 'PATCH', 'games/ABCDE', { status: 'battle', currentTurn: 'red' }, ALICE);
await expect(true, 'web: a guess', 'PATCH', 'games/ABCDE/red', { guessedLetters: ['S'] }, ALICE);
await expect(true, 'web: the turn passes', 'PUT', 'games/ABCDE/currentTurn', 'blue', ALICE);
await expect(true, "web: a player sets the other's wins", 'PUT', 'games/ABCDE/red/wins', 1, BOB);
await expect(true, 'web: round over', 'PUT', 'games/ABCDE/status', 'round_over', BOB);
await expect(true, 'web: ready for next round', 'PUT', 'games/ABCDE/blue/readyForNextRound', true, BOB);
await expect(true, 'web: presence', 'PUT', 'games/ABCDE/blue/connected', false, BOB);
await expect(true, 'web: presence time', 'PUT', 'games/ABCDE/blue/lastSeen', TS, BOB);
await expect(true, 'web: rematch asked', 'PUT', 'games/ABCDE/blue/wantsRematch', true, BOB);
await expect(true, 'web: red resets for a rematch', 'PATCH', 'games/ABCDE', { status: 'rematch_starting', round: 1, currentTurn: null }, ALICE);
await expect(true, 'web: red resets blue for a rematch', 'PATCH', 'games/ABCDE/blue',
  { word: '', score: 0, wins: 0, revealed: [false, false, false, false, false], guessedLetters: [], ready: false,
    plannedWords: ['', '', ''], wantsRematch: null, readyForNextRound: null }, ALICE);
await expect(true, 'web: claim a disconnect win', 'PATCH', 'games/ABCDE',
  { status: 'finished', disconnectWinner: 'red', 'red/wins': 2, 'blue/wins': 0 }, ALICE);
await expect(true, 'web: a player leaves', 'PUT', 'games/ABCDE/blue/exited', true, BOB);

// ---------- Strangers, on a game they are not in ----------
await expect(false, 'stranger sets the status', 'PUT', 'games/ABCDE/status', 'finished', MAL);
await expect(false, 'stranger overwrites the game', 'PUT', 'games/ABCDE', newGame(MAL), MAL);
await expect(false, 'stranger deletes the game', 'DELETE', 'games/ABCDE', undefined, MAL);
await expect(false, 'stranger takes blue of a full game', 'PATCH', 'games/ABCDE/blue', { odid: MAL }, MAL);
await expect(false, 'signed out writes a game', 'PUT', 'games/ABCDE/status', 'finished');

// ---------- The one-request wipe (A3) ----------
await admin('PUT', 'games/BCDEF', newGame(ALICE, true));
await admin('PUT', 'lobby/BCDEF', lobby('BCDEF', ALICE, { createdAt: Date.now() }));
await expect(false, 'WIPE: PUT /games {}', 'PUT', 'games', {}, MAL);
await expect(false, 'WIPE: DELETE /games', 'DELETE', 'games', undefined, MAL);
await expect(false, 'WIPE: PATCH /games with nulls', 'PATCH', 'games', { ABCDE: null, BCDEF: null }, MAL);
await expect(false, 'WIPE: PUT /lobby {}', 'PUT', 'lobby', {}, MAL);
await expect(false, 'WIPE: DELETE /lobby', 'DELETE', 'lobby', undefined, MAL);
await expect(false, 'WIPE: PATCH root', 'PATCH', '', { games: null, lobby: null }, MAL);
const left = await admin('GET', 'games');
if (!left || !left.ABCDE || !left.BCDEF) problems.push('WIPE: games are gone after the attempts');

// ---------- Joining: who may take an empty corner ----------
await expect(true, 'iPhone: host creates a private game', 'PUT', 'games/CDEFG', newGame(ALICE, false), ALICE);
await expect(false, 'joiner who also rewrites red', 'PATCH', 'games/CDEFG',
  { 'blue/odid': MAL, 'red/odid': MAL, status: 'setup' }, MAL);
await expect(false, 'joiner who claims to be someone else', 'PATCH', 'games/CDEFG', { 'blue/odid': BOB, status: 'setup' }, MAL);
await expect(true, 'iPhone: joiner takes blue and starts setup in one write', 'PATCH', 'games/CDEFG', {
  'blue/deviceId': 'ios-dev', 'blue/odid': BOB, 'blue/displayName': 'Brave Owl 7', 'blue/rating': 1250,
  'blue/connected': true, 'blue/lastSeen': TS, status: 'setup', isRated: true }, BOB);
await expect(false, 'a second joiner after blue is taken', 'PATCH', 'games/CDEFG', { 'blue/odid': MAL, status: 'setup' }, MAL);
await expect(false, 'a player changes their own id', 'PUT', 'games/CDEFG/blue/odid', MAL, BOB);
await expect(true, 'iPhone: a guess as a multi-path write', 'PATCH', 'games/CDEFG',
  { 'blue/guessedLetters': ['E'], currentTurn: 'red' }, BOB);
await expect(true, 'iPhone: the host leaves and removes the game', 'DELETE', 'games/CDEFG', undefined, ALICE);
await expect(false, "a late presence write can't bring a deleted game back", 'PUT', 'games/CDEFG/red/connected', false, ALICE);
await expect(true, 'the other player removes the game too (already gone)', 'DELETE', 'games/CDEFG', undefined, BOB);

// ---------- Making a game: codes and fields (A4) ----------
await expect(false, 'stranger creates a game in your name', 'PUT', 'games/DEFGH', newGame(ALICE), MAL);
await expect(false, "game code that breaks out of onclick", 'PUT', `games/${encodeURIComponent("AB'CD")}`, newGame(MAL), MAL);
await expect(false, 'game code with I or O', 'PUT', 'games/ABCDO', newGame(MAL), MAL);
await expect(false, 'game code of six letters', 'PUT', 'games/ABCDEF', newGame(MAL), MAL);
await expect(false, 'rating as text', 'PUT', 'games/DEFGH', { ...newGame(MAL), red: { ...newGame(MAL).red, rating: '<img src=x onerror=alert(1)>' } }, MAL);
await expect(false, 'id with markup', 'PUT', 'games/DEFGH', { ...newGame(MAL), red: { ...newGame(MAL).red, odid: "x');alert(1);//" } }, MAL);
await expect(false, 'score as text', 'PUT', 'games/DEFGH', { ...newGame(MAL), red: { ...newGame(MAL).red, score: '<b>' } }, MAL);
await expect(false, 'wins as text', 'PUT', 'games/DEFGH', { ...newGame(MAL), red: { ...newGame(MAL).red, wins: '<b>' } }, MAL);
await expect(true, 'a well-formed game', 'PUT', 'games/DEFGH', newGame(MAL), MAL);
await expect(false, 'a player sets a rating as text later', 'PUT', 'games/DEFGH/red/rating', '9<b>', MAL);

// ---------- The lobby (A4) ----------
await expect(false, "listing for a game you don't host", 'PUT', 'lobby/BCDEF', lobby('BCDEF', MAL), MAL);
await expect(false, 'listing with a markup game code', 'PUT', 'lobby/DEFGH', lobby("x');alert(1);//", MAL), MAL);
await expect(false, 'listing with hostRating as text', 'PUT', 'lobby/DEFGH', lobby('DEFGH', MAL, { hostRating: '<img src=x onerror=alert(1)>' }), MAL);
await expect(false, "listing with someone else's hostId", 'PUT', 'lobby/DEFGH', lobby('DEFGH', ALICE), MAL);
await expect(false, 'listing with an extra field', 'PUT', 'lobby/DEFGH', lobby('DEFGH', MAL, { note: '<script>' }), MAL);
await expect(false, 'listing with a typed host name', 'PUT', 'lobby/DEFGH', lobby('DEFGH', MAL, { hostName: '<b>me</b>' }), MAL);
await expect(true, 'a well-formed listing', 'PUT', 'lobby/DEFGH', lobby('DEFGH', MAL), MAL);
await expect(true, 'host removes own listing', 'DELETE', 'lobby/DEFGH', undefined, MAL);
await admin('PUT', 'lobby/BCDEF', lobby('BCDEF', ALICE, { createdAt: Date.now() - 11 * 60 * 1000 }));
await expect(true, 'anyone removes a listing older than ten minutes', 'DELETE', 'lobby/BCDEF', undefined, BOB);
await admin('PUT', 'lobby/BCDEF', lobby('BCDEF', ALICE, { createdAt: Date.now() }));
await admin('PUT', 'games/BCDEF/status', 'battle');
await expect(true, 'anyone removes a listing whose game has started', 'DELETE', 'lobby/BCDEF', undefined, BOB);
await admin('PUT', 'lobby/EFGHJ', lobby('EFGHJ', ALICE, { createdAt: Date.now() }));
await expect(true, 'anyone removes a listing whose game is gone', 'DELETE', 'lobby/EFGHJ', undefined, BOB);

// ---------- The leaderboard (A4: it is rendered for everyone) ----------
const row = (uid, extra) => ({ odid: uid, displayName: 'Swift Fox 42', rating: 1200, gamesPlayed: 0, wins: 0, losses: 0,
  lastActive: Date.now(), ...extra });
await expect(true, 'leaderboard: own row', 'PUT', `leaderboard/${MAL}`, row(MAL), MAL);
await expect(false, 'leaderboard: rating as text', 'PUT', `leaderboard/${MAL}`, row(MAL, { rating: '<img src=x onerror=alert(1)>' }), MAL);
await expect(false, 'leaderboard: wins as text', 'PUT', `leaderboard/${MAL}`, row(MAL, { wins: '<b>' }), MAL);
await expect(false, 'leaderboard: losses as text', 'PUT', `leaderboard/${MAL}`, row(MAL, { losses: '<b>' }), MAL);
await expect(false, 'leaderboard: a row that is text', 'PUT', `leaderboard/${MAL}`, '<img src=x onerror=alert(1)>', MAL);
await expect(false, "leaderboard: someone else's row", 'PUT', `leaderboard/${ALICE}`, row(ALICE), MAL);
await expect(false, 'leaderboard: odid not your own', 'PUT', `leaderboard/${MAL}`, row(ALICE), MAL);

console.log(`game rules: ${tried} writes tried`);
if (problems.length) { for (const p of problems) console.error(`game rules: ${p}`); process.exit(1); }
console.log('game rules: every client write goes through and every stranger write is refused');
