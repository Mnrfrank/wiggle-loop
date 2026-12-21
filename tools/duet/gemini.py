#!/usr/bin/env python3
# ===== Y-1: DUET — GEMINI, THE SECOND HALF OF THE BRAIN =====
"""A tiny, dependency-free Gemini client for the duet (see .claude/skills/duet).

Claude (the lead) sends Gemini a brief, the files it should read and any
screenshots; Gemini answers in its role. Nothing is executed here: Gemini's
answer (a plan, a critique, a review, or a patch as a unified diff) comes back
as text for Claude to check against the code and tests before anything lands.

  python3 tools/duet/gemini.py models                 # which Gemini models the key can use
  python3 tools/duet/gemini.py ask --role design \\
      --image tools/out/tall_home.png --file app/lib/scenes/home_scene.dart \\
      "Critique the home map. What would make it feel more alive?"
  git diff | python3 tools/duet/gemini.py ask --role review --stdin "Review this change"

Two ways to reach Gemini (--via, default auto):
  cli  the owner's Gemini CLI (`gemini`, signed in with their Google account,
       no key): the brief goes in on stdin to `gemini -p`, screenshots as @paths.
       auto picks it whenever `gemini` is on PATH (e.g. Claude Code on the laptop).
  api  the REST API with GEMINI_API_KEY (or a Network secret the cloud proxy adds).
Model: --model, else GEMINI_MODEL, else (api) the newest 'pro' model the key
lists / (cli) the CLI's own default.
"""
import argparse, base64, json, mimetypes, os, re, shutil, subprocess, sys, urllib.error, urllib.request

API = "https://generativelanguage.googleapis.com/v1beta"
MAX_FILE = 400_000  # characters per file sent (Gemini's context is large, not endless)

ROLES = {
    # what Gemini is best placed to do for this game; Claude keeps the code,
    # the tests, the gate and git
    "plan": "You are the co-planner. Read the brief and files. Give a short, concrete plan: the steps, the files each touches, the risks, and what would prove it works. Disagree with the brief where it is wrong.",
    "design": "You are the visual and game-feel designer. Study the screenshots and code. Judge hierarchy, spacing, colour, motion and how it feels to play on a phone. Give specific, ranked changes (what, where, why), not general advice. The game's own style rules are in the brief; keep to them.",
    "review": "You are the code reviewer. Find real bugs, broken rules from the brief, performance problems on low-end Android, and missing tests. For each finding give the file, the line, what goes wrong and the fix. Say plainly when you find nothing.",
    "audit": "You are the long-context auditor. Read everything given end to end and report contradictions, dead code, risks and inconsistencies across files, ranked by severity, each with file and line.",
    "patch": "You are the second engineer. Write the change asked for as a unified diff against the files given (paths as given, correct context lines), then one short paragraph on why. Only touch what the task needs.",
    "ask": "You are a senior game developer and Claude's partner on this project. Answer the question directly and concretely.",
}

def key_header():
    return {"x-goog-api-key": os.environ.get("GEMINI_API_KEY", "proxy-injects-the-key")}

def call(path, body=None):
    req = urllib.request.Request(API + path, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json", **key_header()})
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"Gemini API {e.code}: {e.read().decode(errors='replace')[:800]}")
    except urllib.error.URLError as e:
        sys.exit(f"Gemini API unreachable: {e.reason}")

def models():
    out, token = [], ""
    while True:
        page = call("/models?pageSize=200" + (f"&pageToken={token}" if token else ""))
        out += [m for m in page.get("models", []) if "generateContent" in m.get("supportedGenerationMethods", [])]
        token = page.get("nextPageToken")
        if not token:
            return out

def pick_model(explicit):
    if explicit:
        return explicit if explicit.startswith("models/") else "models/" + explicit
    if os.environ.get("GEMINI_MODEL"):
        return pick_model(os.environ["GEMINI_MODEL"])
    names = [m["name"] for m in models()]
    pro = [n for n in names if "pro" in n and not re.search(r"preview|exp|tts|image|audio|live", n)] or \
          [n for n in names if "pro" in n] or names
    ver = lambda n: [float(x) for x in re.findall(r"\d+(?:\.\d+)?", n)[:2]] or [0]
    return sorted(pro, key=ver)[-1]

def brief_rules():
    # the project's own rules travel with every brief, so Gemini judges by them
    try:
        text = open(os.path.join(os.path.dirname(__file__), "../../CLAUDE.md"), encoding="utf-8").read()
        return text.split("## Module roadmap")[0]
    except OSError:
        return ""

