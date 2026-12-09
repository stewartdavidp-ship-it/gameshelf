# Game Shelf health check

GitHub Pages can't host `/healthz`, so ServiceHouse's watcher reads one public value in the
Firebase Realtime Database instead:

    https://word-boxing-default-rtdb.firebaseio.com/health.json   →   200 {"ok": true}

ServiceHouse watches it with `"check": "url"` (and `"means": "data"`), every 5 minutes.

## Why it can fail

The rule only lets anyone read `/health` while it holds `ok: true`:

```json
"health": { ".read": "data.child('ok').val() === true", ".write": false }
```

| What broke | What the watcher gets | Verdict |
|---|---|---|
| Nothing | 200 `{"ok": true}` | OK |
| `/health` deleted, or set to `ok: false` | 401 Permission denied | down |
| The rules were replaced (this happened in Sept 2026: another project's rules wiped Game Shelf's paths) | 401 Permission denied | down |
| The database is unreachable, over quota or slow | 5xx, or no answer in 15 s | down |

Without the condition, a deleted value would answer 200 `null`, which the watcher would count as OK.

Nobody can write `/health` from the app. Only an owner token (gcloud) can set it.

## The rules file is shared

`word-boxing` holds Game Shelf, Command Center, Mast and other apps' data. `wordboxing/database.rules.json`
is a copy of the **live** rules; a deploy replaces the whole ruleset, it never merges. Before any rules
deploy, fetch the live rules and diff them against this file:

```bash
curl -s -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  "https://word-boxing-default-rtdb.firebaseio.com/.settings/rules.json"
```

Any production rules change needs David's yes.
