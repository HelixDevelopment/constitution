# RESEARCH6 — Metadata providers for a commercial movie catalog (LLM Catalog)

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Accessed 2026-12-31. Web-research only; nothing built or run. No secrets. Not legal advice. `UNCONFIRMED` = no primary text read. Fetcher got HTTP 403 on trakt.tv/terms, trakt apiary docs, fanart.tv api-docs and wiki.fanart.tv (retried, still 403). The fetch tool summarises pages with a small model, so wording is paraphrase except where quoted; re-read the terms pages before signing anything. Builds on RESEARCH2.md §1 (TMDB terms: no commercial use without agreement; 6-month cache cap; AI/ML training barred and AI/LLM use listed as commercial).

## Per provider

### TMDB (commercial tier)
- Commercial access exists: "API for Business" page, contact form, clients listed incl. Plex, Letterboxd, Trakt, Infuse. https://www.themoviedb.org/api-for-business (2026-12-31). Pricing: not published (UNCONFIRMED). FAQ: commercial = contact the address on the FAQ page; FAQ says nothing on AI or caching. https://developer.themoviedb.org/docs/faq
- AI-assisted features: public terms bar them (RESEARCH2). Whether the commercial agreement lifts that: UNCONFIRMED → must be asked in writing.
- Cache: public terms 6 months (RESEARCH2); commercial agreement may differ (UNCONFIRMED).

### TheTVDB
- API open to commercial projects and individuals; discounts for free/open-source; commercial pricing requires contacting sales (no price published). Attribution with direct link to TheTVDB.com visible to end users (CLI/libraries may attribute in about/readme). Page is silent on caching and AI. https://www.thetvdb.com/api-information
- Consumer subscription $11.99/yr with a PIN "for subscription-based projects", not required for most projects. https://thetvdb.com/subscribe  (this is the consumer tier, not a commercial licence).
- Strength is TV; film coverage UNCONFIRMED.

### IMDb
- Official datasets (TSV): "personal and non-commercial use" only; local copies allowed; commercial → contact form. No AI statement on that page. https://data.imdb.com/non-commercial-datasets/
- Commercial: IMDb API (GraphQL/REST) and bulk data sold via AWS Data Exchange/Marketplace; custom/private-offer pricing; usage-based overage seen on one listing (~$0.00000093 per 100 bytes, indicative only); some listings pilot/beta; free-trial dataset listing exists. Licensing contact: see the listing. Docs index (llms.txt) says the bulk-data docs list AI applications among intended uses — binding terms are in the AWS subscription agreement, not read (UNCONFIRMED). https://data.imdb.com/llms.txt ; search results of AWS Marketplace listings (e.g. https://aws.amazon.com/marketplace/pp/IMDb-MovieTVOTT-Data/prodview-yeuyizioqmfsy).
- Cache/attribution: UNCONFIRMED.

### OMDb
- Per RESEARCH2: legal text bars building a business on contributions; personal use site. Not usable commercially without written permission. Not re-fetched.

### Trakt
- Terms unreadable (403). Seen earlier: VIP-only endpoints, draft Fair Use Policy (RESEARCH2). Trakt is itself a TMDB commercial client (above). Commercial/AI/cache: UNCONFIRMED. Trakt = user watch data, not a metadata source of record; also personal data (GDPR).

### Fanart.tv
- Terms 403 (retried: api-docs, wiki). Only secondary info (personal vs project keys, delayed access for non-VIP; RESEARCH2). Commercial/AI/cache: UNCONFIRMED → ask.

### Wikidata
- Structured data in main/Property/Lexeme/EntitySchema namespaces is CC0 (public domain); other namespaces CC BY-SA 4.0; "additional terms may apply" via Wikimedia Terms of Use. https://www.wikidata.org/wiki/Wikidata:Licensing . No attribution, caching or AI restriction stated for CC0 data (page silent; check Wikidata:Copyright and the Wikimedia API/robot policies). Best legal fit for AI features. Limits: coverage/quality of film facts (cast, runtime, IDs incl. IMDb/TMDB ids) varies — UNCONFIRMED here; no posters/artwork (Commons files carry individual licences).

