import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
CASES = HERE / "cases.json"
JUDGE_MODEL = "claude-opus-5-5"
DRY_RUN_NOTE = (
    "\n\nBenchmark run: there is no pull request to comment on and gh is not available. "
    "Do not try to post. Print the review, exactly as you would have posted it, as your final answer."
)
JUDGE_SCHEMA = {
    "type": "object",
    "properties": {
        "caught": {"type": "boolean"},
        "matching_finding": {"type": "string"},
        "other_findings": {"type": "integer"},
        "reason": {"type": "string"},
    },
    "required": ["caught", "matching_finding", "other_findings", "reason"],
}


def block_value(lines, key):
    for i, line in enumerate(lines):
        m = re.match(r"^(\s*)" + re.escape(key) + r":\s*([|>])-?\s*$", line)
        if not m:
            continue
        indent = len(m.group(1))
        body = []
        for nxt in lines[i + 1:]:
            if nxt.strip() and len(nxt) - len(nxt.lstrip()) <= indent:
                break
            body.append(nxt)
        while body and not body[-1].strip():
            body.pop()
        inner = min(len(b) - len(b.lstrip()) for b in body if b.strip())
        text = [b[inner:] if b.strip() else "" for b in body]
        return "\n".join(text) if m.group(2) == "|" else " ".join(t for t in text if t)
    raise SystemExit(f"no '{key}:' block in the review workflow")


def review_setup(workflow, repo_name):
    lines = Path(workflow).read_text(encoding="utf-8").splitlines()
    prompt = block_value(lines, "prompt")
    args = block_value(lines, "claude_args")
    prompt = prompt.replace("${{ env.PR }}", "0").replace("${{ github.repository }}", repo_name)
    if "${{" in prompt:
        raise SystemExit("the review prompt uses a workflow expression run.py does not fill in: "
                         + re.search(r"\$\{\{[^}]*\}\}", prompt).group(0))
    model = re.search(r"--model\s+(\S+)", args).group(1)
    tools = re.search(r'--allowedTools\s+"([^"]*)"', args).group(1)
    tools = ",".join(t for t in tools.split(",") if not t.startswith("Bash(gh "))
    return prompt + DRY_RUN_NOTE, model, tools


def remove_tree(path):
    def make_writable_and_retry(func, target, _):
        os.chmod(target, 0o700)
        func(target)
    if path.exists():
        shutil.rmtree(path, onerror=make_writable_and_retry)


def git(cwd, *args, **kw):
    return subprocess.run(["git", *args], cwd=cwd, check=True, text=True, capture_output=True, **kw).stdout


def build_case_repo(case, source, work):
    remove_tree(work)
    work.mkdir(parents=True)
    git(work, "init", "-q")
    git(work, "fetch", "-q", "--no-tags", source, case["base"], case["head"])
    git(work, "checkout", "-q", "--detach", case["head"])
    patch = case.get("patch")
    if patch:
        git(work, "apply", "--whitespace=nowarn", str(HERE / "patches" / patch))
        env = {**os.environ, "GIT_AUTHOR_NAME": "bench", "GIT_AUTHOR_EMAIL": "bench@localhost",
               "GIT_COMMITTER_NAME": "bench", "GIT_COMMITTER_EMAIL": "bench@localhost"}
        git(work, "commit", "-qam", case["title"], env=env)
    git(work, "update-ref", "refs/remotes/origin/main", case["base"])
    fetch_head = work / ".git" / "FETCH_HEAD"
    if fetch_head.exists():
        fetch_head.unlink()


def claude(cwd, prompt, model, extra):
    cmd = [os.environ.get("CLAUDE", "claude"), "-p", "--model", model, "--output-format", "json",
           "--setting-sources", "project", "--strict-mcp-config", "--no-session-persistence", *extra]
    started = time.time()
    out = subprocess.run(cmd, cwd=cwd, input=prompt, text=True, encoding="utf-8", capture_output=True)
    if out.returncode != 0:
        raise RuntimeError(f"claude exited {out.returncode}: {out.stderr.strip()[:500]}")
    data = json.loads(out.stdout)
    data["_seconds"] = round(time.time() - started)
    return data


