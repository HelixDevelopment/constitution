# Kimi login procedure — two subscriptions, first try, no guessing

**Revision:** 3
**Last modified:** 2026-12-07T15:13:09Z
**Status:** authoritative procedure (not executed by its author — see §9)
**Authority:** `docs/multi_subscription/KIMI_TRUTH.md` (the corrected ground truth) + the installed package
source read first-hand on this host (`pi-multi-account` 1.29.0, `@earendil-works/pi-ai` 1.8.0). Where the two
disagree, the code governs and the disagreement is named.

**Scope discipline (§11.4.293).** This document *is* the deliverable: it installs nothing, writes no
`auth.json`, logs in nothing, and reads no credential value. Every factual claim cites either
`KIMI_TRUTH.md` §n (itself `file:line`-cited into published tarballs) or a `file:line` that was read
first-hand on this host on 2026-12-07. Anything not verifiable that way is in the **UNCONFIRMED register
(§8)** and is never asserted.

---

## 0. The answer in one paragraph

A Kimi subscription is **one `auth.json` entry under one provider id**; two subscriptions are **two entries**
(`kimi-coding` and `kimi-coding-account-2`), never two fields of one entry (`KIMI_TRUTH.md` §3.1). The
operator's previous failure was not a wrong command — it was that the multi-account extension had been
installed **mid-session and therefore never loaded**, so the `/login` picker never offered a numbered slot and
every login wrote the same key over the previous one (commit `a6a44529`; `EXTENSION_OWNERSHIP.md`
§"Why a custom extension exists at all"). The procedure below therefore begins by proving the extension is
loaded, then logs in slot 1, then logs in slot 2 **into the numbered slot when the picker offers it** and
otherwise uses **capture-after** — each login's credential is copied out to a named slot file immediately, so
the second login can overwrite `auth.json` without destroying the first subscription, and the store is then
rebuilt from the slot files.

---

## 1. What a Kimi login actually writes

| Fact | Source |
| --- | --- |
| `auth.json` is a flat map `provider id → ONE credential blob` (`type Auth = Record<string, AuthBlob>`) | `KIMI_TRUTH.md` §3.1 — `pi-multi-account-1.29.0/auth-file-transaction.ts:11` |
| Pi resolves exactly one credential per provider id, so a second account **cannot** live inside one key | `KIMI_TRUTH.md` §3.1 — `pi-ai/dist/auth/resolve.js:24` |
| The base Kimi provider id is `kimi-coding`, display name `Kimi For Coding`, with an api-key method (`Kimi API key`, env `KIMI_API_KEY`) **and** a subscription method (`Kimi Code (subscription)`, login label `Sign in with Kimi Code`) | first-hand: `~/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-ai/dist/providers/kimi-coding.js:7-19` |
| The Kimi login is an **RFC 8628 device-code flow** against `https://auth.kimi.com`: it prints a user code plus a verification URI, polls every 5 s, and the device authorisation expires after 15 min | first-hand: `.../pi-ai/dist/auth/oauth/kimi-coding.js:4,14-15`; notification payload at `:207-213` |
| The stored blob is exactly `{type:"oauth", access, refresh, expires}` — **no account id field** | first-hand: `.../pi-ai/dist/auth/oauth/kimi-coding.js:215` |
| The access token is a JWT whose claims are `client_id, user_id, scope, token_id, device_id, region, type, iss, sub, exp, nbf, iat, jti` — `user_id` and `sub` are account-identifying; `jti`, `token_id`, `iat`, `exp` are per-token | first-hand, measured on this host 2026-12-07 (claim **names** only; no value reproduced) |
| There is **no Kimi quota endpoint**: `/usage`, `/quota`, `/me`, `/subscription` all 404, so no 5-hour/7-day bucket exists to display or to pre-empt | `KIMI_TRUTH.md` §4.2 — `pi-multi-account-1.29.0/usage.ts:1257-1267` |
| `KIMI_API_KEY` does **not** override the subscription: the stored OAuth blob outranks ambient env in the built-in provider | `KIMI_TRUTH.md` §5 — `pi-ai/dist/auth/resolve.js:17,24,26-28,35-38` |

**Consequence for the operator.** "Two Kimi subscriptions" is a claim about **the set of keys in `auth.json`**,
not about anything Pi displays. The only trustworthy verification is that set plus a per-key account
identifier — §5 gives both.

---

## 2. The exact name of the second key

**`kimi-coding-account-2`.** Derived, not guessed:

| Step | Evidence |
| --- | --- |
| Slot ids are minted as `index <= 1 ? base : \`${base}-account-${index}\`` | first-hand: `~/.pi/agent/npm/node_modules/pi-multi-account/index.ts:2597-2617` (`slotId`, decisive line **2616**) |
| `base` for the Kimi family is the literal `"kimi-coding"` | first-hand: same file `:2609-2610` (`family === "kimi-coding" ? "kimi-coding"`) and `:3098` (`const KIMI_BASE = "kimi-coding";`) |
| Slot **1 is the bare base id** — the base provider is native and is never aliased | first-hand: `index.ts:2616`; `:6412` (`if (index <= 1) continue; // base provider is native`); `:3160` (`if (id === KIMI_BASE) return;`) |
| Therefore **`kimi-coding-account-1` never exists** | same three lines; matches `KIMI_TRUTH.md` §3.2 |
| The next slot is the **first free index ≥ 2**: the `add` handler probes `n = 2` upward while `auth[slotId(family, n)]` is already taken | first-hand: `index.ts:9637-9660` |
| This host currently holds `kimi-coding` (`type: oauth`) and **no** `kimi-coding-account-*` key | measured 2026-12-07 (key + type listing only) — also the state recorded in `KIMI_TRUTH.md` §7.3 |

So with `kimi-coding` present and `-account-2` absent, the second Kimi subscription's key is exactly
**`kimi-coding-account-2`**. The picker entry for it is labelled **`Kimi For Coding (kimi-coding-account-2)`**
— both the provider name and the OAuth method name are built from the slot id
(first-hand: `index.ts:3154-3169`, `registerKimiSlot`; `name: \`Kimi For Coding (${id})\`` at `:3163`, and the same
string passed as the OAuth method name at `:3167`).

> **Correction to the draft guide (`KIMI_TRUTH.md` §1 claim 2, §3.4).** The draft said `/login kimi-coding`
> stores `kimi-coding-account-1/2`. Both halves are wrong: no `-account-1` exists, and **the provider is not
> an argument to `/login` at all** on this lineage — `pi-multi-account` 1.29.0's own README states it:
> *"Pi 0.79.3 does not accept a provider argument after `/login`; select the account slot from the interactive
> provider picker instead."* (`~/.pi/agent/npm/node_modules/pi-multi-account/README.md:72-73`). The picker is
> the only route.

---

## 3. Preconditions — all five, before any login

Nothing in this section writes a credential. Do not skip 3.1; it is the step whose absence caused the
measured overwrite.

### 3.1 Prove the multi-account extension is LOADED (not merely installed)

Inside Pi, type:

```
/multi-account status
```

**You will see** a notification beginning `pi-multi-account: enabled · auto-discover ON` followed by the
current model, rotation, `Registered login slots:`, `Cooldowns:` and `Invalidated (need re-login):` lines
(format documented first-hand at `~/.pi/agent/npm/node_modules/pi-multi-account/README.md:88-96`).

- **Pass** → the extension is loaded; continue.
- **Pi reports an unknown command / no such command** → the extension is *installed but not loaded*. This is
  the exact measured failure mode: `pi-multi-account` 1.29.0 was installed mid-session, so `/multi-account`
  and `/login` were both served by Pi's built-in auth and a second login replaced the first credential
  (commit `a6a44529`; `EXTENSION_OWNERSHIP.md` §"Why a custom extension exists at all").
  **Act: quit Pi completely, relaunch, repeat 3.1 once.** Still unknown → **STOP** (§7, A1). Do not proceed
  to any login: without the extension every login writes the same key.

It *is* registered in `settings.json` on this host (measured 2026-12-07:
`npm:pi-multi-account` present in `~/.pi/agent/settings.json` `packages`), so a relaunched session is expected
to load it — but "expected" is not "observed", which is why this is a step and not an assumption.

### 3.2 Record what is in the store now, and preserve the incumbent

The host currently has a `kimi-coding` OAuth blob whose **access token expired at 2026-10-18T17:56:51Z**
(measured: JWT `exp` = 1792346211). Only its refresh token is live. Its provenance — which subscription it is
— is **UNKNOWN**.

Two consequences, both load-bearing:

1. The incumbent may or may not be one of the two Allegretto subscriptions. That is an **operator decision**,
   not something this document may assume.
2. When a login writes `kimi-coding`, the incumbent's refresh token is **gone from the host** unless it was
   copied out first. So copy it out first (3.3) — that makes the overwrite reversible instead of destructive.

Read-only inventory (no value printed):

```bash
node -e 'const a=require(process.env.HOME+"/.pi/agent/auth.json");for(const k of Object.keys(a))console.log(k,(a[k]||{}).type||"-")'
```

**You will see** one line per provider, e.g. a `kimi-coding oauth` line and the `fcm-*` / `deepseek`
`api_key` lines — the same shape recorded in `KIMI_TRUTH.md` §7.3 (that document listed seven keys; this host
now shows eight, the extra one being `anthropic`). `kimi-coding-account-2` is **absent**, which is the state
this procedure starts from.

### 3.3 Capture-after, slot 0: copy the incumbent out before anything overwrites it

This is the capture-after primitive (the whole of `pi-msub`'s design — `EXTENSION_OWNERSHIP.md`: *"It captures
the credential after each login into a named slot file, so the unreliable picker is never in the decision
path"*; declared as defect `credential-overwrite-on-relogin` in
`scripts/agent_extensions/pi_required_packages.tsv:101`). It writes one 0600 file in one 0700 directory and
prints a **hash only**:

```bash
node -e '
const fs=require("fs"),path=require("path"),{createHash}=require("crypto");
const [label,srcKey]=process.argv.slice(1);
const A=process.env.HOME+"/.pi/agent/auth.json";
const dir=process.env.HOME+"/.pi/agent/msub-slots";
const a=JSON.parse(fs.readFileSync(A,"utf8"));
const e=a[srcKey];
if(!e||e.type!=="oauth"||typeof e.access!=="string"||typeof e.refresh!=="string"){
  console.error("ABORT: "+srcKey+" is not an oauth blob with access+refresh");process.exit(2);}
const seg=e.access.split(".");
if(seg.length!==3){console.error("ABORT: access token is not a JWT");process.exit(2);}
const p=JSON.parse(Buffer.from(seg[1],"base64url").toString("utf8"));
if(!p.user_id){console.error("ABORT: JWT carries no user_id claim");process.exit(2);}
const h=createHash("sha256").update(p.user_id).digest("hex").slice(0,12);
fs.mkdirSync(dir,{recursive:true,mode:0o700});
const f=path.join(dir,label+".slot.json");
fs.writeFileSync(f,JSON.stringify({label,source_key:srcKey,account_id_hash:h,
  captured_at:new Date().toISOString(),blob:e},null,2),{mode:0o600});
console.log("captured "+label+" from "+srcKey+"  account_id_hash="+h);
' incumbent kimi-coding     # ← the two words to change: <label> <auth.json key>
```

