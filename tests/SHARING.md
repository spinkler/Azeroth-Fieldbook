# Point-funded sharing: implementation and live checkpoint

## Bestiary comparison and bulk exchange

Comparison is a session between two full character names on the existing
version-checked whisper transport. An invitation grants catalogue access.
Each catalogue contains the creature identity, shareable basics and eligible
traits, rank multiplier and a fingerprint of available Beast Lore. Both
players compute incoming differences against their own journal, including
locked basics, held rumours and equivalent ability spell IDs. Received
unverified rumours stay out of the outgoing catalogue.

Either player can propose a selection in both directions. Selection and
approval are bound to the peer and session. Each sender validates the selected
facts and price, then runs the existing reservation, commit and receipt path
for each report. A tagged preflight binds the next incoming report to the
approved creature and contents. Free Lore goes first so its basic information
can qualify for the known-basic waiver. Each side needs enough available
knowledge for the highest reservation encountered after preceding charges.
Comparisons and unstarted selections are temporary. Paid transactions retain
their ordinary receipt, retry and history behaviour across reloads.

The portrait action uses the target unit and rechecks its full name when
clicked. Blizzard's target frame supplies the player, party and raid-player
menu tags. [Forever target-frame menu source](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UnitFrame/Mainline/TargetFrame.lua#L574-L625)

On 2026-11-24 the operator confirmed a live comparison with Erna Lionguard.
The completion screen showed four reports sent for 8 knowledge and one received
with a 1-knowledge sender cost. Both Beast Lore counts were zero. The operator
reported that the catalogue transfer was extremely slow.

### Transfer timing

The original queue waited a full second after every whisper. Updated peers
negotiate byte-based pacing and optional native Deflate/Base64 during the
invitation. Catalogues, quotes, selections and tagged reports use compression
only when the result saves at least one packet. The wire format bounds each
compressed block and checks its decoded length against a 4,096-byte block size
and the original payload limit. The decoded catalogue or report still goes
through its usual validation. [Forever encoding API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncodingUtilDocumentation.lua)

The comparison queue budgets 800 bytes/second per sender, including the whisper
prefix, envelope and a 40-byte overhead estimate. Short replies can go out
100 ms apart. A native throttle halves the rate down to 200 bytes/second and
schedules the existing bounded retry. Successful sends gradually restore the
budget. Ordinary sharing and the original same-version comparison handshake
keep their one-packet-per-second pace. Paid retries use the original stored
report. The initial budget follows the maintained library's published defaults.
[ChatThrottleLib source](https://github.com/WoWUIDev/Ace3/blob/master/AceComm-3.0/ChatThrottleLib.lua)

`test_comparison_transport.py` drives two addon instances through the native
whisper adapter and frame callbacks in Lua 5.1. The timed fixture uses 500 and
497 entries with 496 in common, 50 ms one-way latency, 50 ms frames, immediate
human approvals and a standard Deflate/Base64 stand-in. Catalogue timing starts
at invitation acceptance and includes both sets of quotes. Exchange timing starts
at the second approval and includes all receipts for four reports sent and one
received. Bytes count message text from both players, including its envelope.

| Transport | Time to select | Catalogue whispers | Catalogue bytes | Five-report exchange |
| --- | ---: | ---: | ---: | ---: |
| Original | 235.75 s | 472 | 98,812 | 15.45 s |
| Byte pacing | 83.25 s | 472 | 98,812 | 2.70 s |
| Byte pacing and compression | 25.00 s | 141 | 28,729 | 2.65 s |

The five short reports used 31 whispers in each run. Separate cases exercise
multi-packet paid reports and Beast Lore, native throttle retries, batches
exceeding 180 packets per minute, original peers and paid recovery after
reload. `test_bestiary_comparison.py` covers both window entry points and
exchange pricing. In-game timings for the optimized transport, portrait-menu
behaviour, text scaling and two-player Beast Lore delivery still need live checks.

## Recipient directory and appearance — 2026-11-16

Share now includes **Save name**, **Names & history** and a last-report summary
for the captured creature and entered recipient. The directory has Saved names,
Recent names and Sent history tabs; selecting **Use name** only fills the field.
Saved names require explicit action, retain full surnames and use the existing
recipient normalization/self-offer validation. Removal preserves report history.

The focused Recipient character field also accepts Shift-clicked chat names.
The initial insertion-helper-only implementation failed the operator's live
check on 2026-11-16. Player-link left-clicks now enter through a narrow
`SetItemRef` wrapper before native chat processing can bypass the insertion
helper or change focus. A valid Shift-click into the focused recipient consumes
that click; every other case delegates with the original arguments and return
values. Secure post-hooks on `ChatFrameUtil.InsertLink` and the legacy
`ChatEdit_InsertLink` remain for callers that insert names directly.
Only visible, enabled, focused recipient fields outside an active transfer are
updated. Plain full names and player hyperlinks use the existing name parser;
player links use their character identity, never their decorated display label.
Other links and unreadable values are ignored. Selecting a name neither sends
an offer nor saves a contact. The field tooltip explains the interaction.
The entry points were checked against the
[Forever chat link dispatch](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrame.lua),
[item-reference handler](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/ItemRef.lua)
and [chat insertion implementation](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua).
The regression test dispatches raw player-link clicks through a native-handler
stand-in that clears focus and never calls InsertLink. Live acceptance of the
revised route remains pending.

The character's existing sharing store retains up to 50 saved names, 20 recent
recipients and 100 report attempts. Recent names are deduplicated without case
or extra-space distinctions. History has one row per transaction with creation
time, recipient, creature, rumour count/report kind, outcome and actual spent
knowledge. Acknowledgements mark delivery; acceptance alone does not. Reloads
and retries update the same row, including discounted/free costs and uncertain
delivery. The last pre-update outgoing transaction seeds history on upgrade;
older Event log entries are not replayed. Bestiary resets clear the directory
and history, including when account tracking is active; the preserved Event log
cannot repopulate them. Live transfer accounting and protocols are unchanged.

The composer, recipient directory and incoming report use the book's light tint
and dark-mode desaturation/dimming at every UI background brightness setting.
Appearance is applied during construction and refreshed while windows are open.
Recipient rows scroll, wrap long names and reports, and disable reuse while a
transfer is active. The composer and directory footer grow to fit wrapped text.

Automated checks: `test_sharing.py`, `test_sharing_directory.py` and
`test_sharing_ui.py` cover names, persistence, caps, character isolation,
outcomes, retries, discounted costs, resets, recipient controls, dynamic layout
and light/dark brightness combinations. These are simulated widgets/transports;
in-game visual acceptance remains pending:

- [ ] Change dark mode and UI background brightness with Share, Names & history
  and an incoming report open; compare their parchment with the main book.
- [ ] Save, reuse and remove full names; confirm persistence after `/reload`.
- [ ] Click Recipient character, then Shift-click a chat name; check surname
  preservation, replacing existing text, and no field changes when unfocused,
  closed or sending. Confirm ordinary chat and item/spell links still work.
- [ ] Inspect confirmed, declined, failed and uncertain reports; retry an
  uncertain delivery and confirm its entry updates without another charge.
- [ ] Inspect long names, wrapped report details and scrolling at small/large
  UI and text scales; ensure footers remain accessible.

## Current verification — Beast Lore update 2026-10-11

On 2026-09-27, the operator confirmed that the Forever SavedVariables bug is fixed and data
and settings persist across reloads/logins. Persistence is no longer blocked.
Existing in-session sharing, receipt and attribution results remain confirmed.
The detailed scenarios below are retained as a regression checklist, not a claim
that each network interruption/faction/throttle case has a recorded live pass.
On 2026-10-11, the author confirmed live Beast Lore capture and persistence
between sessions, with matching native-tooltip and Fieldbook screenshots.
**Two-player Beast Lore delivery remains unverified in the live client**,
including offer/receipt, attribution, zero cost, personal/shared precedence and
interruption recovery. The capture/persistence confirmation and normal sharing
results do not establish that delivery path. See [BEAST_LORE.md](BEAST_LORE.md)
for the evidence and suspected client limitation on exposed tooltip fields.
See [VERIFICATION.md](VERIFICATION.md) for the current release record.

## Historical development baseline

Development baseline: clean `main`, `f33e392`, TOC 0.8.3 / interface 16001.
Release version: 0.9.11 Beta, including account-wide tracking and the separate Rumours review window,
updated kill thresholds and Index toggle after the operator-designated 0.9.0 sharing
milestone. The operator requires an increment
of the last version component for each completed local change set. No commit,
push or release has been performed for this implementation.

## Inspection and transport decision

Previously, `GetTotals()` summed one point per visible entry, saved discovery
progress, and derived kill rewards. `Ensure()` created a discovery-credited
entry. The Share button was disabled. Creature Notes already had an independent
notes editor, pinning, target following and scale support, but returned early
when refreshing the same entry.

Research checked the **forever** branch on 2026-09-25, rather than assuming Retail
or an older Classic API. Relevant primary implementation references:

- [Forever ChatInfo API and CHAT_MSG_ADDON payload](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua)
- [Forever chat result enums](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatConstantsDocumentation.lua)
- [Forever restriction APIs](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua)
- [Forever restriction constants](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RestrictedActionsConstantsDocumentation.lua)
- [Forever UnitFullName returns](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
- [AceComm API](https://www.wowace.com/projects/ace3/pages/api/ace-comm-3-0),
  [maintained AceComm implementation](https://github.com/WoWUIDev/Ace3/blob/master/AceComm-3.0/AceComm-3.0.lua),
  [ChatThrottleLib implementation](https://github.com/WoWUIDev/Ace3/blob/master/AceComm-3.0/ChatThrottleLib.lua)

The Forever docs describe targeted addon messages, sender/target event fields,
and **enum** registration/send results. Registration accepts only `Success` (0)
or `DuplicatePrefix` (1); sending accepts only `Success` (0). Failure enums include
throttling, chat lockdown and offline targets. Secret arguments are prohibited
for sending. The code checks readability before interpreting return values or
messages, and blocks combat plus `Enum.AddOnRestrictionType.Chat`, including its
activating state. Restrictions remain authoritative even when the player is out
of combat.

| Option | Decision |
| --- | --- |
| Native targeted WHISPER | Implemented: explicit recipient, small bounded reports, enum-aware failure handling. |
| AceComm / ChatThrottleLib | Useful general chunking/throttling; the maintained implementation uses a 255-byte payload ceiling. It still requires application consent, bounds, receipts and economy logic. Native transport keeps this narrow feature dependency-free. |
| Group/guild channels | Rejected: expose the report to unrelated recipients and change the single-recipient design. |
| Battle.net/logged/visible chat | No concrete benefit for character-bound reports; no account identifiers or visible payload traffic. |
| Encoded copy/paste | Investigated but deferred: unauthenticated author claims and charge-on-export semantics would add a second delivery path before native testing establishes a need. No reusable export exists. |

The API documentation does **not** establish Forever's live WHISPER eligibility
for every relationship, faction or instance, nor server throttle rates.
The library ceiling is a conservative implementation reference, not a live
Forever measurement. All packets stay within 240 bytes. Ordinary sharing sends
one packet per second, and negotiated comparison traffic uses the byte budget
above. A throttled packet has at most three attempts. An unavailable
receiver has a useful timeout but may be offline, disabled, restricted, on an
older addon, or unreachable under server whisper rules. No claim of cross-faction
support is made. First verify two same-faction players; record group and ungrouped
results separately.

Character identity is realm-free and retains surnames, including spaces,
apostrophes, hyphens and localized letters. The native adapter reads both values
from `UnitNameUnmodified("player")` (or `UnitName` when the unmodified API is
unavailable) and joins them with `NameUtil.GetFullNameWithoutRealm`, following
[Forever's Camelot NameUtil](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_FrameXMLUtil/Camelot/NameUtil.lua).
The shared generated API docs still label the second return as a server; this
previously led the addon to discard the surname. A live rejection addressed to
**Peww Pewz** while the adapter reported **Peww** exposed that error on 2026-09-26.
Do not infer surnames from incoming payloads or weaken matching to first names.
Unavailable/restricted name parts leave sharing unavailable until they can be
read. Received attribution uses the actual sender's complete name. Identity and
registration refresh on login, entering the world, leaving combat and player
name updates. Simulated native-adapter tests now exchange reports in both
directions between split-name Erna Lionguard and Peww Pewz; live confirmation
of the correction is still required.

Compatibility requires sharing protocol **4**, literal report schema **1**, and
the **same installed addon version** on both clients (from the current TOC). The native
adapter reads `C_AddOns.GetAddOnMetadata(addonName, "Version")`; an unavailable or
unreadable version disables sharing. `H` and `R` carry a bounded literal version
string. Both ends check it before sending/staging report data, and a mismatch
identifies both versions when available and releases a new offer's reservation.
Replies must still come from the expected recipient and transaction.

Older development protocols may reply with incompatibility or ignore the newer
handshake and time out without spending. Released 0.8.3 does not implement this
prefix and will time out. Paid retries also recheck versions. Their original
schema-1 data and historical cost remain intact after both clients update; a
mismatch keeps an already-paid transaction unknown, without refund or another
charge. Pricing is **1 point for new basics plus 1 point per selected rumour**, with
the basic point waived when the recipient already knows the reported basics.
There is no two-rumour selection cap. The maximum estimate is reserved until
acceptance; the final charge and waiver survive retries without repricing.

## Transaction lifecycle

1. Composer captures the basic report and eligible local traits. It costs nothing.
2. Send validates the frozen allowlisted report and recipient, checks funds and
   reserves 1 point plus the selected rumour count. Only one outgoing transaction
   is active per character.
3. `H`/`R` exchange installed addon versions during compatibility preflight
   (20-second deadline). Only WHISPER is used. `I` rejects incompatibility and
   includes the receiver's addon version when supported. `O` chunks carry the validated offer for
   **preview only**; they cannot import it. Offer staging expires after 180 seconds.
4. Recipient previews actual sender, NPC ID, basics, all selected unverified claims,
   conflicts and new-information status. `D` declines; closing a pending offer
   declines too. `X` cancels an uncommitted outgoing offer. No recipient points move.
5. Accept rechecks the recipient's current basics and saves the full validated
   incoming report, explicit consent and basic cost before sending `A` with a
   literal `0` (already known) or `1` (new basics). The sender atomically turns its
   reservation into the final spending **once**, releasing the waived point,
   records the committed decision, and queues `C` to authorize import. A timeout,
   cancellation, API failure or reload before this decision releases the reservation.
6. Only an accepted matching `C` can import. The receiver revalidates identity,
   capacity and schema before any journal mutation, then saves a receipt and sends
   `K`. `K` from the expected recipient and transaction completes the sender's UI.
7. A failed/missing acknowledgement after commit leaves **unknown** delivery,
   with spending retained. This includes a recipient disappearing after accepting.
   Retry sends a version-bearing `H` for the same ID. After version validation,
   a saved receipt returns `K`; saved consent returns `A` and the same `C` is
   resent; missing state returns a version-bearing `R`, prompting a fresh offer
   and explicit acceptance of the **same paid** report.
   There is no automatic refund or new transaction after an ambiguous delivery.

There are at most three user-requested reconciliation attempts within 24 hours
of creation. Requests and replies must match the actual expected character,
channel and transaction. Retry exhaustion/age permits **Close unresolved report**;
the cost stays spent. New reports are separately paid. Normal reload cancels an
uncommitted sender reservation, preserves accepted receiver consent, and restores
a committed sender as unknown. There is no automated retry loop.

This is a local addon protocol, not distributed exactly-once accounting.
SavedVariables save on normal reload/logout, not after each Lua assignment. A
client crash, restored backup, deleted SavedVariables, full reset or modified
client can lose one side's state; acknowledgement cannot guarantee that the
other client has flushed its save to disk. A refund after an uncertain commit
could authorize free deliveries, so none is automatic. Recipient binding and
sender attribution are not cryptographic truth or anti-cheat guarantees.

## Storage, validation and reward accounting

- `bestiary.points` version 1 holds earned/spent totals, reservations and durable
  per-NPC discovery/level/zone/kill-milestone credit. The one-time migration uses
  the previous derived total and its legacy endpoint logic. No intervening levels
  are invented. Previously deleted legacy records cannot be reconstructed.
- Legacy rewards were first creature 1, subsequent new level/zone 1, silver at
  2 kills +1 and gold at 25 kills +2. Existing credit is retained. Current rewards
  are first kill +1, silver at 25 kills +1, gold at 50 kills +2 and crown at 100
  kills +3, with rank multipliers; discovery, levels and zones award no knowledge.
  Spending cannot change the display entry's kills/stars. A short per-creature
  death-GUID history also prevents repeat corpse events across normal reloads.
- Imports create a display container through `Ensure(id, true)` with no personal
  credit. Importing `sharedReports` and `rumours` does not write personal
  abilities/traits, ID Logs or tooltips. Explicitly verifying a rumour adds a normal
  confirmed ability or trait without discovery credit; locked entries must first
  be unlocked. Later personal observations credit their
  own levels/zones, even when a report already includes them. Entry deletion
  retains the durable ledger and recent receipts. Full Reset Bestiary and the
  existing confirmed `/fieldbook wipe` deliberately clear all of this state and
  queued transfers; the reset interaction itself is unchanged.
- Local identity/type conflicts are preserved; shared basics remain separate.
  Unlocked display summaries can combine level/location coverage and label shared
  sources. Locking captures the display basics, including for an imported-only
  entry, so later reports cannot change its locked metadata.
- Rumour candidates are individual pending/confirmed ability names, including
  manual abilities, or existing offense/resistance school, school/effect immunity and behaviour
  toggles. Each ability contributes only its name and optional spell identifier;
  neither its many effect tags nor freeform note is a selection. ID-log-only
  spells, rejected abilities, sentence-bundled names and unverified received rumours
  are excluded. Explicitly verified journal records become normal sharing candidates.
- Report encoding uses fixed-order length-prefixed literal fields with strict types
  and key allowlists. The comparison transport can compress those fields on the wire.
  The report parser rejects trailing fields and never evaluates Lua. NPC IDs
  are integer 1–10,000,000; known levels are 1–255 in ordered pairs. Names, types,
  locations and claims are bounded; control codes and WoW `|` markup are rejected.
  Incompatible schemas, malformed arrays and duplicate claims are rejected on the
  receiver too. Claim counts are bounded by the available payload bytes when parsing.
- There is no per-report rumour quota. An ordinary report can use 2,048 bytes
  with eight locations. Beast Lore can use 8,192 bytes. Each whisper is at most
  240 bytes, with up to 180 bytes of payload per chunk. An uncompressed report
  takes up to twelve chunks for ordinary data or 46 for Beast Lore. Missing chunks expire;
  duplicates and ordering are handled; conflicting duplicate chunks reject the
  entire offer. Unsolicited chunks/commits cannot populate the journal.
- Limits: 64 queued packets, three staged/accepted incoming transfers, eight new
  ordinary preflights per minute, fifteen seconds between new ordinary preflights from one source,
  180 incoming protocol packets per minute for ordinary traffic. Packets bound
  to the negotiated comparison have their own allowance of 640 per minute.
  Accepted consent expires at the
  report's 24-hour limit. Receipts are capped at 512 and retained for 48 hours;
  new imports fail closed when recent receipt storage is full.
- At most 500 creatures with shared records; sixteen basic reports and 32 rumour
  records per creature, including rejection/resolution history. Active same-source
  duplicates stay suppressed. A new transaction can reactivate a rejected claim,
  reusing that source's slot and marking it Previously rejected. Duplicate delivery
  of the rejected transaction does not reactivate it. Rejection history is checked
  across senders, including old dismissed records and rejected personal abilities.
- A green tick in the Rumours panel confirms an ability in place or uses
  the standard trait setter. Existing notes/effects and tooltip opt-outs survive.
  The manual ability path, ability confirmation and all four trait setters resolve
  matching rumours from every source. Matching uses normalized names or equal
  ability spell IDs. Known personal facts do not create new rumour rows. Review
  does not grant points, mark personal discovery, or automatically lock an entry.

## Automated verification

Run every `tests/test_*.py` with Python and `lupa.lua51`; the existing local
`.codex-test-deps` path is supported by the tests. No extra runtime dependency is
packaged. `.pkgmeta` continues to exclude tests, and TOC loads sharing and the
Rumours window before the main book.

`test_sharing.py` covers pricing, malicious schemas, migration, spending/reloads,
imports with zero credit, subsequent personal discovery, deletion cycles, kill
rewards, local/locked merges, attribution, deduplication, receiver consent,
offline/incompatible receivers, packet/API failures, duplicates, interruptions,
retry reconciliation, bounded queues/storage and reset. `test_sharing_ui.py`
covers actual enum meanings via a mock native adapter, secret/error results,
combat/chat gates, the Share button, captured selection, per-rumour costs, selection
beyond two rumours, insufficient funds for larger reports, old-protocol rejection,
TOC metadata/version display, mismatched/malformed/missing addon versions,
spoofed version replies and rechecking versions without repricing paid retries,
acceptance UI, repeat-rejection warnings and the separate Rumours toggle, including
verification/rejection controls, locked entries, bounded scrolling, scale and
refresh without replacing Creature Notes editor input. `test_rumours.py` covers
all review paths, matching manual records, preserved private fields, no discovery
credit, source-independent rejection history, simulated reloads and storage bounds.
The existing regression scripts remain part of the check.

## Live result — receipt confirmed, 2026-09-25

These screenshots were recorded under the original two-rumour cap and pricing.
They establish the delivery/import path; the new per-rumour pricing and selections
above two still need a live check. Two rumours now cost 3 points including basics.

The operator confirmed receipt and supplied a sender-side screenshot showing:

- Forest Lurker (#1195), Beast, level 11, Loch Modan, sent to **Erna Lionguard**.
- Two selected rumours: **Hostile** and **Uses Nature magic**.
- Status: **Receipt acknowledged by Erna Lionguard. Spent 2 points.**
- Earned 6, spent 2, available 4, reserved 0.
- The surname retained without a realm suffix, two-column choices, and no
  trailing periods on the visible rumour labels.

This confirms native delivery and acknowledgement for this two-rumour report.

The operator then supplied receiving-side screenshots for a report from
**Erna Lionguard**:

- The offer preview identifies Large Crag Boar (#1126), Beast, levels 6–7,
  Dun Morogh, and the sender's full name.
- **Casts Rushing Charge** and **Melee** are presented as two unverified rumours,
  each attributed to Erna Lionguard, with explicit Accept — free / Decline controls.
- After import, the screenshot shows the reported basic details and **Shared basics •
  not personally encountered**. Kills remain 0 and Recorded abilities is empty.
  Current builds name the sender with **Shared by**; hovering lists every source
  and the personal-encounter status.
- Creature Notes shows both rumours as **Unverified**, each with the sender's
  full name, plus a separately attributed basic report. Notes and Rumours are
  both expanded in the screenshot.
- The book displays 6 earned points. These screenshots do not provide a paired
  before/after receiving balance check.

This additionally confirms the offer preview, imported basic information,
recipient-side attribution, and separation from recorded abilities for this case.
Reload persistence, group/faction relationship, and interruption handling remain
part of the acceptance checks below.

**Historical blocker, resolved 2026-09-27:** the operator reported a Forever
SavedVariables bug on 2026-09-25, then confirmed that it was fixed and data/settings
were saving correctly. Earlier deferrals no longer apply. Simulated transaction
recovery tests and in-session live delivery remain useful independent evidence.

## Two-player regression checklist

**Stop at step 1 if real native delivery fails.** Record client build, exact
recipient spelling, relationship/group status and both UI status messages before
considering another transport. Mock tests cannot establish networking or layout.

1. Install this checkout on two same-faction Forever characters, A
   and B. Both reload and leave combat. A needs earned points and a recorded NPC
   that B has not personally encountered. Record both earned/available balances.
   A selects that NPC → Share → B's full character name (including surname,
   without a realm) → no rumours → Send offer. Verify that the native target and
   received sender name retain surnames, if available on the test characters.
   B must see A's character, NPC ID, basics, no rumours and new-information status.
   Before acceptance, A has one reserved point and B has no new entry. B accepts;
   A must show acknowledged completion and exactly one spent point; B's balance
   stays unchanged. Repeat the reachability check grouped if ungrouped delivery
   failed; do not claim ungrouped support from a grouped result.
2. Both clients install the same updated protocol-4 addon version. A selects at least three
   separate local records, including a manually entered ability or trait, and
   sends to B. Additional selections must remain available. Three rumours must
   cost 4 points total; each selection/deselection changes the cost by one point.
   Choices must occupy two columns, wrap without overlap and have no trailing periods.
   Change target/book selection while composing and confirm the captured NPC
   remains the one sent. B accepts and clicks **Rumours** beside **Notes**.
   All selected claims should appear in the loot panel, attributed to A.
   A second click closes it. Creature Notes has no embedded Rumours section.
   Test a locked page, notes input, spell-ID input/links, notes pinning, scrolling,
   Escape, brightness and 50/100/150% scale. Receiving alone must not set traits,
   confirm abilities or add knowledge to NPC tooltips.
3. Decline another offer; A's reservation returns and spending does not increase.
   B, if still at zero earned points, tries to share its imported entry: insufficient
   funds must prevent sending. Merely accepting reports never funds this attempt.
4. Persistence is now working; use this as an upgrade regression check. Reload
   both clients. Verify earned/spent balances, shared basics, attribution,
   notes and rumour rejection/verification history. B later genuinely encounters the NPC: first
   discovery earns once; already-shared but newly personal levels/zones remain
   eligible. Delete/reimport/re-encounter the same milestones: no repeat credit.
5. Try an offline/disabled-addon recipient: useful failure, no spending. For
   interruption/reconnect coverage, use the following scenarios.
   For a deterministic interruption, reload A while B is previewing an unaccepted offer.
   A's reservation must return; a later acceptance of that abandoned preview must
   not import. If a real disconnect can be reproduced **after A shows spent points
   but before acknowledgement**, expect unknown, retained spending and same-ID
   Retry status after reconnecting, with no double debit/import. Record this case
   as unverified if the timing cannot be reproduced safely.

6. In the Rumours panel, verify an ability using its green tick. It should
   appear in Recorded abilities and all matching rumour rows should disappear. Existing
   private notes/effects must survive. Repeat with each trait kind; their normal
   controls reflect the result. Locked entries disable verification but permit x.
   Record a matching ability/trait manually and confirm that its rumours disappear,
   including a different sender's claim. After the final verification or rejection,
   check that loot returns, **Rumours** disappears and **Notes** moves right
   to give the creature's name more room. Send a previously rejected claim in a
   new transaction. The button should return and both the offer and the row
   should say **Previously rejected**.
   A repeated known fact must not create a new rumour. Balances and personal
   discovery credit remain unchanged throughout review.

Before a new offer, also test a deliberate addon-version mismatch between clients
that support protocol 4: the sender must see both versions, send no report payload,
spend no points, and regain its reservation. Restore matching versions for later
checks. The existing automated mismatch checks also exercise this path.

Historical acceptance checklist (retain for regression testing; these are not all current blockers):
separate-window layout, verification/manual matching and repeat-rejection warnings in game;
installed-version mismatch reporting in game, per-rumour pricing and selections above two in game, basic-only
delivery, recipient-side balance checks and locked entries,
declines, insufficient funds, interrupted transfers/retries, broader whisper
eligibility/throttle behavior, long-text wrapping/scaling/clamping, and persistence
across two running game clients. Copy/paste fallback is deliberately not implemented.
