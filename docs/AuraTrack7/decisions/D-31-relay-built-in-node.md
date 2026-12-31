# D-31: The relay built now, in TypeScript on Node with no packages

**Decided:** 2026-12-31, by you ("build the relay code"; after the Swift and Node trade-off, Node
installed on the Mac).

- **Order (changes D-29's timing):** the relay's code is written now, not after the TestFlight test.
  **Deploying it** stays yours: it needs the Google Cloud project, the APNs key and the relay key pair;
  until then `AuraRelayURL` and `AuraRelayPublicKey` stay empty and alerts stay off (D-20).
- **Language:** TypeScript run directly by Node 24 or later (type stripping), with **no packages**:
  Node's own `http`, `http2` and `crypto` (D-25's "no runtime packages"). Chosen over server-side
  Swift because Swift on Linux would need about ten packages (SwiftNIO, swift-crypto,
  AsyncHTTPClient and theirs) on the one internet-facing part.
- **Where:** `../AuraTrack7-Relay`, its own repository (D-24), git initialised, nothing committed; you
  publish it as `Grey-Matter-AS/AuraTrack7-Relay`.
- **Checked:** 16 tests (the relay.json proofs and sizes, every refusal, the 30-per-10-minutes limit,
  the push body, the APNs sign-in token, the HTTP side writing nothing out) and a cross-check: an
  address sealed by the app's Swift code opened by the relay, with the proof matching.
- **Additions to relay.md rule 10, made while building:** the relay pushes only to the app's own bundle
  ids (`RELAY_TOPICS`, `not-allowed`), accepts only a payload of exactly one sealed alert
  (`bad-payload`), and reports `too-many`, `gone` (Apple no longer knows the token) and `failed`.
