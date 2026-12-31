# AuraTrack7 specification: how it is written

The specification is the contract the Swift code must pass. It is written and owned
in this repository (decision D-25). It has two parts that belong together:

- **Spec files** (`docs/spec/*.md`): the rules in words, with the reasoning.
- **Vector files** (`Packages/AuraVectors/Sources/AuraVectors/Vectors/*.json`): concrete
  cases (an input and the expected result) that the Swift tests read and check.

A spec section is not finished until it has vectors, and a vector always names the
spec section it tests.

## Spec files
Written in N2: `codes.md`, `data-model.md`, `rules.md`, `recording.md`, `crypto.md`,
`merge.md`, `csv.md`; `editor.md` in N8; `reports.md` in N14; `backup.md` in N15; trips in `rules.md#trips` (N12.15). `sync.md` and `relay.md` in N16–N17; `sharing.md` (D-32) for N16b.

Each file says: what it covers, the rules (numbered, so a vector can point at one),
the reasons, and what is left open. Clinical rules are the settled ones in
`CLAUDE.md`; a spec file restates them, it never changes them.

## Vector files
One JSON file per area, named after the area (`rules-emergency.json`, not
`test1.json`). The file name without `.json` is the area id.

```json
{
  "area": "rules-emergency",
  "specVersion": 1,
  "dataVersion": 2,
  "cases": [
    {
      "id": "rules-emergency-001",
      "rule": "rules.md#emergency-alert",
      "title": "Alert at five minutes, counted from Start",
      "why": "Why this case exists and what it protects against.",
      "source": "hand",
      "status": "proposed",
      "input": {},
      "expected": {}
    }
  ]
}
```

| Field | Meaning |
|---|---|
| `area` | The file's area id; must equal the file name. |
| `specVersion` | Version of this vector format (1). |
| `dataVersion` | The record data version the cases use (2, D-18). |
| `id` | Unique across all files and starts with the area id, then `-` and a number. |
| `rule` | The spec section the case tests (`file.md#anchor`), never empty. |
| `title`, `why` | Plain English, one line and one short paragraph, so a person can check the case without reading code. |
| `source` | Where the expected value came from: `standard` (a published test vector, named in `reference`), `crosscheck` (made with a second tool, named in `tool`), `hand` (worked out by hand from the rules), or `example` (only for the format examples). |
| `status` | `example`, `proposed` or `approved` (below). |
| `approvedOn` | Required when `status` is `approved`: the date you approved it (`YYYY-MM-DD`). |
| `input`, `expected` | Any JSON. The spec file says what shape each area uses. |

Times are written as ISO 8601 strings with an offset (`2026-12-26T01:54:51+01:00`),
or as whole seconds where a length is meant. A calendar day is a local-date string
(`2026-12-26`), never derived from UTC (`CLAUDE.md`, dates).

## Who decides what is right
Without an independent reference implementation, a test made from the code it tests
proves nothing. So every expected value must come from outside the Swift code:

1. **A published standard** (NIST and RFC test vectors for AES-GCM, HKDF, PBKDF2,
   P-256): `source: standard`, with the document and test name in `reference`.
2. **A second tool**, made once on the Mac with `openssl` or Python's standard
   library: `source: crosscheck`, with the command in `tool`.
3. **A hand-worked case from the settled rules**, written out in `why`:
   `source: hand`. **Clinical cases stay `proposed` until you have read and approved
   them**, and only then become `approved`.

Swift code may be run to print a candidate value, but that value is `proposed` until
it has been checked against one of the three.

## Lifecycle
`example` (a format sample only; it tests nothing in the app and is removed once real
vectors exist) → `proposed` (written, not yet approved) → `approved` (you read it,
with a date).

Changing an `approved` case needs your approval again. The change and its reason are
written in the file's `history` list (date, case id, what changed and why), never
silently.

## The vectors package
`Packages/AuraVectors` carries the JSON files as resources and loads them for any
test target. Its own tests are a **vector lint**: every file parses; `area` equals
the file name; ids are unique and start with the area id; each case has a `rule`,
`title`, `why`, a known `source` and `status`; `approved` cases have `approvedOn`;
`dataVersion` is 2. It runs on its own with:

```bash
swift test --package-path Packages/AuraVectors
```
