# D-29: Care Circle sync design; the relay deployed after the TestFlight test

**Decided:** 2026-12-29, by you ("we will use the Google Cloud thing, but after the app has been tested
by users using TestFlight"; "N16, N17 and N9 rest as per the plan"), with the design choices below made
while building and listed for your review.

## 1. The relay stays on Google Cloud Run, `europe-north1` (D-5, A5), deployed later
- Domeneshop's web hosting was checked (2026-12-29): the plan in use has no PHP and no shell, so it
  cannot run the relay. Cloud Run stays the host.
- **Order:** the app side of N17 is built now (sealed alerts, the opener extension, sending, the
  opt-in, location, SMS) and is switched off while the app has no relay address. The relay itself
  (`AuraTrack7-Relay`, TypeScript with no runtime packages, D-25) is written, tested against
  `docs/spec/relay.md`'s cases and deployed **after users have tested the app through TestFlight**.
- Until then the Care Circle works without the relay: sync on the same Wi-Fi, by QR code or file; each
  device's own alarms; the SMS from the emergency screen.

## 2. Care Circle sync (N16), as built
- **Keys:** one Care Circle key per epoch (32 random bytes), kept on each device sealed under its device
  key; each device has its own P-256 key pairs (key agreement, signing). Removing a device makes a new
  Care Circle key, sealed to each remaining device; the removed device keeps what it already had but
  can read nothing new.
- **Sessions:** Bonjour (a generic service type, a random instance name) and TLS with a pre-shared key
  made from the Care Circle key; inside, every message is sealed again and each device proves who it is
  with its signing key. Devices compare a digest of all records and send only what differs; the
  existing field-level merge does the rest.
- **The change log is not synced:** it stays each device's own audit trail (each device logs what it
  took in).
- **The Watch is not a Bonjour peer** (watchOS allows no such connections): it is a member for alerts
  and gets what it needs from its iPhone.
