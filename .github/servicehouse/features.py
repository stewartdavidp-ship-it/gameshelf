#!/usr/bin/env python3
"""Same on every platform: an app's feature list, and the checks on it (docs/services/same-on-every-platform.md).

Each app keeps `features.json` in the folder above its phone folders (gameshelf: slate/features.json; Carefully: the
repository's top). It records, for each thing a person can see or do, whether each platform has it, is behind, differs on
purpose, or doesn't have it because it belongs elsewhere. This file has no imports beyond Python's own, because app
repositories carry a copy of it for their pull-request check.

    features.py check [LIST...]                    every list in the repository is valid (or the ones named)
    features.py behind PLATFORM [LIST...]          what is behind on web, ios or android, and for how long
    features.py pr --base SHA --head SHA           the pull-request check (the PR's description comes from $PR_BODY)
    features.py install                            copy this file and the workflow into the repository you are in

The pull-request check fails when a PR changes a platform's paths without changing that app's feature list, unless the
description has a line starting "Same on every platform:" saying nothing a person sees changed. It also runs the list's
`rules_check` commands (each game's "has the app drifted from the website" check) from the repository's top.
"""
import argparse, datetime, json, os, posixpath, re, shutil, subprocess, sys

PLATFORMS = ("web", "ios", "android")
STATES = {"has": (), "behind": ("since",), "differs": ("why", "decided"), "not-here": ("why",)}
NAME = "features.json"
SKIP = "same on every platform:"
COPY = ".github/servicehouse/features.py"
WORKFLOW = ".github/workflows/same-on-every-platform.yml"
RULES_TIMEOUT = 120  # seconds for one rules_check command; each game's took 1 second or less on 2026-12-10
PLATFORM_NAMES = {"web": "the website", "ios": "iPhone", "android": "Android"}


class Problem(Exception):
    pass


def problems(data):
    """Everything wrong with a feature list, as plain sentences. [] when it's valid."""
    if not isinstance(data, dict):
        return ["it must be a JSON object with paths and features"]
    out = []
    paths = data.get("paths")
    if not isinstance(paths, dict) or not paths:
        out.append('"paths" must name each platform\'s files, such as {"web": ["index.html"], "ios": ["ios/"]}')
        paths = {}
    for platform, globs in paths.items():
        if platform not in PLATFORMS:
            out.append(f'paths: {platform!r} is not one of {", ".join(PLATFORMS)}')
        elif not isinstance(globs, list) or not globs or not all(isinstance(g, str) and g and not g.startswith("/") for g in globs):
            out.append(f"paths.{platform} must be a list of paths from the list's folder (\"../\" reaches a parent folder)")
    if len([x for x in paths if x in PLATFORMS]) < 2:
        out.append("paths must name at least two platforms: a list for one platform has nothing to keep in step")
    rules = data.get("rules_check", [])
    if not isinstance(rules, list) or not all(isinstance(c, str) and c.strip() for c in rules):
        out.append("rules_check must be a list of commands")
    features = data.get("features")
    if not isinstance(features, list):
        return out + ['"features" must be a list']
    seen = set()
    for i, feat in enumerate(features):
        where = f"features[{i}]"
        if not isinstance(feat, dict):
            out.append(f"{where} must be an object")
            continue
        fid = feat.get("id")
        if not isinstance(fid, str) or not re.fullmatch(r"[a-z0-9][a-z0-9-]*", fid or ""):
            out.append(f"{where}: id must be lowercase letters, digits and hyphens")
        elif fid in seen:
            out.append(f"{where}: id {fid!r} is used twice")
        else:
            seen.add(fid)
            where = fid
        if not isinstance(feat.get("what"), str) or not feat["what"].strip():
            out.append(f"{where}: what must say what a person sees or does")
        for platform in PLATFORMS:
            entry = feat.get(platform)
            if platform not in paths:
                if entry is not None:
                    out.append(f"{where}: has a {platform} entry, but paths doesn't name {platform}")
                continue
            if not isinstance(entry, dict):
                out.append(f"{where}: needs a {platform} entry")
                continue
            state = entry.get("state")
            if state not in STATES:
                out.append(f"{where}.{platform}: state must be one of {', '.join(STATES)}")
                continue
            for key in STATES[state]:
                if not isinstance(entry.get(key), str) or not entry[key].strip():
                    out.append(f"{where}.{platform}: {state} needs {key}")
            if state == "behind" and isinstance(entry.get("since"), str) and not _date(entry["since"]):
                out.append(f"{where}.{platform}: since must be a date, YYYY-MM-DD")
        states = [(feat.get(x) or {}).get("state") for x in paths if x in PLATFORMS and isinstance(feat.get(x), dict)]
        if states and "behind" in states and "has" not in states:
            out.append(f"{where}: is behind on a platform, but no platform has it")
    return out


