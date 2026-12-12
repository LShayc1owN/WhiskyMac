# Architecture

WhiskyMac is one Swift application that follows Clean Architecture:
entities and use cases alone at the center of the onion, a full
interface-adapters ring around them (controllers, presenters, gateways),
and frameworks at the very edge. The rings live as folders in a single
module; the Dependency Rule is enforced by
`scripts/check-dependency-rule.sh`, which CI runs on every push — inner
rings may only import what their ring allows, arrows point inward only.
Current product contracts and maintenance priorities live in [PROJECT.md](PROJECT.md).

## The map

```
Sources/Whisk/
├── Entities/               History · ClipboardItem · Payload · BinaryContent · SplitContent · PinnedMetadata
├── UseCases/               CaptureClipboardChange · SelectItem · FilterHistory ·
│   └── Ports/              TogglePin · DeleteItem · ClearHistory · LoadHistory · EnforceRetention
│                           Pasteboard · HistoryStore · SharingDetector · Clock · Logger  (Foundation only)
├── Adapters/
│   ├── Controllers/        ClipboardController                     (Foundation only)
│   ├── Presenters/         HistoryPresenter · HistoryViewState     (Foundation only)
│   └── Gateways/           SQLiteHistoryStore · LegacyJSONHistory · VolatileHistoryStore ·
│                           AppKitPasteboard · ConsoleLogger        (Foundation + AppKit + SQLite3 + CryptoKit)
├── Components/             Reusable SwiftUI views and modifiers used by this app
└── App/                    frameworks & drivers + composition root (anything goes)
    ├── Composition/        AppIdentity · Distribution · AppUISelector · PanelWiring
    ├── Panel/              PanelController · PanelKeyRouter · PanelActions ·
    │                       HistoryViewStateStore · HotKey · SplitSession
    ├── Settings/           AppearanceSettings · GeneralSettings · SettingsPage ·
    │                       KeyBindings · VimBindings · LegalDocuments
    ├── Privacy/            PrivacyController · SensitiveSessionStore · SharingMonitor
    ├── StatusMenu/         StatusBarSymbol · SymbolCatalog
    ├── Infrastructure/     HistoryStorage · SystemClock · CopySound · UpdateChecker · Debouncer
    ├── Presentation/       Shared viewport, onboarding and preview services
    ├── UI/
    │   ├── Contracts/      AppUIFactory · AppWindowHandle · PanelLayout
    │   ├── Factories/      macOS 15 and macOS 26 window and view factories
    │   ├── Clipboard/      History panel · toolbar · cards · pinned items · previews · dialogs
    │   ├── Settings/       Settings window and pages
    │   ├── Onboarding/     Onboarding window and steps
    │   ├── StatusMenu/     Menu bar messages
    │   ├── Styling/        Rendering styles shared across features
    │   └── Shared/         Helpers shared across features and macOS versions
    └── …                   AppDelegate · WhiskyMacMain
```

## The rings

1. **Kernel (entities + use cases).** `Entities/` and `UseCases/` with its
   `UseCases/Ports/` import Foundation only — never AppKit, never SwiftUI.
   Ports are role-noun protocols (`Pasteboard`, `HistoryStore`, `Clock`,
   `Logger`), one file per port, each owning its error type. Use cases are
   generic over their ports and stay synchronous and pure; time comes in
   through `Clock`.
2. **Interface adapters.**
   - *Controllers*: translate UI and OS events into use case invocations.
     `ClipboardController` receives the gateways, builds the use cases,
     owns the current `History`, search query and keyboard selection, and
     reports storage failures to the `Logger` without killing the session.
     `pollTick` submits one callback-based pasteboard read at a time; a
     paused session consumes the change without recording it. Tests use the
     same polling path with scripted or delayed port implementations.
   - *Presenters*: pure entity → view-state mapping. `HistoryPresenter`
     decides every display string and symbol (kind labels, relative
     times, the empty-state sentence, chip icons, hex-color detection,
     file-list truncation) and emits a `HistoryViewState` that views
     render verbatim. It never reads the system clock — `now` is an
     argument. `ChipEntry.row` decides the order of the filter chips
     once; the controller steers the keyboard along that same list.
   - *Gateways*: implement the kernel's ports. `SQLiteHistoryStore` owns
     the production schema; `LegacyJSONHistory` reads the pre-SQLite JSON
     index for the one-time import; `VolatileHistoryStore` keeps a
     session alive when no database can be opened; `AppKitPasteboard`
     owns the NSPasteboard boundary; `ConsoleLogger` writes to the
     unified log. This is the only ring folder allowed to import AppKit.
     SQLite uses CryptoKit to identify immutable image/RTF revisions. List
     loads return deferred `BinaryContent` references; explicit full loads
     and content operations may materialize their bytes.
