# Data Safety / Accessibility declaration — DRAFT

Publisher must review and complete the actual Console form. No declaration has been submitted. Public support/privacy contact is `sonsumin00@gmail.com` (owner confirmed); publisher identity and privacy URL are pending. Do not answer “no data access.”

## Source audit

| Source | Actual handling | Draft form considerations |
| --- | --- | --- |
| `core/src/lib.rs`, `pairing.rs` | Direct LAN pairing; encrypted original file, generated name, original filename in status, kind/size/hash/ID/status/errors; IP routing; persistent inbox/queue/receipts | Photos, files/documents and metadata move off the Mac to the user's paired tablet for app functionality. Optional user-selected transfers, encrypted transport. No developer endpoint. Review collection definition and user-initiated transfer exception before selecting collection/sharing answers. |
| Android `Bridge.kt` | Private originals, queue and pairing SharedPreferences; MediaStore Downloads/NoteNaru copies; local events.jsonl | Retained until user deletion; no automatic expiry. Queue release is not deletion. Files may contain personal/sensitive data of any kind. |
| `InsertService.kt`, `InsertPlan.kt` | Window/package/text/control/file-name access; title/session checks; deterministic menu operations; title/error diagnostics in local files | Accessibility permission, local screen context and diagnostics. No raw screen-tree upload implementation. Not an accessibility tool. |
| Mac `SelectedFile.swift`, `TransferModel.swift`, `PairingStore.swift` | User-selected original, thumbnail, IP in UserDefaults; key in Keychain; transfer status in memory | No NoteNaru app account, advertising identity, analytics or automatic crash upload. Do not expose Keychain or private diagnostics as review evidence. |
| Gradle, Cargo.lock | AndroidX/Compose UI, Kotlin coroutines, JNA 5.17.0 and UniFFI native bridge; serde/json, RustCrypto, rand, encoding/error crates | Source audit found no ads/analytics/backend SDK. See private `dependencies.txt` for resolved runtime dependency tree. Re-audit any dependency change. |

Do not infer “no collection” solely from no cloud. Play defines collection as transmission off-device, with specified exceptions. User-initiated paired transfer and transfer to Samsung Notes may qualify for a sharing exception; publisher must reconcile the final form with the actual product and linked policy. Data categories may include photos and videos (photos only), files/docs, and other user-generated content in files. No sale, ads or developer analytics implemented. Encryption applies to app transport, not an assertion that retained Downloads or Samsung Notes files are encrypted by NoteNaru. No account deletion flow is applicable because no NoteNaru account exists; explain local deletion separately.

## Accessibility permission declaration draft

- `isAccessibilityTool=false`: convenience transfer/insertion tool, not designed primarily for disability support.
- Core purpose: read Samsung Notes editor and My Files controls and file names, show a pending-file overlay, then execute the static insertion sequence only after the user's Insert tap. File preparation happens on receipt; no insertion on receipt.
- Broad window permission capability is disclosed; no claim that the OS permission technically limits all access to one app. Traversals and title/session checks are local; diagnostics can retain titles/errors.
- Demonstrate the app disclosure, cancel path, affirmative agreement, manual system enablement, paired transfer, real human Insert and safe abort. No automated permission acceptance or guard exceptions for reviewers.
- Required reviewer demonstration video and Console permission form: PENDING. Local regression tests do not replace policy review or real-device video.

Sources reviewed 2026-12-07: [Data Safety definitions](https://support.google.com/googleplay/android-developer/answer/10787469), [Accessibility API policy](https://support.google.com/googleplay/android-developer/answer/10964491). Recheck at submission.
