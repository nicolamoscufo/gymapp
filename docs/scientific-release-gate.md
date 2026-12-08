# Scientific preview release gate

Status: **NO-GO for production or autonomous prescription changes**. This document distinguishes implemented code, CI evidence, independent validation and device measurements. A valid checksum, test pass or model consensus is not a medical assessment or an efficacy result.

## Build and installation

The preview is opt-in. Use synthetic data on an isolated test device or profile. Do not copy real training or health data into a debug build.

- Download the artifact only from a successful Scientific Android Preview job for the intended PR revision; check BUILD_COMMIT.txt against the tested commit (PR CI may test a merge commit), APPLICATION_ID.txt and SHA256SUMS.txt.
- In the extracted directory, run `sha256sum -c SHA256SUMS.txt`. A checksum detects accidental corruption, not signer authenticity.
- Expected preview package: `com.example.gymapp.scientificpreview`. Normal package: `com.example.gymapp`. The CI verifies the preview manifest package and allowBackup=false. The preview has a debug signing key and is not for distribution. Android/OEM device-to-device backup behavior can vary.
- Local Linux/macOS build: `GYMAPP_SCIENTIFIC_ANDROID_PREVIEW=1 flutter build apk --debug --dart-define=GYMAPP_SCIENTIFIC_PREVIEW=true`. On PowerShell set `$env:GYMAPP_SCIENTIFIC_ANDROID_PREVIEW = '1'` before the command, and remove that environment variable afterwards.
- Verify the local APK application ID with Android SDK apkanalyzer before installing. The Dart flag alone does **not** isolate the normal app ID. No production signing, upload to app stores or release build is authorized.

## Device acceptance checklist (not executed)

Record exact device/OS/ABI, APK hash, build commit, model version, backend, and whether data were synthetic.

1. Install preview alongside existing normal app on a test device; verify two distinct launcher entries and no access to the normal app's private DB. Verify migration from a synthetic previous preview database if applicable; never downgrade a real database.
2. Check blank intake, explicit agreement, missing check-in veto, symptoms veto, stale revision, immutable staged revisions, rollback, backup restore into an empty archive, and scientific-only deletion. Confirm ordinary workouts remain unchanged.
3. Exercise no-model, no-network and installed Gemma flows; confirm no check-ins/workout records reach model selection, no hallucinated mutations, invalid JSON blocked, and no new permissions or network calls attributable to scientific review.
4. Run synthetic optimizer benchmark cold and warm; separately record real Gemma first-token latency, decode throughput, peak memory, battery/thermal behavior, responsiveness, and failure cases. Never report CI host timings as phone timings.
5. Check native package identity, background/foreground app transitions, process death, backup selection/cancellation, device orientation, dark mode and accessibility. Confirm new /science results are ephemeral and excluded from ordinary chat, legacy /science turns are not replayed, and archive deletion does not claim secure erasure or erase older local chat.
6. Verify scientific variants cannot enter active workouts, progression or normal schedule persistence through an unapproved path; reject forged or stale row bindings.

## Required independent evidence (not supplied)

- Professional review of the 80 canonical variant definitions and exact execution/setup constraints; 60 legacy candidates are not approved (46 text-compatible pending review, 14 ambiguous), 20 unresolved historical identities remain.
- Approved variant identity, current screening and inventory/setup confirmation, initial load and weekday agreement, atomic active-version binding plus independent mutation review. Stable longitudinal observations must be linked to actual executed, approved prescriptions before AdaptiveProgression or specialization can use them.
- Scientific Arena v2: real outputs for 500 cases, 2,000 independent judgments from four distinct model families, immutable evidence bundle, actual model identifiers and independent professional calibration. Review every fatal error, disputed case and missing category. No fabricated or placeholder judgments.
- Full scoped/full-app CI and Android preview artifact verified on the same candidate revision; current toolchain migration beyond the pinned baseline remains separate.
- Privacy review covering local data, debug storage, plaintext backup, chat retention and OS backup behavior; security review of write boundaries, migrations, crash recovery and unauthorized activation.
- Product/release review of labeling, consent, data handling and distribution signing. No automatic release on passing tests.

Only a new, explicit release decision after these gates can change the production NO-GO. The preview is read-only or staged with respect to scientific prescriptions; it is not a substitute for professional advice.
