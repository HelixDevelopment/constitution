# Preservation inventory (2027-01-01)

**Revision:** 2
**Last modified:** 2027-01-01T20:15:26Z

Hub (bare, scratch): /home/milosvasic/.cache/helix-work/preservation/hub.git ; all clone heads staged under refs/stage/*. Method: every clone's local heads + HEAD fetched into hub, compared with github/* after fetch; unique shas pushed as github refs/heads/preserve/<name>.

## Pushed refs (sha -> ref), 142 refs
```
fd60cc53d0ab351d3f347baba5022754fe6b2bc2 preserve/b7/merge-dry
af486de6dc55f50a578b002f36e77e4924e71c36 preserve/backup/alloc-r3-pre
be8ed1ede8914e2767b49675a96ce7e563724846 preserve/backup/alloc-r4-pre
12d00e8fddca3f208f435a2f1462bab39dae6ce2 preserve/backup/alloc-r5-pre
2361c44eafcbf944922d1258f68811bde7bb5a30 preserve/backup/alloc-s1-pre
79d6772d15d926b405c5d67109ccbc5fea7093ac preserve/backup/alloc-s2-pre
dd5f107895a8f31655015bd765e1c31715ce37ed preserve/backup/alloc-s3-pre
a537c778e4bd1c100542423f346b7619e9199d1a preserve/backup/alloc-s4-pre
39270ce6058d61196a5688d321f5132dc8994cf3 preserve/backup/alloc-v3-s1-pre
4be31c9ef63642282151618b1337922235db8171 preserve/backup/alloc-v3-s2-pre
029833f6cc375f44a8621624fdf64997c6c8f380 preserve/backup/alloc-v3-s3-pre
875e0d5e9dee698bac87613a5433338f3830d5fa preserve/backup/alloc-v3-s4a-pre
6e1adf29304a4881a1cc1c639a1c4681fa9ab2b3 preserve/backup/ds-r4-pre
2546de9192ab61cde7c1b0fb2bb03ad9a31d5b09 preserve/backup/ds-r5-pre
10ea4056d6f9c6cd18019ca198fa6c4936aa0657 preserve/backup/ds-s1-pre
e3565db7e4dc47a8ce73f0b19280961ed20dc834 preserve/backup/ds-s2-pre
ac4ea5ebc2c479e6db94f0840304b79098ab31dc preserve/backup/ds-s3-pre
f15332911c985abe31d75773bed2dff953b8c2a7 preserve/backup/ds-s4-pre
da2dcf3b6010d9e7b3c549a922a0618922a7d36d preserve/backup/ds-s5-pre
1c2801097f5c0e7ed49342c44c76ba127c48ec36 preserve/backup/ds-s6-pre
ae0529896a3b1a9ec36e99f1916f4ab7feaba274 preserve/backup/ds-s7-pre
305307869ee9ad9f26ef6738b80e549e1fc5e42f preserve/backup/ds-s8-pre
8d8442270f2dffbc8092303f6902807dc6589124 preserve/backup/g3-r3-pre
a3823902a8741ac9f85fee46a0cc391d8c443121 preserve/backup/g3-r4-pre
062eb214f9381a87a53c76c30f01c5f3bf038354 preserve/backup/g3-r5-pre
bbebbf6fa0f45411f29dae293a43b714e6526dd3 preserve/backup/g3-s1-pre
82bbd4d9da662d71556cf43deedb94ad90e499ec preserve/backup/g6-r2-pre
270e6d674084b1479b6a48ad907687586039eaa0 preserve/backup/hlba-r1-pre
0b1b77c99222b524f96cb9748eaba909b3418177 preserve/backup/hlba-r2-pre
f7d15403ddb577dbaaba81d4add6a96ba8be5a2f preserve/backup/hlba-r3-pre
07fc53a853835afd94d72a55c31d1fca18f3001b preserve/backup/hlba-r4-pre
03985c693c54a951100c435f1fac6347ad916fe3 preserve/backup/hlba-v2-r1-pre
8a95adf3e5de47af1b090e83bd8fd701b2a5153c preserve/backup/hlba-v2-r2-pre
c42be7ebd8805890fc5d0cee3f5004efd0c96350 preserve/backup/jev-calib-r1-pre
e1f8ce72b20c2f354a329cade06592b2f73b0048 preserve/backup/livetest-r2-pre
09048adec5c1ed9aba266832c864420c4c096c65 preserve/backup/livetest-r3-pre
7951e2a69bd75e6e2a2d06df52eb2d68695d140e preserve/backup/livetest-r4-pre
5b0d83adb3ffc85a2d90992668ca6b5fcdab9fed preserve/backup/livetest-r5-pre
2247bfa1447a7d55e406992fc93c6d29960da1c6 preserve/backup/livetest-r6-pre
7fe8f3c520ed8f36b13accc29e9cabd77d9aab0a preserve/backup/livetest-r7-pre
ed3d97a2a7a4832165d3feddaba32f58a3870cf1 preserve/backup/manifest-r1-pre
a6f0aacf30f2793c502ce944553083576bfd4ce8 preserve/backup/mask-r2-pre
fee8dfa37187ee50725892f5c9c22802dd560b15 preserve/backup/mask-r3-pre
3b57bc1ed1a08d8626c87fbf1fa785c10c367fbb preserve/backup/mask-r4-pre
02cee0d3276d01f64f813f484c6f293abb606db6 preserve/backup/mask-r5-pre
97c286ba2f10517c053d18db4957aa37de70a0b7 preserve/backup/mask-s1-pre
0d1880497ece47debe8f358df4514deb542703c1 preserve/backup/mask-s2-pre
6e6da6bf11f8e21adeffca222826221060b74fd0 preserve/backup/mask-s3-pre
1c4103c326db751b0afe6fac59e89694d30c3fbf preserve/backup/mask-s4-pre
9c2d2284359747edf8ef6dd7d6dd8b040da895e7 preserve/backup/mask-s5-pre
26f87da11c8aa2b2d6660d2ecfa579083f941cac preserve/backup/needle-r1-pre
c68636947975f16f9a419935a5415336b2a0eb59 preserve/backup/needle-r2-pre
52e88f071aebbc149e57891061572c7a6b8e6870 preserve/backup/needle-r3-pre
346f11e7048dee03250dcc99d97e8b39c08e1726 preserve/backup/needle-r4-pre
3ca80e6d754c9a1de10582bcdd98c96b1bbf2097 preserve/backup/needle-r5-pre
d214c7ada89f8340d30eb3e8803d0e9043b23fa6 preserve/backup/prechk-r1-pre
fec9836e2bba95baab996873864ec3c7b8734eaf preserve/backup/prechk-r2-pre
567b892f53527cd3f65105925714feba2f52b6d4 preserve/backup/prechk-r4-pre
e226e0e56ba369f45d472a3ea5a236f102e763fc preserve/backup/prechk-r5-pre
0d571095a47e1a8f84dedf60ba6d90601d872861 preserve/backup/prechk-r6-pre
264850b021726e803f773d1cfad36899fe399800 preserve/backup/symfix-r1-pre
edef05ada4433daa11a225a62750b7d0908aabd6 preserve/backup/symfix-r2-pre
eb6968e281d1510183a8310cfdf74ed2bfa67de3 preserve/backup/symfix-r3-pre
cc3c2e3c6549d1b24edd01dfb91aac69b556cd49 preserve/backup/symfix-r4-pre
225bd2568169df5eda6f9e291179413b6db4870d preserve/bundle-74ce2b36-225bd2568
241b5d2fcb65d8177f812ee0c13a7cae0742d7a3 preserve/bundle-74ce2b36-241b5d2fc
3466086e6fbabc54ab52242374a94e3bb2e34864 preserve/bundle-74ce2b36-3466086e6
37269925d9091a066fc8e1884993b72936e2da98 preserve/bundle-74ce2b36-37269925d
4adcc6b04a76cf383e2a85f898ded388d7e010b3 preserve/bundle-74ce2b36-4adcc6b04
9a9e77a07ae494322f56fa1654ffdc7cde69d717 preserve/bundle-74ce2b36-9a9e77a07
c7b8f6995dba3fb76af6183e85cfa21e5f52b428 preserve/bundle-74ce2b36-c7b8f6995
dd095a3fb8e3932bc31b775be269dd4e13fa7702 preserve/bundle-74ce2b36-dd095a3fb
e7bf4d413a1e6c5632c12a6e93a8707bac3fadbc preserve/bundle-74ce2b36-e7bf4d413
fed933c0936b90d212100cc8d22765264bc8c678 preserve/bundle-74ce2b36-fed933c09
0168e21285de9f6c63d1a7135b882969f7e965b8 preserve/detached-rev192b_m
773049e411355c6796171c3a41355021fff2b948 preserve/detached-rev193m
b9398ffd317ff95dede24e6b35e006326ea21698 preserve/detached-rev200r2_b
25623e11778bea0eb68e91a619fd7a4a07e6d1a2 preserve/detached-rev203b_cM
24b0c6eb2e9f1bd6ccdc0bc3b78b2d7f0f9c6347 preserve/feat/con-691-anchors-gates-ruff-zero
e3e02cac69becb541518eebe25eb2f4f20890221 preserve/fix/con-699-ruff-validation-gates
356c1f0c88eafbaeceb3b7561bd40c919af38236 preserve/land2/jev
1898dcee8a5302d703f5717a7e85f2e83e697c5a preserve/land2/pre
1b90ee706b7479762aa0fe6fbb2c5ae7297abcce preserve/mt
24b0c6eb2e9f1bd6ccdc0bc3b78b2d7f0f9c6347 preserve/pi-agent-033455b0-8436-4f4
e3e02cac69becb541518eebe25eb2f4f20890221 preserve/pi-agent-edfee216-54fe-41d
68dc39cd364720a1e5a37dd3202314fbd911c9b8 preserve/rmain
c67f516af591795e84c1e2affe57f77862e89430 preserve/scratchmerge
3f32370ef3cab6d8629488590fac493ddb10bbaa preserve/t
113e0826be75173f2be0f0b5b9969067c3c0fc0e preserve/task/amend-hlba2-and-server-release-gate
ed3d97a2a7a4832165d3feddaba32f58a3870cf1 preserve/task/fix-manifest-missing-rows
fc0c05dbebce5c19c143f10322dd0cc1a8680133 preserve/task/fix-manifest-missing-rows-r2
264850b021726e803f773d1cfad36899fe399800 preserve/task/fix-symlink-gate-meta
edef05ada4433daa11a225a62750b7d0908aabd6 preserve/task/fix-symlink-gate-meta-r2
eb6968e281d1510183a8310cfdf74ed2bfa67de3 preserve/task/fix-symlink-gate-meta-r3
cc3c2e3c6549d1b24edd01dfb91aac69b556cd49 preserve/task/fix-symlink-gate-meta-r4
0dc97f8c1140aab693645558757a2bbb984ab959 preserve/task/fix-symlink-gate-meta-r5
ac4ea5ebc2c479e6db94f0840304b79098ab31dc preserve/task/fixture-commit-data-safety
f15332911c985abe31d75773bed2dff953b8c2a7 preserve/task/fixture-commit-data-safety-r4
da2dcf3b6010d9e7b3c549a922a0618922a7d36d preserve/task/fixture-commit-data-safety-r5
fa906628abc690ac7e47b5e884af8a32e4d3bb7b preserve/task/fixture-commit-data-safety-r6
9be5cff8a9b3ca9975804a4f4fad2a21ae14843b preserve/task/fixture-commit-into-caller
083e8276c6a5a1b0c3798cec045ad0550979674f preserve/task/hlba2-proposal-v2
e1f8ce72b20c2f354a329cade06592b2f73b0048 preserve/task/live-test-plan
09048adec5c1ed9aba266832c864420c4c096c65 preserve/task/live-test-plan-r3
7951e2a69bd75e6e2a2d06df52eb2d68695d140e preserve/task/live-test-plan-r4
5b0d83adb3ffc85a2d90992668ca6b5fcdab9fed preserve/task/live-test-plan-r5
2247bfa1447a7d55e406992fc93c6d29960da1c6 preserve/task/live-test-plan-r6
7fe8f3c520ed8f36b13accc29e9cabd77d9aab0a preserve/task/live-test-plan-r7
f67d5ce2c38e1535fc3072e3b557425f3ce40bb9 preserve/task/live-test-plan-r8
867375c02c86633c17685475e31be3ef0e1f6e9c preserve/task/pre-review-checklist
1898dcee8a5302d703f5717a7e85f2e83e697c5a preserve/task/release-accept-pre-n
ff588d5816fdb98267cb4babd2bf3ba22d07ce2f preserve/task/scanner-proposals
621674d3e03fb414d7172c11f26ba265703c7b74 preserve/task/server-class-proposal
9f95bd48f6b28596a1799341b55a5a1b2d404df7 preserve/task/triage-g1-sweep-registry
bbebbf6fa0f45411f29dae293a43b714e6526dd3 preserve/task/triage-g3-gate-code
d48a01bb8cbb37ad8de9e8fd793341af2edbad6b preserve/task/triage-g3-gate-code-r2
52e88f071aebbc149e57891061572c7a6b8e6870 preserve/task/triage-g3-needle-gates
346f11e7048dee03250dcc99d97e8b39c08e1726 preserve/task/triage-g3-needle-gates-r4
3ca80e6d754c9a1de10582bcdd98c96b1bbf2097 preserve/task/triage-g3-needle-gates-r5
5de9ea993263e32c5aae349c8d6b0a5f32ba5b76 preserve/task/triage-g3-needle-gates-v3
f0bfaf0d6343d3f92d02b948e657f0a91cebc5a7 preserve/task/v74-custody-b1
b17601661d9c2197cd123362e9fa2f1fcb588ded preserve/task/v74-custody-b2
3f600b5e59c231209591d686444a4cd22d3ffff9 preserve/task/v74-custody-b2b
d6e208fa28e3006f3e41e54ee50684da0f6a9d00 preserve/task/v74-custody-b3
b2948e338a1f3172e48e2320328a343689423356 preserve/task/v74-custody-b4
2007116687f0a39dfdf5c8d653958d8076bcdf2b preserve/task/v74-custody-b5
f62f24734966c35ca4d4e9e6e99316ddb11d3d26 preserve/task/v74-custody-b6
a07a09a29836804a99c2077b2d84f955093aac1f preserve/task/v74-custody-unit2-followups
be3c338098f5530dc3c8320d6fbefb7826cd5526 preserve/task/v74-pdf-file-links
b5acba8948a4884bb0226ead43491a9bf3ad6086 preserve/task/v74-remove-codeberg
8e33648fb08725da3e5291057f28984e7daee7cb preserve/task/v74-tmpchain-n1
81bce65ca5bef5339e9397ad541a49a04580a69f preserve/task/v75-planning-package
09bf1c1ab38888dc95b32a669194cbfa2548de7a preserve/vehicle/id-allocator-structural
79d6772d15d926b405c5d67109ccbc5fea7093ac preserve/vehicle/id-allocator-structural-v2
dd5f107895a8f31655015bd765e1c31715ce37ed preserve/vehicle/id-allocator-structural-v2-r3
83dbd4e7dc1c958f3a3a13459e04eaf2440c5984 preserve/vehicle/id-allocator-structural-v2-r4
8cbba03de6f1b6baee6c5d2f53f958044d17faae preserve/vehicle/jev-calib-adaptive
32af618b7e86f1a116a45015baac032f0d9d71de preserve/vehicle/jev-calib-structural
09fd62219d04d68a5e87c4474e1e83e0c9e3b53e preserve/vehicle/mask-local-paths-structural
6e6da6bf11f8e21adeffca222826221060b74fd0 preserve/vehicle/mask-local-paths-structural-v2
9c2d2284359747edf8ef6dd7d6dd8b040da895e7 preserve/vehicle/mask-local-paths-structural-v2-r4
9ed906ed5611b175b7dcaf7eaa061c4b4cbda61d preserve/vehicle/mask-local-paths-structural-v3
```

## Commit subjects of unique shas
```
0168e21285de9f6c63d1a7135b882969f7e965b8 t
029833f6cc375f44a8621624fdf64997c6c8f380 test(workable-items): git census of the id allocator places table (sli
02cee0d3276d01f64f813f484c6f293abb606db6 fix(mask-account-paths): structural round 5 of v2 review, R4-1..R4-7 (
03985c693c54a951100c435f1fac6347ad916fe3 docs(findings): HLBA-2 proposal v2, structural replacement reduced to 
062eb214f9381a87a53c76c30f01c5f3bf038354 test(CON-653): round-5 class fix - hermetic home adoption census, call
07fc53a853835afd94d72a55c31d1fca18f3001b docs(findings): HLBA-2 proposal rev 4, class-level fixes for review ro
083e8276c6a5a1b0c3798cec045ad0550979674f docs(findings): HLBA-2 v2 revision 3, tracked-tree-only control with a
09048adec5c1ed9aba266832c864420c4c096c65 docs(qa): live testing plan v74 rev 3: operator answers of 2026-12-18
09bf1c1ab38888dc95b32a669194cbfa2548de7a docs(findings): id_allocator round 13 - final runs on c342bc4d and dis
09fd62219d04d68a5e87c4474e1e83e0c9e3b53e fix(mask-account-paths): close the round-4 review findings (CON-584)
0b1b77c99222b524f96cb9748eaba909b3418177 docs(findings): revise HLBA-2 and server release gate proposal after r
0d1880497ece47debe8f358df4514deb542703c1 fix(mask-account-paths): residue checks fixed at the class level, S1-1
0d571095a47e1a8f84dedf60ba6d90601d872861 fix(review): pre_review_checklist round-5 fixes (full e8 table, n_e8_d
0dc97f8c1140aab693645558757a2bbb984ab959 fix(gates): symlink gate and meta-test round 5 - class-level fixes for
10ea4056d6f9c6cd18019ca198fa6c4936aa0657 fix(tests): close the sinks of the fixture script instead of chasing i
113e0826be75173f2be0f0b5b9969067c3c0fc0e docs(findings): HLBA-2 proposal rev 5, class-level fixes for review ro
12d00e8fddca3f208f435a2f1462bab39dae6ce2 fix(id-allocator): class-wide decision-point tests answer the v2 round
1898dcee8a5302d703f5717a7e85f2e83e697c5a docs(qa): correct the round-5 evidence README time and its checksum
1b90ee706b7479762aa0fe6fbb2c5ae7297abcce t
1c2801097f5c0e7ed49342c44c76ba127c48ec36 docs(findings): link fixture_contain script doc from findings index (r
1c4103c326db751b0afe6fac59e89694d30c3fbf fix(workable-items): structural round 4 for mask-account-paths (S3-1..
2007116687f0a39dfdf5c8d653958d8076bcdf2b test(custody): live guards for CON-446, CON-516, CON-517 (batch B5, no
2247bfa1447a7d55e406992fc93c6d29960da1c6 docs(qa): live testing plan rev 6, structural network action table (re
2361c44eafcbf944922d1258f68811bde7bb5a30 fix(id-allocator): a prunable registration with an absent path is cann
24b0c6eb2e9f1bd6ccdc0bc3b78b2d7f0f9c6347 pi-agent: Fix anchors and gates lint
2546de9192ab61cde7c1b0fb2bb03ad9a31d5b09 fix(fixture-safety): closed-world proof, runtime census, handler and l
25623e11778bea0eb68e91a619fd7a4a07e6d1a2 Merge remote-tracking branch 'src/main' into HEAD
264850b021726e803f773d1cfad36899fe399800 fix(gates): CM-TRACKED-SYMLINK-NOT-ABSOLUTE writer classifier matches 
26f87da11c8aa2b2d6660d2ecfa579083f941cac fix(gates): point control-needle A5 at real cbg_validate_waiver (was n
270e6d674084b1479b6a48ad907687586039eaa0 docs(findings): propose HLBA-2 and server release gate amendment text 
305307869ee9ad9f26ef6738b80e549e1fc5e42f fix(fixture-containment): size-cap every sandbox tmpfs, test lifetime/
32af618b7e86f1a116a45015baac032f0d9d71de docs(guides): regenerate the full-suite census line for the two jev fi
346f11e7048dee03250dcc99d97e8b39c08e1726 fix(gates): replace the control-needle carrier lexer with a tokenizer 
356c1f0c88eafbaeceb3b7561bd40c919af38236 Merge remote-tracking branch 'github/main' into land2/jev
39270ce6058d61196a5688d321f5132dc8994cf3 fix(id-allocator): close review s4 by class (CON-2001 s5)
3b57bc1ed1a08d8626c87fbf1fa785c10c367fbb fix(mask-account-paths): structural round 4 of v2 review, R3-1..R3-5, 
3ca80e6d754c9a1de10582bcdd98c96b1bbf2097 fix(needle-gates): round 5 - run-time oracle decides the A5 verdict (C
3f32370ef3cab6d8629488590fac493ddb10bbaa t
3f600b5e59c231209591d686444a4cd22d3ffff9 test(custody): live guards + recorder wiring for CON-647, CON-009, CON
4be31c9ef63642282151618b1337922235db8171 feat(workable-items): id allocator places table, loader and guide gene
52e88f071aebbc149e57891061572c7a6b8e6870 fix(gates): close the carrier class and bind A5 to the cbg_validate_wa
567b892f53527cd3f65105925714feba2f52b6d4 fix(review): pre_review_checklist round-2 class fixes (scenario per ex
5b0d83adb3ffc85a2d90992668ca6b5fcdab9fed docs(qa): live testing plan v74 rev 5: scoped network legs, work-data 
5de9ea993263e32c5aae349c8d6b0a5f32ba5b76 fix(gates): needle gates v3 structural replacement: sandboxed run-time
621674d3e03fb414d7172c11f26ba265703c7b74 docs(findings): park the server-software release class proposal (split
68dc39cd364720a1e5a37dd3202314fbd911c9b8 t
6e1adf29304a4881a1cc1c639a1c4681fa9ab2b3 test(fixture-isolation): property check for fixture failures, determin
6e6da6bf11f8e21adeffca222826221060b74fd0 fix(workable-items): mask-account-paths review round S2 (integrity fir
773049e411355c6796171c3a41355021fff2b948 m
7951e2a69bd75e6e2a2d06df52eb2d68695d140e docs(qa): live testing plan v74 rev 4: review fixes, no personal data
79d6772d15d926b405c5d67109ccbc5fea7093ac fix(id_allocator): fail closed on any doubt - membership by registrati
7fe8f3c520ed8f36b13accc29e9cabd77d9aab0a docs(qa): live testing plan v74 revision 7 - engine-form tag gate, mec
81bce65ca5bef5339e9397ad541a49a04580a69f docs(v75): research and SpecKit planning package for release v75
82bbd4d9da662d71556cf43deedb94ad90e499ec fix(gates): bind two retired gates to the sweep, correct caveats (tria
83dbd4e7dc1c958f3a3a13459e04eaf2440c5984 test(workable-items): id allocator read-site census declares _digest_r
867375c02c86633c17685475e31be3ef0e1f6e9c test(pre-review-checklist): e8 path length and occurrence-count class,
875e0d5e9dee698bac87613a5433338f3830d5fa fix(workable-items): id allocator reads the git directory until two wa
8a95adf3e5de47af1b090e83bd8fd701b2a5153c docs(findings): HLBA-2 proposal v2 revision 2, answers review round 1 
8cbba03de6f1b6baee6c5d2f53f958044d17faae docs(jev): round 10 evidence: two identical full runs on 35270d33, REA
8d8442270f2dffbc8092303f6902807dc6589124 fix(gates): close review round 2 (A9 needle by unique name, unset HOME
8e33648fb08725da3e5291057f28984e7daee7cb test(review-record): a crashed chain checker FAILS the store-tier suit
97c286ba2f10517c053d18db4957aa37de70a0b7 fix(mask-account-paths): structural round 6, fail closed and compare t
9be5cff8a9b3ca9975804a4f4fad2a21ae14843b fix(tests): an empty path from a failed fixture can no longer reach gi
9c2d2284359747edf8ef6dd7d6dd8b040da895e7 docs: restore the Revision headers of Issues_Summary and Fixed_Summary
9ed906ed5611b175b7dcaf7eaa061c4b4cbda61d docs(findings): CON-584 round 6 class inventory, README rewrite, summa
9f95bd48f6b28596a1799341b55a5a1b2d404df7 fix(sweep): review follow-ups for triage group 1 (F1 F2 F6 F7 F8)
a07a09a29836804a99c2077b2d84f955093aac1f Merge remote-tracking branch 'origin/main' into task/v74-custody-unit2
a3823902a8741ac9f85fee46a0cc391d8c443121 test(g3): round-4 structural fix - shared hermetic sandbox, hh_release
a537c778e4bd1c100542423f346b7619e9199d1a test(id-allocator): close second-round mutation survivors, record equi
a6f0aacf30f2793c502ce944553083576bfd4ce8 fix(mask-account-paths): close round-1 v2 review findings R1-1..R1-10 
ac4ea5ebc2c479e6db94f0840304b79098ab31dc fix(fixture-contain): minimal-bind sandbox, exit 77 SKIP without bwrap
ae0529896a3b1a9ec36e99f1916f4ab7feaba274 fix(fixture-containment): round 2 of review ds_s6 (F6-1..F6-7, N-1..N-
af486de6dc55f50a578b002f36e77e4924e71c36 fix(id-allocator): answer the v2 round-2 NO-GO (CON-2001)
b17601661d9c2197cd123362e9fa2f1fcb588ded test(custody): live guards + recorder wiring for CON-450, CON-171, CON
b2948e338a1f3172e48e2320328a343689423356 test(custody): live guards for CON-158, CON-402, CON-653 (batch B4, lo
b5acba8948a4884bb0226ead43491a9bf3ad6086 test(parity): M28 removing a dead mirror never weakens upstream parity
b9398ffd317ff95dede24e6b35e006326ea21698 sim
bbebbf6fa0f45411f29dae293a43b714e6526dd3 test(hermetic): structural replacement of the hermetic census and help
be3c338098f5530dc3c8320d6fbefb7826cd5526 Merge main (4613f6cc) into task/v74-pdf-file-links
be8ed1ede8914e2767b49675a96ce7e563724846 fix(id-allocator): answer the v2 round-3 NO-GO (CON-2001)
c42be7ebd8805890fc5d0cee3f5004efd0c96350 docs(jev): complete evidence for the exit-2 head (run 2, RED regenerat
c68636947975f16f9a419935a5415336b2a0eb59 fix(gates): certify control-needle A5 with a class-matched non-carrier
cc3c2e3c6549d1b24edd01dfb91aac69b556cd49 fix(gate): CM-TRACKED-SYMLINK-NOT-ABSOLUTE structural round 4 - filesy
d214c7ada89f8340d30eb3e8803d0e9043b23fa6 feat(review): pre_review_checklist.sh mechanical pre-review gate (prot
d48a01bb8cbb37ad8de9e8fd793341af2edbad6b test(g3 round 7): inherited-state hermetic-home proof, operator-ack ra
d6e208fa28e3006f3e41e54ee50684da0f6a9d00 test(custody): guards for CON-008, CON-252, CON-271, CON-399, CON-496 
da2dcf3b6010d9e7b3c549a922a0618922a7d36d fix(tests): fixture containment round 5 (env whitelist, socket policy,
dd5f107895a8f31655015bd765e1c31715ce37ed fix(id-allocator): read every root ref and the stash in both ref forma
e1f8ce72b20c2f354a329cade06592b2f73b0048 docs(qa): live testing plan v74 rev 2: consumer project path, Firebase releas
e226e0e56ba369f45d472a3ea5a236f102e763fc fix(review): pre_review_checklist round-4 class fix (generated per-rul
e3565db7e4dc47a8ce73f0b19280961ed20dc834 fix(tests): contain the manifest mutation test in a read-only view; de
e3e02cac69becb541518eebe25eb2f4f20890221 pi-agent: Lint validation and gates
eb6968e281d1510183a8310cfdf74ed2bfa67de3 fix(gate): CM-TRACKED-SYMLINK-NOT-ABSOLUTE fail-closed writer classifi
ed3d97a2a7a4832165d3feddaba32f58a3870cf1 fix(full-suite): account the 37 census files that lacked manifest rows
edef05ada4433daa11a225a62750b7d0908aabd6 fix(gates): CM-TRACKED-SYMLINK-NOT-ABSOLUTE writer classifier by class
f0bfaf0d6343d3f92d02b948e657f0a91cebc5a7 test(custody): B1 live guards for CON-373, 590, 591, 652, 673, 674, 67
f15332911c985abe31d75773bed2dff953b8c2a7 chore(tests): move the adopted reviewer probe script under tests/fixtu
f62f24734966c35ca4d4e9e6e99316ddb11d3d26 test(custody): B6 live guards for scanner items CON-423/436/453/585/58
f67d5ce2c38e1535fc3072e3b557425f3ce40bb9 docs(qa): live testing plan v74 revision 8 - measured-oracle table, de
f7d15403ddb577dbaaba81d4add6a96ba8be5a2f docs(findings): split server class, scanner text and Trivy fix brief o
fa906628abc690ac7e47b5e884af8a32e4d3bb7b fix(fixture-containment): whole mount table, tmpfs-class memory channe
fc0c05dbebce5c19c143f10322dd0cc1a8680133 fix(full-suite): class the 10 non-standalone support files honestly as
fd60cc53d0ab351d3f347baba5022754fe6b2bc2 merge b6 (dry)
fec9836e2bba95baab996873864ec3c7b8734eaf fix(review): needle ignores user --manifest, output redacts the accoun
fee8dfa37187ee50725892f5c9c22802dd560b15 fix(mask-account-paths): structural round 2 of v2 review, R2-1..R2-3, 
ff588d5816fdb98267cb4babd2bf3ba22d07ce2f docs(findings): park the scanner exit parsing proposal and the Trivy w
```

## Clones with uncommitted/untracked work at 2027-01-01T15:41:05Z (NOT preserved; active clones, not touched)
```
./custody-b0/c modified+untracked=1 untracked=0
./fix196r5/red modified+untracked=3 untracked=3
./fix200r2.mut modified+untracked=10 untracked=0
./handoff/clone modified+untracked=6 untracked=1
./mutb1/c modified+untracked=1 untracked=0
./mutharness/repo modified+untracked=1 untracked=1
./rev190b/rr modified+untracked=2 untracked=1
./rev190/r2 modified+untracked=1 untracked=1
./rev195/a modified+untracked=1 untracked=1
./rev196b/m modified+untracked=6 untracked=0
./rev196c/base modified+untracked=5 untracked=2
./rev196c/pr modified+untracked=1 untracked=1
./rev196c/verify modified+untracked=5 untracked=2
./rev196e/c modified+untracked=3 untracked=3
./rev200r2/b modified+untracked=1 untracked=1
./rev203b/cM modified+untracked=12 untracked=0
./rev203b/cR modified+untracked=2 untracked=2
./rev203/mrg modified+untracked=5 untracked=1
./rev203/repo modified+untracked=2 untracked=2
./rev207/t_noname modified+untracked=1 untracked=0
./rev207/t_prodleak modified+untracked=1 untracked=0
./rev207/t_skipall modified+untracked=1 untracked=0
./rev208/c modified+untracked=2 untracked=1
./s9r3/c modified+untracked=1 untracked=1
```

## Bundle refs (added 2027-01-01, later)
The 10 `preserve/bundle-74ce2b36-*` refs come from the local bundle-preservation job (report: [`BUNDLE_PRESERVATION_REPORT.md`](BUNDLE_PRESERVATION_REPORT.md)); each is a head found only in a local bundle of a deleted clone and not reachable from any github ref. Names (suffix = abbreviated head) and content:
- `4adcc6b04` vehicle/fix227-r13, CON-234 round 13 (27 unique commits; contains r11 and r12); `dd095a3fb` round 12 (25); `fed933c09` round 11 (24)
- `c7b8f6995` git identity guard round 6 (11); `e7bf4d413` round 5 (8); `9a9e77a07` git identity guard feature (1)
- `225bd2568` guard PE-1/PE-5 alternative states + G1 round 3 (5); `241b5d2fc` timed bypass checks, guard round 3 (4, ancestor of 225bd2568); `37269925d` pre-rebase WIP snapshot of pe-g1 (3); `3466086e6` case-pattern alternation fix (1, ancestor of 37269925d)

## Non-repo state files to carry (paths only)
/home/milosvasic/.cache/helix-work/handoff
/home/milosvasic/.cache/helix-work/preservation/INVENTORY.md
/home/milosvasic/.claude-claude5/projects/-home-milosvasic-Projects-constitution/memory
/home/milosvasic/Projects/constitution/docs/CONTINUATION.md