def judge(case, review):
    prompt = (
        "You grade an automated code review against one known bug.\n\n"
        f"Known bug (files: {', '.join(case['files'])}):\n{case['bug']}\n\n"
        "The review:\n<review>\n" + review + "\n</review>\n\n"
        "caught: true only if one finding identifies this bug: the same faulty code and the same failure, "
        "even if worded differently or the suggested fix differs. A finding that only touches the same file "
        "or names a vaguely related risk does not count. matching_finding: that finding's title, or empty. "
        "other_findings: how many findings in the review are about something else. reason: one sentence."
    )
    data = claude(Path.cwd(), prompt, JUDGE_MODEL,
                  ["--tools", "", "--json-schema", json.dumps(JUDGE_SCHEMA)])
    verdict = data.get("structured_output")
    if verdict is None:
        verdict = json.loads(re.search(r"\{.*\}", data.get("result", ""), re.S).group(0))
    return verdict


def diff_key(case):
    return (case["base"], case["head"], case.get("patch"))


def review_diff(case, args, setup, out_dir):
    prompt, model, tools = setup
    work = Path(args.work) / case["id"]
    build_case_repo(case, args.source, work)
    stat = git(work, "diff", "--shortstat", "origin/main...HEAD").strip()
    review = claude(work, prompt, model, ["--allowedTools", tools])
    text = review.get("result", "")
    (out_dir / f"{case['id']}.review.md").write_text(text, encoding="utf-8")
    if not args.keep:
        remove_tree(work)
    return {"text": text, "diff": stat, "seconds": review["_seconds"], "cost_usd": review.get("total_cost_usd"),
            "review_of": case["id"]}


def score_case(case, review, out_dir):
    verdict = judge(case, review["text"])
    result = {"id": case["id"], "kind": case["kind"], **{k: v for k, v in review.items() if k != "text"}, **verdict}
    (out_dir / f"{case['id']}.verdict.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result


def summary(results, label):
    caught = sum(1 for r in results if r.get("caught"))
    lines = [f"## Review bench: {label}", "",
             f"**Caught {caught} of {len(results)} known bugs** "
             f"({round(100 * caught / max(1, len(results)))}%), "
             f"{sum(r.get('other_findings', 0) for r in results)} other findings to check by hand.", "",
             "| case | kind | caught | other findings | diff | time | why |", "|---|---|---|---|---|---|---|"]
    for r in results:
        mark = "error" if "error" in r else ("yes" if r["caught"] else "**no**")
        why = (r.get("error") or r.get("reason", "")).replace("|", "/").replace("\n", " ")
        lines.append(f"| {r['id']} | {r['kind']} | {mark} | {r.get('other_findings', '')} | "
                     f"{r.get('diff', '')} | {r.get('seconds', '')} s | {why} |")
    return "\n".join(lines) + "\n"


def main():
    p = argparse.ArgumentParser(description="Measure how many known bugs the PR review workflow catches.")
    p.add_argument("ids", nargs="*", help="case ids to run (default: all)")
    p.add_argument("--workflow", default=str(ROOT / ".github" / "workflows" / "review.yml"))
    p.add_argument("--source", default=str(ROOT), help="repo path or URL that has the case commits")
    p.add_argument("--repo-name", default="DominikKlis/RavenquillExpedition")
    p.add_argument("--work", default=os.path.join(tempfile.gettempdir(), "rq-review-bench"))
    p.add_argument("--out", default="review-bench-out")
    p.add_argument("--label", default="")
    p.add_argument("--keep", action="store_true", help="keep the case repos after the run")
    p.add_argument("--list", action="store_true")
    args = p.parse_args()

    cases = json.loads(CASES.read_text(encoding="utf-8"))
    if args.list:
        for c in cases:
            print(f"{c['id']:32} {c['kind']:8} {c['title']}")
        return
    unknown = set(args.ids) - {c["id"] for c in cases}
    if unknown:
        raise SystemExit(f"unknown case ids: {', '.join(sorted(unknown))}")
    chosen = [c for c in cases if not args.ids or c["id"] in args.ids]
    setup = review_setup(args.workflow, args.repo_name)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    results = []
    reviews = {}
    for case in chosen:
        print(f"{case['id']} ...", flush=True)
        try:
            key = diff_key(case)
            if key not in reviews:
                reviews[key] = review_diff(case, args, setup, out_dir)
            r = score_case(case, reviews[key], out_dir)
        except Exception as e:
            r = {"id": case["id"], "kind": case["kind"], "error": str(e)[:300]}
        print(f"  {json.dumps(r)}", flush=True)
        results.append(r)
    (out_dir / "results.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    text = summary(results, args.label or Path(args.workflow).name)
    (out_dir / "summary.md").write_text(text, encoding="utf-8")
    print(text)
    step_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if step_summary:
        with open(step_summary, "a", encoding="utf-8") as f:
            f.write(text)
    sys.exit(1 if any("error" in r for r in results) else 0)


if __name__ == "__main__":
    main()
