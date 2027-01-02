# N2 sign-off: specification and test vectors

**Written 2026-12-26 (Mac). Waiting for your reading.** Plan: `N2.md` (re-scoped by D-25: native only, no PWA dependency, no Node).
**All 277 cases approved 2026-12-26 at your request** (97 clinical cases first, then the other 180). Note: the lint checks form only; no code has run against them yet.

## What exists
| Slice | Spec | Vectors (cases) | Where the expected values come from |
|---|---|---|---|
| 1 | `docs/spec/README.md` | lint in `Packages/AuraVectors` (4 tests pass) | |
| 2 Codes | `codes.md`, `catalogue.json` (325 codes) | `codes` (12) | counts by script over the original catalogue; code form by hand |
| 3 Data model | `data-model.md` | none (types come in N3) | field lists from the PWA's schemas, read only |
| 4 Rules | `rules.md` | `rules-emergency` 19, `rules-length` 15, `rules-cluster` 23, `rules-ilae` 16, `rules-dates` 9, `rules-regimen` 17, `rules-doses` 21 | **by hand** from your settled rules and the PWA's logic; **you must read these** |
| 5 Recording | `recording.md` | `recording` 40 | by hand |
| 6 Crypto | `crypto.md` | `crypto-primitives` 8, `crypto-backup` 6, `crypto-dropbox` 3, `crypto-wrap` 3 | NIST GCM test case 16, RFC 7914, RFC 5869 and RFC 5903 test vectors; PBKDF2, HKDF, ECDH checked with Python `hashlib`/`hmac` and OpenSSL; AES-GCM by a separate pure-Python implementation that first reproduced the NIST case exactly |
| 7 Merge | `merge.md` | `merge-hlc` 16, `merge-records` 18 | by hand |
| 8 CSV | `csv.md` | `csv-reading` 14, `csv-dates` 19, `csv-tokens` 15, `csv-ids` 3 | by hand; derived ids by Python |
| 10 Translations | | `Packages/AuraKit/.../Resources/Labels.xcstrings` (325 labels x 9 languages) | converted once from `labels/*.json`; none missing or empty |
| 11 | this file | | |

## What was checked
- `swift test --package-path Packages/AuraVectors`: the vector lint passes on all files (ids unique, rule named, source and status valid, standard/crosscheck cases name their reference or tool).
- `swift-format lint --recursive --strict .` clean. `BuildProject` succeeds with the new string catalog in AuraKit.
- **Not checked:** the lint checks the *form* of the vectors, **not whether any expected value is right**. No Swift code reads these vectors yet (that starts in N4, N5 and N6), so none of them has been *run against an implementation*.

## Not done, and why (please read)
1. **UI message strings (about 1,400 per language) are not converted.** The PWA's screen texts are in layered TypeScript files, many for PWA-only screens (install, Care Circle in a browser, Dropbox). Converting them wholesale would import text for screens the native app will not have. Decided 2026-12-26: bring each screen's strings, with their 9 translations, when that screen is built (N4 onwards). The 325 code labels, which are the clinical words, are converted now. This changes slice 10 of the plan.
2. **248 of 325 labels in each language other than English were drafted by a model and are marked `needs_review`.** A native-speaker check of the clinical terms is needed before release (open point C1 in `codes.md`).
3. `data-model.md` has no vectors: it is record definitions and rules; the Swift types and the CSV/merge/backup vectors test it from N3.
4. Crash recovery and Log past seizure (`data-model.md`) are written as proposals with no vectors; they are tested in N5.
5. Sync and hub protocol move to N16 (as planned).
6. The CSV writer (export) is proposed, not copied (open point V1); the PWA's writer was not read.
7. Device key: Keychain with the OS lock, not an Argon2id PIN wrap. Decided 2026-12-26 (K1): no separate app PIN.

## What you need to do
1. **Read the cases when you can** and tell me of any change; a changed case is re-marked and re-approved. Approval was given before reading the 180 non-clinical ones. The `why` of each case is plain English.
2. Arrange native-speaker label checks before beta, N23 (decided C1).
3. Check with your clinical adviser: the 5-minute line, the cluster definition, how recovery is counted, the 90-minute dose window and the 31-day back-fill.
4. In Xcode add `Packages/AuraVectors` as a local package and put its tests in the test plan (or rely on `swift test` and CI).
