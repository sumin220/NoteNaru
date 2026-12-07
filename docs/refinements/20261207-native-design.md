# Native menu-bar refinement

## Plan and pre-implementation critique

Direction: a menu-bar utility opening a persistent native transfer window.
Palette: ink blue #2D5BDB, light canvas #F5F7FC, light surface #FFFFFF,
dark canvas #12151D, dark surface #1C2230, dark readable blue #AFC2FF.
Mac uses semantic AppKit surfaces; Android uses explicit matching Material roles.
Native system sans type uses platform Korean fallback (macOS / One UI), with
13–15 pt Mac body and 16 sp tablet body. Monospaced type is reserved for the
8-character pairing code, with selectable text on the tablet.

Mac: left aligned connection row / single file preview and picker / live status
and one send action / quiet placement and privacy footer. One persistent
Window(id: transfer) owns importer and connection sheet. Menu has actions only.
Tablet: connection-first two-column landscape layout, stacking and scrolling on
narrow screens; connection code and address on left, readiness, permissions and
received-file/recovery on right. Insets and minimum touch targets remain native.

Critique: avoid the proposal's fabricated document preview and unconditional
“ready” copy. Render only actual selected content and actual relay/service state.
Avoid equal decorative cards: the file well is the main Mac surface; the tablet
connection rail has a divider and the received state is a single useful card.
Keep image/PDF placement limitations visible. No new note, auto insertion, or
protocol/storage/auth changes belong in this refinement.

## Evidence boundaries

The user confirmed successful Finder drag on baseline **1ec48c4**. That is
historical user evidence, not a fresh drag observation from this implementation.
Old MVP evidence remains under the existing private evidence directory and is
separate from this UI refinement. No fresh Samsung Notes creation or wireless
insertion trial is required or claimed. Screenshots and machine details belong
in ignored docs/evidence, never in public source.


## Review and refinements in this attempt

- Actual Mac light/dark idle and connection sheet were captured. Cmd+O opened
  the native fileImporter. Cancel returned to the same single window. The public
  photo fixture was selected through that panel and rendered in the real preview.
- A real fixture send reached the tablet's ready state. Both apps displayed
  pending insertion; the Mac disabled Send. The pending file was cancelled and
  the Mac read back “대기 파일을 취소했습니다. 다른 파일을 보낼 수 있습니다.”
  No Insert action was requested and Samsung Notes was never opened in this run.
- Actual tablet landscape light/dark home, code generation (eight characters,
  grouped four/four), retained received/review state, pending fixture and recovery
  copy were captured after an in-place USB update. No permission/data reset.
- Review found a compressed Mac placement footer after selecting a file. The
  footer and containing view now request their full vertical size. Pairing hint
  moved directly below the code; reduced-motion preference is honored. Resolution
  uses an indeterminate indicator instead of a misleading byte progress meter.
- Tablet portrait order now starts with connection. It stacks below 840dp and
  scrolls, including large text and system safe drawing insets. Landscape uses
  a 300dp connection rail, divider and a flexible receiver area.
- The native accessibility overlay retains its original ready/editor-only guard
  and single human Insert action. Styling now uses density-aware padding,
  14sp context/filename (single-line ellipsis), 16sp white-on-ink button, minimum
  48dp height, rounded semantic light/dark surfaces and 24dp trailing clearance.

The tablet debug APK also showed an Android compatibility warning about existing
native libraries lacking 16KB alignment. Confirm dismissed the warning; it was not
suppressed and is not fixed by this visual-only refinement. This is a pre-existing
build/dependency limitation observed on the device, separate from UI verification.

## Verification matrix and limits

| Requirement | Evidence in this attempt |
| --- | --- |
| Mac persistent window/menu, drop, picker, shared state | Source inspection: one Window(id: transfer), same TransferModel for menu/commands/window; importer and sheet belong only to TransferView. Original URL-provider drop code unchanged. Actual Cmd+O/picker/cancel/fixture preview and pending cancellation observed. |
| Mac native light/dark, idle/pair/file/pending/recovery/progress | Actual idle/pair/file/pending captures; real relay response and cancellation readback. Existing model regression covers acknowledgement, uncertain states, IDs, retries and resolution failure; live byte progress remains bound to sendProgress. No new Finder drag trial claimed. |
| Tablet connection-first, readiness, setup/recovery, code/address/received | Actual landscape device captures in both appearances, generated eight-character code, existing review record and new pending fixture. Permission setup opens the unchanged Android Settings intent. |
| Insert and safety preservation | InsertPlan's 11 existing unit tests pass; only overlay visual construction changed in InsertService. No changes to Bridge, InsertPlan, TransferModel, SelectedFile, PairingStore or core. No fresh insertion or visual placement claim. |
| Builds/checks | make build passes Mac Swift compilation, ad-hoc signing verification and Android assembleDebug. make test passes 9 Rust tests, 11 Kotlin tests, Swift binding/file validation/model tests, runtime-reference checks and immutable MVP-document checks. |
| Evidence privacy | Captures and raw UI trees are in ignored docs/evidence/native-refinement. Only source and sanitized documentation are eligible for publication; screenshots, pairing secrets, local machine paths and device serials stay private. |

## Final native review

The final Mac app was relaunched successfully with its stored connection intact;
no Keychain approval remains pending. Actual native photo and original PDF
selection, preview and the full placement footer were inspected after the sizing
fix. A final dark idle window was reviewed after the small-control contrast fix.
The tablet update was installed without clearing data or changing permissions;
its final landscape screen was captured and reviewed.

The final readability pass uses the lighter blue for small Mac controls in dark
appearance while keeping white text on the darker primary Send button. Transfer
sizes use KB/MB formatting. The tablet uses a compact configured-permission row,
keeps full setup guidance for missing permission, and separates ordinary pending
cancel from uncertain-result release. Generated relay UUID filenames are displayed
as their actual file type, without inventing an original filename; the underlying
identifier and insertion selection remain unchanged. The overlay shares this
presentation rule. A normal editor return needs no release button.

Both apps were rebuilt after this final pass. Android unit tests and Swift model,
input validation, runtime-resource and document checks passed again. The prior
full build/test and five-criterion review cover the initial refinement; the
readability pass has its own build/check and native-review evidence rather than
being silently attributed to that earlier verdict.

Untested: fresh Finder drag on this revision, fresh pairing exchange, portrait and
large-font device rendering, accessibility off/on recovery, live overlay appearance
inside Notes, long-running transfer animation, and any fresh Notes insertion or
wireless-disconnected trial. These are not represented by mock screenshots. The
existing regression tests and unchanged safety guards are evidence of preservation,
not a claim of fresh device execution of every automation branch.

The current Mac app and tablet debug APK use their standard ignored build
locations. New insertion trials remain separate from this UI review; no Samsung
Notes document was created or changed for the final visual checks.