def brief_text(a):
    # the whole brief as text (the CLI reads it on stdin)
    out = [ROLES[a.role], "\nPROJECT RULES (from CLAUDE.md):\n" + brief_rules()]
    for f in a.file or []:
        out.append(f"\n===== FILE {f} =====\n" + open(f, encoding="utf-8", errors="replace").read()[:MAX_FILE])
    if a.stdin:
        out.append("\n===== STDIN =====\n" + sys.stdin.read()[:MAX_FILE])
    out.append("\n===== TASK =====\n" + a.task)
    return "\n".join(out)

def ask_cli(a, exe):
    # Gemini CLI: stdin is joined to the -p prompt; @path pulls a screenshot in
    # (paths relative to the repo root, the CLI's workspace)
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
    imgs = " ".join("@" + os.path.relpath(os.path.abspath(i), root).replace(os.sep, "/") for i in a.image or [])
    cmd = [exe, "-p", ("Look at " + imgs + ". " if imgs else "") + "Do the TASK in the brief above, in your role."]
    model = a.model or os.environ.get("GEMINI_MODEL")
    if model:
        cmd += ["-m", model.split("/")[-1]]
    r = subprocess.run(cmd, input=brief_text(a), capture_output=True, text=True, encoding="utf-8", cwd=root, timeout=900)
    if r.returncode != 0 or not r.stdout.strip():
        sys.exit(f"Gemini CLI failed ({r.returncode}): {(r.stderr or r.stdout)[-800:]}")
    print(f"[gemini cli{(' ' + model) if model else ''} · {a.role}]\n{r.stdout.strip()}")

def ask(a):
    exe = shutil.which("gemini") if a.via in ("auto", "cli") else None
    if a.via == "cli" and not exe:
        sys.exit("Gemini CLI not found on PATH (npm i -g @google/gemini-cli, then run `gemini` once to sign in)")
    if exe:
        return ask_cli(a, exe)
    parts = [{"text": "PROJECT RULES (from CLAUDE.md):\n" + brief_rules()}]
    for f in a.file or []:
        body = open(f, encoding="utf-8", errors="replace").read()
        parts.append({"text": f"\n===== FILE {f} =====\n{body[:MAX_FILE]}"})
    if a.stdin:
        parts.append({"text": "\n===== STDIN =====\n" + sys.stdin.read()[:MAX_FILE]})
    for img in a.image or []:
        mime = mimetypes.guess_type(img)[0] or "image/png"
        parts.append({"inline_data": {"mime_type": mime, "data": base64.b64encode(open(img, "rb").read()).decode()}})
    parts.append({"text": "\n===== TASK =====\n" + a.task})
    model = pick_model(a.model)
    res = call(f"/{model}:generateContent", {
        "systemInstruction": {"parts": [{"text": ROLES[a.role]}]},
        "contents": [{"role": "user", "parts": parts}],
        "generationConfig": {"temperature": a.temperature},
    })
    cands = res.get("candidates") or []
    text = "".join(p.get("text", "") for p in (cands[0].get("content", {}).get("parts", []) if cands else []))
    if not text:
        sys.exit("Gemini gave no answer: " + json.dumps(res)[:800])
    print(f"[gemini {model.split('/')[-1]} · {a.role}]\n{text}")

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("models")
    q = sub.add_parser("ask")
    q.add_argument("task")
    q.add_argument("--role", choices=sorted(ROLES), default="ask")
    q.add_argument("--file", action="append", help="a file Gemini should read (repeatable)")
    q.add_argument("--image", action="append", help="a screenshot Gemini should look at (repeatable)")
    q.add_argument("--stdin", action="store_true", help="also send stdin (e.g. git diff)")
    q.add_argument("--model")
    q.add_argument("--temperature", type=float, default=0.4)
    q.add_argument("--via", choices=["auto", "cli", "api"], default="auto", help="the Gemini CLI or the REST API")
    q.add_argument("--print-brief", action="store_true", help="only print the brief (to hand to a Gemini CLI elsewhere)")
    a = p.parse_args()
    if a.cmd == "models":
        for m in models():
            print(m["name"].split("/")[-1], "·", m.get("displayName", ""))
    elif a.print_brief:
        print(brief_text(a))
    else:
        ask(a)

if __name__ == "__main__":
    main()
