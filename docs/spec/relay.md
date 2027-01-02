# Relay: sealed alerts through Apple's push service

**Draft, 2026-12-29.** N17. Vectors: `relay.json` (`proposed`). The relay (`AuraTrack7-Relay`, Google Cloud Run
`europe-north1`, D-5, A5) passes sealed alerts to Apple's push service. **It cannot read them and keeps
nothing.** The app side is built first; the relay's code is written (D-31, `AuraTrack7-Relay`, Node with no packages); it is deployed when you set up Google Cloud and the APNs key. Until
the app has a relay address, everything here is off and the Care Circle works without it (D-20).

## What passes through whom
| Who | Sees | Never sees |
|---|---|---|
| Apple's push service | the recipient's push token, the time, a sealed blob | names, the person, the alert, the place |
| The relay | the sender's IP address, the time, how many recipients | the push token in the clear outside one request; anything in the alert; which Care Circle |
| The receiving device | everything in the alert, after checking who sent it | |

## Sealed addresses
1. The relay has a P-256 key-agreement key pair; its public key and address are part of the app
   (`AuraRelayPublicKey`, `AuraRelayURL` in Info.plist; empty = no relay).
2. A device that turns alerts on makes a **push secret** (32 random bytes) and a **sealed address**: the JSON
   `{ v: 1, t: <push token, hex>, e: development | production, b: <bundle id>, s: <push secret, base64url>,
   c: <critical alerts allowed> }` sealed to the relay's key: one-time P-256 key, ECDH x coordinate,
   HKDF-SHA-256(x, salt = the one-time public key, info = `auratrack relay address v1`), AES-256-GCM, AAD
   `relay:address`. Written as base64url of `epk (65) | iv (12) | ct+tag`.
3. The sealed address and the push secret go into the device's `careCircleDevice` record (`sync.md`): only the
   Care Circle has them. A new token, a removed device (a new epoch) or turning alerts off and on makes new ones.

## The alert
4. **Inside** (JSON, keys as listed): `v` 1; `id` (UUID); `k` the kind: `started` (a recording started),
   `long` (past the plan's alert time), `ended` (saved or cancelled); `from` (sender device id); `rid`
   (recording id); `pid` (person id); `n` (the person's name, only when the Care Circle's `namesInAlerts` is on,
   at most 40 characters); `st` (Start, epoch ms); `al` (the alert time, epoch ms: Start + the plan's alert
   minutes); `en` (End, epoch ms, `ended` only); `sent` (epoch ms); `loc` (only when `alertLocation` is on and
   the place is known: `{ la, lo, ac }`, latitude and longitude as whole numbers of 1/100,000 degree, accuracy
   in whole metres, so the signed text is the same on every platform).
5. **Signed:** `sig` = ECDSA P-256 (raw 64 bytes, base64url) over SHA-256 of the stable text (`merge.md`) of the
   object **without** `sig`, with the sender's signing key.
6. **Constant size:** the signed JSON as UTF-8, a 2-byte big-endian length before it, random bytes after it, to
   exactly **640 bytes**; an alert that would not fit drops `n`, then `loc`.
7. **Sealed to each recipient:** one-time P-256 key, ECDH with the recipient's agreement key, HKDF-SHA-256(x,
   salt = the one-time public key, info = `auratrack alert v1`), AES-256-GCM, AAD `alert:<recipient deviceId>`.
   The payload is base64url of `epk (65) | iv (12) | ct+tag (656)`: the same length for every alert.

## Sending
8. The sender posts to `<AuraRelayURL>/v1/send` the JSON `{ v: 1, sent, items: [ { a, p, m } ] }`, at most 16
   items: `a` the sealed address, `p` the payload, `m` = HMAC-SHA-256(push secret, `auratrack relay v1|<sent>|<p>`),
   base64url. Recipients: every **active** device of the Care Circle with alerts on that follows the person
   (`*` or the person's id), except the sender.
9. **When:** `started` at Start (also from the Lock Screen: the sender keeps an alert kit, rule 14); `ended` when
   the recording is saved or cancelled. `long` is sent only when the sender is still running at the alert time;
   receivers do not rely on it (rule 12).
10. **The relay**, per item: opens `a` (a failure: `bad-address`), checks `m` with the secret inside (`bad-proof`),
    checks that `sent` is within 5 minutes of its clock (`expired`), then sends one push: `apns-push-type: alert`,
    priority 10, expiry `sent` + 10 minutes, topic `b`, body `{ aps: { alert: { loc-key: RELAY_FALLBACK },
    mutable-content: 1, interruption-level: critical if c else time-sensitive, sound }, p }`. It pushes only to the app's own bundle ids and only a payload of exactly one sealed alert (733 bytes). It
    answers one result per item: `ok`, `bad-address`, `bad-proof`, `expired`, `bad-payload`, `not-allowed`,
    `too-many`, `gone` (Apple no longer knows the token) or `failed`. It writes nothing to disk, keeps no log of requests, and holds per-address counts in memory
    for 10 minutes only (at most 30 pushes per address per 10 minutes).

## Receiving (the Notification Service Extension)
11. The extension opens `p` with this device's agreement key, reads the length, checks `sig` against the sender's
    signing key **from this device's own copy of the Care Circle** (the alert kit), and refuses:
    - anything that does not open, an unknown or removed sender, a bad signature (**forged or unsigned**);
    - an `id` seen before, or `sent` more than 15 minutes old or 5 minutes ahead (**replayed**).
    A refused alert is never shown as an alert: its text becomes "AuraTrack7 received a message it could not
    check." (Without Apple's notification filtering entitlement, iOS must show something; with it, nothing is
    shown. Requested in `apple-requests.md`.)
12. `started`: "Seizure recording started" with the time (and the name only when `n` is present). The
    extension also **schedules this device's own notification for the alert time** (`al`), id
    `aura.remote.long.<rid>`, so the alert time reaches the carer even if the sender's phone sleeps. `long`:
    "Long seizure: over N minutes". `ended`: "Recording ended" with its length, and the pending
    `aura.remote.long.<rid>` is removed.
13. `loc`, when present, is passed to the app (Open in Maps); the notification text says "Place shared" and never
    the coordinates.

## The alert kit
14. The app keeps, in the shared Keychain of the app group (this device only, after first unlock): this device's
    id and keys, the Care Circle's active devices with their public keys, addresses, secrets and `follows`, and the
    Care Circle's three choices. The extension reads it to check senders; a recording started from the Lock Screen
    uses it to send `started` at once. Refreshed after every sync and every change to the Care Circle.
