#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
"""Builds Packages/AuraKit/Sources/AuraKit/Resources/Reports.xcstrings from the shared i18n package.

The report texts (`rep.*`) come from AuraTrack7-Shared/packages/i18n/src/messages/m5/en.ts (English)
and extra/<lang>.ts (the other 8 languages). The native app's own report texts (`rep.n.*`, D-27) are
English below until they are added to the shared package; every key a language lacks falls back to
English in the app and is listed here, never invented. Standard library only.

Usage: scripts/report-strings.py [--check]
  --check  exit 1 if the catalogue on disk differs from what would be written.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MESSAGES = os.path.join(ROOT, "AuraTrack7-Shared", "packages", "i18n", "src", "messages")
TARGET = os.path.join(ROOT, "Packages", "AuraKit", "Sources", "AuraKit", "Resources", "Reports.xcstrings")
LANGUAGES = ["en", "nb", "nn", "da", "sv", "fi", "de", "fr", "es"]

# The native report's own texts (2026-12-28), English only until the shared package has them.
NATIVE_EN = {
    "rep.n.questions": "Questions for the doctor",
    "rep.n.per28": "Seizures per 28 days: {value}",
    "rep.n.change": "Change from the period before: {percent} %",
    "rep.n.changeNone": "No seizures in the period before, so no change can be given.",
    "rep.n.longestFree": "Longest time without a seizure: {days} days",
    "rep.n.lastSeizure": "Last seizure: {date}",
    "rep.n.clinicalTitle": "For the neurologist and the surgical team",
    "rep.n.clinicalHelp": "Counts from what was recorded. The app does not interpret them.",
    "rep.n.bilateral": "Seizures with bilateral tonic-clonic activity: {count}",
    "rep.n.firstSigns": "First sign of the seizure",
    "rep.n.side": "Side of the body at the first sign",
    "rep.n.left": "Left",
    "rep.n.right": "Right",
    "rep.n.both": "Both sides",
    "rep.n.notGiven": "Not given",
    "rep.n.withAura": "Seizures that began with an aura: {count}",
    "rep.n.bodyMap": "Where signs were noted",
    "rep.n.bodyMapNote": "{with} of {total} seizures noted a place on the body. Darker means more seizures.",
    "rep.n.front": "Front",
    "rep.n.back": "Back",
    "rep.n.bodyKey": "Seizures",
    "rep.n.bodySides": "Left side only: {left}. Right side only: {right}. Both sides: {both}. To the whole body: {whole}.",
    "rep.n.bodyArea": "Area",
    "rep.n.bodyNoted": "Seizures",
    "rep.n.bodyStarted": "Started here",
    "rep.n.captured": "Filmed: {video}. During an EEG session: {eeg}.",
    "rep.n.beforeAfter": "28 days before: {before}. 28 days from the change: {after}.",
    "rep.n.prolongedRule": "Prolonged means {minutes} minutes or more, from the person's emergency plan.",
    "rep.n.excluded": "Cancelled: {cancelled}. Still recording: {recording}. Not readable by this version: {unreadable}.",
    "rep.n.language": "Language: {language}",
    "rep.n.dosesNone": "No doses were logged in this period.",
    "rep.n.none": "None in this period.",
    "rep.n.count": "Count",
    "rep.n.session": "Session",
    "rep.n.started": "Started",
    "rep.n.changed": "Changed",
    "rep.n.stopped": "Stopped",
    "rep.n.correction": "Correction",
    "rep.n.triggers": "Possible triggers noted",
    "rep.n.noSeizures": "No seizures were recorded in this period.",
    "rep.n.month": "Month",
    "rep.n.preserved": "Aware",
    "rep.n.impaired": "Awareness impaired",
    "rep.n.unknown": "Not known",
    "rep.n.adherence": "Taken: {taken}. Early: {early}. Late: {late}. Missed: {missed}. Assumed, not marked by anyone: {assumed}.",
    "rep.n.takenPercent": "Logged doses that were taken: {percent} %",
    "rep.n.halves": "First half of the period: {first}. Second half: {second}.",
    "rep.n.phases": "Aura: {aura}. Seizure: {seizure}. Recovery: {recovery}.",
}

ENTRY = re.compile(
    r"""^\s*'(?P<key>rep\.[^']+)':\s*(?:\n\s*)?(?P<quote>['"])(?P<value>(?:\\.|(?!(?P=quote)).)*)(?P=quote),?\s*$""",
    re.MULTILINE,
)


def read(path):
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    values = {}
    for match in ENTRY.finditer(text):
        value = match.group("value")
        value = value.replace("\\'", "'").replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")
        values[match.group("key")] = value
    return values


def build():
    english = read(os.path.join(MESSAGES, "m5", "en.ts"))
    english.update(NATIVE_EN)
    per_language = {"en": english}
    for language in LANGUAGES[1:]:
        per_language[language] = read(os.path.join(MESSAGES, "extra", f"{language}.ts"))
    strings = {}
    missing = {language: [] for language in LANGUAGES[1:]}
    for key in sorted(english):
        localizations = {}
        for language in LANGUAGES:
            value = per_language[language].get(key)
            if value is None:
                missing.setdefault(language, []).append(key)
                continue
            state = "translated" if language == "en" else "needs_review"
            localizations[language] = {"stringUnit": {"state": state, "value": value}}
        strings[key] = {"extractionState": "manual", "localizations": localizations}
    catalogue = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    return json.dumps(catalogue, ensure_ascii=False, indent=2, sort_keys=True) + "\n", missing, len(english)


def main():
    text, missing, count = build()
    if "--check" in sys.argv:
        with open(TARGET, encoding="utf-8") as handle:
            same = handle.read() == text
        print("Reports.xcstrings is current." if same else "Reports.xcstrings is out of date.")
        sys.exit(0 if same else 1)
    with open(TARGET, "w", encoding="utf-8") as handle:
        handle.write(text)
    print(f"Wrote {count} keys to {os.path.relpath(TARGET, ROOT)}.")
    for language, keys in missing.items():
        if keys:
            print(f"{language}: {len(keys)} keys fall back to English: {', '.join(keys)}")


if __name__ == "__main__":
    main()
