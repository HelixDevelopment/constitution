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