**You will see** `captured incumbent from kimi-coding  account_id_hash=<12 hex>`.
Write that hash down; it is the incumbent's account identity and it is the value that proves later whether the
incumbent was replaced or merely re-authenticated.

- **ABORT** on any `ABORT:` line — that means the store is not the shape this procedure expects; stop at §7 A2.
- The file contains a **live refresh token**. Per `§11.4.10` / `§11.4.303` it must never enter any repository,
  any ticket, any log, or any chat. It stays in `~/.pi/agent/msub-slots/` (0700) and is deleted once the
  procedure is finished (§6.4).

### 3.4 Back up the store (§9.2 pre-operation backup)

```bash
stamp=$(date -u +%Y%m%dT%H%M%SZ)
cp -a "$HOME/.pi/agent/auth.json" "$HOME/.pi/agent/auth.json.backup-$stamp"
chmod 600 "$HOME/.pi/agent/auth.json.backup-$stamp"
ls -l "$HOME/.pi/agent/auth.json.backup-$stamp"
```

**You will see** the new backup file listed with mode `-rw-------`. If it is not listed, stop (§7 A3) — every
remaining step assumes a restorable pre-state.

### 3.5 Decide the incumbent's fate (operator decision, recorded)

| Situation | Slot 1 action |
| --- | --- |
| The incumbent **is** Allegretto subscription #1 | Keep it. Skip step 4's login, and re-run the §3.3 capture with the label `kimi-1` so every later label is uniform for §6.3. |
| The incumbent is **a different** subscription you want to keep in the pool | It cannot be slot 1 *and* stay if slot 1 is re-pointed. Either keep it as slot 1 and put both Allegrettos in slots 2 and 3 (`kimi-coding-account-2`, `kimi-coding-account-3` — the same `slotId` rule, `index.ts:2616`), or accept its replacement (it stays recoverable in `incumbent.slot.json` and can be restored later by the same materialise step as §5.3). |
| The incumbent is dead / unknown / unwanted | Replace it. Nothing is lost — `incumbent.slot.json` holds it. |

This is the one decision this document cannot make for the operator. What it *can* do is guarantee the
decision is reversible, which 3.3 and 3.4 do.

---

## 4. Log in subscription #1 into the BASE slot (`kimi-coding`)

### 4.1 Point slot 1 at Allegretto #1

```
/login
```

**You will see** an interactive provider picker. Choose **`Use a subscription`** (the `pi-multi-account`
README's own example, `README.md:63-70`), then choose **`Kimi For Coding`** — the *bare* name, no parentheses;
that is Pi's built-in provider (`providers/kimi-coding.js:9`). Then choose the subscription method
**`Sign in with Kimi Code`** (`providers/kimi-coding.js:16`; the method's own name is
`Kimi Code (subscription)`, `:14`).

Do **not** pick an entry whose name is `Kimi For Coding (kimi-coding-account-N)` in this step — that is slot N,
and it is §5.2's choice.

### 4.2 Complete the device-code flow

**You will see** a device notification carrying a short **user code** and a **verification URL** with the code
pre-filled (`verificationUriComplete`, `kimi-coding.js:204-210`). Open the URL, approve the sign-in for
**Allegretto subscription #1**, and return to Pi.

- Poll interval is 5 s (`DEFAULT_POLL_INTERVAL_SECONDS`, `kimi-coding.js:15`).
- The device authorisation expires after **15 minutes** (`DEVICE_CODE_TIMEOUT_SECONDS`, `kimi-coding.js:14`).
  On expiry Pi reports `Kimi Code device authorization expired. Please restart login.` (`:142`); a denial
  reports `Kimi Code login was denied.` (`:145`). Both are recoverable: re-run 4.1. A denial is **not** a
  reason to try a different slot.
- On success Pi writes `{type:"oauth", access, refresh, expires}` under **`kimi-coding`** (`:215`;
  store shape `KIMI_TRUTH.md` §3.1).

### 4.3 Capture subscription #1 immediately (capture-after)

Re-run the §3.3 command with its **final two words changed** from `incumbent kimi-coding` to
`kimi-1 kimi-coding`. (The words after the closing quote of `node -e` are the label and the source key; the
script body is unchanged every time.)

**You will see** `captured kimi-1 from kimi-coding  account_id_hash=<12 hex>`.

Two checks, both mandatory:

1. **`kimi-1`'s hash must differ from `incumbent`'s hash.** Equal hashes mean the login re-authenticated the
   *same* account — you have not added a subscription, you have refreshed one. If so: §7 A4.
2. **If the hash is identical to the previous capture and you expected a change, the capture ran too early**
   (the login had not flushed to disk yet). Wait 2 s, re-run, re-compare. The file is overwritten each run, so
   a stale read is self-correcting; a stale *comparison* is not — always compare hashes, never timestamps.

### 4.4 Confirm Pi sees slot 1

```
/multi-account rediscover
```

**You will see** `pi-multi-account: rediscovered accounts (no auth.json change). Rotation: … → kimi-coding → …`
— the `(no auth.json change)` variant is expected here, because `kimi-coding` already existed
(first-hand: `index.ts:9632-9635` for the message text). What matters is that `kimi-coding` is listed.

---

## 5. Log in subscription #2 — Lane A (preferred) or Lane B (fallback)

### 5.1 Ask the extension which slot is free, and confirm it is registered

```
/multi-account add kimi
```

**You will see, verbatim** (first-hand: `index.ts:9678-9685`):

```
pi-multi-account: run /login, choose "Use a subscription", select kimi-coding-account-2, then run /multi-account rediscover
```

That message is itself the proof that the extension computed slot **2** as free. Then confirm the slot is
actually *registered* (registered ≠ merely named — only a registered slot has an OAuth method the picker can
drive):

```
/multi-account status
```

**You will see** the `Registered login slots:` line (README `:94`) and it must contain
**`kimi-coding-account-2`**.

- **Present** → use **Lane A** (§5.2).
- **Absent**, or `/multi-account add kimi` above reported `no free kimi slot` → use **Lane B** (§5.3). Do not
  attempt Lane A with an unregistered slot: choosing the base entry "and hoping" is precisely the overwrite.

> Why the slot is expected to be registered on this host: `syncRegisteredSlots()` admits the Kimi family and
> deliberately provisions one **spare** slot at index ≥ 2 so the picker can offer it —
> `index.ts:6389-6403` (comment at `:6389-6392`, loop at `:6396-6398`). With `kimi-coding` present and
> `-account-2` free, `wanted = {1, 2}` → `kimi-coding-account-2` is registered with its own `oauth` block
> (`registerKimiSlot`, `:3153-3166`).
> Whether that OAuth block can complete a login on this host is **structurally** satisfied but not
> **executed**: the slot's flow resolves Pi's own Kimi OAuth through
> `requirePiAiOauth().kimi` (`index.ts:3126-3145`), whose bridge is built from the host's builtin provider
> factories (`adaptProviderFactories`, `index.ts:245-268`, requiring `login`+`refresh` functions on
> `oauth("kimi-coding")`); the installed `pi-ai` 1.8.0 declares exactly that
> (`providers/kimi-coding.js:11-19` via `lazyOAuth`, whose `login`/`refresh` are eager functions —
> `dist/auth/helpers.js:38-52`), and `builtinProviders()` includes `kimiCodingProvider()`
> (`providers/all.js:19,101`). This is the item `KIMI_TRUTH.md` §9 flagged as unexecuted; it is still
> unexecuted, and Lane B exists so that a failure here costs nothing.

### 5.2 Lane A — log in straight into the numbered slot (no overwrite possible)

```
/login
```

Choose **`Use a subscription`** → **`Kimi For Coding (kimi-coding-account-2)`** → **`Sign in with Kimi Code`**
→ complete the device flow for **Allegretto subscription #2**.

**You will see** the same device-code notification as §4.2. On success Pi writes the credential under the key
**`kimi-coding-account-2`** and leaves `kimi-coding` untouched.

**Failure you may see instead, and its meaning:** Pi reports
`pi-multi-account: subscription (OAuth) login is unavailable — …` or
`pi-multi-account: this @earendil-works/pi-ai exposes no Kimi OAuth flow; upgrade pi-ai to log Kimi slots in
via subscription.` (texts first-hand: `index.ts:292-294` and `:3134`). That means the slot-level flow cannot
run on this host — **switch to Lane B**. It does **not** mean the base login is broken, so do not retry 5.2.

Then capture slot 2 the same way — §3.3's command with the final two words changed to
`kimi-2 kimi-coding-account-2` — and read the line it prints:

**You will see** `captured kimi-2 from kimi-coding-account-2  account_id_hash=<12 hex>` — and this hash must
differ from `kimi-1`'s. Equal → the same subscription went into both slots (§7 A4: this is the one mistake
for which the store offers no automatic guard, see §6.3).

