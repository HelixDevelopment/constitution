## Appendix A — Mutation testing — academic and industrial foundations

The anti-bluff / paired-mutation policy in §1.1 is rooted in the
**mutation testing** literature. References that the consuming
project SHOULD cite when explaining its meta-test harness:

- Jia, Y. & Harman, M. (2011). *An Analysis and Survey of the
  Development of Mutation Testing*. IEEE Transactions on Software
  Engineering, 37(5).
- DeMillo, R.A., Lipton, R.J., Sayward, F.G. (1978). *Hints on Test
  Data Selection: Help for the Practicing Programmer*. IEEE Computer.
- Open-source mutation testers worth studying:
  - **PIT** (Java) — https://pitest.org/
  - **Stryker** (JS / C# / Scala) — https://stryker-mutator.io/
  - **Cosmic Ray** (Python) — https://github.com/sixty-north/cosmic-ray
  - **mutmut** (Python) — https://mutmut.readthedocs.io/
  - **mull** (LLVM-IR) — https://mull.readthedocs.io/

The §1.1 paired-mutation policy is a **lightweight** variant of
mutation testing applied at the gate-assertion layer rather than at
the production-code layer. It does not need a mutation framework;
it needs ONE mutation per gate that proves the gate catches the
break. This is computationally cheap (O(gates), not O(production
code lines)) and produces a strong "bluff-immunity" guarantee.

---
