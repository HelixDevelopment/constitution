# tests/release/fixtures/evidence_census/evidence_census_needle.py - control needles of the Python half of the evidence census (rev 5, 1.2).
# Block format as in evidence_census_needle.sh. Not executed, not scanned by the census.
#@needle py-refs-tags-f-string expect=FAIL tokens=refs/tags
def tag_exists(repo, tag):
    return git(repo, "rev-parse", "-q", "--verify", f"refs/tags/{tag}")
#@needle py-list-form-cat-file expect=FAIL tokens=cat-file
subprocess.run(["git", "cat-file", "-t", tag])
#@needle py-doubled-brace-peel expect=FAIL tokens=^{commit}
git(repo, "rev-parse", f"{end}^{{commit}}")
#@needle py-open-path expect=FAIL tokens=release-evidence
data = open("docs/qa/release-evidence/x").read()
#@needle py-var-token expect=FAIL tokens=QA_EVIDENCE
x = os.environ["QA_EVIDENCE"]
#@needle py-comment-only expect=none
# docs/qa/release-evidence/x and git cat-file refs/tags are only a comment
x = 1
#@needle py-docstring expect=none
"""A docstring that names refs/tags, git show and docs/qa/release-evidence."""
#@needle py-describe expect=FAIL tokens=describe
git(repo, "describe", "--tags")
#@needle py-fabricated expect=none
y = "NOT_AN_EVIDENCE_TOKEN_x9"
# ---- the git add -A class in Python (design 3.1): list-form and string-form commands
#@needle py-add-list-form expect=add:1 tokens=add-all
subprocess.run(["git", "add", "-A"])
#@needle py-add-list-with-variable expect=add:1 tokens=add-all
subprocess.run(["git", "-C", root, "add", "--all"], check=True)
#@needle py-add-dot expect=add:1 tokens=add-all
subprocess.check_call(["git", "add", "."])
#@needle py-stage-cluster expect=add:1 tokens=add-all
subprocess.run(("git", "stage", "-Af"))
#@needle py-add-string-form expect=add:1 tokens=add-all
subprocess.run("git add -A", shell=True)
#@needle py-commit-a expect=add:1 tokens=commit-a
subprocess.run(["git", "commit", "-qam", msg])
#@needle py-rm-r expect=add:1 tokens=rm-r
subprocess.run(["git", "rm", "-rf", path])
#@needle py-add-dir expect=add:1 tokens=add-dir
subprocess.run(["git", "add", "docs/qa/"])
#@needle py-add-named expect=add:0
subprocess.run(["git", "add", path])
#@needle py-commit-plain expect=add:0
subprocess.run(["git", "commit", "-m", msg])
#@needle py-add-in-message expect=add:0
raise SystemExit("run git add -A first")
#@needle py-add-in-docstring expect=add:0
"""Never run git add -A here."""
#@needle py-add-in-comment expect=add:0
# subprocess.run(["git", "add", "-A"]) is a comment
#@needle py-add-other-command expect=add:0
subprocess.run(["ls", "add", "-A"])
