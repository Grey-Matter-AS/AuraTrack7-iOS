# Sync: the Care Circle, its keys, sessions, updates by QR code or file

**Draft, 2026-12-29.** N16. Vectors: `sync.json` (`proposed`). Builds on `merge.md` (stamps, field-level merge)
and `crypto.md` (sealing). No hub and no server (D-26): devices sync when they meet on the same Wi-Fi, or by an
update passed as QR codes or a file. CryptoKit and Network.framework only.

## The Care Circle
1. A Care Circle has an id (`careCircleId`, a random UUID) and a **Care Circle key** per **epoch**: 32 random bytes;
   epoch 0 when the Care Circle is made, one more each time a device is removed.
2. Each device keeps, sealed under its device key (AAD `secret:careCircle`), the Care Circle id, every epoch's key
   it has held (older ones only to tell old devices about the new key, rule 10), and its own two P-256 key
   pairs: **agreement** (sealing to this device) and **signing** (proving who it is). They never leave it.
3. Synced records describe the Care Circle (`data-model.md`):
   - `careCircle` (id = `careCircleId`): `relayOn` (alerts through the relay, opt-in, off), `alertLocation`
     (the place in the alert, opt-in, off), `namesInAlerts` (the person's name in alerts, off).
   - `careCircleDevice` (id = the device's store id): `name`, `platform` (`iphone`, `ipad`, `watch`),
     `agreementKey`, `signingKey` (raw public keys, base64url), `state` (`active` or `removed`), `follows`
     (person ids whose alerts it receives; `["*"]` for all), `alerts` (on or off), `pushAddress` and
     `pushSecret` (N17, `relay.md`; null without the relay), `criticalAlerts`, `addedBy`.
   - `careCircleKey` (id = `<epoch>:<deviceId>`): `epoch`, `deviceId`, `sealed` (the epoch's key sealed to that
     device, rule 9).
4. **Merge rule:** `careCircleDevice.state` ranks `removed` over `active` (`merge.md` rule 5): a removal is final
   whatever the clocks say.

## Joining (F-1101)
5. A member shows **Add a Device**: a QR code `AT7J1:` + base64url JSON `{ v: 1, joinId, key, tag, until }`
   (`joinId` 16 random bytes; `key` a one-time P-256 public key; `tag` 8 random bytes naming the invite on the
   network; `until` epoch ms, 10 minutes) and a **6-digit PIN** on its screen. The QR code alone is not enough.
6. The new device scans it, the person types the PIN, and the new device makes its own one-time key.
   `K` = HKDF-SHA-256(ECDH x coordinate, salt = `joinId`, info = `auratrack join v1|<PIN>`), 32 bytes.
   - **Request** `{ v, joinId, key (the new device's one-time public key), sealed }`: its device details (id,
     name, platform, agreement and signing public keys) sealed with `K`, AAD `join:request:<joinId>`.
   - **Answer** sealed with `K`, AAD `join:accept:<joinId>`: `careCircleId`, `epoch`, the key, the member's
     device id.
7. A request that does not open (a wrong PIN) counts as a failure; **after 3 failures or 10 minutes the invite
   is void.** A request opened once voids the invite. The member writes the new device's `careCircleDevice`
   record (`addedBy` = itself) before answering; the new device then syncs in full.
8. The two messages travel over the local network (Bonjour, the invite's `tag`; protected by `K`), or as QR
   codes shown and scanned the other way (`AT7R1:` request, `AT7A1:` answer) when there is no shared Wi-Fi or no
   Local Network permission (IOS-HH-03).

## Removing a device (F-1102)
9. Any active member can remove another. It sets that device's `state` to `removed`, makes the next epoch's key,
   and writes a `careCircleKey` for **every remaining active device** (itself included): one-time P-256 key, ECDH
   with the device's agreement key, HKDF-SHA-256(x, salt = the one-time public key, info = `auratrack careCircle
   key v1`), AES-256-GCM, AAD `careCircleKey:<epoch>:<deviceId>`; stored `{ epk, iv, ct }`. It moves to the new
   epoch at once.
10. A device that receives a `careCircleKey` for itself at a newer epoch opens it and moves on. If two members
    remove at the same epoch, the merged record wins (`merge.md`) and every device follows the winning key.
11. A removed device keeps everything it already had (nothing is deleted, D-24) but gets nothing new: sessions
    at the new epoch need the new key, and sessions at an old epoch carry only device and key records (rule 17).
    The app says so before removing.

## Sessions (F-1103)
12. **Finding each other:** Bonjour service type `_hhsync._tcp` (generic, D-24); instance name random hex,
    changed at each start; TXT `h` = a fresh 8-byte nonce at each start, then the first 8 bytes of
    HMAC-SHA-256(Care Circle key, `auratrack bonjour v2` | nonce), both hex (32 characters), so a device only
    connects to its own Care Circle and no one else can link two adverts (v1's fixed value could be followed
    from place to place; changed 2027-01-01). The connection is TLS 1.2 with a pre-shared key:
    PSK = HKDF-SHA-256(Care Circle key, salt = empty, info = `auratrack sync psk v1`), identity
    `auratrack-<epoch>`, cipher suite `TLS_PSK_WITH_AES_128_GCM_SHA256`.
13. **Frames:** a 4-byte big-endian length, then the frame. The **hello** is `{ epoch }` in the clear followed by
    `{ proto, minProto, deviceId, nonce (16 random bytes), device (its `careCircleDevice` fields) }` sealed with
    the epoch's Care Circle key, AAD `sync:hello:<epoch>`. Every later frame is sealed with the **session key**:
    HKDF-SHA-256(Care Circle key, salt = the two nonces in byte order, info = `auratrack sync session v1`), AAD
    `sync:<sender deviceId>:<sequence>`, sequences counting from 0 per sender; a frame out of order ends the
    session.
14. A listener without the hello's epoch answers `{ "unknownEpoch": <its epoch> }` in the clear; a device that
    holds that older key starts again at it (rule 17); otherwise the session ends.
15. **Who it is:** each side sends `auth` = ECDSA P-256 over SHA-256 of `auratrack sync auth v1|<epoch>|<own
    nonce>|<peer nonce>|<own deviceId>` with its signing key. The peer checks it against the signing key in its
    own copy of that device's record, or, for a device it does not know yet, the record in the hello. A bad
    signature ends the session; nothing is taken in.
16. **Versions** (`proto` 2 and `minProto` 2 from N16b, D-32: a device before it can't meet one after it):
    the session runs at the lower `proto` if both are at least the other's `minProto`; otherwise it
    ends with "update needed" on the older side (IOS-HH-01). Records of types a device does not know pass
    through untouched and are counted on Home (D-18).
17. **Full or limited:** a session is **full** when both are at the same, current epoch and neither is removed.
    Otherwise it is **limited**: only `careCircleDevice` and `careCircleKey` records cross, and from the older or
    removed side only its own device record.
18. **Exchange** (N16b, D-32, `sharing.md` rules 19–22): a full session runs in three parts. First the
    circle-wide records (devices, keys, the Care Circle, `keeper` and `grant` records) are exchanged and merged;
    then each side works out from them what the other may hold and both exchange that **subset**, as it may hold
    it (a seizure without `heartRate` for a carer without that category); a record received that this device
    may not hold is not taken in. Third, videos (`sharing.md` rule 21). Each part works as follows: the record set (all records, tombstones included; limited: the types above) is hashed per
    record: SHA-256 of the record's stable text (`merge.md`), first 16 bytes. Records fall into 256 buckets by
    the first byte of SHA-256(`<type>/<id>`); each side sends the 256 bucket hashes (SHA-256 of the sorted
    `<type>/<id>:<hash>` lines, first 8 bytes), then the lines of the buckets that differ, then **its own copy of
    every record whose hash differs or that the other lacks**, then `done` with its count. Each side merges what
    it receives (`merge.md`), so both end with the same records whatever the order. A record without
    `dataVersion` or with a stamp more than 24 hours ahead is refused and reported, never written; the rest still
    goes in. After a full session each device notes which of its records the other confirmed holding as a home
    device (`<type>/<id>:<hash>`, on itself only) and tidies: a copy it may no longer hold is removed here, with
    no tombstone, once a home device has confirmed it; its own copy waits until then (`sharing.md` rule 22).
19. **Afterwards** each device notes for that peer (on itself only, not synced): when they met, its own latest
    stamp then, and any **conflict notes**: a field both devices changed since they last met, with which value
    was kept (IOS-HH-02). No record content goes into the note's text beyond the record type and field name.

## Care Circle up to date? (F-1104)
20. Per other device: its name, when this device last met it, and **how many records changed here since then**
    (records with any stamp later than the noted one). "Up to date" when none. A removed device is listed apart.

## Updates by QR code or file (F-1105)
21. An **update** is `{ format: auratrack.update, v: 1, careCircleId, epoch, from, madeAt, records }`, compressed
    (LZFSE) and sealed with the epoch's Care Circle key, AAD `update:<careCircleId>:<epoch>`. As a file:
    `.atupd`, JSON `{ format, v, epoch, iv, ct }`. As QR codes: the sealed bytes in parts of at most 900 bytes,
    each `AT7U1/<part>/<parts>/<id>/<base64url>`; the scanner collects them in any order.
22. A file holds every record; QR codes hold the records changed in the last 7 days (the screen says how many
    codes). Opening an update merges it like a session (rule 18), with the same refusals. **Only an update made at
    the receiver's current epoch opens**: an older key may be held by a removed device.

## Background (F-1106)
23. The app looks for its Care Circle for about a minute when it opens, and stays findable for 3 minutes after a
    recording is saved. A background task tries again when iOS allows. **A closed app cannot be woken** except by
    an alert; Settings says so. Devices catch up when they meet.

## Not synced
24. The change log (each device keeps its own trail and logs what it took in) and videos (they stay on their
    device, `recording.md#video`; **from N16b** a video goes to its person's home devices and to granted carers
    as a separate file transfer, `sharing.md` rule 21). Settings of scope `device` (`rules.md`, the app lock, the automatic backup)
    do sync as records but only apply on the device that wrote them; the backup passphrase is in that device's
    Keychain only (D-27).