Finish with §5.4.

### 5.3 Lane B — capture-after, when the numbered slot is not offered

Lane B deliberately performs the overwrite **with the first subscription already safe in a slot file**, then
rebuilds the store from the slot files. This is the pattern `pi-msub` automates
(`EXTENSION_OWNERSHIP.md`; `pi_required_packages.tsv:101`).

**B1. Log in subscription #2 into the base entry.**

```
/login
```

→ **`Use a subscription`** → **`Kimi For Coding`** (bare) → **`Sign in with Kimi Code`** → complete the device
flow for **Allegretto subscription #2**.

`kimi-coding` now holds subscription **#2**. Subscription **#1 is safe only in `kimi-1.slot.json`** — do not
close Pi, do not open a second session, do not run another `/login` before B2.

**B2. Capture it immediately, into slot 2's file** — §3.3's command with the final two words changed to
`kimi-2 kimi-coding` (the **base** key: in Lane B the second subscription is what `kimi-coding` now holds).

**You will see** `captured kimi-2 from kimi-coding  account_id_hash=<12 hex>`. This hash must differ from
`kimi-1`'s — if it is equal, both logins were the same subscription and the pool has gained nothing (§7 A4).

**B3. Quit Pi.** Two writers must not race on `auth.json`; the extension's own writer replaces the file
atomically (`KIMI_TRUTH.md` §3.1 — `auth-file-transaction.ts:21-29`), and a second writer while Pi is live is
exactly the kind of unowned race the pool must not have.

**B4. Rebuild both keys from the slot files** (same atomic shape: temp file in the same directory, then rename):

```bash
node -e '
const fs=require("fs"),path=require("path");
const A=process.env.HOME+"/.pi/agent/auth.json";
const dir=process.env.HOME+"/.pi/agent/msub-slots";
const [l1,l2]=process.argv.slice(1);
const rd=l=>JSON.parse(fs.readFileSync(path.join(dir,l+".slot.json"),"utf8"));
const s1=rd(l1), s2=rd(l2);
if(s1.account_id_hash===s2.account_id_hash){
  console.error("ABORT: both slot files hold the SAME subscription ("+s1.account_id_hash+")");process.exit(2);}
for(const s of [s1,s2]) if(!s.blob||s.blob.type!=="oauth"||!s.blob.access||!s.blob.refresh){
  console.error("ABORT: slot file "+s.label+" lacks a complete oauth blob");process.exit(2);}
const a=JSON.parse(fs.readFileSync(A,"utf8"));
a["kimi-coding"]=s1.blob;            // subscription 1 -> base slot
a["kimi-coding-account-2"]=s2.blob;  // subscription 2 -> numbered slot
fs.writeFileSync(A+".tmp",JSON.stringify(a,null,2)+"\n",{mode:0o600});
fs.renameSync(A+".tmp",A);
console.log("materialised kimi-coding <- "+l1+" ("+s1.account_id_hash+")");
console.log("materialised kimi-coding-account-2 <- "+l2+" ("+s2.account_id_hash+")");
' kimi-1 kimi-2
```

