# N12c sign-off: trips on the travel card (N12.15)

**Built 2026-12-28 (Mac)**, as approved the same day (`N12c.md`). Committed (`315e2b6`).

## What was built
- **Trips** in Settings → Emergency Plan → Trips: Add a Trip (country from every country the iPhone knows, first and
  last day, language defaulting to the country's main one), Now / Upcoming / Past, a trip's screen with the days,
  language, the local emergency number, **Prepare the Travel Card** / **Translate Again**, **Open the Travel Card**,
  Change and Delete (asks first).
- **Prepared before leaving:** saving a trip translates the plan on the iPhone (iOS asks to download the language)
  and keeps it with the trip. The list says "Ready without a signal", "The plan changed: Translate Again" or "Not
  prepared yet".
- **The travel card** opened from a trip shows that trip's country and its kept translation ("Prepared on …; opens
  without a signal"), with no location and no signal needed. Opened from Home, the emergency screen or Settings, it
  takes the location when allowed, else the current trip, and uses the kept translation when the country matches.
- **One reminder** per upcoming trip, 10:00 three days before: "Your travel card for Spain is ready." / "… needs the
  internet once." and "Open AuraTrack7 before you leave."
- **During a trip:** a Home card ("Travelling: Spain until 10 July", the emergency number, Travel Card); the
  emergency screen's first button is "Call 112 (Spain)", with "112 also works." or "not in the app's list" under it.
  The Lock Screen plan text (when turned on) takes the local number too.
- **Numbers:** the list grows from 37 to 93 countries; "112 also works" for the EU and EEA.
- A trip is a record: in backups and restores (named "Trips" in the comparison), deleted by Clear All Data (its
  warning says so), and a trip this version cannot read is kept and counted on the Trips screen.

## Checks done
- Packages: AuraRules 56 tests (with the 47 `trips.json` cases), AuraStore 125 (4 new trip tests), AuraModel,
  AuraVectors (the lint accepts `trips.json`): all pass.
- App unit tests: **70 of 70 pass** (5 new in `AuraTripTests`: the local number during a trip, a home number not used
  abroad, a refused trip, the kept card going stale when the plan changes, a trip in a backup and deleted).
- iPhone build and build-for-testing (the UI test target compiles), Watch build, `swift-format lint --strict`: pass.
- **Not run (your instruction: no long UI tests):** `AuraTripsUITests` (3: the list, a trip needs a country, the Home
  card with 112) and the audit `AuraLayoutAuditTests.testTripScreens` (trips, trip-form, home-trip). They run in your
  next batched run.

## Found and fixed on the way
- Deleting a trip asked the notification centre even where reminders are off; the unit-test host has none and the
  test process stopped. Now behind the same switch as the other reminders.
- The Lock Screen's copy of the plan was only refreshed when the plan changed, so during a trip it would still have
  named the home number. It is now refreshed when trips change and whenever the app opens.

## Departures and choices (please read)
1. **The numbers:** 56 countries added, all `proposed`. I left out countries where I was not sure of the medical
   number (for example Indonesia, Pakistan, Ghana, Morocco, Nepal, Sri Lanka): they get 112 with "check the local
   number", never a guess. **In the EU the existing choice stays 112** even where an ambulance number also exists
   (Czechia 155, Poland 999, Greece 166 and others): 112 is answered in several languages, which suits a traveller.
   Tell me if you want the ambulance numbers there instead.
2. **During a trip a number typed in the plan is not used**, because it was typed for home (a family in Norway types
   113; in Spain that number does not reach help). Contacts stay as they are.
3. **The Home card's call button is grey (bordered), not red:** Home is touched all day; the red button stays on the
   emergency screen.
4. **Reminders follow the person shown.** Another person's trip reminders stay as they were scheduled and are
   worked out again when that person is shown. A deleted trip's reminder always goes.
5. **The rescue medicine names are machine-translated with the rest** of that part; your original is always under
   it on the card.
6. **When the plan's language is the trip's language** (a Norwegian plan for a trip to Norway), the card is kept as
   it is, with no translation.
7. **The new screen words are English** in the other 8 languages until translated, like the other native screens.
8. A trip is at most 365 days; the form always stores a language code (empty only from another source, meaning the
   country's main language).

## Needs you
1. **Check the 56 new numbers** (and the 37 old ones) against an official source; then the cases can be `approved`.
2. **Device checks:** add a trip with the internet on (the language download prompt), then open its card in flight
   mode; a trip that includes today (Home card, "Call 112 (Spain)" on the emergency screen after the alert time); a
   trip starting in 4 days (the reminder the next day at 10:00); change the plan and see "Translate Again".
3. **The batched UI run** with the new UI tests and the trip audit, when it suits you.
4. **Commit** (new branch from `main`), together with N13–N15.
