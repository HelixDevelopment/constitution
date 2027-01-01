# Memory snapshot: project_operator_decisions_2026_12_31

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Original frontmatter:

```yaml
name: operator-decisions-2026-12-31
description: "V74 validation re-run, PR rounds, cut inputs, LLM Catalog, Helix Terminator, constitution polish, job_seeker pause"
metadata:
  node_type: memory
  type: project
  originSessionId: e6360c57-1676-4907-adef-c06e287136dc
  modified: 2026-12-31T19:12:14.106Z
```

Answers via the question tool, 2026-12-31, about 19:40-20:10 CET.

**V74 validation:** pause heavy fan-out; re-run the full recent-work validation on the NVMe clone `const-v74-r5` with validator `--timeout 3600` only (tracked 600 s `go test` timeout unchanged). PR #189 continues to final round 3. PRs #183 and #184 got one extra round; both ended GO-with-follow-ups.

**Cut inputs:** operator ticked platform tokens, Jev live checkout path, `claude auth login`, cut authorisation + CON-574/645 and said "do it all fully autonomously". Agents still cannot supply tokens, the Jev path or the auth login; a missing platform is a SKIP.

**LLM Catalog:** product = movie catalog (`/mnt/DATA1TB/projects/llm_catalog`); commercial/public class (TMDB commercial terms); surface "all of it" (UI + Firebase + release gate in scope); PRIVATE secrets submodule; pr mode, author agent merges; operator rotates the TMDB credentials found in git history; tests may read the data dir and real SMB hosts read-only (variable names only); phase 2 waits for the V74 tag.

**Helix Terminator:** = `/mnt/DATA7TB/projects/helix_terminator`; products = server stack (Go) + Flutter clients; repo PRIVATE + private secrets submodule; drop the unpushed open-design commit (after backup); merge authoritative branches, retire merged ones, ask per ref; production target later; GDPR only; provisional pre-release class allowed; operator supplies test credentials via the private submodule (by variable name).

**Constitution polish:** tombstone anchors 62/64/205 as never allocated; stay SLSA L2; pdftotext optional with documented SKIP; OWASP Agentic Top 10 appendix (process-doc); study bwrap/landlock sandbox layer (feasibility only, after tag); V74 changelog quotes a measured gate-debt number.

**job_seeker:** "Skip any work on job seeker proj" — do no job_seeker work. Earlier answers: 0.1.0 tag on RC commit with 3 identical runs; T120 gates the tag; personal-data gate answered both ways (conflict, open); MS-7/8 keep as is. Whether milosvasic.ru site work is also paused is UNCONFIRMED (treated as paused).