**You will see** two `materialised …` lines with **two different** hashes. An `ABORT:` line means nothing was
written — the store is untouched and you are still in the pre-B4 state, which is safe.

**B5. Relaunch Pi** and confirm the extension loaded (§3.1 again), then `/multi-account rediscover`.

### 5.4 Confirm the rotation contains BOTH subscriptions

```
/multi-account rediscover
/multi-account accounts
/multi-account status
```

**You will see:**

- `rediscover` → `pi-multi-account: rediscovered accounts. Rotation: … → kimi-coding → kimi-coding-account-2 → …`
  (with `(no auth.json change)` omitted when the store changed, `index.ts:9632-9633`).
- `accounts` → one row **per slot**, including both Kimi slots (`README.md:112` describes the columns; provider-
  reported alias/email may be blank for Kimi, which is **not** a failure — see §8).
- `status` → `Registered login slots:` contains both slot ids.

The family classifier is what groups them for rotation:
`kimi-coding` and every `kimi-coding-account-\d+` classify to the single family `kimi-coding`
(`KIMI_TRUTH.md` §4.1 — `usage.ts:133`), which is why two keys behave as one rotation with two members.

**What you will NOT see, and must not go looking for:** a 5-hour or weekly **bucket** for Kimi. Kimi publishes
no quota endpoint — `/usage`, `/quota`, `/me`, `/subscription` all 404 (`KIMI_TRUTH.md` §4.2 —
`usage.ts:1257-1267`), and `limits` will report a subscription with no usage endpoint. Kimi rotation is driven
by recorded authentication/response failures and `429` cooldowns (`KIMI_TRUTH.md` §4.2 —
`index.ts:7848-7870`), not by a quota reading. Anyone waiting for a bucket to appear will wait forever, and
anyone who "fixes" the absence by adding a quota parser will have invented one.

---

## 6. What breaks if the second login overwrites the first

### 6.1 The mechanism

`auth.json` maps **one** credential blob per provider id (`KIMI_TRUTH.md` §3.1 —
`auth-file-transaction.ts:11`), and Pi resolves exactly one credential for that id (`resolve.js:24`). A second
login that selects the **bare** `Kimi For Coding` entry therefore does not append — it **replaces**
`kimi-coding`'s `access` **and** `refresh` and `expires` (`kimi-coding.js:215` writes the whole blob).

This is measured for the Anthropic leg, on this host, and the code path is shared: three logins produced
`anthropic id=68ae111d23` → unchanged → `id=8ac648ff4f`, **slots stayed 1**; two subscriptions were replaced,
not pooled, and the operator believed five were registered when one was
(`EXTENSION_OWNERSHIP.md` §"Why a custom extension exists at all"; commit `a6a44529` records the same
finding for the Claude leg: `67d92c69 → 68ae111d`, slot count 1). **For Kimi specifically the overwrite is
derived from the store shape, not independently measured** — the code path is identical and there is no Kimi-
specific append logic anywhere in either package; the honest label is DERIVED.

### 6.2 The damage, in order of how it bites

| # | Consequence |
| --- | --- |
| 1 | **The replaced subscription is unrecoverable from the host.** The only copy of its refresh token was the blob that got overwritten. Recovering it needs a fresh device-code login, which needs the operator, a browser and that account's credentials — and if that account needs an SMS/OTP step, it needs the operator *present* (§4.2's 15-minute window). Nothing on the machine can restore it. |
| 2 | **Kimi capacity halves, silently.** Rotation keeps one Kimi member. A single `429` on that account benches Kimi for the cooldown (default 6 h, `UNIFIED_FAILOVER_DECISION.md` §4.4) and the pool falls through to the API-token providers — the `fcm-*` / `deepseek` `api_key` entries that exist in this store — i.e. it spends money instead of rotating a subscription. |
| 3 | **Every downstream display lies in the operator's favour.** `status` shows a healthy rotation, `accounts` shows one Kimi row, and both are *true statements about a store that no longer contains two subscriptions*. `EXTENSION_OWNERSHIP.md` records the exact failure this produces: an operator who believes N subscriptions are pooled when 1 is. |
| 4 | **The pool's premise collapses.** `UNIFIED_FAILOVER_DECISION.md` §1 assigns Kimi **2** subscriptions to `kimi-coding` + `kimi-coding-account-2`; with one key, half of that decision's Kimi leg is a fiction and §7's "cross-family hop" story has one Kimi rung instead of two. |
| 5 | **It is not caught by the extension's own duplicate-login guard.** `rejectDuplicateLogin` compares `accountIdentity` across slots (`index.ts:2456-2472`) and throws `This real account is already logged in as "<slot>".` (`:2467-2469`) — but for a Kimi blob `accountIdentity` (`index.ts:2415-2432`) has no `accountId` to key on and falls back to `tok:` + `hash12(entry.access)` (`:2429`; the blob carries no account id — `kimi-coding.js:215`, `KIMI_TRUTH.md` §3.1). Each login mints a **fresh access token**, so the same subscription logged in twice has a *different* identity. The guard therefore cannot see a duplicated Kimi account, and cannot see an overwrite either. §6.3's `user_id` comparison is the only detector. |

### 6.3 How `/msub verify` detects it

