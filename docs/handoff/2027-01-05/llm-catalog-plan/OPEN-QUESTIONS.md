# Operator-only questions

**Revision:** 1
**Last modified:** 2027-01-01T15:36:14Z

Q1 Intent: is "LLM Catalog" the movie catalog as found (/mnt/DATA1TB/projects/llm_catalog) or a model registry? Everything assumes the former.
Q2 Release class: personal tool or commercial/public? (TMDB commercial licence, ToS, attribution; production-class vs pre-release.)
Q3 Is there a UI/client surface (HelixQA vision needs one) or API/CLI only?
Q4 §11.4.298/Firebase: product class and "target hardware" for a Go server; is Firebase release in scope for this project?
Q5 Which hosting visibility for the repo and the private config submodule (PRIVATE required for secrets); create missing repos?
Q6 Confirm rotation of the TMDB credentials that exist in git history; who rotates.
Q7 Wait for v74 final tag before Phase 2, or start on v74-pre-2?
Q8 Delivery mode PR (§11.4.297): merger agent or human gate; reviewer account list.
Q9 Data policy: may tests use the 8 GB production data dir read-only, and the real SMB hosts (credentials via env names only)?
