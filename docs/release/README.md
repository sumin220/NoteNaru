# Local Google Play release preparation

**Not published, uploaded, approved or production-eligible.** This directory is a reviewable local candidate and draft submission material. On 2026-12-07, the owner reported creating the developer account and paying the US$25 registration fee. The supplied Console screen still requires account verification, including address proof. The owner cannot currently recruit a test group; that is an unresolved external gate.

## Build and preserve the upload identity

Use existing project toolchains from `scripts/bootstrap.sh` / `scripts/env.sh`: JDK 17, Gradle 8.11.1, AGP 8.9.2, NDK 27.1.12297006, Rust Android target, Android SDK 36 / build-tools 36.0.0. No new large SDK image is required for artifact validation.

1. `make release-key` creates an independent 3072-bit RSA upload key, not the debug key. It refuses to overwrite any existing key/password/config. Its CN is a technical key label, not a claim about publisher identity. Keep `.release-private` mode 700 and key/password/properties mode 600. Passwords are random, passed via protected files, never literal argv/log values. Do not use shell tracing or Gradle debug logging for signing.
2. Securely back up `.release-private/upload.p12`, `password.txt`, and `signing.properties` together in owner-controlled encrypted offline storage. Verify recovery before submission. No backup has been made by this run. These are permanent identity material, **never disposable cache**, even if other development tools are cleaned up. Loss may require Play upload-key recovery; do not regenerate to fix an installed signature mismatch.
3. Place the official [bundletool 1.18.2 release](https://github.com/google/bundletool/releases/tag/1.18.2) `bundletool-all-1.18.2.jar` at `.release-private/bundletool.jar`. Download URL: `https://github.com/google/bundletool/releases/download/1.18.2/bundletool-all-1.18.2.jar`. It is a small required release checker, not an app dependency. `verify-release.py` checks its version.
4. `make release` generates bindings, builds optimized Android Rust with explicit 16 KB linker alignment, then builds upload-signed release AAB/APK. It validates the AAB, creates signed APKs with bundletool, checks the pinned upload certificate, release manifest identity/debug flag, every packaged ELF LOAD segment, bundle alignment config and every generated APK's native ZIP alignment and signature. It also confirms embedded privacy text matches its reviewable source. It does not install anything.
5. `make release-check` repeats artifact validation. Private outputs: `NoteNaru-release.aab`, `release.apks`, `artifact-report.json` (SHA-256 and signer fingerprint), checked APKs. Do not publish the private directory, evidence or diagnostics. `android/app/build/outputs/apk/release/app-release.apk` is separately upload-signed; debug QA remains `make build` / assembleDebug with the existing debug identity.
6. `make build` and `make test` exercise the full existing Mac/Android build and regression targets plus release checker negative tests/document contracts. Run after final changes. Never install the upload-signed build over the owner's debug-signed installation, change applicationId or clear data to overcome mismatch. A dedicated clean emulator may run the candidate. Future Play App Signing/account decisions remain the publisher's responsibility; an upload-signed local AAB is not a Play-distributed signing identity.

## 16 KB compatibility and evidence limits

NDK r27 needs explicit `-Wl,-z,max-page-size=16384` for the Rust shared library. AGP 8.9.2 supports 16 KB ZIP alignment with uncompressed native libs (`useLegacyPackaging=false`). JNA upgraded 5.16.0 → **5.17.0**: the released changelog includes the second Android 16 KB dispatch fix (#1647); ELF alignment alone would not detect that runtime bug. Checks inspect all bundled libraries including transitive AndroidX graphics, JNA and Rust, rather than assuming a two-library list.

Private artifact report records actual segment alignments and AAB→APK coverage. A passing ELF/ZIP check is **not runtime proof**. The available API 36 arm64 emulator was launched and `getconf PAGE_SIZE` returned **4096**, not 16384; no physical device is connected in this run. A 16 KB boot verified by `adb shell getconf PAGE_SIZE` returning `16384`, candidate launch, JNA/UniFFI call, encrypted transfer and human-triggered insertion remain pending on a suitable runtime/device. Do not claim emulator UI screenshots prove Samsung Notes insertion. Avoid installing a large unused image only to conceal this gap.

Sources reviewed 2026-12-07: [Android 16 KB support and verification](https://developer.android.com/guide/practices/page-sizes), [released JNA 5.17.0 changelog](https://github.com/java-native-access/jna/blob/5.17.0/CHANGES.md), [released Maven AAR](https://repo.maven.apache.org/maven2/net/java/dev/jna/jna/5.17.0/jna-5.17.0.aar). Recheck before submission.

## Release-readiness checklist

Local preparation (review alongside actual command results):

- [x] Separate non-debug upload signing workflow; identity/package/pairing/protocol/insertion guards retained. No install or data reset on the owner's tablet.
- [x] JNA fix, Rust linker flags and uncompressed native packaging; AAB and generated APK checks plus checker failure tests.
- [x] Prominent in-app accessibility disclosure and affirmative agreement before setup, manual OS permission toggle, discoverable offline privacy-policy draft.
- [x] Source/data/SDK audit, Korean policy, listing and reviewer drafts; original icon/feature graphics and actual setup UI screenshots with provenance.
- [ ] Owner verifies secure key backup. No automatic backup or key deletion.
- [ ] The 2026-12-14 Mac clipboard-input update is documented separately in [clipboard validation](../refinements/20261214-clipboard-image.md). Incorporate its explicit clipboard access, bounded temporary PNG storage and cleanup into the final public/embedded privacy policy and Data Safety review before submission. The 2026-12-07 Android release package and screenshot provenance below remain their earlier preparation snapshot; this Mac feature does not constitute a newly approved Play release.
- [ ] Fresh candidate Samsung Notes photo/current-page/free-movement + native PDF append regression and accessibility consent QA on supported physical device. Prior baseline insertion evidence is not a fresh release test.
- [ ] 16 KB runtime proof as above; artifact checks cover alignment, not all runtime behavior.

Owner / Play Console status:

- [x] Owner reported developer-account registration and US$25 payment. No account, payment or terms action was performed by the preparation tools; terms acceptance has not been independently verified.
- [ ] Complete Console identity/address verification, trader-status declaration, Android-device verification and contact-phone verification. Follow the account's actual prompts; account registration/payment does not establish verification or production access.
- [x] Owner confirmed public support/privacy contact `sonsumin00@gmail.com` and free app download. These decisions are reflected in the draft policy and listing; they have not been submitted to Play Console.
- [ ] Supply real public publisher identity, policy and companion hosting URLs; publish final policy, update embedded draft and declarations. Choose countries/audience/category and complete content rating/ads/Data Safety/accessibility declarations and reviewer video. Free pricing does not determine trader status.
- [ ] Deliver the Mac companion through a real reviewer-accessible channel. Mac companion + Samsung Notes + same Wi-Fi + user-enabled accessibility are mandatory. Only S9 FE SM-X510 is currently verified; broaden compatibility before broader claims.
- [ ] For a new personal developer account, at least **12 genuine closed-test opted-in users continuously for 14 days** before applying for production access. Internal testing is optional. **Open testing requires production access** and cannot bypass the closed test. No testers were recruited, enrolled or simulated. The owner's current inability to recruit remains a blocker to this path.
- [ ] Apply for production access after eligibility, obtain permission/app review and approval, then deliberately publish. None is accomplished by this local candidate.

Official [personal-account testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465) and [Accessibility policy](https://support.google.com/googleplay/android-developer/answer/10964491) reviewed 2026-12-07. Google determines eligibility and review, not local tests.

## Verification after owner metadata confirmation

The automated local-preparation review approved its earlier snapshot. Afterwards, the owner-supplied support email, free-download choice and account-registration/payment status were applied to these drafts; the canonical and embedded privacy policies were synchronized. The existing upload key was preserved. `make release`, `make build` and `make test` passed again on 2026-12-07. The rebuilt AAB and all 83 generated APKs passed signature/alignment checks; all three bundled native libraries passed ELF checks.

The rebuilt AAB's APK set was installed only on the dedicated API 36 arm64 emulator. `scripts/check-release-ui.py` passed launch, offline policy viewing, disclosure viewing and cancellation without changing accessibility permission or generating a pairing code. It verified installed APK hashes against that AAB and recaptured the three actual UI screenshots. Runtime page size remained 4096. These post-review checks do not establish fresh Samsung Notes insertion, 16 KB runtime compatibility, account verification, a submitted declaration or Play approval.

Drafts: [privacy source](privacy-ko.txt), [Data Safety audit](data-safety-draft.md), [store metadata](listing-draft.md), [review instructions](reviewer-draft.md), [asset provenance](assets/README.md).