`pi-msub` is this repository's own extension, declared at
`scripts/agent_extensions/pi_required_packages.tsv:101` (`scripts/agent_extensions/pi-msub`, satisfies
`multi-subscription-control`, defect `credential-overwrite-on-relogin`, **optional until it lands, required
after**). Its design contract is stated once: *capture the credential after each login into a named slot file,
so the picker is never in the decision path* (`EXTENSION_OWNERSHIP.md`). The commands below are that contract's
verbs; the **predicate** `/msub verify` implements is fully specified here, so it is checkable today and the
implementation cannot drift from the rule.

**The stable account identity.** The Kimi access token is a JWT carrying a `user_id` claim (measured claim
names, §1). `user_id`/`sub` identify the **account**; `jti`, `token_id`, `iat`, `exp` identify the **token**
and change on every login and refresh. Define

```
account_id(blob) := sha256( JWT(blob.access).user_id ) hex, first 12 characters
```

This is stable across token refreshes, differs between two different subscriptions, and is derived from the
token **without printing it** (hash only — `§11.4.10`).

**`/msub verify` asserts exactly four things, in this order:**

1. **Presence** — every expected slot key exists in `auth.json`, has `type: "oauth"`, and carries both `access`
   and `refresh`. (A slot whose `expires` is in the past but which has a `refresh` is *usable*, not missing —
   `isEntryUsable`, `index.ts:2475-2491`: expired access + refresh present ⇒ usable.)
2. **Placement** — each expected subscription's **recorded** `account_id` is found in the slot key it was
   recorded for, and in no other key. Asserting on the *subscription's* identity (rather than on each key's
   current value) is what makes the failure direction unambiguous: an equal-hash pair cannot tell you which
   login went to the wrong place; a misplaced identity can.
3. **Distinctness** — no two occupied slots share an `account_id`. This is the check that catches "the same
   subscription logged in twice", which §6.2 row 5 shows the extension cannot catch.
4. **Overwrite** — a recorded subscription identity found in a key that is **not** its own. That means "a later
   login landed on an earlier slot"; the report then names both: `OVERWRITE: the credential of <label> now sits
   in <key>` — never a pass. When the recorded identity is found **nowhere**, the report says
   `found in nowhere`: that is the harsher outcome, not a lesser one — the credential is no longer in the store
   and the slot file is the only remaining copy of that subscription (§5.3 B4 restores it).

**Run the same predicate by hand, today** (this is not a substitute for `/msub verify`; it is the same four
assertions, so the day the extension lands, its verdict and this one can be compared):

```bash
node -e '
const fs=require("fs"),path=require("path"),{createHash}=require("crypto");
const A=process.env.HOME+"/.pi/agent/auth.json";
const dir=process.env.HOME+"/.pi/agent/msub-slots";
const want={"kimi-coding":"kimi-1","kimi-coding-account-2":"kimi-2"}; // slot key -> capture label
const a=JSON.parse(fs.readFileSync(A,"utf8"));
const id=e=>{ if(!e||e.type!=="oauth"||typeof e.access!=="string")return null;
  const s=e.access.split("."); if(s.length!==3)return null;
  try{const p=JSON.parse(Buffer.from(s[1],"base64url").toString("utf8"));
      return p.user_id?createHash("sha256").update(p.user_id).digest("hex").slice(0,12):null;}catch{return null;} };
const rec=l=>{const f=path.join(dir,l+".slot.json");
  return fs.existsSync(f)?JSON.parse(fs.readFileSync(f,"utf8")).account_id_hash:null;};
