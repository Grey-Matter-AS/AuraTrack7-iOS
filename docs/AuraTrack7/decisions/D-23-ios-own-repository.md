# D-23: The iOS app moves to its own repository, with copied shared files

**Decided:** 2026-12-24, by you: split now, copy the shared files. Amends D-3. **Carried out locally on 2026-12-24; not on GitHub yet, nothing removed from the web repository.**

## Decision
- A new repository, **AuraTrack7-iOS**, holds the Apple project. The current repository keeps the PWA, server, relay and `AuraTrack7-Shared`.
- The iOS repository gets **copies** of what it needs: translations (`packages/i18n`) now; the specification and test vectors as N2 produces them.
- **Copies are never edited in the iOS repository.** A change is made in the source repository and copied again. A sync script records the source commit, and CI checks that the copies match that commit.

## Also decided at the split (your yes, 2026-12-24)
- `docs/AuraTrack7/` (roadmap, status, requirements, decisions) moves with the iOS app, so there is one plan and no copy of it.
- History of `AuraTrack7-Apple` is kept.

## Steps
1. Commit the current work.
2. Create the local repository from `AuraTrack7-Apple` (with history), add the documents, the shared copies, `CLAUDE.md`, `LICENSE`, `.gitignore`, the sync script.
3. You create the empty GitHub repository under Grey-Matter-AS and publish with GitHub Desktop.
4. Only after it is on GitHub and builds: remove the moved folders from this repository.

## Cost
Copies can fall behind the source; the recorded commit and the CI check make that visible but do not prevent it.
