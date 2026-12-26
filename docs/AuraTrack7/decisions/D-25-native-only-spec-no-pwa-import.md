# D-25: The specification is native-only; nothing is imported from the PWA

**Decided:** 2026-12-26, by you, answering the five questions of `../N2.md`. Follows D-24 (PWA deprecated, no Node until the relay). Amends D-10 (backup import), the N2 definition in `../ROADMAP.md`, and the N5 and N15 "done when" lines.

## Decision
1. **The specification and the test vectors live in this repository and are owned here** (`docs/spec/`, vectors as JSON read by the Swift tests). They are not copied from the web repository, and `sync-shared.sh` gets no spec paths.
2. **No TypeScript, no Node** until the relay (N17, in its own repository). The TypeScript reference no longer generates or checks vectors.
3. **Cross-checks** of formats no standard covers may use `openssl` and Python's standard library on the Mac. They only make test files; nothing from them ships in the app. Nothing is installed.
4. **Reading the PWA's source is allowed** (read only, nothing run), to re-derive the catalogue structure and the record schemas. It is a reference to read, not a dependency. You clone the web repository next to this one for that.
5. **Sync and the hub protocol move from N2 to N16.** The relay protocol goes to the `AuraTrack7-Relay` repository (N17).
6. **No PWA-specific import.** The app does not read a PWA backup file and does not import the PWA's CSV. It has **its own backup format** and **its own CSV format**, and **CSV import and export in our own format stay** (spreadsheets, clinicians; F-408, N14, N15).
7. **Translations:** the TypeScript messages are converted once into String Catalogs (`.xcstrings`); after that the catalogs in this repository are the source of the 9 languages.

## What follows
- ROADMAP A4 ("Main way in: the encrypted v7 backup file from the PWA") and D-10 no longer hold. N5's "a PWA-made backup restores natively and a native backup restores in the PWA" and N15's "restore from a PWA v7 backup" and "your own PWA data moves to both platforms" are replaced by: our own backup restores on another iPhone; our own CSV round-trips. They are marked in the roadmap, not rewritten.
- Anyone with PWA data must export it themselves (the PWA's own backup or CSV) and keep it; the app will not read it. The app and listing must not promise a move from the PWA.
- The backup format is ours alone, so it is specified from scratch in `crypto.md` with standards-based and cross-checked vectors. It may reuse the proven parameters (PBKDF2-SHA256, 600,000 rounds, AES-GCM), but it does not have to match the PWA byte for byte.
- Without the TypeScript reference there is no independent second opinion: the vectors use standards, a second tool, and your review of every clinical case (`../N2.md`).

## Why
Keeping the PWA as a dependency would tie the first release to a deprecated app. A contract written and owned here is simpler to keep correct.