def _date(text):
    try:
        return datetime.date.fromisoformat(text)
    except (TypeError, ValueError):
        return None


def behind(data, platform, today=None):
    """[(id, what, since, days)] for each feature behind on `platform`, oldest first."""
    today = today or datetime.date.today()
    out = []
    for feat in data.get("features") or []:
        entry = feat.get(platform) or {}
        if entry.get("state") == "behind":
            since = _date(entry.get("since"))
            out.append((feat.get("id"), feat.get("what"), entry.get("since"), (today - since).days if since else None))
    return sorted(out, key=lambda x: -(x[3] or 0))


# Files no person sees in the app: its tests and its store listing. A PR that changes only these needs no "Same on every
# platform:" line (Word Boxing 89 and Rungs 103 failed for want of one, 2026-12-10).
UNSEEN = re.compile(r"(^|/)(androidTest|test|tests|__tests__|[^/]*UITests|[^/]*Tests|fastlane)/|(^|/)(ios|android)/store/|(^|/)(test_[^/]*\.py|[^/]*[._]test\.[a-z]+|[^/]*Tests?\.(swift|kt))$")


def seen(changed):
    """The changed files a person could see in the app: everything but tests and store listings."""
    return [name for name in changed if not UNSEEN.search(name)]


def owner(data, list_path, changed):
    """The platforms whose paths `changed` touch, for the list at `list_path`. Both are paths from the repository's top.
    Tests and store listings don't count (UNSEEN)."""
    top = os.path.dirname(list_path)
    return sorted({platform for platform, globs in (data.get("paths") or {}).items() if platform in PLATFORMS
                   for name in seen(changed) for g in globs if _matches(name, top, g)})


def _full(top, glob):
    """A list's path from the repository's top. "../index.html" from app/ is index.html: the Game Shelf hub's list sits in
    app/ beside its phone folders, and its website is the repository's top."""
    full = posixpath.normpath("/".join(x for x in (top, glob) if x))
    return full + "/" if glob.endswith("/") and full != "." else ("" if full == "." else full)


def _matches(name, top, glob):
    full = _full(top, glob)
    return name.startswith(full) if full.endswith("/") or not full else name == full


def load(path):
    with open(path) as fh:
        try:
            return json.load(fh)
        except json.JSONDecodeError as e:
            raise Problem(f"{path} isn't valid JSON: {e}")


def git(*args, cwd="."):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def lists(cwd="."):
    """Every feature list in the repository, by path from its top: committed, or new and not yet added (but not ignored)."""
    found = git("ls-files", "--cached", "--others", "--exclude-standard", "--", NAME, f"*/{NAME}", cwd=cwd).splitlines()
    return sorted({x for x in found if x and os.path.exists(os.path.join(cwd, x))})


def newest(source=__file__):
    """ServiceHouse main's features.py (fetched), or None offline or outside a servicehouse checkout. What an app's
    installed copy is compared with: a laptop checkout one commit behind made a current copy look old (Rungs, 2026-12-10)."""
    top = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(source)), "..", ".."))
    if os.path.basename(os.path.dirname(os.path.abspath(source))) != "phone" or not os.path.exists(os.path.join(top, ".git")):
        return None
    if subprocess.run(["git", "fetch", "-q", "origin", "main"], cwd=top, capture_output=True).returncode:
        return None
    done = subprocess.run(["git", "show", "origin/main:tools/phone/features.py"], cwd=top, capture_output=True, text=True)
    return done.stdout if done.returncode == 0 else None


