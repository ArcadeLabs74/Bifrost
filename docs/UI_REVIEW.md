# UI review

A review of Bifrost's user interface, written in November 2026 from the screen and widget code (`lib/pages`, `lib/components`).

> **Method:** this review comes from reading the code, not from using the app on a device. It is solid on structure, states, accessibility hooks and consistency. It can't judge exact spacing, colour balance on screen, or how animations feel. Check the visual points on a real phone before acting on them.

- [Overall rating](#overall-rating)
- [What works well](#what-works-well)
- [What it lacks](#what-it-lacks)
- [Suggested order of work](#suggested-order-of-work)

---

## Overall rating

**6.5 / 10**: an expressive, modern-looking phone app whose polish stops at the happy path. It looks better than most hobby projects. It falls behind on accessibility, error states and anything that isn't a phone held upright.

| Area | Score | In one line |
|---|---|---|
| Visual design and identity | 8 | Material 3 with a real personality: three themes, custom font, expressive buttons, wavy progress, container transforms |
| Motion | 8 | Predictive-back transitions, Hero/container transforms, and an in-app "disable animations" switch |
| Core flows | 7 | Create → start → terminal → players/world/settings is clear; per-server drawer navigation |
| Feedback and states | 5 | Loading and empty states exist; error states are mostly missing or show raw exception text |
| Terminal | 5 | Works, but plain text only: no copy, no history, no colours |
| Accessibility | 4 | Tooltips on icon buttons, but almost no semantics; ignores the system "remove animations" setting |
| Large screens and landscape | 3 | Phone-portrait layouts only |
| Localisation | 2 | All text is hard-coded English |
| Light mode | 2 | Dark only (`ThemeMode.dark`) |

### Update: after the November 2026 fixes

Most gaps below have now been addressed in code. **Estimated rating after fixes: 8 / 10.** That's an estimate from the code; confirm it on a device.

| Area | Before | Now | What changed |
|---|---|---|---|
| Feedback and states | 5 | 8 | Server loading offers Retry and Grant access. World operations, player loading, and Drive sign-in and sync show persistent errors with Retry. The download card shows creation progress. |
| Terminal | 5 | 8 | Copy log, colour by level, ANSI stripped, filter, command history, quick commands, jump to latest |
| Accessibility | 4 | 7 | Status chips and inline errors have screen reader announcements. The app respects system "Remove animations". Widget tests cover key layouts at 200% text size and check theme text contrast. |
| Large screens | 3 | 5 | Content centred at a readable width on every page. Still open: two-pane layouts |
| Light mode | 2 | 8 | Dark / Light / System setting (default Dark) and a Material You theme |
| Localisation | 2 | 2 | Not done: needs generated code and a compiler (see KNOWN_ISSUES #48) |
| Navigation | – | ✅ | Back returns to the server dashboard; pull-to-refresh on the server and player lists |
| Destructive actions | – | ✅ | Regenerate asks first; backups are named in success messages; Delete disabled while a server runs |

Items still open are marked **(open)** in the tables below. The rest are done.

### Material 3 Expressive pass

The home cards and server page share the v1.0.1 Start and Stop layout, with a
rocket icon for Start and a stop-circle icon for Stop. The buttons expand to
show their labels when active, and the server phase controls availability.
Startup tiles respond to world-loading messages and assemble into the live
badge when the server is ready. The badge settles when the runtime reports
Stopped. New player avatars ripple through the server overview, and the terminal
counts unread lines while the reader is away from the live edge.

The dashboard now has a first-server panel, server cards use tonal surfaces and a
clearer title hierarchy, and Settings has an overview and a more readable appearance section.
The Licenses screen lists packages alphabetically and opens each package's full
license text on a separate, selectable reading screen.
Entry panels and server controls use Flutter's official
[`material_ui` springs](https://pub.dev/documentation/material_ui/latest/material_ui/Springs-class.html).
The new motion has no effect on server lifecycle actions and respects both
Bifrost's motion toggle and the system accessibility preference.

---

## What works well

- **Strong identity.** The "Bifröst" title in the OldNorth font, three themes (`MidnightGreen`, `ClassicTeal`, `TacticalHud`) chosen in Settings, and Material 3 throughout (`useMaterial3: true`). It doesn't look like a template.
- **Modern motion.** `PredictiveBackPageTransitionsBuilder` (Android 14+ back gesture), a custom container transform from the server card into the "new server" window, a `WavyLinearProgressIndicator` for downloads, and press-scale feedback on buttons.
- **Motion can be turned off.** `AppSettings.disableAnimations` is respected in about 24 places.
- **Icon buttons are labelled.** All 24 `IconButton`s have a `tooltip`, which screen readers also use.
- **The main states are covered on the home screen:** loading spinner, a designed "No servers yet" empty state, and a confirmation dialog before deleting a server.
- **Onboarding** walks the user through storage access and battery optimization, the two things most likely to break a phone-hosted server.
- **Download progress** shows file name, bytes and a cancel action while a server is created.

---

## What it lacks

Grouped by area; most important first within each.

### 1. Error states

| Gap | Where | Why it matters | Suggested fix |
| **Fixed** FOSS offered unavailable Drive actions | World, Settings and server dashboard | Sign-in cannot work in this variant | The service capability now hides these controls. The World page is checked in both builds. |
|---|---|---|---|
| **Server-list errors are never shown.** `ServerManagerService.lastErrorMessage` is set but no screen reads it. If loading fails (e.g. storage permission revoked), the home screen says "No servers yet". | `bifrost_dashboard.dart` | Users think their servers were deleted | Show an error state with the message and "Grant access" / "Retry" buttons when `lastErrorMessage != null` |
| **Raw exception text.** Several places show `error.toString()` or `'Error: ${e.toString()}'` (onboarding, players list loading, Drive page). Users see `ServerStorageException: …` or stack-like text. | onboarding sheet, players page, Drive page | Looks broken, hard to act on | Show `exception.message` and a plain next step |
| **Errors in snackbars** (partly addressed). World backup, import and regeneration, player-list loading, and Drive sign-in, loading and sync failures now stay visible with Retry. | World, Players, Drive and server dashboard | Users can read the error and retry from the affected screen | Use the same pattern for other recoverable failures where a snackbar is easy to miss |

### 2. Accessibility

| Gap | Where | Suggested fix |
|---|---|---|
| **Almost no semantics.** One `Semantics` widget in the whole app (inside `MaterialExpressiveButton`). Status pills, server cards, metrics and the terminal have no screen-reader labels, and colour-only status (green or red pill) isn't announced. | `server_card.dart`, `server_page.dart` panels, `_StatusPill`, `_StatusBadge`, `_StatusChip` | Wrap status chips and metrics in `Semantics(label: 'Status: Running')`; use `MergeSemantics` on cards |
| **System "remove animations" is ignored.** Only the in-app switch is used. | everywhere `AppSettings.disableAnimations` is checked | Also respect `MediaQuery.disableAnimationsOf(context)` (treat either as "off") |
| **Large text** (partly addressed). World and player tiles reflow, the dashboard toolbar grows with the wordmark, and terminal badges wrap. Widget tests cover key screens at 200% on a 320 dp viewport. | World, Players, Drive, terminal and server cards | Check remaining screens on Android with the system's largest font setting |
| **Theme text contrast** (verified for common colour pairs). Tests require at least 4.5:1 for the checked text and background pairs in all built-in light and dark themes and sampled wallpaper schemes. | `Components/theme.dart`, `test/widget/accessibility_test.dart` | Check remaining custom component states with Android's accessibility tools |
| **Custom tap targets.** (done: 48 dp touch area) Custom buttons and tiles (`InkWell` with scale animations) may be smaller than 48 × 48 dp. | `material_expressive_button.dart`, world and player tiles | Enforce `minimumSize: Size(48, 48)` |

### 3. Terminal

| Gap | Suggested fix |
|---|---|
| **Can't copy text.** The console is a plain `Text`, so a crash log can't be copied into a bug report. | Use `SelectableText`, or wrap it in `SelectionArea`, plus a "Copy log" action |
| **No colours.** The README promises ANSI-coloured logs, but output is shown as plain text. If the server emits colour codes they appear as raw characters like `[32m`. | Strip ANSI codes at least; better, map them to `TextSpan` colours, and colour lines by level (`WARN` amber, `ERROR` red) |
| **No command history or shortcuts.** Every command is typed from scratch on a phone keyboard. | Up/down history, plus chips for common commands (`list`, `save-all`, `time set day`, `weather clear`, `op …`) |
| **No search or filter**, and no way to pause auto-scroll while reading. | A filter field, and a "jump to latest" button that appears when scrolled up |
| **Rebuilds the whole 500-line text on every update.** | A `ListView.builder` of lines scales better and allows per-line styling |

### 4. Destructive actions

| Gap | Where | Suggested fix |
|---|---|---|
| **"Regenerate world" has no confirmation.** One tap replaces the world. A backup is kept, but the user isn't told that or where. | `server_world_page.dart` (`_runAction(regenerateWorld)`) | Confirm dialog: "Replace the world with a new random one? The current world is backed up to backups/." |
| **Imports and Drive restores don't say a backup was made**, or where it is. | world page, Drive page | Include the backup path in the success message, with an "Open folder" action |

### 5. Layout, platform and language

| Gap | Suggested fix |
|---|---|
| **Phone portrait only.** (partly: readable width done; two-pane open) Only 2 `LayoutBuilder`s; nothing adapts for tablets, foldables or landscape. | At ≥ 600 dp: a two-column server grid, and the server page as list + detail with the drawer as a `NavigationRail` |
| **Dark mode only.** `themeMode: ThemeMode.dark` is hard-coded and all three themes are dark. | Add light variants and follow the system setting; keep "always dark" as an option |
| **Partial localisation.** The dashboard and server controls support Hindi. | Continue translating secondary screens and errors. The controls test checks Hindi labels at 200% text on a 320 dp layout. |
| **No Material You.** The colours ignore the user's wallpaper on Android 12+. | Optional "Dynamic colour" theme via `dynamic_color` |

### 6. Navigation and flow

| Gap | Suggested fix |
|---|---|
| **Back skips the server dashboard.** The server drawer uses `pushReplacementNamed`, so Back from Terminal or Players goes straight to the home screen. | Make the server dashboard the root of a nested navigator, or use `pushNamed` from it, so Back returns to the dashboard |
| **The drawer sits on the right** (open) (`endDrawer`), unlike most Android apps. | Move it to the left, or use a bottom navigation bar for the 5 server sections |
| **No pull-to-refresh** anywhere. | `RefreshIndicator` on the server list and the players list |
| **Server status isn't visible from other server pages** (open), apart from the drawer chip. | A small status chip in each server page's app bar |
| **No way to see what failed in the background** (done: activity log on the server dashboard) (auto-sync errors, webhook failures). | A per-server activity log (last 20 events) on the server dashboard |

### 7. Small polish items

- Running servers could show uptime and player count on the home screen card, not just on the server page.
- The "online-mode" switch needs a short explanation. Turning it off lets cracked clients join and changes every player's UUID.
- The RAM slider could say *why* it stops below the phone's total RAM (see KNOWN_ISSUES #16).
- Onboarding could add a third step: how friends connect (LAN address and Playit.gg), which is currently only in the README.

---

## Suggested order of work

1. **Error states** (section 1): users currently get wrong information ("No servers yet") or raw exception text. Highest impact for the effort.
2. **Regenerate confirmation and backup messages** (section 4): small change, protects worlds.
3. **Terminal copy + ANSI stripping + command history** (section 3): the screen power users spend the most time on.
4. **Accessibility basics** (section 2): semantics on status, system animation setting, text-scale testing.
5. **Back navigation fix** (section 6).
6. **Large screens, light mode, localisation** (section 5): bigger projects; plan them alongside splitting the large page files (KNOWN_ISSUES #28).
