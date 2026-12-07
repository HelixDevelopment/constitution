# Badge Row FAQ — real questions about the computed README badges

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:17:37Z |
| Status | active |
Questions users actually ask about `scripts/badges/`. Reference detail is in
[`../manuals/badge_row_manual.md`](../manuals/badge_row_manual.md); walkthroughs in
[`../guides/badge_row_guide.md`](../guides/badge_row_guide.md).

---

**`--check` exited 2 and printed no row at all. Why not just mark the badge red?**

Because exit 2 is not a verdict about the tree — it is the computer saying it could not measure.
A missing source of truth cannot be rendered red or green without inventing the answer, and
inventing a colour is precisely the bluff §11.4.259(C) forbids (§11.4.201). The three codes are
deliberately distinct: `0` computed and agreed, `1` computed and disagreed, `2` could not compute.
Collapsing 2 into 1 would make "the index is missing" look identical to "the index is stale", and
those need different fixes.

---

**A badge is red but the tree looks fine. Is the badge wrong?**

No. The badge is a statement about a specific input pair. `--facts` prints those inputs, and the
red badge names which pair disagrees:

- `Anchors` / `Progressive` compare a recorded SHA-256 against the current one. Red means
  `Constitution.md` changed and `constitution_index.yaml` or `progressive/catalog.json` was not
  regenerated. The badge is right; the generated artifact is behind.
- `Submodules` compares counts. Red means a `.gitmodules` `path =` has no mode-160000 entry, or the
  reverse. Again the badge is right.
- `Gates` goes amber up to 10 % unpaired and red beyond, and prints the unpaired names.

If `--facts` shows the pair agreeing and the badge is still red, you have found a defect in the
computer — run `--selftest` and report it, do not hand-edit the colour.

---

**Why is `Twins` gray and not green?**

The formats-export switch ships `false` (`config/formats_export.conf`). With the switch off, no
`.html` / `.pdf` / `.docx` siblings are produced, so sibling parity is a class that **does not
apply**. The closed vocabulary has gray for exactly this, and gray never moves the Readiness gauge.
Green would claim "all twins are current" about a set with no members, which is a claim about
nothing. §11.4.106(E) requires the skip be announced rather than silent — `markdown only` is that
announcement.

---

**I turned the switch off and a red `Twins` went away. Is that a fix?**

That is changing the measurement to change the answer. It is only legitimate if the project has
genuinely stopped producing exports — a decision, recorded as one (`docs/context/doc_export.policy`
or the conf value), not a way to clear a badge before a commit. If exports are still being
produced, the correct response is to regenerate the stale sibling or declare the staleness pending
in the canon header, which is what earns amber.

---

**Why is `Version` amber on a release? It says `PROVISIONAL` nowhere I can see.**

The rule matches `PROVISIONAL` in **any letter case** anywhere in the release heading. That is
deliberate (§11.4.290): a provisional pre-release must never turn the Readiness gauge green. The
cost is a conservative false amber when a *final* release heading happens to contain the word in
prose. The manual states that precondition explicitly rather than hiding it — a conservative amber
is cheaper than a provisional release reading `ready`.

---

**I added a static badge and the whole row disappeared. Why?**

A static line outside the strict grammar makes the computer exit 2 and print no row. That is the
designed behaviour, not a crash: half a valid row would silently drop a derived badge from the
README. The stderr message gives the file and line number and states the grammar:

`![alt](https://url)` or `[![alt](https://url)](https://link)`, with no spaces, quotes, angle
brackets, backticks or parentheses inside the URLs.

The second common cause is an alt collision — a static alt may not reuse a derived badge alt or an
earlier static line's alt, and the message names the duplicate.

---

**Can I just add a plain `https://img.shields.io/...` line with my own colour?**

Only by declaring it as a static badge, and static badges are exempt from the colour and provenance
gates by design — they carry no computed value. A badge with a *computed* value must be a derived
badge, appended to the row by the computer, with a section in `docs/BADGES.md` naming its source.
Adding a hand-coloured badge for something that has a source of truth is the hand-typed colour
§11.4.259(C) forbids.

---

**`--check` fails but the row visibly looks identical. What differs?**

Whitespace and badge order are part of the comparison. The row is one line with single spaces
between badges, in the fixed order Version, Anchors, Groups, Gates, Mutation, Progressive,
Submodules, Twins, Readiness, then stats. A reordered or re-wrapped row differs even when every
badge renders the same. Regenerate with `--print` and replace the line wholesale rather than editing
it.

---

**Does the computer reach the network?**

No. It has no network code of its own; badge *images* are fetched by the renderer that displays the
README, not by the computer. The static badge host matters for rendering — `deepwiki.com/badge.svg`
was tried and is not an image endpoint (it answers a bot-protection page), which is why the
`config/static_badges.list` header records that the host must be one the repository renders from.
A badge that renders as a broken image is a broken badge even though nothing failed locally.

---

**The Readiness gauge says `attention` but I only see one amber badge.**

That is how the composite works: green only when every constituent is green, amber when any is amber
and none red, red when any is red. One amber badge is enough for `attention`. Gray badges are
excluded from the scan entirely, so a gray `Twins` cannot hold the gauge at amber.

---

**What does `--selftest` actually prove?**

That the computer still distinguishes its three cases. It builds a tree where every badge is
genuinely green (must pass), seeds a defect that must turn a badge red (must fail), and removes a
source (must return BLIND, exit 2). It also checks the amber form and the `PROVISIONAL` heading case.
A comparator that passed its golden-bad case would be the defect, so the failure direction is
asserted, not assumed (§11.4.107(10)).

It does *not* prove the badge set is the right badge set for your project, only that each badge
computes as declared.

---

**Can I point it at another checkout?**

Yes: `--root DIR`. The script first clears the caller's repository-locating `GIT_*` variables, so a
`--root` pointed at another tree is measured in that tree rather than in whatever repository your
shell was inside. If it reports `BLIND: missing scripts/gates`, `--root` is not a constitution tree.

---

**Why does a stale sibling read red instead of amber?**

Amber is reserved for staleness the canon header **declares** as pending regeneration. Undeclared
staleness is red, because nobody has asserted that it is understood. The distinction is the
difference between "we know and have scheduled it" and "nobody has looked" — and only the first is
an honest amber.
