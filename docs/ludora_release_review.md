# Ludora release review

Reviewed the Flutter checkout at commit `0955fa4` and the local working changes. The findings below describe the checked-in implementation. **Production configuration and deployed rules were not inspected or changed.** The server and rules fixes take effect only after a coordinated deployment. Both new themes require clients that recognize their IDs.

## 1. Technical audit

### Execution paths

- `lib/main.dart` awaits Firebase initialization with the existing platform options. `MyApp` opens `LudoApp`, whose controller restores the current Firebase user or waits for the initial auth event, then signs in anonymously only when needed. It subscribes to user changes, initializes native Google sign-in, and reads progression configuration and the user profile. The profile stores nickname, dice skin, active room ID and counters. Linking normally retains the UID. On an existing Google credential the native flow prepares a short-lived guest ticket, signs in to the existing account, and asks the backend to finish the merge.
- Lobby actions create or join `games/{code}` transactionally. The five-character code is also the result key. Quick Match queries public, open, unexpired rooms and rechecks the candidate in a transaction. It creates a public two-seat room if no candidate succeeds. Private rooms are reachable by code. Physical seats are 0 and 2 for two players, 0 through 2 for three, and 0 through 3 for four. Host settings reserve occupied human seats and create deterministic bot IDs. The host can start only when the room is full.
- `listenGame` decodes room snapshots into `LudoGame`. The app chooses lobby, profile, waiting room, match, or results from the controller state. Continue reads the user’s active ID and the same room document. Presence and quick chat use RTDB. Session records are removed on disconnect. The takeover decision uses the turn deadline, independently of presence.
- `GameplayFunctions` sends authenticated intents to the existing callable Functions in `europe-west1`. The client schedules automation after presentation, staggered by human seat order. The server validates participant, phase, action ID and version transactionally, resolves the move, and writes the next authoritative snapshot. Legacy lease fields remain readable and are cleared on transitions. Snapshots contain timed descriptors for local dice, movement, capture and finish effects. No animation completion writes gameplay state.
- At finish, the game and result are committed together. Profile history queries result membership ordered by finish time. The server checks an original result, placement and progression configuration, then writes the profile and a per-user claim atomically. Client levels derive from XP thresholds. Default human rewards combine completion, placement and a human-opponent bonus. Bot-only opposition receives 25% by default. Sandbox XP and coins default to zero. Rerolls cost 50, 60 and 70 coins under the default server pricing.

### Findings and disposition

