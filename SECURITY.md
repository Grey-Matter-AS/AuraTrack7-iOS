# Security policy

AuraTrack7 holds health information about people with epilepsy, so we take
security reports seriously and want to hear about problems before anyone is
harmed.

## How to report
Please **do not open a public issue** for a security problem. Use one of:
- **GitHub private vulnerability reporting:** on this repository, Security tab,
  "Report a vulnerability".
- **Email:** `post@grey-matter.eu`, with "Security" in the subject.

## What to include
- What you found and where (file, screen, or feature).
- How to reproduce it, and the version or commit you tested.
- What you think the impact is.
- Whether you want to be credited, and under what name.

Please do not include real medical data, and do not access, change or delete
anyone else's data while testing.

## What to expect
- We acknowledge your report **within 7 days**.
- We tell you what we plan to do, and keep you informed until it is fixed or we
  decide it is not a vulnerability (with our reasons).
- We credit you in the fix notes if you want, and not if you prefer to stay
  anonymous.
- We will not take legal action against research done in good faith under this
  policy.

We cannot promise a fix date; it depends on the problem. A problem that could
lose a record, expose records, or stop an emergency alert comes first.

## What is in scope
- The AuraTrack7 iPhone, iPad and Apple Watch apps built from this repository.
- Their code, storage, encryption, backup files, sync, alerts, and the way they
  use Apple services.

## What is out of scope
- Apple's own services and operating systems (report those to Apple).
- Attacks that need a phone that is already unlocked and in the attacker's hands
  with the app lock off, or a jailbroken device.
- Social engineering, spam, and denial-of-service tests against anyone's servers.
- Missing hardening that has no practical effect, with no way to exploit it.

## Supported versions
Only the latest release and the current `main` branch. The app is in
development and has no public release yet.

## Our promises that you can test
These are the design promises (`docs/AuraTrack7/threat-model.md`). The app is
still being built, and some are not implemented yet; the threat model says in
which milestone each arrives.
- No analytics, crash reporting, ads or third-party code in the shipped app.
- No records on any hosted server.
- Records stored on the device will be sealed (AES-GCM) with keys that never
  leave the device (milestone N5; not built yet).

If you find that one of these is not true of a released version, that is a
vulnerability: please tell us.