def stale(source=__file__):
    """Why the copy at `source` shouldn't be installed, or None. Only for ServiceHouse's own copy: if its checkout's
    origin/main has a different features.py, installing would spread an old checker (Slate's session, 2026-12-10)."""
    here = os.path.dirname(os.path.abspath(source))
    if os.path.basename(here) != "phone" or not os.path.isdir(os.path.join(here, "..", "..", ".git")) and not \
            os.path.isfile(os.path.join(here, "..", "..", ".git")):
        return None
    top = os.path.abspath(os.path.join(here, "..", ".."))
    if subprocess.run(["git", "fetch", "-q", "origin", "main"], cwd=top, capture_output=True).returncode:
        return None  # offline: nothing to compare with
    newest = subprocess.run(["git", "show", "origin/main:tools/phone/features.py"], cwd=top, capture_output=True, text=True)
    with open(source) as fh:
        if newest.returncode == 0 and newest.stdout.strip() != fh.read().strip():
            return (f"this copy of features.py ({source}) differs from ServiceHouse's main. Run install from a checkout of "
                    f"servicehouse at origin/main, or `git -C {top} show origin/main:tools/phone/features.py > /tmp/features.py`"
                    f" and run that one")
    return None


def run_rules(data, cwd=".", say=print):
    """Each rules_check command, from the repository's top. [(ok, command, output)]."""
    out = []
    for command in data.get("rules_check") or []:
        try:
            done = subprocess.run(command, shell=True, cwd=cwd, capture_output=True, text=True, timeout=RULES_TIMEOUT)
            out.append((done.returncode == 0, command, (done.stdout + done.stderr).strip()[-600:]))
        except subprocess.TimeoutExpired:
            out.append((False, command, f"took more than {RULES_TIMEOUT} seconds"))
    return out


def pr_check(changed, body, cwd=".", say=print):
    """The pull-request check. `changed` is every file the PR changes. Returns the number of failures."""
    skip = any(line.strip().lower().startswith(SKIP) and len(line.strip()) > len(SKIP) + 3 for line in (body or "").splitlines())
    failures = 0
    for path in lists(cwd):
        full = os.path.join(cwd, path)
        try:
            data = load(full)
        except Problem as e:
            say(f"FAIL  {e}")
            failures += 1
            continue
        bad = problems(data)
        touched = owner(data, path, changed) if not bad else []
        if path in changed or touched:
            for b in bad:
                say(f"FAIL  {path}: {b}")
            failures += len(bad)
        if bad or not (touched or path in changed):
            continue
        names = ", ".join(PLATFORM_NAMES[x] for x in touched)
        if not touched:
            say(f"ok    {path}: this PR updates the feature list")
        elif path in changed:
            say(f"ok    {path}: this PR changes {names} and updates the feature list")
        elif skip:
            say(f"ok    {path}: this PR changes {names}, and its description says nothing a person sees changed")
        else:
            failures += 1
            say(f"FAIL  {path}: this PR changes {names} but not the feature list. Make the same change on the other platforms, "
                f"or mark them behind in {path}; or, if nothing a person sees changed, add a line to the PR's description "
                f"starting \"Same on every platform:\" that says so")
        for ok, command, output in run_rules(data, cwd):
            say(f"{'ok  ' if ok else 'FAIL'}  the game rules match the website: {command}")
            if not ok:
                failures += 1
                say("      " + output.replace("\n", "\n      "))
    if not failures:
        say("Same on every platform: nothing to fix.")
    return failures


def repo_of(cwd="."):
    """owner/name of the repository at cwd, from its origin's URL, or None."""
    url = subprocess.run(["git", "remote", "get-url", "origin"], cwd=cwd, capture_output=True, text=True).stdout.strip()
    found = re.search(r"github\.com[:/]([^/]+/[^/]+?)(?:\.git)?$", url)
    return found.group(1) if found else None


