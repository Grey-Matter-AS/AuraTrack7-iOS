# Crypto: sealing, the device key, backups, the drop box

**Draft, 2026-12-26.** N2 slice 6. Vectors: `crypto-primitives.json`, `crypto-backup.json`, `crypto-dropbox.json`,
`crypto-wrap.json`. Apple's CryptoKit gives every primitive needed; **no third-party code** (`CLAUDE.md`).
Every expected value is either from a published standard (NIST, RFC) or computed by a second tool (OpenSSL,
Python's `hashlib`/`hmac`, and a small independent AES-GCM that first reproduces NIST test case 16). **None comes
from the Swift code under test.**

## Primitives
| Use | Primitive |
|---|---|
| Sealing | AES-256-GCM, 12-byte random nonce (never reused with a key), 16-byte tag |
| Passphrase to key | PBKDF2-HMAC-SHA-256, 600,000 rounds, 32 bytes |
| Secret to key | HKDF-SHA-256 |
| Drop box | ECDH on P-256 (x coordinate), then HKDF-SHA-256, then AES-256-GCM |

**Stored text form:** base64url, no padding. A sealed value is `iv` (12 bytes) and `ct`, where `ct` is the encrypted bytes
**followed by the tag**. (CryptoKit's `SealedBox` keeps them apart; the stored form joins them.) Vectors:
`crypto-primitives-001` to `-008`.

## Sealing
1. Every stored record is sealed with the device key. The **additional authenticated data (AAD)** ties the ciphertext
   to its place, so a sealed record cannot be swapped for another:
   - a record: `<type>:<recordId>`; a change-log line: `changeLog:<id>`
   - a secret: `secret:<name>`; a video: `video:<seizureId>`
   - the drop box private key: `dropBoxPrivateKey`; a drop box entry: `dropbox:<entryId>`
   - a backup file: `auratrack.backup`
2. **Opening with a wrong key, wrong AAD, or any changed byte fails.** It returns nothing; the caller gets one
   "wrong key or damaged" error and never partial data. Vectors `crypto-primitives-002`, `-003`.
3. Video and other large data is sealed as bytes (no base64 growth).

## Device key and recovery kit
1. The device key is a random 256-bit AES key made on first start.
2. **On Apple devices it lives in the Keychain** (this device only, available after first unlock), not wrapped by a PIN.
   The app lock (Face ID, Touch ID or device passcode, via LocalAuthentication) decides when the app shows data.
   *The PWA wrapped the key under an Argon2id PIN; CryptoKit has no Argon2. Decided 2026-12-26 (K1): no separate app PIN.*
3. **Recovery kit:** the device key can be wrapped under a **recovery secret** of 32 random bytes, shown once for the
   person to keep. Wrapping key = HKDF-SHA-256(secret, salt = 16 random bytes, info = `auratrack device key`), 32 bytes.
   The device key is sealed with AES-256-GCM under it with **no AAD**. Stored: `{ version: 1, kdf: { name: HKDF, salt }, iv, wrapped }`.
   Vectors `crypto-wrap-001` to `-003`.
4. A wrapped key opened with a wrong secret fails the same way as any other.

## Backup file
One encrypted file of everything on the device: records with their per-field stamps, deleted ones as tombstones, and the
whole change log. The native app's **own format** (D-25); the PWA's backups are not read.

1. File (JSON): `schema` = `auratrack.encrypted-backup`, `version` 1, `exportedAt`, `kdf` = `{ name: PBKDF2, hash: SHA-256, iterations, salt }`,
   `cipher` = `{ name: AES-GCM, iv }`, `ciphertext`. Extension `.atbak`; name `auratrack-backup-<local date>.atbak`.
2. Key = PBKDF2-HMAC-SHA-256(NFKC(passphrase) as UTF-8, salt, iterations), 32 bytes. Salt is 16 random bytes.
   **The passphrase is normalised (NFKC) first**, so the same text typed on two keyboards gives the same key. Vector `crypto-backup-004`.
3. The **passphrase has at least 8 characters** after normalisation, else nothing is made (`crypto-backup-005`).
4. Sealed content (the payload text) uses AAD `auratrack.backup`. Vectors `crypto-backup-001` to `-003`.
5. **A file asking for more than 2,000,000 rounds is refused as damaged before any key is derived** (a hostile or damaged
   file cannot freeze the app). Vector `crypto-backup-006`.
6. **Payload** (`schema` = `auratrack.backup`, `version` 1): `exportedAt`, `catalogueVersion`, `careCircleId`, `deviceId`,
   `counts` (records per type, tombstones, change-log lines), `records`, `changeLog`.
7. **Checked on making and on restoring:** counts per type must equal what is in the file; a file whose counts do not match
   is **refused**; records that do not validate are **kept, restored and listed**, never dropped; change-log lines that are
   not valid changes make the file refused. A backup holding records **without `dataVersion` is refused before anything is written**
   (`data-model.md`).
8. **Restore** replays the change log so stamps, history and deletions all return, then checks every record equals the
   backup. A backup can hold one person only: restoring adds them without touching others.
9. A wrong passphrase and a damaged file look the same to the user ("wrong passphrase or damaged file").

## Drop box (locked start)
A locked app has no key to the records, but a recording can still start (`docs/decisions/locked-start.md`). Every event
is sealed with a **public** key kept in the clear; only the unlocked app holds the private key (sealed under the device key).

1. The recipient key pair is P-256 and is made once. The public key is stored raw (uncompressed point, 65 bytes, `0x04 x y`).
2. **Sealing an entry:** make a one-time P-256 key; `shared` = ECDH(one-time private, recipient public), the x coordinate
   (32 bytes); AES key = HKDF-SHA-256(`shared`, salt = the one-time public key (65 bytes), info = `auratrack dropbox v1`), 32 bytes;
   seal the event text with AES-256-GCM, a random nonce, AAD = `dropbox:<entryId>`. Store `eid`, `epk` (one-time public key),
   `iv`, `ct` (ciphertext followed by tag). Vector `crypto-dropbox-001`.
3. **Opening:** the reverse, with the private key. An entry that does not open, or that holds something not valid, is
   **kept apart and reported, never dropped** (`crypto-dropbox-002`). An entry presented under another id does not open (`-003`).
4. Inside an entry: the recording id and one event (`recording.md`); the time, notes and patient are all inside the ciphertext.
5. At most 5,000 entries; the limit only stops a runaway writer.

## Open points
**K1. Decided 2026-12-26:** device key in the Keychain with the OS lock (Face ID, Touch ID or device passcode); no separate app PIN.
**K2.** Backup format names (`auratrack.backup`, `.atbak`): kept close to the PWA's but not compatible; no import from the PWA (D-25).
