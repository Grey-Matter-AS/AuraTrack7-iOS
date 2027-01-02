# Text review: every changed string (2026-12-31)

Approved style: `text-style.md`. English (en-GB) only; translation is N20. Stored codes, identifiers and
clinical rules are unchanged. Read the **New** column; say which to change back or reword. Strings
from the shared package (`Labels`, `Reports` tables) are changed in the web repository, not here.

222 changes.

## Made earlier the same day (your remarks; see `N16c-signoff.md`, "Second look")
- Recording Mode: Simple (the default) or Advanced; Settings row and page "Recording Mode".
- The person page asks "Whose Seizures Are We Recording?".
- The emergency plan page rewritten: help note, written parts on their own pages ("Not written yet.
  Tap to write it."), "Checked With the Doctor", "Show on the Lock Screen", "Calling for Help", new
  footers; the wizard's page is titled "Emergency Plan".

## Facts corrected on the way
- Help said reports "come in a later version": they exist. Now: made on this device, shared as PDF or CSV.
- Help's "Recording a Seizure" described only Advanced; now Simple and Advanced.
- What's New described the PWA's 7.0.x list; now the first native version.
- The Last Entry widget said to turn it on in "Set-Up"; it is in Settings > History and Widgets.
- Add a Device said an emergency phone "opens on Advanced recording"; no longer true.
- Dose status "To Come" is now "Due Later".

## Set-up wizard

| Old | New | File |
|---|---|---|
| It could not be saved. Nothing was changed. | This could not be saved. Nothing was changed. Try again. | AuraSetUpWizard.swift |
| Time seizures as they happen, keep a diary of them, and keep track of medications. | Time seizures as they happen, keep a seizure diary and keep track of medications. | AuraSetUpWizard.swift |
| A few questions to set it up. Each can be skipped and changed later in Settings. | A few short questions set up the app. You can skip any of them and change your answers later in Settings. | AuraSetUpWizard.swift |
| When another iPhone or iPad already records for the same people: join it, and their records come here. | If another device already records seizures for the same people, join its Care Circle to see and add to their records here. | AuraSetUpWizard.swift |
| This tells the app whether the person with seizures uses this device themselves. | Choose Myself if you have seizures and will use this device yourself. | AuraSetUpWizard.swift |
| Who It Is For | Set Up | AuraSetUpWizard.swift |
| Born | Date | AuraSetUpWizard.swift |
| Your name and details. More people can be added later. | Your name tells people apart in the app. You can add more people later. | AuraSetUpWizard.swift |
| The person whose seizures are recorded. More people can be added later. | The person whose seizures you will record. You can add more people later. | AuraSetUpWizard.swift |
| Yes: \(shownName) decides who sees their records. No, for a child or an adult who can't consent: the caregivers using this device decide. It can be changed later in People. | Choose Yes if \(shownName) can decide who sees their records. Choose No for a child, or for an adult who cannot decide: their caregivers then decide for them. You can change this later in People. | AuraSetUpWizard.swift |
| A name and number shown with the contacts on the emergency screen. In a Care Circle, the caregivers who see the records are added in People. | Shown with the contacts on the emergency screen. Caregivers who share the records in a Care Circle are added in People. | AuraSetUpWizard.swift |
| The alert counts from Start, aura included. A cluster is that many seizures within that time. This plan is \(shownName)'s own. Ask their doctor before changing it. | The alert time counts from Start, including any aura. A cluster is that many seizures within that time. This plan applies to \(shownName) only. Change it only on their doctor's advice. | AuraSetUpWizard.swift |
| Use the Usual Plan | Use the Standard Plan | AuraSetUpWizard.swift |
| Alert after 5 minutes; a cluster is 3 seizures within 8 minutes. | Alert after 5 minutes. A cluster is 3 seizures within 8 minutes. | AuraSetUpWizard.swift |
| Today's doses on Home, and reminders if you want them. | Shows today's doses on Home, with reminders if you want them. | AuraSetUpWizard.swift |
| Also Use | Optional Features | AuraSetUpWizard.swift |
| Wellbeing: a short daily check-in of how they feel, sleep and other factors. EEG Diary: a timeline of what happened during an EEG recording. | Wellbeing is a short daily check-in on mood, sleep and other factors. EEG Diary is a timeline of events during an EEG recording. | AuraSetUpWizard.swift |
| Track Menstrual Cycle? | Track Menstrual Cycle | AuraSetUpWizard.swift |
| For this person only: the check-in then asks Period Today and Premenstrual Symptoms. Anyone who has periods can turn it on. The app never asks for sex or gender. Change it later in Settings, Wellbeing. | Applies to this person only. The daily check-in then also asks about periods and premenstrual symptoms. The app never asks for sex or gender. You can change this later in Settings > Wellbeing. | AuraSetUpWizard.swift |
| What to Use | Features | AuraSetUpWizard.swift |
| A backup is one encrypted file to keep somewhere other than this device. Make one any time in Settings. | A backup is a single encrypted file. Keep it somewhere other than this device. You can make one at any time in Settings. | AuraSetUpWizard.swift |
| Opens with Face ID, Touch ID or the passcode. Never during a recording: starting one never needs it. | The app opens with Face ID, Touch ID or your passcode. Starting a recording never needs it. | AuraSetUpWizard.swift |
| Backup and Lock | Backup and App Lock | AuraSetUpWizard.swift |
| Tap Start Timer on Home when a seizure begins. Everything here can be changed in Settings, and Set Up Again runs these steps once more. | When a seizure starts, tap Start Timer on Home. You can change all of this in Settings, or go through these steps again with Set Up Again. | AuraSetUpWizard.swift |

## Settings

| Old | New | File |
|---|---|---|
| Automatic follows the iPhone. Text size follows Display & Brightness → Text Size. | Automatic follows this device's appearance. Text size is set in the Settings app, under Display & Brightness > Text Size. | AuraSettingsView.swift |
| A seizure recorded here by the person themselves is marked as recorded by them; otherwise by a caregiver. In a Care Circle, this comes from Who Uses This Device. | Each seizure recorded on this device is marked as recorded by the person themselves or by a caregiver. | AuraSettingsView.swift |
| Shows Video on a recording started from the Lock Screen. Videos stay on this iPhone and are never in a backup. | Shows the Video button when a recording is started from the Lock Screen. Videos are never included in a backup. | AuraSettingsView.swift |
| Counted from Start, aura included. | Counted from Start, including any aura. | AuraSettingsView.swift |
| Use the Usual Plan | Use the Standard Plan | AuraSettingsView.swift |
| Use the usual plan? | Use the standard plan? | AuraSettingsView.swift |
| Alert after 5 minutes; a cluster is 3 seizures within 8 minutes. | Alert after 5 minutes. A cluster is 3 seizures within 8 minutes. | AuraSettingsView.swift |
| This plan is \(auraDisplayName(model.patient))'s own, the same on every device that holds \(auraDisplayName(model.patient))'s records. Ask their doctor before changing it. | This plan applies to \(auraDisplayName(model.patient)) only, on every device that holds their records. Change it only on their doctor's advice. | AuraSettingsView.swift |
| Dose Reminders on This iPhone | Dose Reminders on This Device | AuraSettingsView.swift |
| For the medications set to Remind at Dose Times. No medication is named. An alarm rings even when the iPhone is silent or in a Focus. | For medications with Remind at Dose Times turned on. Reminders never name the medication. An alarm sounds even when this device is silenced or in a Focus. | AuraSettingsView.swift |
| For \(auraDisplayName(model.patient)). Home and the medication say when it is running low, and a notification comes that morning. No medication is named in the notification. | For \(auraDisplayName(model.patient)). Home and the medication show when a supply is running low, and a notification comes that morning without naming the medication. | AuraSettingsView.swift |
| A dose not marked within 90 minutes counts as taken, not missed, from today on. | From today, a dose not marked within 90 minutes counts as taken instead of missed. | AuraSettingsView.swift |
| For \(auraDisplayName(model.patient)). A card on Home and a place in More. | For \(auraDisplayName(model.patient)). Adds a card on Home and a page in More. | AuraSettingsView.swift |
| Only on days without a check-in. | Only on days without a check-in yet. | AuraSettingsView.swift |
| Asks Period Today and Premenstrual Symptoms in \(auraDisplayName(model.patient))'s check-ins. Nobody else is asked. The app never asks for sex or gender. | Adds questions about periods and premenstrual symptoms to \(auraDisplayName(model.patient))'s check-ins. No one else is asked. The app never asks for sex or gender. | AuraSettingsView.swift |
| Only when this iPhone's Health data is \(auraDisplayName(model.patient))'s own. Fills in the check-in from State of Mind and, when tracked, Cycle Tracking. Read only: nothing is written to Health. Change it at any time before saving. | Use only when the Health data on this device is \(auraDisplayName(model.patient))'s own. Fills in the check-in from State of Mind and, if used, Cycle Tracking. The app only reads from Health and never writes to it. You can change the answers before saving. | AuraSettingsView.swift |
| Only how long ago, when, and how long it lasted. Hidden while the iPhone is locked. | Shows only when the last seizure was and how long it lasted. Hidden while this device is locked. | AuraSettingsView.swift |
| One encrypted file with every person and record on this iPhone. | A single encrypted file with every person and record on this device. | AuraSettingsView.swift |
| A restore adds the backup's records to this iPhone; to move to a new iPhone, restore there. Nothing here is deleted. | Restoring adds the backup's records to this device and deletes nothing. To move to a new device, restore the backup there. | AuraSettingsView.swift |
| Never during a recording. Starting a recording never needs it. | Starting a recording never needs it, and the app never locks during a recording. | AuraSettingsView.swift |
| None of your own yet: the recording screen shows Fell, Cried Out, Eyes Open and Stiffened. | None of your own yet. The recording screen shows Fell, Cried Out, Eyes Open and Stiffened. | AuraSettingsView.swift |
| Shown on the recording screen in this order. At most 8. | Shown on the recording screen in this order. Up to 8. | AuraSettingsView.swift |
| Keep it somewhere other than this phone. Without the passphrase nobody can open it, not even us. | Keep it somewhere other than this device. Without the passphrase no one can open it, not even us. | AuraSettingsView.swift |
| At least \(minimum) characters. Keep it safe: without it nobody can open the file, not even us. | At least \(minimum) characters. Keep it safe: without it no one can open the file, not even us. | AuraSettingsView.swift |
| The backup could not be made. Nothing was changed. | The backup could not be made. Nothing was changed. Try again. | AuraSettingsView.swift |

## People and Help

| Old | New | File |
|---|---|---|
| More than one person on one device, all settings in one place, a daily wellbeing check-in, an EEG diary, a check before saving an unusual dose, and making an encrypted backup. | The first version for iPhone, iPad and Apple Watch: start a recording from the Lock Screen or the watch, show the emergency plan on the Lock Screen, make reports for the doctor, share records between your devices in a Care Circle, and keep encrypted backups. | AuraHelpView.swift |
| Tap Start Timer when it begins, then End Aura, End Seizure and Back to Usual Self as they happen. Nothing else is needed. The app warns a minute before the alert, alerts at 5 minutes unless the plan says otherwise, and stops by itself at 12 minutes. | Tap Start Timer when a seizure begins. In Simple mode, tap Stop when it is over. In Advanced mode, tap End Aura, End Seizure and Back to Usual Self as they happen. The app warns a minute before the alert, alerts at 5 minutes unless the plan says otherwise, and stops by itself at 12 minutes. | AuraHelpView.swift |
| After a recording, Add Details opens the editor: the type, what happened before, during and after, and notes. Fill in only what you know; you can come back later. | After a recording, Add Details opens the editor: the type, what happened before, during and after, and notes. Fill in only what you know. You can come back to it later. | AuraHelpView.swift |
| Add each medication with its doses and times. Today's doses are on Home, where you mark them taken. A change is kept in the medication's history. A dose far from the usual asks you to check it before it is saved. | Add each medication with its doses and times. Today's doses are on Home, where you mark them as taken. Every change is kept in the medication's history. A dose far from the usual one is checked with you before it is saved. | AuraHelpView.swift |
| Optional, per person: switch it on in Settings. A short daily check-in of mood and factors such as sleep and stress. The overview shows what came on the same days as seizures; it does not show what caused what. | Optional, for each person: turn it on in Settings. A short daily check-in on mood and factors such as sleep and stress. The overview shows what happened on the same days as seizures. It does not show what caused them. | AuraHelpView.swift |
| Optional, per person: switch it on in Settings. Start a session when the EEG starts and note what is happening. A seizure during a session is added to the diary by itself. | Optional, for each person: turn it on in Settings. Start a session when the EEG starts and note what is happening. A seizure recorded during a session is added to the diary automatically. | AuraHelpView.swift |
| Reports for your doctor are made on this device and come in a later version. | Reports for your doctor are made on this device and can be shared as a PDF or CSV file. | AuraHelpView.swift |
| Settings → Make a Backup makes one encrypted file with every person and record on this device, protected by your passphrase. Keep the file somewhere other than this phone, and the passphrase somewhere safe: without it nobody can open the file, not even us. | Make a Backup in Settings creates a single encrypted file with every person and record on this device, protected by your passphrase. Keep the file somewhere other than this device, and the passphrase somewhere safe: without it no one can open the file, not even us. | AuraHelpView.swift |
| People, appearance, the emergency plan, quick notes, medications, the app lock, the doctor's details, and the permissions the alerts rely on. | People, Recording Mode, the emergency plan, medications, the Care Circle, backup, the app lock, the doctor's details and the permissions the alerts rely on. | AuraHelpView.swift |
| AuraTrack7 records and reminds; it does not diagnose or treat. It is a diary, not a medical device, and cannot replace the emergency plan from your doctor. In an emergency, call the emergency number. | AuraTrack7 records and reminds. It does not diagnose or treat. It is a diary, not a medical device, and does not replace the emergency plan from your doctor. In an emergency, call the emergency number. | AuraHelpView.swift |
| The automatic backup did not work. | The automatic backup could not be made. | AuraHelpView.swift |
| A caregiver sees all the records of the people they are linked to, gets their alerts and can record. Link them on each person's page. | A caregiver sees all the records of the people they are linked to, receives their alerts and can record for them. Link caregivers on each person's page. | AuraPeopleView.swift |
| Each person's seizures, medications and notes are kept apart. The colour tells them apart on Home, in History and while recording. | Each person's seizures, medications and notes are kept separate. Their colour tells them apart on Home, in History and while recording. | AuraPeopleView.swift |
| \(removingCounts.seizures) seizures and \(removingCounts.total - removingCounts.seizures) other records of this person are deleted on this device and in the next backup. This cannot be undone. | \(removingCounts.seizures) seizures and \(removingCounts.total - removingCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone. | AuraPeopleView.swift |
| \(removeCounts.seizures) seizures and \(removeCounts.total - removeCounts.seizures) other records of this person are deleted on this device and in the next backup. This cannot be undone. | \(removeCounts.seizures) seizures and \(removeCounts.total - removeCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone. | AuraPeopleView.swift |
| It could not be done. Nothing was changed. | This could not be done. Nothing was changed. Try again. | AuraPeopleView.swift |
| It could not be saved. Nothing was changed. | This could not be saved. Nothing was changed. Try again. | AuraPeopleView.swift |
| Born | Date | AuraPeopleView.swift |
| A name and number shown with the contacts on the emergency screen. In a Care Circle, the caregivers who see the records are added in People. | Shown with the contacts on the emergency screen. Caregivers who share the records in a Care Circle are added in People. | AuraPeopleView.swift |
| Used to mark where on the body signs were seen. Either figure can be chosen. | Used to mark where on the body signs were seen. Choose either figure. | AuraFigureChoice.swift |

## Home, recording, video

| Old | New | File |
|---|---|---|
| The store could not be opened. Nothing was changed. | Your records could not be opened. Nothing was changed. Close the app and open it again. | AuraAppModel.swift |
| It could not be saved. Nothing was changed. | This could not be saved. Nothing was changed. Try again. | AuraAppModel.swift, AuraLogPastSeizureView.swift |
| No one is linked to you yet. When someone who decides links you to a person, their records come here and you can record for them. | No one is linked to you yet. When you are linked to a person in the Care Circle, their records appear here and you can record for them. | AuraHomeView.swift |
| Who the app is for and their name. Recording works meanwhile. | Add who the app is for and their name. You can record seizures in the meantime. | AuraHomeView.swift |
| \(model.unknownRecords) records this device cannot show yet. They are kept and backed up. | \(model.unknownRecords) records cannot be shown in this version of the app. They are kept and included in backups. | AuraHomeView.swift |
| \(waiting.count - 3) more seizures are waiting for their details. | Details still to add for ^[\(waiting.count - 3) more seizure](inflect: true). | AuraHomeView.swift |
| The phases are tapped on the Watch. The recording comes here when the Watch sends it. | Tap the phases on the watch. The recording appears here when the watch sends it. | AuraHomeView.swift |
| \(medication.name): count again | \(medication.name): count what is left | AuraHomeView.swift |
| The aura is the start of the seizure, so the total counts from its first sign. With no aura, the seizure after the aura is the whole seizure. Recovery comes after the seizure and is never part of it. | An aura is the start of the seizure, so the total counts from its first sign. If there was no aura, enter the seizure only. Recovery comes after the seizure and is not part of its length. | AuraLogPastSeizureView.swift |
| It is kept and marked as cancelled. You can delete it or keep it later. | The recording is kept and marked as cancelled. You can delete it later. | AuraRecordingView.swift |
| It is saved as entered later. | It is saved and marked Entered Later. | AuraRecordingView.swift |
| Recent seizures are inside the cluster window. | Several seizures have happened within the cluster time in the emergency plan. | AuraRecordingView.swift |
| Saving failed. The recording goes on and saving is retried. | The recording could not be saved yet. It continues, and the app keeps trying to save it. | AuraRecordingView.swift |
| The timer stopped itself. The end of the seizure is unknown. | The timer stopped automatically at 12 minutes. The end of the seizure is unknown. | AuraRecordingView.swift |
| \(controller.plan.alertMinutes) minutes have passed since Start. Think about calling for help. | \(controller.plan.alertMinutes) minutes have passed since Start. Follow the emergency plan and consider calling for help. | AuraRecordingView.swift |
| \(model.plan.alertMinutes) minutes have passed since Start. Think about calling for help. | \(model.plan.alertMinutes) minutes have passed since Start. Follow the emergency plan and consider calling for help. | AuraEmergencyPlanView.swift |
| Camera picture | Camera View | AuraCameraView.swift |
| The camera is off for AuraTrack7, or this device has none. The recording goes on; the camera can be allowed in Settings → Permissions. | AuraTrack7 is not allowed to use the camera, or this device has no camera. The recording continues. You can allow the camera in Settings > Permissions. | AuraCameraView.swift |
| The video could not be saved. | The video could not be saved. The recording continues. | AuraCameraView.swift |
| The video is kept on another device of the Care Circle. It comes to the devices of this person and of the caregivers linked to them. | The video is on another device in the Care Circle. It is sent to this person's devices and to the devices of their linked caregivers. | AuraVideoSection.swift |
| The video file is not on this iPhone any more. | The video file is no longer on this device. | AuraVideoSection.swift |
| A copy is kept in AuraTrack7 on this iPhone; it is never in a backup. | A copy is kept in AuraTrack7 on this device. Videos are never included in a backup. | AuraVideoSection.swift |
| It could not be deleted. Nothing was changed. | This could not be deleted. Nothing was changed. Try again. | AuraVideoSection.swift |
| The seizure stays. The video cannot be brought back. | The seizure is kept. The video cannot be recovered. | AuraVideoSection.swift |
| Starts the seizure timer. It shows no records. | Starts the seizure timer without showing any records. | StartSeizureRecordingIntent.swift |
| To Come | Due Later | AuraDosePanel.swift, AuraStatusPill.swift |

## Apple Watch

| Old | New | File |
|---|---|---|
| Starts the seizure timer on the Watch. | Starts the seizure timer on the watch. | AuraWatchIntents.swift |
| No recording is running on the Watch. | No recording is running on the watch. | AuraWatchIntents.swift |
| The phases are tapped on the iPhone. | Tap the phases on the iPhone. | AuraWatchRecordingView.swift |
| The timer stopped itself. The end of the seizure is unknown. | The timer stopped automatically at 12 minutes. The end of the seizure is unknown. | AuraWatchRecordingView.swift |
| Goes to the iPhone when it is near. | Sent to the iPhone when it is nearby. | AuraWatchRecordingView.swift |
| Heart rate is kept, and Automatic Recording offered, only on recordings of the person who wears this watch. | Heart rate is saved, and Automatic Recording is offered, only for the person who wears this watch. | AuraWatchSettingsView.swift |
| With Only When I Choose, each recording stays on this watch until you tap Send to iPhone. That a recording started or ended always goes to the iPhone, so others can be alerted. | With Only When I Choose, each recording stays on this watch until you tap Send to iPhone. The iPhone is always told when a recording starts or ends, so others can be alerted. | AuraWatchSettingsView.swift |

## Seizure editor

| Old | New | File |
|---|---|---|
| No profiles yet. Answer the questions below, then keep them as a profile. | No profiles yet. Answer the questions below, then save them as a profile. | AuraClassificationTab.swift |
| Keep These Answers as a Profile | Save These Answers as a Profile | AuraClassificationTab.swift |
| Others could see signs of it: this follows from the answers above. | Others could see signs of it. This follows from the answers above. | AuraClassificationTab.swift |
| No profiles yet. In the seizure editor, answer the questions, then keep them as a profile. | No profiles yet. In the seizure editor, answer the questions, then save them as a profile. | AuraSeizureDetailView.swift |
| New entries for this seizure arrived while it was open. Nothing was saved: close it and open it again. | This seizure was changed on another device while it was open. Nothing was saved. Close it and open it again. | AuraEditorModel.swift |
| Nothing is deleted: it is kept, marked as cancelled, and shown as cancelled in the list of seizures. | Nothing is deleted. The seizure is kept and shown as cancelled in the list of seizures. | AuraSeizureEditorView.swift |
| Your other changes (symptoms, classification, notes) are not saved. To keep them, use Save. | Your other changes, such as symptoms, classification and notes, are not saved yet. To keep them, tap Save. | AuraSeizureEditorView.swift |
| The Timer Stopped Itself at 12 Minutes; the End Is Unknown | Stopped Automatically at 12 Minutes, End Unknown | AuraSeizureTimeline.swift |
| Seizure Length \($0), Aura Included | Seizure Length \($0), Including Aura | AuraSeizureTimeline.swift |
| The timer stopped itself at 12 minutes. When did it end? Enter the length if you know it. | The timer stopped automatically at 12 minutes. If you know when the seizure ended, enter its length. | AuraTimelineTab.swift |
| Without the end of the seizure there is nothing to count the recovery from. | Recovery is counted from the end of the seizure, so enter that first. | AuraTimelineTab.swift |
| These symptoms are in a phase this version does not know. They are kept. | These symptoms belong to a phase this version of the app does not know. They are kept. | AuraTimelineTab.swift |

## History, Wellbeing, EEG Diary

| Old | New | File |
|---|---|---|
| \(counts.withPlaces) of \(counts.seizures) seizures noted a place on the body. | A place on the body was noted for \(counts.withPlaces) of \(counts.seizures) seizures. | AuraHistoryBodyMap.swift |
| The filters chosen in the List apply here too. | The filters chosen in the list apply here too. | AuraHistoryBodyMap.swift |
| Circles are seizures: larger for longer ones, with the number on that day. A ring: the end was not recorded. A second ring: long. Squares: entries between seizures. | Circles are seizures, larger for longer ones, with the number on that day. A ring means the end was not recorded. A second ring means a long seizure. Squares are entries between seizures. | AuraHistoryTimeline.swift |
| \(model.seizuresNotShown) seizures from a newer version of the app are not shown here. They are kept and backed up. | \(model.seizuresNotShown) seizures from a newer version of the app are not shown here. They are kept and included in backups. | AuraHistoryView.swift |
| How long ago the last entry was. Turn it on in AuraTrack7, Set-Up. | How long ago the last entry was. Turn it on in AuraTrack7, in Settings > History and Widgets. | AuraLastSeizureWidget.swift |
| It is removed from History and the charts. This cannot be undone. | It will be removed from History and the charts. This cannot be undone. | AuraSeizureListRow.swift |
| The upper limit is the average plus three times its square root. A bar above it is unusual compared with the rest of this period. It needs at least 7 bars. | The upper limit is the average plus three times its square root. A bar above it is unusual compared with the rest of this period. At least 7 bars are needed. | AuraTrendChart.swift |
| No upper limit: it needs at least 7 bars and some seizures. | No upper limit yet. It needs at least 7 bars with some seizures. | AuraTrendChart.swift |
| Bars are entries, faint while they have no end. Diamonds are moments, red triangles what was felt and seizures, squares doses. Tap one to change it. | Bars are entries, faint until they end. Diamonds are moments, red triangles are seizures and things felt, and squares are doses. Tap one to change it. | AuraEegDiaryView.swift |
| What is still going ends now too. | Anything still going also ends now. | AuraEegDiaryView.swift |
| The session and its entries are removed. The seizures themselves are kept in History. | The session and its entries will be removed. The seizures stay in History. | AuraEegDiaryView.swift |
| It is removed from the diary and cannot be brought back. | It will be removed from the diary. This cannot be undone. | AuraEegDiaryView.swift |
| \(length) ahead of the phone | \(length) ahead of this device | AuraEegDiaryView.swift |
| The diary is read beside the EEG trace. If the recorder's clock is a few minutes off, the report prints each time in both clocks. Optional. | Optional. The diary is read alongside the EEG trace. If the recorder's clock is a few minutes off, the report shows each time by both clocks. | AuraEegDiaryView.swift |
| It could not be started. Nothing was changed. | This could not be started. Nothing was changed. Try again. | AuraEegDiaryView.swift |
| Choose as many as fit, or none. | Choose any that apply, or none. | AuraWellbeingView.swift |
| It is removed from this device and cannot be brought back. | It will be removed from this device. This cannot be undone. | AuraWellbeingView.swift |
| This shows what came on the same days. It does not show what caused what. | This shows what happened on the same days. It does not show what caused what. | AuraWellbeingView.swift |
| Asks Period Today and Premenstrual Symptoms at each check-in, for this person only. | Adds questions about periods and premenstrual symptoms to each check-in, for this person only. | AuraWellbeingView.swift |
| Off unless you turn them on, and your own factors. | These are off until you turn them on. You can also add your own. | AuraWellbeingView.swift |
| A dose marked missed for this day counts. Change it in Dose History. | Filled in from doses marked as missed on this day. Change them in Dose History. | AuraWellbeingView.swift |

## Medications

| Old | New | File |
|---|---|---|
| The camera is off for AuraTrack7, or this iPhone cannot read text with it. Type the details in instead; the camera can be allowed in Settings → Permissions. | AuraTrack7 is not allowed to use the camera, or this device cannot read text with it. Type the details in instead. You can allow the camera in Settings > Permissions. | AuraBoxScanView.swift |
| \(doses)\n\nMore than 12 hours from now. Saved for its own time today, as taken at \(now). | \(doses)\n\nThis dose is due more than 12 hours from now. It is saved for its own time today, marked as taken at \(now). | AuraDosePanel.swift |
| It was deleted, here or on another device. | This medication was deleted, on this device or on another one. | AuraMedicationDetailView.swift |
| Only for a medication entered by mistake. To end a medication, stop it instead: its history stays. This cannot be undone. | Only for a medication entered by mistake. To end a medication, stop it instead, so its history is kept. This cannot be undone. | AuraMedicationDetailView.swift |
| A different medication is not a new name: the old one is stopped and the new one started, each with its own history. | A different medication is not just a new name. The old one is stopped and the new one is started, each with its own history. | AuraMedicationForm.swift |
| A correction fixes something entered wrongly; the medication was always taken like this. | A correction fixes something entered wrongly. The medication was always taken this way. | AuraMedicationForm.swift |
| A change: the medication is taken differently from the day and time below. | A change means the medication is taken differently from the day and time below. | AuraMedicationForm.swift |
| \(model.medicinesNotShown) medication entries from a newer version of the app are not shown here. They are kept and backed up. | \(model.medicinesNotShown) medication entries from a newer version of the app are not shown here. They are kept and included in backups. | AuraMedicationsView.swift |
| No scheduled doses in these days. | No doses were scheduled on these days. | AuraMedicationsView.swift |
| Counted down by the doses marked taken; assumed doses are not counted. Count again whenever the number is off. | Goes down with each dose marked as taken. Doses assumed taken are not counted. Count again whenever the number looks wrong. | AuraSupplyViews.swift |
| 1 entry could not be counted: it is kept in the supply history. | 1 entry could not be counted. It is kept in the supply history. | AuraSupplyViews.swift |
| \(state.notCounted) entries could not be counted: they are kept in the supply history. | \(state.notCounted) entries could not be counted. They are kept in the supply history. | AuraSupplyViews.swift |
| The camera reads the strength and the count on this iPhone; you check them before saving. | The camera reads the strength and the count on this device. You check them before saving. | AuraSupplyViews.swift |
| Only for an entry made by mistake. The supply is worked out again. | Only for an entry made by mistake. The supply is then recalculated. | AuraSupplyViews.swift |

## Emergency plan, travel, Care Circle

| Old | New | File |
|---|---|---|
| Agreed with the doctor on \(day). | Checked with the doctor on \(day). | AuraEmergencyPlanView.swift |
| This country is not in the app's list. 112 reaches emergency services from most mobile phones; check the local number. | This country is not in the app's list. 112 reaches emergency services from most mobile phones, but check the local number. | AuraEmergencyPlanView.swift, AuraTravelCardView.swift, AuraTripsView.swift |
| During a recording, the plan appears on the Lock Screen and in the alert, so someone can help without unlocking the device. Off by default; applies to this device only. | During a recording, the plan appears on the Lock Screen and in the alert, so someone can help without unlocking the device. Off by default, and applies to this device only. | AuraEmergencyPlanView.swift |
| Up to 3 people to call. Choose them from Contacts; their name and number are copied into the plan. | Up to 3 people to call. Choose them from Contacts. Their name and number are copied into the plan. | AuraEmergencyPlanView.swift |
| The emergency plan has no instructions yet. Add them in Settings → Emergency Plan. | The emergency plan has no instructions yet. Add them in Settings > Emergency Plan. | AuraTravelCardView.swift, AuraTripsView.swift |
| Location is off for AuraTrack7. Pick the country yourself. | AuraTrack7 is not allowed to use your location. Choose the country yourself. | AuraTravelCardView.swift |
| Prepared on \(Date(timeIntervalSince1970: Double(kept.madeAtMs) / 1000).formatted(date: .abbreviated, time: .omitted)); opens without a signal. | Prepared on \(Date(timeIntervalSince1970: Double(kept.madeAtMs) / 1000).formatted(date: .abbreviated, time: .omitted)). Opens without a signal. | AuraTravelCardView.swift |
| The travel card is translated when you save a trip and kept on this iPhone, so it opens without a signal. During the trip, Home and the emergency screen show the local emergency number. | The travel card is translated when you save a trip and kept on this device, so it opens without a signal. During the trip, Home and the emergency screen show the local emergency number. | AuraTripsView.swift |
| Translated on this iPhone by Apple's translation; marked as machine translation, with your words under it. | Translated on this device by Apple's translation. It is marked as a machine translation, with your own words underneath. | AuraTripsView.swift |
| Its travel card and reminder go too. The emergency plan stays. | Its travel card and reminder are deleted too. The emergency plan is kept. | AuraTripsView.swift |
| The language the travel card is translated into: the country's main language unless you choose another. iOS may ask to download it. | The language the travel card is translated into: the country's main language, unless you choose another. This device may need to download it. | AuraTripsView.swift |
| Every linked caregiver decides about \(name)'s information, all equal. | Every linked caregiver has an equal say about \(name)'s information. | AuraCareViews.swift |
| First say who uses this device: \(name), or a caregiver. | First choose who uses this device: \(name) or a caregiver. | AuraCareViews.swift |
| Yes: \(name) decides who is linked. No, for a child or an adult who can't consent: every linked caregiver decides. | Choose Yes if \(name) can decide who is linked. Choose No for a child, or for an adult who cannot decide: every linked caregiver then decides. | AuraCareViews.swift |
| Each linked caregiver sees all of \(name)'s records, gets the alerts and can record. | Each linked caregiver sees all of \(name)'s records, receives the alerts and can record for them. | AuraCareViews.swift |
| A linked caregiver sees all of \(name)'s records, gets the alerts and can record. | A linked caregiver sees all of \(name)'s records, receives the alerts and can record for them. | AuraCareViews.swift |
| Only when that person uses it themselves, or it is their emergency phone. A parent's or partner's phone is a caregiver's. | Choose this only if that person uses it themselves, or it is their emergency phone. A parent's or partner's phone counts as a caregiver's. | AuraCareViews.swift |
| This device then holds what that person may see. A device used by several people holds everything any of them may see. | This device then holds the records that person may see. A device used by several people holds everything any of them may see. | AuraCareViews.swift |
| \(waitingHome) records made here are waiting to reach the devices of those who decide. They are kept until then. | \(waitingHome) records made here have not yet reached the devices of those who decide. They are kept here until then. | AuraCareViews.swift |
| Not changed: the device could not confirm it is you. | Nothing was changed. This device could not confirm it is you. | AuraCareCircleModel+Care.swift |
| The Care Circle's rules don't allow this change from this device. | The Care Circle does not allow this change from this device. | AuraCareCircleModel+Care.swift |
| The code did not open. Check the PIN on this screen was typed on the new device. After 3 tries, show a new code. | The code could not be opened. Check that the PIN on this screen was typed on the new device. After 3 tries, show a new code. | AuraCareCircleModel.swift |
| The other device was not found or did not accept the PIN. Check both are on the same Wi-Fi and the PIN, or use QR codes instead. | The other device was not found or did not accept the PIN. Check that both are on the same Wi-Fi and that the PIN is right, or use QR codes instead. | AuraCareCircleModel.swift |
| The answer did not open. Check the PIN and start again. | The answer code could not be opened. Check the PIN and start again. | AuraCareCircleModel.swift |
| A device of the Care Circle needs a newer version of AuraTrack7 to sync. | A device in the Care Circle needs a newer version of AuraTrack7 to sync. | AuraCareCircleModel.swift |
| \(result.conflicts.count) details were changed on both devices; the later change was kept. | \(result.conflicts.count) details were changed on both devices. The later change was kept. | AuraCareCircleModel.swift |
| \(result.refused.count) records could not be taken in and were left out. | \(result.refused.count) records could not be read and were left out. | AuraCareCircleModel.swift |
| That device was removed: it was told so and got nothing new. | That device was removed from the Care Circle. It was told so and received nothing new. | AuraCareCircleModel.swift |
| The update did not open. It may be from another Care Circle, damaged, or made before a device was removed. | The update could not be opened. It may be from another Care Circle, damaged, or made before a device was removed. | AuraCareCircleModel.swift |
| \(opened.refused.count) records could not be taken in. | \(opened.refused.count) records could not be read. | AuraCareCircleModel.swift |
| Your iPhone asks once to find devices on your local network. AuraTrack7 uses it only to reach your Care Circle's devices; without it, use QR codes and files. | This device asks once for permission to find devices on your local network. AuraTrack7 uses it only to reach your Care Circle's devices. Without it, use QR codes and files. | AuraCareCircleDeviceViews.swift |
| This device was removed from the Care Circle. It keeps what it had but gets nothing new. | This device was removed from the Care Circle. It keeps what it had but receives nothing new. | AuraCareCircleDeviceViews.swift |
| A removed device keeps what it already has, but can read nothing new: the Care Circle gets new keys. | A removed device keeps what it already has but cannot read anything new, because the Care Circle changes its keys. | AuraCareCircleDeviceViews.swift |
| This cannot be undone. To use it again, it joins again. | This cannot be undone. To use the device again, it must join again. | AuraCareCircleDeviceViews.swift |
| Last time, \(met.conflicts.count) details had been changed on both devices; the later change was kept. | Last time, \(met.conflicts.count) details had been changed on both devices. The later change was kept. | AuraCareCircleDeviceViews.swift |
| \(met.refused) records from it could not be taken in. | \(met.refused) records from it could not be read. | AuraCareCircleDeviceViews.swift |
| First say who uses this device; then choose who will use the new one. | First choose who uses this device, then who will use the new one. | AuraCareCircleDeviceViews.swift |
| An emergency phone is kept with the person for others to use, such as a babysitter. It holds all of the person's records and opens on Advanced recording. | An emergency phone stays with the person for others to use, such as a babysitter. It holds all of the person's records. | AuraCareCircleDeviceViews.swift |
| On the new device: Join a Care Circle on its welcome screen, or Settings, Care Circle, Join a Care Circle. Scan this code and type the PIN. Valid for 10 minutes. | On the new device, tap Join a Care Circle on the welcome screen, or go to Settings > Care Circle > Join a Care Circle. Scan this code and type the PIN. The code is valid for 10 minutes. | AuraCareCircleDeviceViews.swift |
| On a device of the Care Circle: Settings, Care Circle, Add a Device. | On a device already in the Care Circle, go to Settings > Care Circle > Add a Device. | AuraCareCircleDeviceViews.swift |
| Everything on this device, sealed with the Care Circle's key. Send it by AirDrop, Messages or Files; only your Care Circle's devices can open it. | Everything on this device, sealed with the Care Circle's key. Send it by AirDrop, Messages or Files. Only your Care Circle's devices can open it. | AuraCareCircleDeviceViews.swift |
| Translating on this iPhone… | Translating on this device… | AuraTravelCardView.swift, AuraTripsView.swift |

## Backup, reports, permissions

| Old | New | File |
|---|---|---|
| The last automatic backup did not work. Check that the folder is still there. | The last automatic backup could not be made. Check that the folder is still there. | AuraAutoBackupView.swift |
| Runs at night when the iPhone is not in use, and when you open the app if one is due. Older automatic backups in the folder are removed; other files never are. | Runs at night while this device is not in use, and when you open the app if a backup is due. Older automatic backups in the folder are removed. Other files are never touched. | AuraAutoBackupView.swift |
| Turning it off deletes the passphrase kept on this iPhone. Backups already made stay in the folder. | Turning it off deletes the passphrase kept on this device. Backups already made stay in the folder. | AuraAutoBackupView.swift |
| A folder in Files: on iCloud Drive, another provider or a drive. Not this iPhone alone, or a lost iPhone takes the backups with it. | A folder in Files, on iCloud Drive, another provider or an external drive. Avoid a folder only on this device: if the device is lost, the backups are lost with it. | AuraAutoBackupView.swift |
| Kept in this iPhone's Keychain only, never synced. Write it down too: without it nobody can open the backups, not even us. | Kept only in this device's Keychain, never synced. Write it down too: without it no one can open the backups, not even us. | AuraAutoBackupView.swift |
| All data on this iPhone was deleted. | All data on this device was deleted. | AuraAutoBackupView.swift |
| This deletes every person, seizure, medication, dose, check-in, EEG diary entry, question, trip and video on this iPhone, and turns the automatic backup off. It cannot be undone. | This deletes every person, seizure, medication, dose, check-in, EEG diary entry, question, trip and video on this device, and turns off automatic backup. This cannot be undone. | AuraAutoBackupView.swift |
| Seizures, symptoms between seizures and wellbeing check-ins are imported for the person chosen now. Medications and the EEG diary move with a backup. | Seizures, symptoms between seizures and wellbeing check-ins are imported for the person chosen here. Medications and the EEG diary are moved with a backup instead. | AuraImportView.swift |
| Not a block this version knows: \(section) | A section this version does not know: \(section) | AuraImportView.swift |
| Records in the backup are added to what is on this iPhone. Where a record was changed on both, the newer change is kept. Nothing on this iPhone is deleted. | Records in the backup are added to what is on this device. Where a record was changed in both, the newer change is kept. Nothing on this device is deleted. | AuraRestoreView.swift |
| The passphrase that was typed when the backup was made. | The passphrase chosen when the backup was made. | AuraRestoreView.swift |
| \(summary.report.differsFromBackup.count) records were newer on this iPhone, so they now differ from the backup's copy. | \(summary.report.differsFromBackup.count) records were newer on this device, so they now differ from the backup's copy. | AuraRestoreView.swift |
| \(summary.report.unknownTypeRecords) records from a newer version were kept as they are. | \(summary.report.unknownTypeRecords) records from a newer version of the app were kept as they are. | AuraRestoreView.swift |
| Videos are not in a backup: they stay on the iPhone that filmed them. | Videos are not included in backups, so they are not restored. | AuraRestoreView.swift |
| The restore stopped part way. What was restored is kept and nothing was deleted. Try again. | The restore stopped partway. What was restored is kept and nothing was deleted. Try again. | AuraRestoreView.swift |
| This backup holds data from before version 7.0.8, which this app does not take in. Nothing was changed. | This backup holds data from before version 7.0.8, which this app does not accept. Nothing was changed. | AuraRestoreView.swift |
| The question could not be saved. | The question could not be saved. Try again. | AuraDoctorQuestionsView.swift |
| Exporting needs the Export permission from the person who decides. | Only those who decide for this person can export their records. | AuraReportsView.swift |
| A report holds medical details. Share it only with people you choose. The CSV covers the same period; a backup holds everything. | A report holds medical details. Share it only with people you choose. The CSV file covers the same period. A backup holds everything. | AuraReportsView.swift |
| The warning, the alert and the 12-minute stop, and dose reminders, when the app is closed. | Shows the warning, the alert, the 12-minute stop and dose reminders when the app is closed. | AuraPermission.swift |
| Sounds the alert even when the phone is silent. Only if Apple allows it for this app. | Sounds the alert even when this device is silenced. Only if Apple allows it for this app. | AuraPermission.swift |
| Rings an alarm for the warning, the alert and the 12-minute stop, even when the phone is silent or in a Focus. Off unless you turn on Sound Alarms. | Sounds an alarm for the warning, the alert and the 12-minute stop, even when this device is silenced or in a Focus. Off unless you turn on Sound Alarms. | AuraPermission.swift |
| Finds the country you are in when you open the travel card, to show the local emergency number. The location is sent to Apple Maps to name the country; it is not kept. | Finds the country you are in when you open the travel card, to show the local emergency number. The location is sent to Apple Maps to name the country. It is not kept. | AuraPermission.swift |
| Films a seizure when you tap Video during a recording, and reads a medication box or pharmacy label to fill in the form. The video stays on this iPhone; a box scan is not kept. | Films a seizure when you tap Video during a recording, and reads a medication box or pharmacy label to fill in the form. Videos are kept in the app. A box scan is not kept. | AuraPermission.swift |
| Reads State of Mind and Cycle Tracking to fill in the wellbeing check-in, for the person whose iPhone this is (Settings, Wellbeing). Read only: nothing is written to Health. | Reads State of Mind and Cycle Tracking to fill in the wellbeing check-in, for the person whose device this is, chosen in Settings > Wellbeing. The app only reads from Health and never writes to it. | AuraPermission.swift |
| Finds your Care Circle's other devices on the same Wi-Fi to sync records directly between them. iOS asks the first time the Care Circle looks for them; change it in the Settings app, Privacy and Security, Local Network. | Finds your Care Circle's other devices on the same Wi-Fi to sync records directly between them. You are asked the first time the Care Circle looks for them. To change it, go to Settings > Privacy & Security > Local Network. | AuraPermission.swift |
| Optional. Without it the alert follows the phone's sound settings. | Optional. Without it the alert follows this device's sound settings. | AuraPermission.swift |
| Without it the app is unlocked with the phone's passcode. | Without it the app is unlocked with this device's passcode. | AuraPermission.swift |
| Without it, pick the country on the travel card yourself. | Without it, choose the country on the travel card yourself. | AuraPermission.swift |
| iOS does not tell the app what you allowed. To see or change it: the Settings app, Privacy and Security, Health, AuraTrack7. | The app is not told what you allowed. To see or change it, go to Settings > Privacy & Security > Health > AuraTrack7. | AuraPermissionsView.swift |

## Everywhere

| Old | New | File |
|---|---|---|
| It could not be saved. Nothing was changed. | This could not be saved. Nothing was changed. Try again. | AuraEditorModel.swift, AuraEegDiaryView.swift, AuraEegEntryForms.swift, AuraCareCircleModel+Care.swift, AuraCareCircleDeviceViews.swift, AuraPlacePicker.swift, AuraSeizureDetailView.swift, AuraSymptomPicker.swift, AuraWellbeingView.swift |