3. **Frameworks & drivers (`Components/` and `App/`).** `Components/` holds
   small reusable SwiftUI pieces that the app actually uses. The private
   PetaToolKit and PetaKitUIX packages are not dependencies. `App/` holds
   the composition root and everything
   framework-shaped: SwiftUI views (dumb renderers of `HistoryViewState`),
   the floating `NSPanel`, the menu bar item, the polling `Timer`, the
   Carbon hot key, paste simulation. `HistoryStorage` opens the database,
   reads it once before trusting it, sets an unreadable one aside, falls
   back to memory, imports legacy history and passes the validated list to
   the controller without reading it again. `PanelActions` defines the
   view-facing action table and its privacy guard in its own file;
   `HistoryViewStateStore` owns observable UI state and drafts. Two other
   pieces hold rules rather than wiring and remain independently testable:
   `PanelWiring` builds the panel's action table (which actions
   flush the search debounce, which close and paste), and `PanelKeyRouter`
   turns key presses into actions — vim's normal mode, the user's
   bindings, ⌘digits. `AppDelegate` assembles dependencies and lifecycles.
   Worker queues and framework tasks live in the gateways and frameworks
   ring; the controller coordinates callbacks through its Foundation-only
   port. Kernel mutations remain synchronous.

## UI generations

`WhiskyMacMain` calls `AppUISelector.make()` once on the main actor and passes
the chosen factory to `AppDelegate`. The delegate passes that same instance to
`PanelController`, which supplies it to the history host and background veil.
The factory owns its generation's SwiftUI renderers, window appearance and
layout rules. The window handle keeps settings toolbars alive and invokes
the generation's sizing rules before presentation.

Both factories receive the same stores, actions, onboarding state and
preview services. The panel coordinator retains responsibility for visibility,
focus, keyboard routing and teardown. Protected hosting still receives masked
state, and content actions still pass through the shared privacy guards.

The single `Whisk` SwiftPM target groups UI sources by feature first. Each
feature keeps its generation-specific files under `MacOS15/` and `MacOS26/`.
For example, clipboard preview views for macOS 26 live under
`App/UI/Clipboard/MacOS26/Preview/`. Generation-independent helpers that
belong to one feature sit in that feature's `Shared/` folder.
`scripts/check-ui-boundaries.py`, called by the existing dependency check,
enforces source references, UI placement and selection at startup. Swift
availability annotations still control access to platform APIs. Run the
script with `--self-test` to verify its valid and invalid examples.

## Invariants

- **Newtypes over primitives; illegal states unrepresentable.**
  `HistoryCapacity` rejects zero at construction; `SourceApp` guarantees at
  least one identifying field; `History` enforces its own eviction
  invariant in every mutation.
- **Fail closed.** No force-unwraps in production paths. A storage failure
  is logged and the in-memory history keeps working; a corrupt persisted
  entry is skipped, never fatal; a database that will not open is set
  aside and the session runs in memory rather than refusing to launch.
- **Deferred opaque content crosses seams.** Captures initially carry `Data`;
  persisted history, undo and view state hold immutable `BinaryContent` /
  `StoredBytes` references. Filtering, grouping and list presentation do not
  hydrate originals. Mounted previews and explicit exports read them on
  demand. The pasteboard gateway owns PNG normalization; SQLite owns the
  schema, byte integrity checks and dates pinned to whole milliseconds.
- **Content lifetimes are bounded.** Panel teardown and privacy changes
  invalidate requests and release preview/original caches. Sensitive sessions
  stay outside normal history, SQLite, undo and preview caches. Test-only
  observability of cache counts and released hosts is intentional.

## Tests

One `WhiskTests` target (`@testable import Whisk`) with deterministic
doubles in `Fakes.swift`: `FakeClock`, `InMemoryHistoryStore`,
`FailingHistoryStore`, `SaveFailingHistoryStore`, `ScriptedPasteboard`,
`RecordingLogger`. Test names state behaviour
(`a_storage_failure_is_logged_and_the_presented_state_stays_alive`).

- **Kernel and adapters** are covered line by line: history behaviour,
  every use case, the controller's navigation and facets, the presenter's
  strings, icons and VoiceOver labels. The `HistoryStore` contract is one
  parameterized suite run against every gateway (SQLite, in-memory) in a
  fresh temporary directory per test; a raw connection sabotages the
  schema to reach every error path. The legacy JSON reader is tested
  against a fixture of its on-disk format, the storage bootstrap against
  corrupt, drifted and legacy directories, the pasteboard gateway against
  a private pasteboard, the string catalogs against the code that reads
  them.
- **The frameworks ring is tested without a screen.** Views are drawn
  off screen with `ImageRenderer` in every state they can be in, and
  hosted in a window that is never ordered in so the behind-window blur
  gets a layer and a layout pass; the panel is fed state changes and
  pumped through the run loop so its observers run. Key routing is driven
  by synthetic `NSEvent`s, the debouncer by a hand-cranked scheduler, the
  update check by canned replies, QuickLook and LinkPresentation by
  awaiting their published values. A test never shows a window.
- **Outside the suite, on purpose:** `AppDelegate` (status item, global
  hot keys, timers — the composition root the release smoke test covers),
  `HotKey` (registering one would hijack the tester's shortcut),
  `PasteSimulator` (posts ⌘V to the frontmost app), `main`, and the
  parts of `PanelController` that order windows in. `scripts/coverage.sh`
  runs the suite with coverage and prints the report CI archives.