| Severity | Problem and location | Trigger and impact | Safest response and status |
|---|---|---|---|
| CRITICAL | Guest balances were copied with a target-local deduplication check in `functions/src/progression.ts`. | Separate transfer tickets could credit more than one destination, and the original balance remained spendable. | Fixed for new transfers. Require anonymous source and Google sign-in destination, reserve a single destination per source, and move balances and counters in one transaction. See historical caveat in §14. |
| HIGH | Copied results retained reward authority in `progression.ts`. | History copies could be eligible as independent matches, including for opponents. History queries could double-count them. | Reject all merged copies as new reward sources. Index new copies only for the target and skip copies of copies and matches already involving the target. Existing history is retained. |
| HIGH | Ordinary rolls and moves lacked the server deadline check in `game_service.ts`. | A late action could win the race with a delayed timeout request. | Fixed. Check server time inside each normal action transaction using the same expiry rule as rerolls. |
| HIGH | Results were upserted by reusable room code in `game_service.ts`. | Once the old game document disappears, a new match could overwrite history or conflict with an existing claim. | Reserve codes with results in Firestore rules, retry collisions in the creator and use create-only result writes. Check pre-existing collisions before rollout. |
| HIGH | Waiting-room rules allowed inconsistent seats, guest metadata changes and manipulated availability. | Conflicting seats or altered names could block starts, misidentify a participant or hide a room. | Fixed the identified paths. Validate membership, availability, expiry, seat and nickname on join, restrict host metadata edits, prevent departing users changing slot types, and revalidate the layout and bot identities on start. |
| HIGH | Finished-room cleanup could race reward handling or clear a newer room in `ludo_room_mixin.dart` and `ludo_profile_mixin.dart`. | A transient failure could lose the automatic retry path. A stale device could clear another session’s active room. | Coalesce claims, await the receipt, retain the pointer on transient failures and compare the stored room ID in a transaction before clearing. A new match can still replace the single pointer. |
| MEDIUM | Public and sandbox switches used a different save path from the board and seats in `waiting_room.dart`. | A slower earlier save could overwrite a later choice at start. | Fixed. Queue all options through one draft and wait for the matching snapshot before enabling Start. |
| MEDIUM | Lobby callbacks and leave failure handling in `ludo_app.dart` and the room mixin. | Rapid taps could create multiple rooms. A failed leave could drop the local resume state. | Serialize local entry actions, preserve the room on failed departure and avoid silently abandoning a match started during departure. |
| MEDIUM | Stale presence cleanup, automation timers and deferred recovery in the presence, bot and room mixins and game service. | Fast app resume could detach a newer session. Clock changes could leave an early timer unscheduled. A peer recovering a legacy action could leave takeover pending. | Guard by session and generation, remove before cancelling disconnect cleanup, reschedule on clock corrections, cancel recovery/retry timers and complete authenticated pending take-back during recovery. |
| MEDIUM | Auth and profile write errors in the controller, Google mixin and profile screens. | A Google SDK initialization exception blocked guest startup. A failed nickname save appeared successful. A partial account switch could leave old account details visible. | Allow guest loading and later linking retry, check write outcomes, guard stale account callbacks, and refresh the signed-in profile even when history copying fails. |
| MEDIUM | RTDB authorization and chat fallback in `database.rules.json` and the chat mixin. | A signed-in nonmember with a code can read presence/chat and post under their own UID. RTDB errors caused a second write denied by active-room rules. | Removed the invalid write and filter nonmember chat in the UI. **Open** for RTDB privacy. Mirror membership from a trusted source and test revocation before enforcing it. |
| MEDIUM | Full guest history copies in `completeAccountTransferIntent` are outside the balance transaction. | A large account, timeout or lost network response can leave the history partially copied. | **Open**. Use resumable, bounded batches and a durable server completion record. Keep the financial transfer atomic and history retries idempotent. |
| MEDIUM | `GameBoard` used the outer square for taps. | A five-pixel frame displaced touch targets relative to edge cells, most noticeably on small screens. | Subtract the frame origin and use the inner extent. Added edge taps on every theme. |
| LOW | `TurnStatusCard` and presence chip readability. | At 320 logical pixels the active label truncated and the dark green status was hard to read. | Allow a second line inside the existing card and improve foreground contrast. No control, board or navigation relocation. |
| LOW | `docs/firebase_architecture.md` still described client-authored gameplay. | Release decisions could rely on the wrong trust model. | Corrected the authority and chat descriptions and marked historic estimates. |
| OPTIONAL | The previous bot scored the same candidate repeatedly and ignored immediate danger. | A small positional gain could be preferred over escaping a capture. | Score once per legal piece and account for one-roll threats. |
| OPTIONAL | App Check is disabled in `functions/src/index.ts`. | Valid signed-in sessions can still generate unwanted call volume. | Validate providers and observe metrics in staging before considering enforcement. No change to platform setup. |

## 2. Critical and high-priority fixes

The first six rows cover the release priorities. The only new durable coordination record is server-owned `accountTransferSources/{guestUid}`. The existing default deny rule blocks direct client access. A successful new merge credits the Google account and sets the source guest’s transferred XP, coins and reward counters to zero in the same commit. The guest profile, original claims and results remain. No production balances were moved by this work.

## 3. Multiplayer and concurrency

Clients can request a roll, piece ID, paid reroll, pass, start, recovery, timeout, forfeit or take-back. They submit a turn version and an action ID. The server retains up to 16 recent IDs, checks state again on transaction retries and advances versions for game transitions. The reroll additionally binds to the current roll ID. A retry of a finished move may be rejected as already finished. It cannot grant an extra move or a second reward. Forfeited seats stay automated. No client-owned automation lease is required.

The server returns the canonical player order. Bots and disconnected humans use the same validated move path. Intentional local color preferences can produce different color assignments on two devices. The board ID, seat geometry, turn, positions, capture results and ranking remain shared.

Firebase’s [callable authentication](https://firebase.google.com/docs/functions/callable), [transaction retry guidance](https://firebase.google.com/docs/firestore/manage-data/transactions), [server SDK trust boundary](https://firebase.google.com/docs/firestore/security/rules-conditions) and [RTDB disconnect handling](https://firebase.google.com/docs/database/flutter/offline-capabilities) explain why callable authorization, transaction checks and client rules all matter.

## 4. Security and cheating

Ratings refer to the reviewed code and local rules, assuming the matching versions are deployed. “Protected” applies to the specific operation, without implying protection against account theft, collusion or all forms of abuse.

| Area | Before → after | Enforcement and residual exposure |
|---|---|---|
| Choose dice or reroll outcome | Protected → protected | Server RNG. Forced rolls and teleport require the verified sandbox owner and sandbox state. |
| Move illegally or move another player’s piece | Protected → protected | Current human UID, phase, ownership and legal piece are checked. Automation chooses its own piece. |
| Multiple ordinary actions in one phase | Protected → protected | Transaction, expected version, phase and duplicate checks. Legitimate bonus turns remain. |
| Bypass decision deadlines | Exploitable → protected | Late normal rolls and moves now fail even before a timeout request arrives. |
| Overwrite active game state, winners or results | Protected → protected | No direct client writes. Historic result replacement by code reuse was separately fixed. |
| Change another room’s settings or seat data | Partially protected → partially protected | Host-only board and structural changes. Join, leave and preference writes are narrower. Hosts still control allowed waiting-room settings and metadata validation is not exhaustive. |
| Start as a non-host | Protected → protected | Participant and host checks precede seat validation. |
| Manipulate automation leases or bot actions | Protected → protected | Legacy lease data confers no authority. Authenticated participants can trigger eligible automation early in its visual presentation, without choosing its outcome. |
| Fabricate results or replay original claims | Protected → protected | Server-created canonical result, membership, placement, atomic claim per UID and match. |
| Mint rewards from merge copies | Exploitable → protected | New and old merged results cannot mint new rewards. Previously credited amounts remain untouched. |
| Direct XP, coin, counter or reroll-price edits | Protected → protected | Rules protect profile balances. Server debit, price and usage are transactional. |
| Duplicate progression by transfer | Exploitable → protected for new transfers | Provider checks, source reservation, transactional debit and credit. Historical transfers require reconciliation. |
| Impersonate another UID | Protected → protected | Firebase identity is authoritative. Display names remain nonunique and self-selected. |
| Reconnect and regain control | Partially protected → protected for seat ownership | A caller can reclaim only their own eligible seat. Forfeits remain permanent. No proof of a physical disconnect is required to request eligible take-back. |
| Private waiting-room discovery and RTDB chat/presence | Partially protected → partially protected | Private rooms are excluded from public lists. Possession of a code is the invitation. RTDB authenticates senders but does not check membership. |
| Farming legitimate games or using multiple accounts | Partially protected → partially protected | Server pricing and AI reward reduction apply. Multiple real or automated accounts, forfeits and collusion are policy concerns. No new penalty was imposed. |

## 5. Gameplay and AI

The Dart preview and TypeScript authority agree on six to enter, a 52-position track, home positions 0–4 and the exact goal at 5. A piece at relative 51 moves into home position 0 on a one. Start offsets are 11, 24, 37 and 50. All starts and eight additional marked cells are protected. Capturing on an unsafe cell returns every opposing piece there to base. A six, capture or goal grants a bonus turn unless the player just finished. Ludora also retains the turn on an unusable six. There is no three-sixes penalty or blockade rule. These are consistent house rules, so they were preserved. A player finishes after all four pieces reach goal, finished seats are skipped, and the final remaining seat receives last place.

Roll and move decisions have separate 30-second clocks. An affordable no-move reroll can hold the decision for three seconds after the 800 ms roll presentation. A paid reroll preserves the decision clock. Ordinary timeout takeover and the shorter no-move pass are separate conditions.

The server bot still prioritizes scoring a goal, a capture, home entry, bringing a piece out, safety and progress. It now builds two sets for occupied and threatened track cells, stopping at each opponent’s home entrance. At most 12 opposing pieces × 6 possible steps are examined, followed by at most four candidate scores. It rewards leaving danger and discounts exposed destinations. Tied best choices remain random. There is no tree search, extra database read or theme-specific move strategy.

## 6. Board architecture

`LudoBoardThemeResolver.availableThemes` provides selection order, names and case-insensitive lookup. `boardPainter` now dispatches both the waiting-room miniature and the live static surface. `OrnamentalStyle` supplies the two new palettes and decorative callbacks. The renderer clips decorative work to each base, uses game safe indices and start offsets, and draws lanes and goals from the shared geometry. Static paint stays inside the existing repaint boundary. Changes to style, geometry, seats or colors invalidate it.

To add a related skin, add its stable registry entry, palette and decoration callback, wire the painter and music choice and extend the label and rendering tests. Keep the existing geometry and rule vectors. An unknown ID still falls back to Classic. Clients predating a new theme will show that fallback, so coordinate the client rollout before public selection.

## 7. Existing boards preserved

| ID | Name | Readability review |
|---|---|---|
| `classic` | Classic | Original white grid, colored bases, safe markers and crowns preserved. Test-renderer font coverage for the emoji markers was incomplete. Verify them on Android. |
| `auroraCircuit` | Aurora Circuit | Original dark tracks, luminous safe stations, lanes and central core preserved. |
| `solarisTemple` | Solaris Temple | Original pale stone tracks, sun discs and center preserved. |
| `nusantara` | Nusantara | Original Indonesian artwork, rosettes, paths and center medallion preserved. |

All existing static painter files, the geometry, mapper, dynamic pieces, dice painter, glow and animation rules are unchanged. The selector still scrolls horizontally. The lobby, resume card and history resolve names from the same registry.

## 8. Blossom Garden

`blossomGarden` uses blush and ivory flowers, gold stems, layered leaves and cream path tiles. The four seat colors remain visible on nest rings, outlined starts, home arrows and goal wedges. Safe stars are vector shapes. No fonts, downloaded artwork or new music assets are needed.

## 9. Christmas

`christmas` uses cold blue-white tiles, deep evergreen bases, garlands, warm lights, red and gold baubles, snowflakes and snowbanks. The lights are static. Both additions use the existing Classic music, following the Nusantara fallback. The host stores a single board ID in the room. Starting, reconnecting and final results retain it.

## 10. Unicode

A UTF-8 scan of the working source, tests, rules, configuration and documentation found no malformed text or requested mojibake patterns. Binary assets were excluded. Existing working emoji and Unicode escapes were preserved. Missing glyphs in a test font are separate from damaged source encoding.

## 11. Performance

- The game snapshot remains event-driven. Session presence uses RTDB, with no periodic Firestore presence heartbeat. An idle waiting host refreshes the 12-minute lease every five minutes. Quick Match still requests at most five indexed candidates or 20 during missing-index fallback. History requests 30 by default or up to 100 for fallback. The profile screen caches the history future.
- The one-second clock updates a value notifier. Movement uses a demand-driven ticker and dice playback uses the server descriptor. Static artwork does not repaint on selection pulses. The turn card keeps its existing pulse child. No permanent theme animation was added.
- Fewer redundant nickname writes, no rewriting the dice preference on profile load, no active-document chat fallback writes, coalesced finish claims, one settings queue and bounded bot evaluation reduce avoidable work. The guarded active-pointer clear costs one read. Room creation checks historic result existence. The source transfer reservation adds a read and a one-time write. These are structural trade-offs, without measured production billing or frame-time claims.

## 12. Files modified

| Area | Paths |
|---|---|
| Authority | `firestore.rules`, `functions/src/auth.ts`, `functions/src/index.ts`, `functions/src/game_service.ts`, `functions/src/progression.ts` |
| Backend tests | `functions/test/auth.test.ts`, `functions/test/firestore.rules.test.ts`, `functions/test/game_service.test.ts` |
| Flutter controller | `lib/controllers/ludo_controller.dart` and under `lib/controllers/mixins/` the files `ludo_bot_mixin.dart`, `ludo_chat_mixin.dart`, `ludo_google_auth_mixin.dart`, `ludo_presence_mixin.dart`, `ludo_profile_mixin.dart`, `ludo_progression_mixin.dart`, `ludo_room_mixin.dart` |
| Lobby and profile callbacks | `lib/screens/ludo_app.dart`, `lib/screens/profile_screen.dart` |
| Theme and sound | `lib/game/ludo_board_theme.dart`, `lib/audio/audio_catalog.dart` |
| Rendering and settings under `lib/components/` | `game_board.dart`, `painters/board_painters.dart`, `painters/ornamental_board_painter.dart` (new), `waiting_room.dart`, `waiting_room/board_style_selector.dart`, `game/player_presence_bar.dart`, `game_controls/turn_status_card.dart` |
| Flutter tests | `test/ludo_board_theme_test.dart`, `test/board_play_test.dart` (new), `test/match_settlement_test.dart` (new) |
| Documentation | `docs/firebase_architecture.md`, `docs/ludora_release_review.md` (new) |

Firebase identity, Android package, signing files, Google Play settings, CI workflows, dependencies and the original board assets were left alone.

## 13. Checks performed

| Check | Result |
|---|---|
| Dart formatting and Flutter analysis | All 22 changed Dart files checked. No analyzer issues. Analyzer configuration unchanged. |
| `flutter test --no-pub` | 177 passed, including 12 added tests. |
| Backend ESLint, TypeScript build and unit tests | Passed, 7 tests. |
| Firestore emulator and gameplay service | 39 passed against `demo-ludora`. Local port 18371 replaced busy 8080 for this run only. Negative authorization cases produced expected denials. No rule-expression-limit failures on the final run. |
| Portrait widget tests | All six themes with two and four players at 320×568 and three players at 390×844, restored through model serialization. Checked square board, edge tap dispatch, active turn and die. Also tested preview selection and repaint conditions. |
| Visual checks | Rendered each board at 600×600 and the actual game widget at 320×568 with test players. Inspected starts, nests, lanes, selection and goals. Re-rendered after contrast and label corrections. These are local Flutter renders, without physical device insets or production font guarantees. |
| Android release | `flutter build apk --release --no-pub` succeeded. Android SDK `apksigner verify` passed with one v2 signer. `aapt` confirmed the existing app label, package, INTERNET permission, minimum SDK 24 and target SDK 36. Local version 1.0.0+1 is a test build, not a Play release number. |
| Diff review | Reviewed changes, checked added files, scanned text and ran `git diff --check`. No deployment, installation, signing configuration change or release upload. |

## 14. Remaining risks

- **HIGH, deployment.** The rules and callables only protect the running app if deployed together. Verify the actual Firebase rules, Functions region, indexes, Google provider, RTDB and supported client versions in staging. Old clients fall back to Classic for unknown IDs.
- **HIGH, historical data.** Existing merge receipts predate the new source reservation. Reconcile previous transfer records and duplicate credits before enabling the new transfer path. Look for active rooms already sharing a historic result code. The create-only result write deliberately fails closed on such a collision. No retroactive migration, deletion or balance correction was performed.
- **MEDIUM, connectivity and progression.** All clients offline means no caller drives automation until someone reconnects. A device going offline during a claim retains its pointer on transient failure, but replacing the single active ID or losing the guest session can still strand a claim. A lost success response may require reloading balances. A failed transfer after the account switch can still require support to reconcile history. Web popup conflicts do not have the full native credential merge flow.
- **MEDIUM, room access and abuse.** A code is sufficient for a signed-in user to read a waiting room. RTDB does not enforce room membership. Creating many games and human-account farming remain possible. A guest with no working authentication or unavailable Firebase configuration may need a restart. No live abuse, service cost or production failure rate was measured.
- **LOW, Android.** The release build warned about the Kotlin Gradle Plugin used by `cloud_functions`, `firebase_auth`, `firebase_core` and `firebase_database`. Review compatible versions before upgrading Flutter. Verify physical safe areas, font scaling, selection near corners, legacy star/crown glyphs and contrast on actual devices. No hardware session, online Google login, production Firebase match or RTDB emulator run was performed.

## 15. Recommended release sequence

1. Reconcile historic transfers and room IDs, review current service configuration and verify rollback options. Use staging accounts and data.
2. Run the checklist below with matching server, rules and client versions. Include concurrent clients, network interruptions, and at least one lower-end Android phone.
3. Coordinate the Functions, rules and compatible client rollout. Check denied writes, timeout latency, claim failures and client versions before exposing the new themes broadly.
4. Prioritize membership-based RTDB rules and resumable account history transfers. Consider a durable reward retry queue, App Check and abuse monitoring using measured production needs.

## Manual acceptance checklist

These boxes record manual work still to perform. Automated tests are reported separately above.

### Identity and persistence

- [ ] Start with fresh app data on a staging device. Confirm one anonymous UID and a guest profile.
- [ ] Save a nickname and dice preference, restart twice, and confirm UID, profile, nickname, skin and balances persist.
- [ ] Link an unused Google account. Verify the same profile and history after a restart. Cancel a second sign-in attempt and confirm no progress changed.
- [ ] Use a separate guest and an existing Google account. Verify one confirmed transfer, no duplicated history or balance, and the new account’s nickname. Interrupt the network during the merge and inspect recovery.
- [ ] Sign out to a new guest. Confirm old nickname, currency and history are absent. Try to switch accounts while a game is active.

### Rooms and synchronization

- [ ] Create a public room, join by code, leave and rejoin. Confirm occupied seats, open seats, colors, names and dice skins on both devices.
- [ ] Create a private room. Check it is absent from Quick Match and a valid code still works. Check invalid, full, expired and already-started rooms.
- [ ] Run Quick Match with an available room and with none. Double-tap entry and race two peers for the last slot. Only one should get that slot.
- [ ] Rapidly change board, visibility and seat count. Ensure the final combination persists and Start waits for synchronization. Confirm guests cannot start or alter host settings.
- [ ] Play a two-player match with opposite seats, a three-player match with one inactive seat, and a four-player match. Include a human plus AI game and a mixed room.
- [ ] Test two users preferring the same color. Each device should show four distinguishable seat colors and matching logical positions.

### Connectivity, clocks and gameplay

- [ ] Disconnect and reconnect before timeout. Background and resume repeatedly, then close one of two sessions. Confirm the remaining session stays online and chat still works.
- [ ] Allow the roll and move deadlines to expire separately. Confirm one AI action, no late human move and no duplicated turn. Reconnect, take control back and verify the timer.
- [ ] Leave temporarily and resume after an app restart. Forfeit on a different run and confirm AI control cannot be reclaimed.
- [ ] Roll a six to enter. Check bonus turns for a six, capture and goal, including an unusable six. Verify the no-move reroll window, charge, limits and pass.
- [ ] Capture one piece and a stack. Check all protected starts and marked safe spaces. Confirm capture feedback matches the committed result.
- [ ] Cross the home entrance, reject an overshoot and land exactly at goal. Finish all four pieces, skip the finished player, finish the match and verify the final player’s rank.
- [ ] Replay the final snapshot after reconnect. Confirm one XP reward, one coin reward, correct level and one history row with the saved board, ordering and duration. Compare a bot-only opponent, a human opponent and an owner sandbox match.

### Board and device review

For each board, compare the room preview, both players’ live screens, resumed game and history. Check all four colors, safe cells, home arrows or lanes, center goals, stacked pieces, possible-move glows, active identity, timer and die. Test edge taps, reduced motion, small portrait phones, physical status/navigation bars and enlarged text. Check that artwork stays outside playable cells and no controls clip or overflow.

- [ ] Classic, including existing star and crown fonts
- [ ] Aurora Circuit
- [ ] Solaris Temple
- [ ] Nusantara
- [ ] Blossom Garden
- [ ] Christmas
