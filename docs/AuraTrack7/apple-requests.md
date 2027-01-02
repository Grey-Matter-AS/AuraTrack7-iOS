# Texts for Apple (N0 slice 2.7)

**Draft, 2026-12-15 (Mac).** Three texts for you to read, change and send: the Critical Alerts request, the Local Push Connectivity request, and the App Review question on workout sessions. Nothing here has been sent.

**Before you send anything**
- Bundle ids must be registered first (N0 slice 1.4): `eu.greymatter.auratrack7`, `eu.greymatter.auratrack7.watchkitapp`, and later the extensions (`…widgets`, `…notificationservice`, `…pushprovider`).
- Apple's request forms change. The field names below are from memory; check each form when you open it (D-20) and paste the matching text into each field. Anything marked ⚠ must be checked against Apple's current page.
- Send them from the Account Holder's Apple Account for Grey-Matter AS. Contact address on every form: `post@grey-matter.eu`.
- Wording rules: careful and neutral. The app records and alerts; it does not "detect", "predict" or "prevent" anything, and never "life-saving". The first release has no seizure detection (it is hidden, D-12), so none of these texts mention it except the App Review question, which is about the later feature and is clearly labelled as such.

**What the app is (used in all three texts)**
AuraTrack7 is a privacy-first app for people with epilepsy and their carers. It lets them time and record a seizure, log medicines, and alert the Care Circle. It keeps all records on the Care Circle's own devices. It has no ads, no analytics and no third-party code. Grey-Matter AS (Norway) publishes it; the source is open.

---

## 1. Critical Alerts (entitlement `com.apple.developer.usernotifications.critical-alerts`)

**App:** AuraTrack7, `eu.greymatter.auratrack7` (iPhone, iPad; the Apple Watch app shows the same alerts)

**Why the app needs Critical Alerts** (paste into the "describe how your app uses Critical Alerts" field):

