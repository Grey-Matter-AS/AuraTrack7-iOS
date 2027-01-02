# N16d stage 7a: the Family Setup watch, device tests

These tests need your own devices: an Apple Watch set up with **Family Setup** (managed from your iPhone, no
iPhone of its own) and your iPhone. The simulator can't stand in for them. Each result decides what stage 7b
builds (`N16d.md`, "The Family Setup watch"). Whatever doesn't work is left off the watch with a plain
notice; it is never faked.

Use fake data only. Write the result (works / doesn't / partly, plus what you saw) under each test, then
tell me and I'll build 7b from it.

## Before you start
- The watch runs the current build, installed from Xcode with your iPhone (Family Setup watches take
  development builds through the managing iPhone).
- Note the watchOS version and whether the watch has cellular.

## 1. Workout session and heart rate
1. On the watch, start a recording.
2. Wait two minutes with the watch on your wrist, then stop it.
3. Check whether the recording has heart-rate readings. Check whether the workout indicator showed while it ran.

Decides: whether an own Family Setup watch keeps heart rate during its own recordings.
Result:

## 2. Automatic Recording
1. Turn on Automatic Recording on the watch (Settings on the watch).
2. Check that the setting stays on after the watch app is closed and opened again.
3. Leave it for 30 minutes of ordinary wear. Note whether the app is still monitoring, whether any
   Start happened without a seizure, and how much battery it used.

Decides: whether Automatic Recording is offered on a Family Setup watch.
Result:

## 3. Sharing a file from the watch
1. On the watch, share a small test file: the share sheet, to Messages, then to Mail.
2. Check that it arrives on your iPhone and opens in AuraTrack7.

Decides: how **Export** leaves the watch (and whether it can at all).
Result:

## 4. The relay from the watch
1. Turn relay alerts on for the Care Circle.
2. With the watch on Wi-Fi only (your iPhone far away or off), start a recording and let the alert time pass.
   Check that your iPhone gets the alert.
3. Do it again on cellular if the watch has it.

Decides: whether alerts from a Family Setup watch reach the Caregivers.
Result:

## 5. The join file and PIN
1. On your iPhone (a device that decides for the person), make a join file for the watch.
2. Send it to the watch (Messages or Mail) and open it there.
3. Type the PIN on the watch.

Decides: how a Family Setup watch joins the Care Circle (D-32 rule 16).
Result:
