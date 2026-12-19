# SwitchZen end-to-end tests

Run these checks on a logged-in Mac with the requested build running. Follow the case index in order. An agent can use the application's accessibility tree and keyboard or pointer controls for the UI steps. Run shell commands from this repository's root.

## Compatibility evidence

Record the output of `sw_vers`, hardware architecture, app build and whether this is a virtual or physical Mac. Keep CI, synthetic policy checks and device results separate. Do not change permissions without authorization.

With access unavailable, verify that the system retains Command-Tab. If an approved separate test account grants access, verify shortcut interception and fallback after access is lost. Record the keyboard layout and display arrangement.

For an authorized upgrade test, record the original version, signing requirement, shortcut settings, exclusions and login status on a disposable Mac running v0.5.4. Quit the old app and install the new DMG manually. Verify only one copy runs. Check the SwitchZen name in the status item, menu header, settings and Quit action. Verify the prior preferences, login registration, Accessibility status and keyboard switching after relaunch. Report any new permission prompt separately. Do not infer upgrade success from a development bundle or a matching identifier.

## 1. Choose a scope

- **Smoke** covers the everyday path. Run all rows marked Smoke.
- **Full** includes Smoke and every additional row, including conditional cases. Report missing prerequisites per case.
- **One ID** runs that case with its setup, prerequisites and cleanup.

Use the installed copy by default. A request to test does not authorize replacing the app, changing macOS permissions or publishing a release. Record the running build separately from the test checkout. If a requested build is unavailable, mark the affected cases BLOCKED.

## 2. Prepare the run

Run this read-only preflight. Stop the installed-app checks if the process or bundle does not match the intended build.

```sh
(
  set -eu
  sw_vers -productVersion
  uname -m
  git rev-parse HEAD
  pid=$(pgrep -x SwitchZen || true)
  case "$pid" in
    ""|*[!0-9]*) echo "Expected exactly one SwitchZen process" >&2; exit 2 ;;
  esac
  exe=$(ps -p "$pid" -o comm=)
  app="${exe%/Contents/MacOS/SwitchZen}"
  test "$app" != "$exe"
  echo "$app"
  test "$(plutil -extract CFBundleDisplayName raw "$app/Contents/Info.plist")" = SwitchZen
  test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = com.thezensuite.SwitchZen
  plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist"
  plutil -extract CFBundleVersion raw "$app/Contents/Info.plist"
)
```

Record the original frontmost app and relevant settings. Use a private run folder outside the checkout for the report. Never put personal data in logs or screenshots.

Run one interactive test at a time. Wait until the desktop is idle. Stop sending input on unexpected focus changes, user activity or a system prompt. Release only the modifiers held by the test. Clean up before retrying.

Run `swift test` for the unit suite and `swift test -c release` for the optimized suite. Report them separately from the installed-app checks. A green build or a successful helper launch alone cannot pass a case.

Check Accessibility for both SwitchZen and the terminal or agent driving the UI. Verify **Settings → Switcher → Replace macOS ⌘Tab** and **One icon per app**. In **Window Filters**, check **Skip apps without windows** and set **Minimized windows** to **Exclude** for the baseline. Record any changes and restore them. Keep the fixture windows on the same visible desktop and display. If settings cannot be changed safely, block only the cases that depend on them.

### Shared menu and settings checks

Left-click the status icon and confirm app search opens. Press Escape without selecting anything and verify the original window keeps focus. Reopen the panel and press ⌘, to open **Switcher**. Check **System** last and confirm the version. Close the window, then right-click or Control-click the icon. Verify **Settings…** and **Quit SwitchZen** are present. Choose **Settings…** and confirm the first tab resets. Do not quit a user's app or change permissions, login items or update preferences during the check.

### Search editing and shortcut changes

Use synthetic text. In Search All Apps, type `Switch` followed by two Korean syllables, press ⌘A, and type a new query. Only the new query should remain. Check that ⌘Z and ⇧⌘Z also restore the matching results. Repeat via ⌘Tab and the search shortcut after releasing Command. An assigned A should still select its app while cycling. With a Korean composition active, pressing Return to commit text should leave search open.

Record the three shortcut choices. Click each shortcut and record ⌥K, semicolon and ↑. Confirm a plain letter is rejected for global switching. Press Esc while recording and verify no change. Confirm the menu, search hint and window badge match. Check forward and Shift-reverse cycling, commit on Option release, and ↑ to expand grouped windows during ⌘Tab. Use both arrows inside the list. Verify typing a semicolon in search edits the query. Check persistence after reopening Settings. If a shortcut is already registered elsewhere, confirm both directions stay on the previous keys. Reset each shortcut, check the default values and restore the original choices before other cases.

## 3. Case index

| ID | Scope | Observable behavior | Related tests |
|---|---|---|---|
| ATZ-001 | Smoke | Forward, reverse, cancel and commit | [Selection](CoreTests/SelectionTests.swift) |
| ATZ-002 | Full | A selected window becomes minimized mid-switch | [Filters](CoreTests/FilterTests.swift) |
| ATZ-003 | Smoke | Grouping, title search and windowless apps | [Filters](CoreTests/FilterTests.swift) |
| ATZ-004 | Full | Pointer selection and keyboard navigation | [Strip layout](CoreTests/StripTests.swift) |
| ATZ-005 | Full | Minimize all windows, then restore one | [Filters](CoreTests/FilterTests.swift) |
| ATZ-006 | Full | Exclusions and title rules also affect search | [Filters](CoreTests/FilterTests.swift) |
| ATZ-007 | Full | Current app window selection and the alternate shortcut | [Selection](CoreTests/SelectionTests.swift) |
| ATZ-008 | Full | Icon size and display filtering | [Strip layout](CoreTests/StripTests.swift) |
| ATZ-009 | Smoke | Expand an app and switch to an individual window | [Window list](SettingsTests/WindowListTests.swift), [Layout](CoreTests/WindowListLayoutTests.swift) |
| ATZ-010 | Full | Assign, use and clear a switcher letter | [Picker and jump](SettingsTests/WindowListTests.swift) |
| ATZ-011 | Full | Recognize duplicate titles across displays | [Duplicate labels](SettingsTests/WindowListTests.swift) |

## 4. Run the cases

ATZ-002 creates its own apps. Before running it, finish any interactive fixtures, then start a new session for later cases. For the other cases, start `./Tests/Live/window-choice.sh --fixtures` in a separate terminal session and keep it running. It creates **ZenStart** with one window, **ZenTarget** with two windows named **Window check 1** and **Window check 2**, and **ZenEmpty** with no windows. The apps exit after ten minutes. Start a fresh session if needed. Do not run the two modes together.

Allow up to five seconds for inventory changes. Close and reopen the strip when checking a rescan. It stays fixed while open. For each case start with both target windows restored. Use the test windows' main and minimized states, frontmost process and selected button as evidence. Never log other window titles.

### ATZ-001 · Cycle, cancel and commit

1. Activate ZenTarget and then ZenStart, pausing one second on each. Hold Command and press Tab once. Verify that the SwitchZen strip selects ZenTarget while ZenStart stays active.
2. Keep Command down. Press Shift-Tab to go back to ZenStart, then Tab to return to ZenTarget. Press Escape before releasing Command. The strip must close and ZenStart must retain focus.
3. Repeat the forward switch and release Command with ZenTarget selected. Verify ZenTarget becomes active within two seconds. If another app is selected, cancel before releasing the modifier.

### ATZ-002 · Recheck the window on release

Run `./Tests/Live/window-choice.sh` once on an idle desktop, with no interactive fixtures running. Allow 90 seconds including compilation. The [driver](Live/WindowChoice.swift) holds Command, checks the selected app, minimizes its main test window and releases Command.

Require exit 0 and both `Kept minimized: true` and `focused sibling: true`. A valid run that restores the minimized window or misses the sibling fails. Exit 2 indicates missing setup or an interrupted selection. Check the diagnostic before retrying and confirm both temporary processes exit. A compiler failure is a tool error.

### ATZ-003 · Group and search

Hold Command and press Tab. Verify the search bar and slash hint are visible without a caret. Click the bar, then release Command. Within one second the field must have focus, the icons must stay in place and no app should activate. Type `zt wc` and confirm both ZenTarget windows appear. Escape cancels. Repeat with slash after expanding the ZenTarget list. The list must collapse as search takes focus. Repeat with Control-Option-Tab and Space. Verify normal release still switches when the bar is untouched. See [header hit testing](CoreTests/StripTests.swift).

Left-click the SwitchZen icon to open **Search All Apps**. With an empty query, expect one ZenTarget icon. Type ZenTarget and expect two rows with separate titles. Repeat with the initials “zt wc” and verify both target rows. Clear the query and verify the single icon returns. Search for `ZenEmpty` and expect no match. Search for `ZenTarget check 1` and press Return only if the selected label identifies that fixture. The panel must close and window 1 must become main. Repeat with `ZenTarget check 2`. Record both resulting window numbers.

### ATZ-004 · Move the pointer between icons

Open **Search All Apps** and search for `Window check`. Locate ZenStart and ZenTarget by their labels. Press Down and Up to move and return. Move the pointer through several points inside the other row, ending at its center. Alternate between the two fixtures three times. Each move must select the row under the pointer within one second without scrolling it away. Record each hit and press Escape. An external pointer movement invalidates that attempt.

### ATZ-005 · Remove and restore minimized windows

Find `ZenTarget check 1` and verify its label before pressing Command-M. Reopen search after the scan. Only window 2 should represent ZenTarget. Repeat for window 2. Searching for `ZenTarget` should now return no matches. Restore only window 1 via its Accessibility minimized attribute or Dock entry. Verify it is searchable again, then restore window 2. Never send Command-M to an unverified selection.

### ATZ-006 · Exclude an app and a window title

1. Record existing **Excluded Apps** and **App Rules** entries for ZenTarget. If a fixture already has a custom rule, use an isolated run or restore that exact rule afterwards.
2. Check ZenTarget under **Excluded Apps**. Verify it disappears from both cycling and search while ZenStart stays available. Uncheck the test exclusion.
3. Set **App Rules → ZenTarget → Skip windows whose title contains** to `check 1` and save. Window 2 must remain searchable and window 1 must be absent. Restore the previous rule and confirm both titles match again.

### ATZ-007 · Choose a specific window

Activate ZenTarget, then open **Current App Windows**. Both target windows must appear individually, with no ZenStart entry. Select window 1, confirm with Return and verify its main state. Activate ZenStart and hold Control-Option while pressing Tab. With ZenTarget selected, release Option to switch. Verify the frontmost app. Release any remaining test modifiers.

### ATZ-008 · Change icon size and constrain the display

Open **Settings** and confirm it starts on **Switcher**. Verify **Replace macOS ⌘Tab**, the shortcut labels and the absence of a Preview section. Record the original size and search preference. Drag **Icon size** to 64, 103 and 144 pt. Confirm the readout changes and reopen the strip to compare sizes. Reopen settings to confirm the last value. Reset and verify automatic sizing up to 112 pt. Turn **Always show search bar** off, open both switchers and verify the header is absent. Press slash and release the modifiers. Search must remain open and accept typing. Escape, turn the setting back on and check that the header returns. Restore the original settings.

With two displays, enable **Only on display under pointer** and put both ZenTarget window centers on the second display. Open the switcher with the pointer on each display. ZenTarget must appear only on the second. Restore the filter and window positions. With one display report the size result separately and mark the display check BLOCKED.

### ATZ-009 · Expand a grouped app

1. Focus ZenTarget’s **Window check 1**, wait two seconds, then focus ZenStart and wait two seconds. Hold Command and press Tab. With ZenTarget selected, verify one icon and a down arrow with a count of two. Keep Command held until each check finishes.
2. Press Down. Both fixture titles should appear below the strip with window 1 selected. Press Up to wrap to window 2, then Down to wrap back. Press Down again. Verify that window 2 is selected while ZenStart retains focus. Release Command and verify window 2 becomes main within two seconds.
3. Return to ZenStart and reopen the ZenTarget list. Press Shift-Tab. Verify the list closes and ZenStart is selected. Down must keep its single window selected without a badge or list. Tab back to ZenTarget, press Down and then Escape. Release Command and verify the whole panel closed without moving focus.
4. With minimized windows excluded, minimize window 1 before opening the switcher. Verify Down on ZenTarget leaves window 2 selected with no badge. Restore both windows and reopen the list from ZenStart. Minimize the selected fixture window through its Accessibility attribute while Command is held. Release Command. Verify ZenStart retains focus and the selected window stays minimized. Restore both fixtures. ATZ-002 checks the separate grouped fallback.

### ATZ-010 · Assign a letter

1. Record the original ZenTarget rule. Open App Rules → ZenTarget. Choose an unused switcher letter such as T and save. In the ZenStart rule verify the same letter is unavailable, then cancel.
2. With ZenStart in front, hold Command-Tab, select a different app and press the assigned letter. ZenTarget must be selected within one second. Press Down and verify both titles, then Escape and release Command. ZenStart must retain focus.
3. Hold Control and Option and press Tab until ZenStart is selected. Keep **both** modifiers held. Press the assigned letter and verify the highlight moves to ZenTarget within one second. Release Option and confirm the frontmost app, then release Control. Repeat with a different assigned letter. Record the input source and each result.
4. Repeat with Control released before pressing the letter, keeping Option down. Confirm the same destination. While cycling, try a letter with no assignment and confirm the selection stays put. Escape cancels. Open search and type the assigned letter. It must enter the field normally. Set the letter to None, verify the badge disappears, then restore the original rule.

### ATZ-011 · Distinguish matching titles

On a single display, open two disposable windows with the same title in one app. Check that both the expanded list and search show only #1 and #2 beside the titles. Close one and check the number disappears after a rescan. For the multi-display check, open two such windows, one per display. If a second display is unavailable mark only that check BLOCKED. With display filtering off, verify display names in both the expanded list and title search. Move both windows onto one display. After a rescan the next list should distinguish them by number. Close one and confirm the extra label disappears. Cancel with Escape and close only the test windows. Use synthetic titles for evidence.

## 5. Clean up

Dismiss the switcher with Escape before releasing any remaining test modifiers. Reverse fixture-specific rules and exclusions, then restore the original filter, grouping, shortcut and size settings. Click **Finish Fixtures** in ZenStart. Verify ZenStart, ZenTarget and ZenEmpty exit, and verify the shell exits. Restore the original focus if the user has not changed it. If a fixture closed unexpectedly, identify the remaining test processes by their exact bundle IDs under `com.thezensuite.SwitchZen.test.` before closing them.

## 6. Record the result

Use **PASS** for a verified outcome, **FAIL** for a mismatch after valid setup, **BLOCKED** for a missing prerequisite or interrupted observation and **NOT RUN** for a selected case that was skipped. Give a reason for each incomplete case. Continue independent cases when safe. Keep the first failure and every retry, even if a retry passes. Only report an overall pass after every selected case passes and cleanup succeeds.

Save an English report as `<run-folder>/SwitchZen/report.md`. Include the date, scope, macOS version, CPU, running app path, version, build, test commit and both unit results. Record one row per selected case. For a fix, include the failing build, the retested build and the observed difference.

| ID | Result | Valid / attempted | Expected | Observed and evidence | Cleanup |
|---|---|---|---|---|---|
| … | … | … | … | … | … |

When adding a feature or fixing a bug, keep the relevant unit tests and add or update the user flow here. Preserve existing IDs. Include test data, exact steps, observable outcomes, timeouts, invalid attempts, cleanup and a link to related tests. Write repository content in English, including comments, sample data and screenshots.