> AuraTrack7 helps carers of people with epilepsy time a seizure and alert the Care Circle. When a recording is running, a family member or carer must hear and feel the alert at the moments that matter even if their iPhone is on silent, or a Focus such as Sleep or Do Not Disturb is on.
>
> The app sends a critical alert only in these situations, all started by a person who pressed Start on a recording:
> 1. The seizure has lasted five minutes (the length is the person's emergency plan; five minutes is the default). The alert reaches the recording person's devices and the other members of the Care Circle who chose to receive alerts.
> 2. The recording has been running for a minute short of the app's twelve-minute limit, and when it reaches the limit.
> 3. Several seizures were recorded within a short window set in the person's emergency plan.
>
> Alerts are never used for marketing, reminders, news or general updates. Medicine reminders and all other notifications use ordinary or time-sensitive notifications. Alerts carry neutral text on the lock screen; names and details are shown only if the Care Circle has chosen that.
>
> Critical alerts are optional for the user: the app asks for permission only in its set-up, explains what it is for, and keeps working without it. Without the entitlement or permission, the app falls back to time-sensitive notifications and a full-screen alert in the app, and tells the user plainly in Set-up that the alert may not sound through silent mode or Focus.

**Short version** (if the form has a small text field):

> Carers of people with epilepsy start a recording when a seizure begins. The app must be able to sound the person's own emergency-plan alerts (the seizure has lasted five minutes, a recording reaches its twelve-minute limit, or several seizures are recorded within a short window) on the carer's devices through silent mode and Focus. It is used for nothing else.

**Notes for you**
- Apple reviews this request by hand and may refuse it or ask for details. A refusal does not stop the project: X-106 in `extras.md` has the fallback (time-sensitive notifications, AlarmKit on iOS 26 (X-109), the in-app alert).
- ⚠ Check whether Apple wants a link to a privacy policy or a screenshot of the permission screen. We have neither yet (the permission screen arrives in N6).

---

## 2. Local Push Connectivity (entitlement `com.apple.developer.networking.networkextension`, value `app-push-provider`)

**App:** AuraTrack7, `eu.greymatter.auratrack7`; the provider extension will be `eu.greymatter.auratrack7.pushprovider` (N17)

**Why the app needs it** (paste into the request form):

> AuraTrack7 lets the members of one Care Circle alert each other during a seizure, with no records and no readable messages on any server. At home, the Care Circle's devices already talk to a small program the Care Circle runs on its own computer (a "hub") over the home Wi-Fi network.
>
> We ask for Local Push Connectivity so that an iPhone on the Care Circle's named home Wi-Fi network can receive an alert from that hub directly over the local network, without depending on an internet connection or on a cloud service being reachable. The alert is the same emergency-plan alert described in our Critical Alerts request: it is started by a person who began a recording, and it is end-to-end sealed with keys that only the Care Circle's devices hold.
>
> The extension connects only to the Care Circle's own hub, only on the network names the user has chosen in the app, and only when the Care Circle has set up a hub. It sends no data to us or any third party and reads no content other than the sealed alert, which the app opens.
>
> Away from home, the app uses Apple's standard push notifications through an opt-in relay that passes on sealed alerts it cannot read and keeps nothing. Local Push Connectivity is an additional, optional route for homes with poor or no internet access.

**Notes for you**
- ⚠ This entitlement is intended for apps that need to push notifications on a local network. Check Apple's current page for who may request it and which form to use; also check whether it needs a Wi-Fi network name that the user sets (the app would ask for it in N17).
- This is the least urgent of the three: nothing in the app uses it before N17. It is requested now only because approval can take weeks. If it is refused, the layered alert routes in `ROADMAP.md` A5 still work (the other routes), so it can be refused without harm.

---

## 3. App Review question: workout sessions for seizure monitoring (later feature)

**Send:** through the App Review contact form (⚠ check the current route: "Contact Us" on developer.apple.com, topic App Review). Not urgent: the feature is built in N9 and stays **hidden in released apps** until the regulatory work is finished (D-8, D-12).

**Question** (paste as written):

> We are building AuraTrack7, an app for people with epilepsy and their carers (Grey-Matter AS, Norway), with an Apple Watch app. Before we build a feature, we would like to ask whether it is acceptable under the App Review Guidelines.
>
> **The feature.** The wearer can choose to start a monitoring session on their Apple Watch, for example overnight or during the day, and stop it whenever they want. While the session runs, the watch analyses its motion and heart-rate sensors on the watch itself. If it sees a pattern that may be a generalised tonic-clonic seizure, the watch shows a countdown of 15 to 30 seconds. If the wearer does not cancel, the app starts a recording of the event and alerts the Care Circle. A cancelled countdown is kept in the app as a false alarm. The feature is intended as an aid and does not replace supervision or medical care. The sensor data stays on the user's devices and is never sent to us.
>
> **Our question.** To keep the app running and read the sensors at a high rate while the screen is off, we would like to use an `HKWorkoutSession` that the wearer starts and stops themselves, in the app's own monitoring session. Is it acceptable to use a workout session for this purpose, which is not exercise? If not, which approach does Apple recommend for a user-started, long-running health-monitoring session on Apple Watch?
>
> We would also like to know whether Apple has any requirements for apps that start a recording or alert when the wearer does not cancel a countdown (for example regarding medical-device claims or wording), so that we can follow them from the start. We will not publish the feature until our regulatory review is complete, and we do not make claims in the store listing that the app detects, predicts or prevents seizures.

**Notes for you**
- This is a question, not a request: the answer decides how N9 builds the monitoring session. Keep the answer in `docs/AuraTrack7/` (a new decision note) when it comes.
- The roadmap and X-304 / X-306 / X-307 in `extras.md` depend on it.

---

## 4. Notification filtering (entitlement `com.apple.developer.usernotifications.filtering`, N17)

Ask when the relay is deployed (D-29), from the same request form, in English.

> **What the app does.** AuraTrack7 lets a Care Circle's devices alert each other when a seizure recording starts. Each alert is sealed and signed on the sending device; our relay and Apple's push service pass it on without being able to read it. The receiving device's notification service extension opens it and checks, against the Care Circle's own keys stored on that device, who sent it and that it is new.
>
> **Why we ask.** If a push cannot be checked (damaged, from a device that was removed from the Care Circle, a replay, or forged), we must not show it as a seizure alert, because a false alert frightens carers and a wrong one could send them to the wrong place. Without filtering, iOS still shows something; today we replace the text with "AuraTrack7 received a message it could not check." With the filtering entitlement, the extension would show nothing for such a push. Pushes that check out are always shown.

**Notes for you**
- Without it, nothing breaks: the neutral text is shown for a refused push (relay.md rule 11).

---

## After sending

| Item | Where Claude records it |
|---|---|
| Date sent, answer (granted, refused, more questions) | `STATUS.md`, "Your accounts and requests" |
| Apple's answer on workout sessions | a new decision note, and X-304, X-306, X-307 in `extras.md` |
| A refused entitlement | the fallback in `extras.md` (X-106, X-109) is used; nothing in the plan changes |