### Wikipedia / Wikimedia
- Text CC BY-SA 4.0 (and GFDL); commercial use allowed (ToU §7.1); modified text must stay CC BY-SA and be marked modified; attribution by link to page/history or list of authors (§7.7); facts may be reused without attribution; each media file has its own licence; Wikimedia trademarks separate; API use must follow User-Agent, Robot policy, API etiquette (§12). https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use . AI/LLM use of CC BY-SA text: share-alike reach for derived summaries is a legal question — UNCONFIRMED, counsel.

### MovieLens (GroupLens)
- Page defers to each dataset README for the licence; typically no public redistribution; permission by request form. https://grouplens.org/datasets/movielens/ . It is ratings data for recommender research, not a metadata catalogue; README terms not read; commercial use UNCONFIRMED (generally research-oriented). Skip for catalog.

## Decision matrix (paid product; AI-assisted features planned)

| Provider | Paid product allowed | AI features | Cache | Cost | Attribution | Verdict |
|---|---|---|---|---|---|---|
| TMDB | Only with signed commercial agreement | Barred publicly; agreement UNCONFIRMED | 6 mo public; agreement UNCONFIRMED | Not published | Logo + notice (RESEARCH2) | Strongest data; needs agreement + AI clause |
| TheTVDB | Yes, commercial pricing via sales | UNCONFIRMED | UNCONFIRMED | Contact sales | Required, link to TheTVDB | Complement (TV); get terms |
| IMDb | Only via paid AWS DX licence | Bulk docs mention AI uses; terms UNCONFIRMED | UNCONFIRMED | Custom/private offer + usage | UNCONFIRMED | Premium option; costly, contractual |
| IMDb free datasets | No (non-commercial) | n/a | local copies ok | free | per terms | Not for paid product |
| OMDb | No without written permission | No | — | — | — | Exclude |
| Trakt | UNCONFIRMED | UNCONFIRMED | UNCONFIRMED | VIP/UNCONFIRMED | UNCONFIRMED | Exclude until read |
| Fanart.tv | UNCONFIRMED | UNCONFIRMED | UNCONFIRMED | UNCONFIRMED | UNCONFIRMED | Ask; artwork only |
| Wikidata | Yes (CC0) | No restriction stated | none stated | free | none | Use for IDs/facts, AI-safe core |
| Wikipedia text | Yes (CC BY-SA) | share-alike question | per API etiquette | free | Required | Optional descriptions with attribution |
| MovieLens | UNCONFIRMED | UNCONFIRMED | no redistribution | free | — | Skip |

## Proposed approach
Tiered, fail-closed provider flags: (1) Wikidata (CC0) as the AI-safe base for facts/IDs; (2) TMDB commercial agreement for posters/rich metadata, with AI-feature carve-out kept OFF for TMDB-derived content until the agreement says otherwise; (3) TheTVDB for TV, after quote; (4) IMDb licence only if budget justifies. Per-provider data lineage in storage so TMDB rows can be purged (cache cap/termination) and kept out of any LLM/embedding path.

## Operator decisions needed
1. Start the TMDB commercial contact now; ask in writing: price, whether LLM/AI-assisted features over TMDB content are covered, cache period, attribution.
2. Accept a launch with Wikidata-only AI features (TMDB content excluded from LLM paths) if the TMDB AI answer is no?
3. Request TheTVDB commercial quote (TV coverage needed in v1?).
4. IMDb: pursue AWS Data Exchange quote, or drop?
5. Email Fanart.tv and Trakt for terms (pages block automated reading), or drop both from the commercial build?
6. Counsel review: CC BY-SA share-alike effect on LLM-derived text; film-metadata database rights.
7. Confirm OMDb, MovieLens excluded.
