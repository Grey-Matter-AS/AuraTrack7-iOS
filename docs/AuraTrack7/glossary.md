# Glossary: one term per meaning

Decided 2026-12-28 at your answers to the terminology review (17 decisions). Every on-screen string
follows this list. `AuraTrack7Tests/AuraTerminologyTests.swift` fails when a retired term comes back
in a screen string. **Stored codes never change because of wording** (D-18): only the text on
screen does.

Translators (the language step before beta, and N20) work from this list: one word per meaning in
each language too, chosen with the native-speaker reviewer.

## Base language

**British English (en-GB)** is the base: colour, licence, centre, generalised, paediatrician,
cancelled. American English comes later as its own localisation (en-US). Proper names keep their
own spelling ("GNU General Public License"). Apple's own names follow Apple's en-GB wording
("Control Centre").

- **Not yet in en-GB:** the ILAE 2025 seizure names ("Generalized tonic-clonic seizure" and the
  others) come from the shared i18n copy (`AuraTrack7-Shared/packages/i18n`) and are changed only
  in the web repository, then synced. Until then, the editor's own "Generalized" answer keeps the
  same spelling, so one screen never shows both. The terminology test does not check this word yet.

## Terms

| # | Meaning | Use | Retired | Why |
|---|---|---|---|---|
| 1 | The end of recovery | **Back to Usual Self** ("Not Back to Usual Self Yet") | Back to Normal | Seizure first-aid wording; "normal" implies that a seizure is not. Code `backToNormal` stays. |
| 2 | A recording stopped by mistake | Button **Cancel This Recording**, state **Cancelled** | Discard, Discarded, Cancel Recording | One state, one word. The record is kept and marked cancelled. Code `cancelled` stays. |
| 3 | A seizure added afterwards | Marker **Entered Later**, button **Log a Past Seizure** | Typed in Later, Log Past Seizure | Tells a doctor that the times were not timed live. |
| 4 | Medicines | **Medication**, **Medications**, **Add Medication**, **Rescue Medication**, **Stop Medication**, **Restart Medication** | Medicine, Medicines | As the Health app and clinical use. |
| 5 | Missing information | **Type Not Set** (no ILAE classification); **Needs Details** (anything else missing) | Not Classified Yet, Details Not Added Yet | Two meanings, two terms. |
| 6 | Not known | **Unknown** ("Unknown Onset", "Time Unknown") | Not Known | The ILAE 2025 term, so the app and reports match. |
| 7 | The doctor | Settings group **Care Team and Reports**; field **Doctor**; in sentences **your doctor** | Clinician, Neurologist | Many people are followed by an epilepsy nurse or a paediatrician. Setting keys `neurologist…` stay. |
| 8 | Symptoms between seizures | Card **Between Seizures**, button **Add Between-Seizure Note** | Log Symptoms | One name for the card and the button; "symptoms" alone is confused with a seizure's symptoms. |
| 9 | A person without a name | **The Person** | Unnamed Person | Reads naturally in sentences. |
| 10 | Vibration on tap | **Haptics**, footer "A short vibration with each tap on the recording screen." | Feel Each Tap | Apple's own term in Settings. |
| 11 | Starting a stopped medication again | **Restart Medication** (confirm: **Restart**; title "Restart [name]") | Take Up Again | Pairs with Stop Medication. |
| 12 | Base language | en-GB | mixed spelling | See above. |
| 13 | The person who helps | **Caregiver** on screen | Carer (on screen) | Your choice: understood everywhere. Stored code `carer` stays. |

## Care Circle terms (D-33, 2026-12-31, approved for build; replace N16b's keeper, grant and categories)

| Meaning | On screen | Stored code | Note |
|---|---|---|---|
| The people and devices that share care | **Care Circle** (Join a Care Circle, Make a Care Circle, Leave the Care Circle) | `careCircle` | Identifiers `aura.careCircle.*`. The older word for it is retired everywhere: on screen, in code, stored codes and docs (2027-01-02) |
| A person whose seizures are recorded | **Has Seizures** (section and role) | `patient` | "Patient" stays in code and documents only; the doctor's report (`Reports.xcstrings`) uses "Patient" (2027-01-01) |
| A person linked to patients | **Caregiver** | `caregiver` | Term 13 |
| A caregiver given all of a patient's data | **Linked**; **Link a Caregiver**, **Unlink** | `careState.caregivers` | |
| Who decides about a patient's information | **[name] Can Consent** (Yes or No); sentences say who decides | `canConsent` | Never "keeper" |
| The undo of a switch to "can't consent" | "[caregiver] now decides about your information.", **Not Right? Undo** | `undoable` | |
| A change agreed with the patient present | **[name] Agreed in Person**; "Not yet confirmed by [name]." | `inPerson`, `confirmed` | |
| A change waiting for a second caregiver | "Another caregiver needs to agree before this counts."; **Agree**, **Decline** | `careRequest` | |
| Who a device belongs to | **Belongs To**: **[name]'s Own** or **Caregiver Device** ([names]); first launch: **This iPhone Belongs To** | `personDevices` | Replaces Who Uses This Device? (D-35, *proposed 2027-01-02*) |
| A patient's phone kept for others to use | **Emergency Phone** | `emergency` | For babysitters and schools; they are never in the circle |
| Caregivers allowed to export | **Caregivers May Share Reports** | `sharesReports` | |
| The recording screen | **Recording Mode**: **Simple** (one Stop, the default), **Advanced** (a button for each phase) | `recordingMode` | Replaces Who Records; device setting |
| A Caregiver watch's Start | **Start for [name]**, one per person; "To measure [name]'s heart rate, pair this watch with [name]'s own iPhone or use Family Setup." | | Replaces Who Wears This Watch? (D-35, *proposed 2027-01-02*) |
| One seizure saved twice | **Recorded Twice**; **Combine** | `combinedInto` | D-35, *proposed 2027-01-02* |
| A plan contact without the app | "No app: no automatic alerts" | | D-35, *proposed 2027-01-02* |
| Watch to iPhone | **Send Automatically**, **Only When I Choose**, **Send to iPhone**, "Not Sent Yet" | | |
| Family Setup watch export | **Share**, "[n] Recordings Not Exported Yet" | | |

## Not wording, decided at the same review

| # | Decision | Where |
|---|---|---|
| 14 | The emergency plan becomes the doctor's written instructions per person: rescue medication and when to give it, when to call an ambulance, the emergency number, contacts; shown on the emergency screen. The clinical rules (alert at 5 min from Start, cluster 3 in 8 min, 12-minute auto-stop) do not change. | New slice, planned with you first (ROADMAP, N12.13) |
| 15 | Before beta: a regulatory classification check (EU MDR Rule 11, Norway through the EEA; a regulatory adviser or Statens legemiddelverk), a clinical review of wording, phases, default plan and reports (an epilepsy nurse or neurologist), and testing with real caregivers. | ROADMAP N22, N23 |
| 16 | A standalone Watch recording right after N12: Start, the phase buttons, timer and alert on the Watch, the recording sent to the phone (WatchConnectivity). Full sync stays in N16. | ROADMAP, the iOS order |
| 17 | Settings keeps its icon tiles. | No change |

## Rules that stay

- Wording careful and neutral; never "detects", "predicts", "prevents" or "life-saving".
- Title Case for short labels, sentences stay sentences (N7).
- In reports (N14): assumed doses always shown apart from doses marked taken, never merged into a
  taken percentage (noted at the N12 review). **Proposed, to settle in N14's plan:** "prolonged
  (≥ 5 min)" in reports for doctors, "Long Seizure" on screen.