def repo_public(repo):
    """True for a public GitHub repository, False for a private one, None when it can't be told (offline, no gh)."""
    if not repo:
        return None
    try:
        done = subprocess.run(["gh", "repo", "view", repo, "--json", "visibility", "-q", ".visibility"], capture_output=True,
                              text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return {"PUBLIC": True, "PRIVATE": False, "INTERNAL": False}.get(done.stdout.strip().upper())


def workflow_text(cwd=".", found=None, public=None):
    """The pull-request workflow. A private repository's runs only when a PR touches a path some list names (or a list):
    its runner minutes are paid. A public repository's runs on every PR (about a second, and free there), with no
    per-game path list, so two games adding their lists at once never conflict on that file (Parity, 2026-12-10).
    `found` is {list path: its data}; by default, every list in the repository at cwd. `public` None: asked of GitHub."""
    if public is None:
        public = repo_public(repo_of(cwd))
    if found is None:
        found = {}
        for path in lists(cwd):
            try:
                found[path] = load(os.path.join(cwd, path))
            except Problem:
                found[path] = {}
    triggers = set()
    for path, data in found.items():
        top = os.path.dirname(path)
        triggers.add(path)
        for globs in ((data or {}).get("paths") or {}).values() if isinstance(data, dict) else []:
            for g in globs if isinstance(globs, list) else []:
                full = _full(top, g)
                triggers.add(full + "**" if full.endswith("/") or not full else full)
    triggers.add(COPY)
    triggers.add(WORKFLOW)
    if public:
        when = ("# Runs on every pull request: the repository is public, so GitHub's runners cost nothing, and with no per-game\n"
                "# path list here, games adding their lists at the same time never conflict on this file. About a second.\n")
        paths = ""
    else:
        when = "# Runs only when a pull request touches a path a feature list names. One short Linux job: about a minute of runner time.\n"
        paths = "    paths:\n" + "\n".join(f"      - '{t}'" for t in sorted(triggers)) + "\n"
    return f"""# Written by ServiceHouse's features.py install (docs/services/same-on-every-platform.md). Don't edit: run it again.
{when}name: Same on every platform
on:
  pull_request:
    types: [opened, synchronize, reopened, edited]
{paths}concurrency:
  group: same-on-every-platform-${{{{ github.event.pull_request.number }}}}
  cancel-in-progress: true
permissions:
  contents: read
jobs:
  check:
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 2
      - name: The feature lists, and the game rules
        env:
          PR_BODY: ${{{{ github.event.pull_request.body }}}}
        run: python3 {COPY} pr --base HEAD^1 --head HEAD
"""


def install(cwd=".", source=__file__, say=print):
    """Copy this file and the workflow into the repository at cwd. Returns the paths written."""
    top = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=cwd, capture_output=True, text=True).stdout.strip()
    if not top or os.path.realpath(top) != os.path.realpath(cwd):
        raise Problem(f"Nothing installed: run install from the top of the app's repository ({top or 'not a git repository'}), "
                      f"not {os.path.abspath(cwd)}.")
    if not lists(cwd):
        raise Problem(f"Nothing installed: {os.path.abspath(cwd)} has no {NAME}, so it isn't an app with a list. A failed cd "
                      "would write into the wrong repository (Quotle, 2026-12-10).")
    why = stale(source)
    if why:
        raise Problem("Nothing installed: " + why)
    os.makedirs(os.path.join(cwd, os.path.dirname(COPY)), exist_ok=True)
    os.makedirs(os.path.join(cwd, os.path.dirname(WORKFLOW)), exist_ok=True)
    shutil.copyfile(source, os.path.join(cwd, COPY))
    with open(os.path.join(cwd, WORKFLOW), "w") as fh:
        fh.write(workflow_text(cwd))
    here = os.path.dirname(os.path.abspath(source))
    made = subprocess.run(["git", "log", "-1", "--format=%h %cs", "--", os.path.basename(source)], cwd=here, capture_output=True,
                          text=True).stdout.strip()
    say(f"Wrote {COPY} and {WORKFLOW}" + (f", from ServiceHouse's features.py at {made}" if made else "") + ". Commit both. "
        "Run install again whenever a list's paths change.")
    return [COPY, WORKFLOW]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("check")
    c.add_argument("lists", nargs="*")
    b = sub.add_parser("behind")
    b.add_argument("platform", choices=PLATFORMS)
    b.add_argument("lists", nargs="*")
    pr = sub.add_parser("pr")
    pr.add_argument("--base", required=True)
    pr.add_argument("--head", required=True)
    sub.add_parser("install")
    a = ap.parse_args(argv)
    try:
        if a.cmd == "install":
            install()
            return 0
        if a.cmd == "pr":
            changed = [x for x in git("diff", "--name-only", a.base, a.head).splitlines() if x]
            return 1 if pr_check(changed, os.environ.get("PR_BODY", "")) else 0
        paths = a.lists or lists()
        if not paths:
            print(f"No feature lists in this repository: none named {NAME} in any folder (an ignored file isn't counted).")
            return 0
        failures = 0
        for path in paths:
            data = load(path)
            if a.cmd == "check":
                bad = problems(data)
                failures += len(bad)
                print(f"{'FAIL' if bad else 'ok  '}  {path}" + "".join(f"\n      {x}" for x in bad))
            else:
                for fid, what, since, days in behind(data, a.platform):
                    print(f"{path}: {fid} behind on {PLATFORM_NAMES[a.platform]} since {since} ({days} days): {what}")
        return 1 if failures else 0
    except (Problem, subprocess.CalledProcessError) as e:
        print(getattr(e, "stderr", None) or str(e), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