let fail=0;
const live={}; for(const k of Object.keys(want)) live[k]=id(a[k]);
const where={}; for(const [k,v] of Object.entries(live)) if(v) (where[v]=where[v]||[]).push(k);
for(const k of Object.keys(want)){
  if(!a[k]){console.log("FAIL presence   "+k+" absent");fail++;continue;}
  if(!live[k]){console.log("FAIL presence   "+k+" present but not a complete JWT oauth blob");fail++;continue;}
  console.log("ok   presence   "+k+" "+live[k]);
}
for(const [k,l] of Object.entries(want)){
  const r=rec(l);
  if(!r){console.log("FAIL no-capture "+l+" (no slot file: placement unverifiable = not a pass)");fail++;continue;}
  if(live[k]===r){console.log("ok   placement  "+l+" -> "+k);continue;}
  const found=where[r]||[];
  console.log("FAIL placement  "+l+" recorded="+r+" expected in "+k+", found in "+(found.join(",")||"nowhere"));
  if(found.length) console.log("OVERWRITE: the credential of "+l+" now sits in "+found.join(","));
  fail++;
}
const held=Object.values(live).filter(Boolean);
if(held.length===2&&new Set(held).size!==2){console.log("FAIL distinct   both slots hold ONE account: "+JSON.stringify(live));fail++;}
else if(held.length===2) console.log("ok   distinct   two different accounts");
console.log(fail?"VERDICT: FAIL ("+fail+")":"VERDICT: PASS");
process.exit(fail?1:0);
'
```

Exit 0 = each recorded subscription is in its own slot and the two are different accounts. Exit 1 = read the
`FAIL` / `OVERWRITE` line: it names which subscription moved and where it is now. A `FAIL no-capture` line is
the absence of a verdict, not a pass: that slot holds a credential nobody recorded, so its placement is
unverified (§8 item 9).

### 6.4 After the pool is proven

```bash
rm -f ~/.pi/agent/msub-slots/*.slot.json
```

The slot files exist to survive an overwrite during the procedure; once §5.4 and §6.3 both pass they are live
refresh tokens sitting on disk for no reason (`§11.4.10`). Keep only the **hashes** — those are not secrets
and belong in the record below. Do not keep the blobs "just in case": a stale refresh token is a credential
copy with no owner, and the store is now the authoritative copy.

**Record the evidence** (hashes and dates only, never a token) where the project's workable-item or session
record lives, e.g.:

```
kimi-coding              account_id_hash=<h1>  verified 2026-12-07T…Z
kimi-coding-account-2    account_id_hash=<h2>  verified 2026-12-07T…Z
incumbent (pre-login)    account_id_hash=<h0>  preserved in slot file | discarded
pool config              ~/.pi/agent/provider-failover.json  maxAccountsPerProvider=10, providerOrder has kimi-coding
```

The `provider-failover.json` values above were applied and measured 2026-12-07 (commit `a6a44529`;
`UNIFIED_FAILOVER_DECISION.md` §8.1 is the specification they implement), so the pool is already configured
to hold two Kimi members — `maxAccountsPerProvider: 10` is what bounds slot creation (`index.ts:1709`).

---

## 7. Abort conditions — what NOT to do

Each row is a mistake that has either been measured on this host or is forced by the cited code. **A** = stop;
**B** = recoverable, follow the recovery.

| id | Do NOT | Why (evidence) | If it happened |
| --- | --- | --- | --- |
| **A1** | Do not log in at all while `/multi-account status` is not answering (§3.1). | Measured: extension installed mid-session was never loaded, so `/login` was Pi's built-in and login 2 replaced login 1 (commit `a6a44529`). | **A** — quit, relaunch, redo §3.1. Two failures ⇒ stop and report; do not "try one login to see". |
| **A2** | Do not log in when the §3.3 capture aborts (`not an oauth blob`, `not a JWT`, `no user_id claim`). | The capture is the only thing that makes the next overwrite reversible; if the store is not the expected shape, the recovery path does not exist. | **A** — investigate the store shape; do not proceed on the assumption that the old shape is "close enough". |
| **A3** | Do not proceed without the §3.4 backup listing. | `§9.2` pre-operation backup. | **A** — create the backup. |
| **A4** | Do not count a login whose `account_id_hash` equals an earlier capture's hash as a **second** subscription. | Two logins of one account yield two fresh tokens with one `user_id`; the extension cannot detect this for Kimi (§6.2 row 5), so nothing else will warn you. | **B** — that slot is a duplicate: log that account out of it with `/multi-account remove <exact-slot-id>` (exact provider id, never the family name — §7 B1) and log in the *other* Allegretto subscription. |
| **A5** | Do not run `/login` (any provider) while a Lane-B capture is pending (§5.3 B1→B2), and do not open a second Pi session during it. | `kimi-coding` then holds subscription #2 and subscription #1 exists **only** in `kimi-1.slot.json`; another login overwrites the pending one and another session may write the store concurrently (`auth-file-transaction.ts:21-29` is a *single*-writer atomic replace, not a lock across processes). | **B** | Re-capture: if `kimi-2.slot.json` was already written, the pending blob is safe — finish B3–B5. If it was not, redo B1–B2 for subscription #2. |
| **A6** | Do not attempt Lane A and Lane B "at the same time", and do not retry a failed Lane A slot login more than once before switching lanes. | Lane A failing is a capability answer, not a transient error (`index.ts:292-294`, `:3134`); Lane B is the sanctioned fallback and needs slot 1 already captured (§4.3). | **B** — finish Lane B. |
| **B1** | Do not run `/multi-account remove kimi`. | It is **log out**, not "remove from rotation": *"Log out an account by deleting its credential … Family name drops the highest numbered alias slot"* (first-hand `README.md:114`). On a two-Kimi pool that deletes `kimi-coding-account-2`. If you want a slot out of rotation without deleting it, `/multi-account exclude kimi-coding-account-2` (`README.md:129-134`). | **B** — if a credential was deleted, only a fresh device-code login restores it (§4.2). |
| **B2** | Do not hand-copy a blob from one key to another to "make two accounts". | Two keys holding one subscription = one quota billed twice, and §6.3's distinctness check is the thing that catches you; the pool then lies in the other direction. | **B** — delete the fabricated key (`/multi-account remove <exact-id>`) and log in the real second subscription. |
| **B3** | Do not hand-edit `auth.json` without the §3.4 backup and without the temp-file-then-rename shape of §5.3 B4. | A partial write corrupts the whole credential store; the extension's own writer is atomic (`KIMI_TRUTH.md` §3.1). | **B** — restore the backup, redo from §3.2. |
| **B4** | Do not expect `KIMI_API_KEY` to matter. It does not override the subscription; unsetting it changes nothing while a stored OAuth blob exists. | `KIMI_TRUTH.md` §5 (claim 4 verdict FALSE) — `resolve.js:24-28` outranks the ambient path at `:35-38`; the built-in provider's api-key method is env-backed (`providers/kimi-coding.js:12`). | **B** — no action; it is inert. Its presence is not a reason to change any step. |
| **B5** | Do not wait for a Kimi quota/bucket display, and do not add one. | No Kimi quota endpoint exists (`KIMI_TRUTH.md` §4.2 — `usage.ts:1257-1267`). | **B** — none needed; rotation is failure/`429`-driven. |
| **B6** | Do not select a bare `Kimi For Coding` entry for the second subscription **in Lane A**, and do not select a `(kimi-coding-account-N)` entry for the first. | The bare entry is slot 1; a parenthesised entry is slot N (`index.ts:2616`, `:3163`). Choosing wrong is an overwrite (slot 1) or a duplicate (slot N). | **B** — if slot 1 was overwritten: `kimi-1.slot.json` restores it (§5.3 B4). If a numbered slot was overwritten: redo that login into the correct entry. |
| **B7** | Do not put a slot file, an `auth.json` backup, a token, a JWT payload or a `user_id` value into git, a ticket, a doc, a log or a chat. | `§11.4.10` (credentials never tracked/logged) and `§11.4.303` (sensitive data lives only in a private nested submodule). The only portable artefact is the 12-hex **hash**. | **B** — remove it from the working tree, and treat a value that reached a remote as compromised: rotate that subscription's login, never rewrite the remote's history (`§11.4.303` (H)). |

---

## 8. UNCONFIRMED register (§11.4.6 — never asserted above)

1. **Which subscription the current `kimi-coding` entry belongs to.** Its access token expired 2026-10-18 and
   its provenance is not recorded anywhere on this host. §3.5 makes that an operator decision.
2. **Whether the incumbent's refresh still works.** A refresh that returns 401/403/`invalid_grant` raises
   `Kimi Code token refresh unauthorized (status …)` and Models clears the credential and prompts re-login
   (first-hand: `kimi-coding.js:190-193`). Not observed; the token was not exercised.
3. **Whether a Lane-A slot login completes end-to-end on Pi 1.8.0.** Structurally satisfied (§5.1 note: the
   bridge's requirements are met by the installed `pi-ai`), never executed. `KIMI_TRUTH.md` §9 carries the same
   open item.
4. **Whether `user_id` survives a token refresh unchanged.** It is an account-identifying claim and the
   procedure only compares captures taken within one sitting (no refresh intervenes), so the check is valid
   for its purpose either way — but the claim's behaviour across a real refresh is unmeasured.
5. **Whether Kimi reports a per-slot alias/email to `/multi-account accounts`.** `README.md:112` says the
   command lists "provider-reported alias/email"; whether Kimi's `oauth` method supplies one is unmeasured, so
   blank alias/email cells are **not** evidence of a failed login. §6.3's hash comparison is the evidence.
6. **Exact `pi-msub` command names and output strings.** The extension does not exist in the tree yet
   (`scripts/agent_extensions/pi-msub/` is declared at `pi_required_packages.tsv:101` but absent on disk), so
   this document specifies the **predicate** (§6.3) and gives a runnable implementation of it, rather than
   quoting output it cannot cite. When `/msub capture` and `/msub verify` land, their output must satisfy
   §6.3's four assertions; a mismatch between the two is a defect in one of them, not a redefinition.
7. **The slot-file location used by `pi-msub`.** §3.3 uses `~/.pi/agent/msub-slots/` as the manual lane's
   location. If the extension chooses a different path, the manual lane must be reconciled with it (one
   location, not two conventions) — recorded as owed work, not claimed as agreement.
8. **The identity-hash recipe used in commit `a6a44529`** (`kimi-coding oauth id=35ccb48826`,
   `anthropic oauth id=68ae111d23`). Re-derived 2026-12-07, sha256-of-access-token truncated to 10 or 12 hex
   does **not** reproduce those values, and neither does sha256 of the `user_id` claim. The recipe behind that
   baseline is therefore unknown, and its values are **not comparable** to §6.3's hashes. Capture a fresh
   baseline with §3.3; do not treat the commit's numbers as a reference.
9. **The placement of any slot that holds a credential with no recorded capture.** If an incumbent was kept as
   slot 1 without being captured (§3.5) or a login was made without §4.3 / §5.2's capture, §6.3 reports
   `FAIL no-capture` and can only say that: the credential exists, its account identity was never recorded, so
   "it is subscription N" is unverified. Re-capture it and re-run §6.3 to convert the failure into a verdict.

---

## 9. What this document did and did not do

- **Wrote:** this file only. No package installed, no `auth.json` written, no backup created, no login
  performed, no provider contacted, no token read into this document, no `~/.pi` file modified
  (`§11.4.287` — an agent does not edit the operator's agent homes; the operator runs the commands above).
- **Read first-hand, read-only:** `~/.pi/agent/auth.json` (**shape and claim names only** — key names, types,
  field lengths, JWT claim names, and the `exp` value), `~/.pi/agent/settings.json` (package list),
  `~/.pi/agent/provider-failover.json`, `~/.pi/agent/npm/node_modules/pi-multi-account/` (`index.ts`,
  `README.md`), `~/.pi/agent/install/releases/1.8.0/node_modules/@earendil-works/pi-ai/dist/` (`providers/`,
  `auth/oauth/kimi-coding.js`, `auth/helpers.js`).
- **Not a §11.4.60 composite-sync class.** `docs/multi_subscription/` is not one of the eight always-sync
  document classes; this file follows its siblings (`KIMI_TRUTH.md`, `UNIFIED_FAILOVER_DECISION.md`,
  `EXTENSION_OWNERSHIP.md`), which also ship Markdown only. HTML/PDF siblings, if a wider export policy
  requires them, are owed follow-up work — not claimed here (`UNIFIED_FAILOVER_DECISION.md` §12 states the
  same boundary for this directory).
- **Honest limit.** This procedure removes the failure it was written for — a second login landing on slot 1 —
  by making slot 1's credential survive independently of the store, and by giving the operator a verdict with
  four named assertions instead of a feeling. It cannot make a subscription the operator never approved, nor
  recover one that was already overwritten by an earlier session before these slot files existed.

---

## 10. Cross-references

`KIMI_TRUTH.md` (mechanism + the five adjudicated draft claims) · `EXTENSION_OWNERSHIP.md` (capture-after,
measured overwrite, `pi-msub` mandate) · `UNIFIED_FAILOVER_DECISION.md` (§1 target shape
`kimi-coding` + `kimi-coding-account-2`, §8.1 pool config) · `EXTENSION_INVENTORY.md` (`pi-multi-account`
installed/registered) · `scripts/agent_extensions/pi_required_packages.tsv:100-101` (declared packages) ·
`scripts/setup.sh`, `scripts/update.sh` (install seams) · commit `a6a44529` (pool config applied, extension
activated, login baseline captured) · `§11.4.10` (credentials) · `§11.4.287` (no agent edits operator homes) ·
`§11.4.293` (scope discipline) · `§11.4.303` (sensitive data) · `§11.4.6` (no guessing).
