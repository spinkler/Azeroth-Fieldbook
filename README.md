# Azeroth Fieldbook 0.63.0 (Pre-1.0)

Bestiary Options includes a master AFB tooltip switch (on by default) and separate
spell observation/ID chat feedback (off by default). Player debuffs and Loss of
Control effects require a verified NPC caster; player-controlled and unknown
sources are ignored.

Adventurer's Annals adds an eighth journal for
this character's quest history and Journey Trail. It is independent of account
tracking. Login and normal logout events have separate icons, filters and legend
entries; logout is confirmed on the next real login, and UI reloads create neither
event. Combat entry and exit are captured in Journey Trail without timeline rows
or extra map pins. Combat turns the historical arrow and trail orange, with an
explicit state in the map footer; older history retains its original colours.
The arrow turns grey after ten seconds standing still out of combat, and yellow
during Herbalism or Mining casts. Movement, combat or gathering ends idle.
The compact legend separates Journey colours from Events icons.
Completed quests show recorded quest text and objectives. See
[usage, API evidence and in-game acceptance](tests/ANNALS.md) and
the [measured long-term storage report](tests/ANNALS_STORAGE.md). Annals remains subject to native API and visual acceptance.

The preceding 0.22.0 release extended spell-ID portraits with manual ability assignment and
Ctrl+Click navigation to the captured creature. Chronicle, Ledger, Almanac and
Treasure now group filters into compact menus, with matching sort controls where
available, alongside clearer journal headings and layout refinements.
Whole-Fieldbook backup and recovery remains available through
**Options → Whole-Fieldbook backups** or `/fieldbook backups`.

This is a Release-channel build. Remaining
native acceptance work includes full mineral-catalog framing, tutorial placement,
traced sub-zone outlines and two-player Beast Lore delivery. Beast Lore capture
and persistence between sessions were confirmed by the author on 2026-10-11;
the former level-cap block on capture testing is historical.

Saved-data protections cover initialization, Lore consolidation and
report validation boundaries. An unsupported or malformed main save disables
initialization with a chat notice and leaves the original data untouched; it
does not allocate a new account import key or initialize other journals.
Only a genuinely absent main save receives defaults. After a blocked load, restore
a supported save and reload; capture stays disabled for the rest of that session.

Fishing reports retain the original contributor when another character exports
them. Account migration preserves Lore links to Atlas discoveries and reconciles
duplicate merchant contacts with the same original report, retaining both
characters' notes and receipt evidence. Historical fishing observers that were
never saved remain unknown; ambiguous old Atlas links remain unavailable rather
than selecting another discovery. See [identity and migration repair](tests/IDENTITY_MIGRATION.md).

**Lorekeeper's Chronicle** is a personal archive of writings, landmarks, noteworthy
people and mysteries. Open a supported readable source to preserve its displayed
pages, then read them later in the Fieldbook. **Automatically archive readable
lore** and **Only archive pages I open** both start on. Turn
off the second option for best-effort whole-book archiving through supported
page navigation; keep the source open while it runs. Automatically retrieved
pages remain distinct from pages you personally opened. Partial captures retain
their text, and unavailable sources can be transcribed manually.

- **Sources** shows saved pages, gaps, passages and translations in one
  scrollable view by default. For the page selector and arrows, turn off
  **Options > Journals > Lorekeeper's Chronicle > Display Lore items on a single page**.
  Select a page heading for narration or translation. Consecutive pages opened
  or retrieved in the same minute show the timestamp on the first page only.
  Hover over a page to shorten its divider and reveal **Show details**.
  The divider returns to full width when the link is hidden.
  Amber notices mark known gaps. Each view remembers its own place.
- **Entry & notes** shows capture details, encounter dates, observations and
  private notes. Use **Edit** to update your own writing.
- **Location** lists recorded positions and text-only references. Select a
  location to show its map, or click a pin to find the corresponding record.
  **Inventory item read here** marks the first position the Chronicle could
  record when you opened an item from your bags. Rereading it elsewhere
  keeps that pin in place. If coordinates were unavailable, reopen the item
  to record a position. The item's original location remains unknown.
  Dungeon and raid readings use the entrance observed by Adventurer’s Annals.
  When the entrance is unknown, the instance name is saved without a pin.
- **Related** opens linked evidence. Choose **Manage links** to search for
  records and add or remove connections.
- **Reports** has its own selector for received pages, source claims and
  shared annotations. These stay separate from your own encounters.

The Chronicle remembers your reading position in each tab. The map and its
controls appear only in **Location**, leaving the full page for every other tab.

Rereading matching captured pages reuses the archive. Different source text is
retained separately. Use **Delete** beside **Share** to remove the selected
entry. Deleted books can be archived again. Compatible partial captures
of the same writing combine across visits, and existing duplicates consolidate
on reload. Source title, language, source kind and any source ID must agree;
conflicting text or page boundaries keep versions separate. Notes, passages,
locations and reports survive, with differing annotations kept as private passages.
Old IDs and references remain usable through saved aliases. Merges are staged
against all capacity limits; a declined merge never undoes a captured page.
Object dialogue readers such as **Draconic for Dummies** also archive their
displayed text as writings. Draconic for Dummies is a complete single-page reader;
other object readers retain unconfirmed page boundaries.
**Record… > Capture / retry current text** works when automatic archiving is disabled.
If an open book stays **Unread**, run `/afblorestatus` before reloading. Local
chat shows the recent reader events, source ID, current page and text length,
along with the Chronicle’s capture status and settings.

In the default **Open Mail** window, choose **Copy** beside **Reply** to save the
letter with its subject and sender. Look for the envelope in the Chronicle’s
list of writings. A grey envelope on **Copy** means the text is already archived.
Enable **Options → Journals → Lorekeeper’s Chronicle → Automatically record mail I open**
to save letters as you open them. This option starts off.

Recognized world lore and predefined readable item tooltips show
**[AFB] Chronicle: Unread** when no matching source text is stored, or
**[AFB] Chronicle: Missing pages (2, 4, 5)** for known numbered gaps in an entry.
The prefix and section label use AFB cyan; the hint uses tooltip gold. Complete
sources add no line. The master AFB tooltip switch controls these hints.

With **Automatically archive readable lore** enabled, hovering over a recognized
item such as **The Pariah's Instructions** adds its title to Writings as **Unread**.
Opening the item fills the same entry with the pages WoW supplies. Its first
captured page triggers the recording notice. Standalone chat-link previews and
world-object tooltips only show status. Picture-only items such as **Faded
Photograph** have no Chronicle hint or automatic entry. Illustrated books with
written pages still qualify.

With automatic archiving enabled, right-click a marked bag item or world object
to save the pages WoW displays. The Chronicle remembers the clicked source
for that reading, including single-page texts whose reader drops the ID or
shows a different heading. You can search for both the source name and the
reader heading. The reader itself or the used bag slot can also identify a book.
If the reader supplies neither a source nor an author check,
a matching English catalogue heading and evidence of a second page can still
qualify the displayed text. This applies to both carried books and world books.
When several sources share a catalogue title, each source’s tooltip needs its
own matching ID before the Unread hint clears.

With **Spoken**, **Spoken Readables** and a matching voice pack enabled, a square
button with a play triangle appears beside the title for a matching preserved page.
It shows a stop square while that book is queued or speaking. Spoken's discovery
locks and whole-book setting apply; playback can continue through later pages.
From **Entry & notes**, playback starts at the first matching preserved
page. Personal notes and translations are not narrated. Archive playback leaves
the original book's found/read history unchanged. Native playback and layout
still need in-game verification.

Record people and deliberately save displayed gossip or quest passages; record
landmarks, private thoughts, related evidence and a mystery's next step.
Lore follows Account-wide tracking. Turning it off restores the character
archive in `AzerothFieldbookLoreDB`.
Lore reports use bounded copy/paste, exact previews and explicit acceptance.
Malformed report lists are rejected without dropping source text. Valid older
stored reports remain readable; malformed stored evidence is retained in the
archive's invalid-entry handling. New imports still require matching addon versions;
private annotations are excluded by default. There is no Lore addon-message
delivery, Knowledge charge or reward. Captured statements and received reports
never establish their truth. See [Lore capture, limits and live checklist](tests/LORE.md).

**Treasure Journal** groups past encounters by container kind. Use **Record a find**
for world finds, portable acquisitions, salvage, access attempts and observed
contents. Search the catalogue by name, zone, item or note, combine filters and
bookmark entries with **Look for again**.

Use **Record a find → New provisional kind → Map icon** for a new container
or **Edit → Map icon** for an existing kind. Choose **Automatic** to restore
its default. Save applies the icon to that kind in the catalogue, journal map
and world map. Minimap rings keep their usual appearance. Icon choices stay
out of reports.

Choose a find on the left and switch between **Observed contents**, **Summary / access**,
**Encounter history** and **Personal notes** on the right. Click an item or map pin
to open its encounter for review, correction or deletion. The arrow beside the
tabs expands the reader. The map’s top-right arrow switches between compact and
maximised views while keeping your zoom and position. Pins mark past finds.
Current availability is unknown.

Above **Record a find**, **Show treasure on world map** and **Show treasure on
minimap** start off. Each shows past world finds and recorded acquisitions
with coordinates, even when the book is closed. The catalogue filters and
selected entry only affect the journal. Hover a marker on the world map or
hold **Shift** and hover a violet minimap ring to see the location and date.
Repeat visits to one spot share a marker. Bag openings and carried items
alone never add pins.

Readable openable bag items are recorded in the background as **Observed
carried**. Strictly matched portable loot can record a partial contents
inspection; neither bag changes nor loot visibility prove personal recovery.
Recognized world containers can also record partial contents automatically when
a recent tooltip or opening interaction matches a single world-object loot source.
The loot source alone can identify **Windstone** and **Raw Windstone** containers
even when autoloot dismisses the tooltip. Each kind gets a blue stone icon.
Picking up the same item from another source adds no Windstone marker.
Locations are approximate player positions. Uncertain world finds,
acquisition context and recovery claims still require manual input.
Treasure follows Account-wide tracking, retaining `AzerothFieldbookTreasureDB` for
character mode. Sharing has tested
report-builder, validator, preview and merge hooks; delivery/import/export UI
awaits an extension to the existing transport and points policy. See
[Treasure model, capture limits and pending in-game checks](tests/TREASURE.md).

**Merchant’s Ledger** keeps the directory visible while you browse **Goods**,
**Training**, **Notes** and **Cash flow**. Goods and Training turn grey when
the selected contact has no personal or reported offerings of that type. Search
either list without losing your directory search. Notes includes directions,
specialities and reports. Use **Edit** to change your own notes.

The map opens at the same compact size as the Treasure Journal map. Its
top-right arrow maximises or restores it while keeping the same zoom and
position. The arrow beside the tabs expands the reader over the map.

**Cash flow** tracks the current character's balance even when contacts are
shared account-wide. Search by date, name or activity and filter by **Gold in**
or **Gold out**. The arrows page through 25 transactions at a time. The tab
shows cumulative income, spending, net change, total rows and estimated storage.
The history has no row limit. The first balance establishes a baseline. Changes
since the last saved balance appear as login discrepancies, including changes
while the addon was disabled. Consecutive confirmed loot collections share
one row until another income source or an expense occurs. Nearby purchases
and training provide context. Unverified sources remain labelled.

The directory remembers merchants, trainers and other service providers.
Class trainers with recognized English trainer titles
are also discovered on target, mouseover or dialogue. Open an NPC's service
interface to remember readable
offerings, quoted bundle prices, stock and training without buying anything.
Search goods, recipes, lessons, NPC sublabels, places and access notes. Use
role, zone, provenance, favourite and recipe filters. Stock and prices describe
past observations.

**Map icons** near **NPC Locations** controls the Ledger map, world map
and map drawer. **Services + trades** is the default. Coins mark general
vendors, an anvil marks repairs and a hammer marks blacksmithing trainers.
The Ledger uses a trainer’s title or repeated skill requirements from
different lessons to identify the trade. Unclear cases keep a trainer icon.
Choose **Services** to group trades under one trainer icon or **Classic coins**
to keep coins for everyone except flight masters. The same menu offers
14, 16, 20 and 24 px world map pins, starting at 14 px. On both maps,
zooming separates nearby pins while the icons and outlined counts stay
the same size.

To give one contact a different icon, select them and choose **Edit → Map icon**.
Pick a service, trade or item icon, then **Save**. Choose **Automatic** and
save to follow the current style again. A custom icon stays private and
leaves the contact’s roles, filters and shared reports unchanged.

Ledger reports support selected-contact preparation, copy/paste, validation,
preview and acceptance into separate reported facts. Notes are opt-in. Ledger
addon-message delivery and contact discovery rewards remain deferred because
the existing transport and reward policy are Bestiary-specific. See
[Ledger data/API boundaries and in-game checklist](tests/LEDGER.md).

Atlas and Almanac maps support scroll-wheel zoom (1×–4×) toward the pointer,
including over map pins. Scroll down to return to the full map. Changing maps
resets zoom; the map frame and border stay fixed. Player coordinates remain
visible in the map's lower-left corner with a thin antialiased black outline.
While zoomed in, hold the left mouse button and drag to pan, including from a
marker. Movement stays within the map edges; a short click retains its usual action.

Both maps show the native zone/continent glow under the pointer when map
navigation is enabled, following the artwork through zoom and pan.

Both maps also support world-map navigation: **left-click** a zone to open it,
or **right-click** to open the parent map. Disable **World-map click navigation**
under **Options → Atlas and Almanac maps** to turn this off; it defaults on.
Marker selection, Ctrl+right-click removal and Atlas point placement keep their
existing actions. Map navigation does not assign a fishing source.

The single zone selector on both pages opens a cascading menu. Hover a base map
such as Eastern Kingdoms or Kalimdor to choose one of its zones, or select
**View** to open that base map. **Battlegrounds** has its own submenu; Zephras
Isle is under **Other**. Long menus scroll and selecting a map adds no discoveries.

On Almanac map markers, **Ctrl+right-click** removes a remembered spot or the
displayed automatic fishing position. Catch history remains intact. Restore
remembered spots through **Show: removed**; new catches can display a fresh
automatic position. For overlapping markers, select the intended spot first.

*A personal monster journal for World of Warcraft.*

Azeroth Fieldbook currently contains the **Bestiary**, a personal record of
creatures encountered by the player, with individually accepted reports from
other players. It starts empty and records only readable personal observations
or explicitly accepted shared information. It does not ship with creature or
spell databases. Version 0.19.2 includes sharing, addon-version compatibility
checks, account-wide tracking and a separate Rumours review window.

The main window now has eight native icon tabs down its outside right edge:
**Bestiary**, **Gatherer's Compendium**, **Traveller’s Atlas**, **Angler’s Almanac**,
**Merchant’s Ledger**, **Treasure Journal**, **Lorekeeper's Chronicle**, and **Adventurer's Annals**.
Bestiary is selected on first opening. **Gatherer's Compendium** is a personal gathering
journal; **Traveller’s Atlas** is a personal geographical journal, and **Angler’s
Almanac** records personal fishing knowledge. **Merchant’s Ledger** remembers
encountered contacts, goods, training and useful services. **Treasure Journal**
records historical container knowledge. **Lorekeeper's Chronicle** preserves encountered
writings, significant places, noteworthy people and personal investigations.
Hover a tab for its name. The selected icon has a gold border and the other
icons are dimmed. Inside the book, a gold outline and underline mark the active
tab. Grey labels mark unavailable tabs. Switching
tabs retains the Bestiary's creature selection, filters, list/ability browsing
positions and unfinished fields. Creature-entry actions select the Bestiary.

Open **Options → AddOns → Azeroth Fieldbook** in WoW to show or hide any of the
eight journals. The same **Fieldbook tabs** controls are in the book under
**Options → Journals**. All tabs start enabled. Hiding a tab immediately pauses its automatic
features and keeps its recorded data; showing it resumes tracking with fresh
interaction context. Choices are saved per character, independently of account-wide
journal storage. Hide every tab to leave a blank Fieldbook with Options and Close
at the top; Options remains available to show tabs again.
With only one journal enabled, its side tab is hidden and its icon replaces the
book icon in the circular portrait. Enabling another journal restores the tabs
and the shared book icon.
Hiding Bestiary also blocks new sharing offers; transfers already accepted can
finish their delivery and receipt exchange.

Each newly recorded Lore entry is announced in chat and the persistent Event log,
available from Lorekeeper's Chronicle. Rereads and extra pages do not repeat the announcement.
Locally captured entries carry the Bestiary's cyan **[A]** tag in the catalogue,
entry heading and announcement. Manual transcriptions and received records stay
untagged; renaming or annotating a captured entry retains its capture provenance.

## Angler’s Almanac

The title-bar **Event log** button opens the active journal’s ongoing history of Almanac
events: acquired catches, fish getting away, pool discoveries, source changes,
skipped captures and journal corrections. Events survive reloads and appear
newest first, in pages of 50. Partial loot updates share one catch entry. **Clear
log**, then **Confirm clear**, removes only the log; catches and notes remain.
Older activity cannot be reconstructed, and this log is not included in reports.
The Catches list puts the most recently caught item first. Record names appear
in the yellow detail title without a duplicate heading in the description.

The Almanac starts with no fishing knowledge. The **Waters**, **Pool Types**
and **Catches** tabs in the sidebar each remember your search, filters and
selection. Use the arrows on the map and beside the reader tabs to expand
either area. Collapsing the reader brings back the previous map size.

Select an item under **Catches** to see dots at your recorded fishing positions.
Nearby catches share a dot. Hover for the coordinates, the number of individual
fish or items caught at that spot and the last catch date. When older catches
have only a water name, the tooltip also shows the total for those waters.
The zone dropdown lists the zones recorded for that item as individual buttons.
**Current Zone** appears when your current zone has matching catches.

- **Sources / spots** shows observations, location evidence and skill snapshots.
  Select a source to open its record, including sightings without catches.
- **Catches** shows quantities, observed frequency and recent history. Select an
  item to open its record. The tab turns grey when there are no recorded catches.
- **Notes** keeps personal, merged and reported notes together. Select
  **Edit notes** to update your note or rename a remembered spot.
- **Favourite** lists favourites for the current sidebar tab. Tick or untick
  the selected record to change its status.

**Recording and managing observations**

- Readable fishing loot records acquired
  item slots in the background, including autoloot and non-fish items. Quantities
  and catch-event occurrences are separate; interrupted casts and uncollected
  full-bag slots do not count. Unidentified sources remain **Unclassified water**.
  A missing client cast ID no longer blocks confirmed fishing loot; the collector
  uses a local event identity without inventing historical skill evidence.
  Fish-escaped and fish-not-hooked errors discard pending loot and show a status;
  they do not add catches, change skill evidence or clear the session source.
- Hovering a recognizable fishing-pool world tooltip adds its type to the current
  zone, without a coordinate pin or catch association. Localized Fishing requirements
  are recognized; English school/pool/shoal and wreckage names also have a fallback.
  **Delete** beside **Share** hides the selected entry in Waters, Pool Types or
  Catches, preserving notes and catch history. A new observation can rediscover
  it immediately; deletion never blacklists it. **Show: removed** and **Restore**
  also let you bring an entry back manually. Other entries remain unchanged.
- **Remember spot** and **Pool sighting** record deliberate, named observations
  at your approximate player position. A sighting reveals no pool contents.
  Map pins remember past observations; they do not promise a live pool.
- **Assign selected pool** or **Assign open water** explicitly assigns the next
  session's source. The assignment is visible and clearable. Movement, changed
  waters, another activity, five minutes idle, or reload invalidate it.
- **Record catch** is a player-recorded fallback when automatic evidence is
  unavailable. Enter only catches missing from the history. **Merge spot**
  combines compatible duplicate spots and preserves their original notes,
  positions and catch history.
- Successful effective skill is qualified evidence, never a minimum requirement.
  Unreadable requirements and separate equipment/lure contributions stay unknown.
- The **Catches** reader and sidebar both show item icons and native
  item tooltips on hover. Uncached or name-only items have a safe text fallback.
- **Reports** prepares selected knowledge, excludes notes by default, and provides
  a data-only copy/paste boundary. Incoming data must be **Previewed** and
  **Accepted**. Reported facts keep original source claims (not authenticated),
  remain separate from personal statistics, and survive forwarding without adding
  duplicate results. Addon-message transport, fishing prices and rewards are not
  configured; Bestiary sharing and its point rules remain unchanged.

`AzerothFieldbookAnglingDB` holds the separate character journal. Account-wide
tracking selects the shared Almanac store; other sections' resets and backups
remain independent. The last 200 catch events and 32 sessions
are retained alongside durable source-specific totals. Browsing, notes and map
selection persist. The maximised map lines up with the Atlas and keeps its
own zoom and browsing state. See the
[implementation contract and remaining in-game checks](tests/ANGLING.md).

## Traveller’s Atlas

Build a personal record of caves, ruins, routes, crossings and useful places.
Add expedition notes, connect discoveries across Fieldbook sections, and prepare
regional field reports. The Atlas starts empty, with no seeded sub-zone boundaries
or secret-place database. Deliberate discoveries stay separate from optional
entrance observations; personal sub-zone crossings and encountered weather are
observed automatically.

- The Atlas opens with the large map above the tabs. The map and zone selector
  line up with Journey in Adventurer’s Annals. Maximised maps in the Almanac,
  Ledger, Treasure Journal and Chronicle sit at the same height. Use the arrow in the
  map’s top-right corner to shrink it or restore its full size. Weather and
  observed levels move beside the smaller map. Click the arrow beside the tabs
  to expand the reader. Click it again to restore the previous map size.
- Select a discovery and open **Field notes** for its location, source, dates
  and personal notes.
  Open **Access & interior** for directions, interior maps and entrance evidence.
  Each tab remembers its scroll position while you browse the same discovery.
  Hover over a shortened name in the index to read the full title.
- **Auto-discover entrances** starts off. Enable it to learn exterior entrances
  from physical indoor / outdoor crossings, with entry/exit evidence counts.
  Nearby traversals corroborate the same entrance. Loading, summons, death,
  spirit release, resurrection and other discontinuities reset detection.
  Each new entrance announces once in chat and the shared Event log, even with
  Atlas closed or its layer hidden. Automatic entries carry a cyan **[A]** tag;
  later observations update their evidence without repeating the announcement.
- **Generic Entrances** starts hidden in Map Layers; hiding it does not stop
  recording. Choose a category in Edit and Save to confirm it; later inference
  cannot replace a player-confirmed category.
- **Ley Lines** record automatically when you gain or refresh **Attuned**, even
  with the Atlas closed. Hovering, gaining **Leyline Convergence** or casting
  **Read Leyline** without a fresh Attuned buff adds no pin. A cyan **[A]**
  marks your approximate position at the time of discovery. Repeat uses within
  40 yards on the same map keep your existing personal entry and notes. When
  yard distances are unavailable, the Atlas uses one map percentage point.
  Use **Map Layers → Ley Line** to hide or show the pins. The **Ley Line**
  category also works for manual discoveries.
- **Add Discovery** captures readable current-map context and coordinates. Give
  the entry a name and category; notes are optional. Coordinates can be left
  blank and added later. **Choose on displayed map** explicitly picks a map
  position. Record cave entrances deliberately; interior labels/maps are optional.
- In **Add Discovery** or **Edit**, pick a **Map icon** and save. Choose from
  Atlas symbols, Windstone and container icons, or the Ledger’s service, trade
  and supply icons. The index and pins use your choice. **Automatic** follows
  the category again. The choice is private and leaves filters, map layers
  and route stops unchanged.
- Browse continent/zone selectors or use **Current Zone**. Search the displayed
  map or all recorded zones. Pins and the index share selection. Map layers
  leave the index unchanged. **Reveal layer** shows a hidden selected category.
  Overlapping pins cycle on repeated clicks.
  A facing arrow shows your live position when viewing your current map; it
  hides on other maps or unavailable position data and records no movement history.
- Choose **Route / Passage**, then **Save & route stops** to add, remove and reorder
  existing places and named waypoints. To change an itinerary, open **Route stops**
  and choose **Edit stops**. Numbered stops span zones. Map lines connect
  consecutive visible stops within the same coordinate space when supported.
- **Map Layers** opens a dropdown with a checkbox for each discovery category,
  plus **Show all** and **Hide all**. Changes apply immediately; the menu stays
  open for selecting several layers. Settings persist without filtering the index
  or changing the sub-zone controls. The Map Layers button sits in the top-left
  corner of the map. The zone selector stays above the map at both sizes.
- Open **Sub-zones** beside the zone selector to change **Shading**, **Points**,
  **Labels**, **Hide zone-name areas** or **Label size**. The menu stays open
  while you adjust the map. Click outside it to close. New journals start with
  shading and labels on and points off. Shading estimates regions from your
  crossings and interior observations, with a unique colour for each area on
  the map. New colours maximise their minimum perceptual distance from those
  already assigned, retaining existing colours as the visible map updates.
  The main map overlay defaults off and reuses the cached, time-budgeted renderer.
  Enable its layers through the main map's **Filters** dropdown, which
  has an **Azeroth Fieldbook** group with independent **Points**, **Labels**,
  **Zones**, **Merchants**, **Nodes** and **Treasure** checkboxes. Its sub-zone layers initially
  follow the Atlas selections; changing a main-map filter saves separate choices.
  Main-map Points off hides all survey dots. Nodes uses the existing world-map
  herb/mineral setting. Treasure uses the Treasure Journal’s world map setting.
  Both leave the minimap unchanged.
  **Merchants** starts off and remembers its previous setting. Its submenu
  starts with **All types**, including contacts who offer services without
  selling goods. Each contact appears under one main service. An innkeeper
  who sells food appears under **Innkeepers**. Choose a single type while the
  layer is off to show it alone. The main switch remembers your selection.
  Each contact contributes one location on the current map, preferring personal
  sightings over reports. Hover to see services, coordinates and sources.
  Left-click a numbered pin to cycle through nearby contacts or zoom in to
  separate them. **Right-click a pin** to open the contact named at the top of
  the tooltip in the Merchant’s Ledger. This also works on stops shown by the
  drawer and follows **Close map when opening a journal**. Quest markers
  take priority where they overlap contact pins.
  These filters never change automatic recording.
  A gold tutorial callout points to Filters the first time the world map opens,
  once per account after this tutorial is introduced.
  The experimental default fill traces inward through supporting samples instead
  of spanning every inward bend. It retains every observed location, but remains
  an estimate because sparse samples can still bridge unknown space. **Legacy Fill**
  in **Options → Journals → Traveller's Atlas** restores the original convex hull on both maps
  without changing saved samples. Switching back re-enables traced fill.
  **Clean Redundant Points** works in either fill mode. It tests each connected
  group against both outlines and checks which area owns overlapping ground.
  It keeps crossings and manual points, packs redundant coordinates, and reports
  how many points it removed from the selected map. Ctrl-click checks all maps.
  **Hide zone-name areas** hides shading and labels matching the displayed zone
  name (such as Loch Modan in Loch Modan). It starts on for new journals
  and leaves sample points, neighbouring regions and recorded evidence intact.
  Checked **Points** shows every recorded crossing and interior sample, including
  incorporated samples, as small dots that stay the same size when zooming.
  Unchecked retains automatic isolated dots with shading and hides incorporated
  samples. Saved evidence remains available. Shading needs at least
  three non-collinear samples. Brighter saturated colours and refined
  triangle contours replace the coarse square-cell edges. **Labels**
  independently shows names with a thin, non-monochrome outline. Names use their
  measured width and try two lines before being hidden for lack of space. **Label size**
  adjusts text from 2–24, defaulting to 4 while preserving saved sizes. The styled
  **Brightness** slider sits on the map below player coordinates and adjusts
  artwork from 20–100% across every Fieldbook map and Locations window, without
  dimming labels, shading, markers or the player arrow. One shared preference
  persists per character, independent of journal storage scope. Existing
  enabled overlays retain their visible points on upgrade. Hiding points leaves
  recording and saved evidence intact.
  Hover the map for names, from/to labels,
  coordinates and observation type; interior samples are identified separately
  from crossings. Convex estimates may bridge bays or holes;
  these are personal approximations, not exact game borders. Crossings collect
  with the Atlas closed or the layer hidden, persist per character, and stay out
  of discovery entries and field reports. Automatic mapping pauses in The Great Sea, on flight
  paths and while flying. Cities, including all six Classic capitals, are mapped
  normally while grounded. Existing evidence and manual survey points remain
  available. Sampling resumes
  without drawing a crossing across the pause. Loading screens, unavailable positions
  and large jumps break continuity. Samples of the same border within about
  10 yards coalesce, including reverse crossings. Redundant saved samples are
  thinned when you visit or display their map; different border pairs remain
  distinct. If map dimensions are unavailable, the existing same-direction
  0.25% coordinate-cell fallback applies for borders. With readable map dimensions,
  the Atlas also records your initial sub-zone position and further interior
  samples only when more than 25 yards from every existing sample on that map,
  including other named areas and
  cross-over points. Cross-over recording keeps its separate ten-yard rule. The Atlas polls every
  quarter second and continues recording as the survey grows. At 1,024 interior points,
  the Atlas suggests cleanup once per map. Discovery chat notifications also show
  the notice when enabled. **Options → Journals → Traveller's Atlas → Check zone points on login**
  starts on. At login, a zone with at least 1,024 automatic, non-excluded interior
  points can trigger a cleanup suggestion. The **Azeroth Fieldbook** pop-up shows
  the zone’s current eligible point count and its cleanup threshold. Choose
  **This zone** or **All zones** to continue. **Cancel** on either dialog skips
  this login. Select **Do not notify me again** to disable future reminders.
  Turn **Check zone points on login** back on in Options to restore them.
  Confirm when you can stand still and watch chat for the green
  **[Cleanup complete]** message or an amber **[Cleanup incomplete]**. If a
  cleaned zone still meets its threshold, that zone’s threshold rises by 128,
  up to 2,048. For each increase, the completion message names the zone, gives
  the old and new thresholds, and shows how many eligible automatic survey points
  remained after cleanup. A login reminder requires both reaching the zone’s threshold
  and gaining points since its last cleanup. Clean Redundant Points
  stores each compacted coordinate in eight characters and applies a five-yard
  tolerance to both outlines.
  Recording queues lightweight updates; indexing, geometry and drawing are spread
  across frames. The previous completed shading remains visible while updating,
  and observations on another map do not rebuild the displayed map.
- **Observed Weather** lists the conditions you’ve encountered in the selected zone,
  even while the Atlas was closed. On your current map, the latest reading
  appears in AFB cyan. The percentage shows the strength of the current weather. Hover
  over **Observed Weather** to see the lowest and highest intensity recorded
  for each weather type in the selected zone.
  The Atlas records light, moderate and heavy rain, snow and sandstorms.
  Rain at 85% or higher is labelled **Rainstorm**. The game doesn’t report thunder
  separately. Earlier records keep their general labels until you observe a
  specific intensity. Weather history follows your Atlas account-wide setting.
- With the map minimised, the panel on the right shows a bar chart of
  **Bestiary entries by level** and the lowest- and highest-level creatures.
  On the large map, hover over **Observed levels** to see the same information.
  Hover over a bar to list the creatures at that level. Move down to the list
  and use the mouse wheel to scroll. When a bar groups several levels, each
  name shows its recorded level. Hover over any gold name for a hint and
  click to open its Bestiary **Locations** map for the zone shown in the
  Atlas. Each bar counts personal Bestiary entries
  observed at that level in the selected zone, excluding critters. Repeated
  sightings at the same level count once. The Bestiary keeps its overall range.
  On first load, Fieldbook checks this character’s discovery log for sightings
  that recorded both a level and a location. Other older entries gain local
  levels as you encounter those creatures again and their locations qualify.
  **Unknown** means the Atlas has no confirmed levels for that zone yet.
- **Expeditions** stores longer journals with dates, zone associations and links.
  Use **Linked notes → Link notes** to attach the selected discovery to a new
  or existing expedition. Use **Connections → Manage links** to link Atlas
  records or existing Bestiary or Gatherer's Compendium discoveries.
  Bestiary links use existing entry navigation. Gathering links show
  an Atlas-contained summary. Removing a link never deletes its source record.
- **Share** saves a zone or named-selection field-report draft, explicit record
  selections, optional private notes and chosen expedition excerpts. The preview
  shows the exact included content. Versioned validation, bounded literal
  serialization and recipient staging are implemented; transport, inbox and import
  UI are deferred. No report is sent or imported by this page.

Atlas data and layer/browsing settings use the active account or character
journal. `AzerothFieldbookAtlasDB` retains the separate character store. Atlas
remains independent of Bestiary resets, sharing and backups. Explored status is always a player assertion, separate from Recorded
or Reported provenance. Deleted entries leave clearly unresolved links, allowing
the player to preserve or remove their history. See [Atlas implementation and
validation](tests/ATLAS.md) for limits, sharing contracts and the live-client checklist.

## Gatherer's Compendium

Use the **Show nodes** checkboxes at the bottom of the Compendium to display
your recorded positions on the **world map** and **minimap** independently.
Both default to off in the active journal. World map markers appear in the
recorded zone. Minimap rings show nearby positions and follow movement, zoom
and rotation. Hover a world map marker or hold **Shift** and hover a minimap
ring for the resource name and approximate coordinates. These positions show
where you gathered in the past. Minimap pins hide when position or view-radius information
is unavailable. Dense maps display up to 512 recent world-map positions and 128
nearest minimap positions; all recorded positions remain in the journal and its
per-resource Locations view. The main window's **Options** cog is accessible from every section. Every section
also has a **? Help** button in the same title-bar position with instructions for
the active journal.

The world map uses green dots for herbs and gold dots for ore by default.
Under **Options → General → Appearance**, turn on **Use herb and ore icons instead
of dots on the world map** to show each item's icon, including for selections in
the Gatherer's drawer. If the item icon is unavailable, the map uses the Herbalism
or Mining icon. The Compendium's **Locations** view keeps its dots.

**Minimap node opacity** under **Options → General → Appearance** adjusts the
green herb, gold ore and violet treasure rings together. It starts at 65%.
The centre stays clear for live tracking markers. Set it to 0% to hide all
Fieldbook rings without changing your map checkboxes. World map pins and
WoW’s own markers keep their normal opacity.

The gathering journal starts empty. Mouse over a herb or mineral to discover
its name, type and zone from its readable world-object tooltip, even without
Herbalism or Mining. You can search and filter by these zones immediately.
The **Locations** list and map picker show only zones with at least one mapped
position for that resource. Hovering adds no coordinate markers or interaction counts.
Targeting, minimap tracking, unrelated loot and opening the page never add markers.

Coordinate markers require an interaction. Starting a Herbalism or Mining cast records
one, even if interrupted; a matching successful cast also counts as a completed
gather. Without the profession or required rank, right-clicking the node can
still record a location when the client reports its matching skill requirement.
A matching skill error can identify the attempted resource from its live
world-object tooltip even when the client does not deliver a mouse-click event.
World clicks also retain the recent hovered identity briefly if the tooltip
clears before the click handler runs. A cached click must match the skill error
within two seconds; cached hover identity alone cannot create markers. Actual UI
controls, out-of-range failures and unrelated errors are excluded. Player
coordinates are sampled when the interaction is confirmed by the error. Completed gathers are casts, not quantities of looted materials.

Use the scrollable list to browse resources. Filter by Herbs, Minerals or
known locations, search names or zones, and sort by name, type,
interactions, completed gathers or encounter dates. Each entry includes saved
field notes and a draggable 3D preview using the classic node's own model in
the same frame as the Bestiary. The model catalog supplies presentation assets
only; it never seeds discoveries or locations. Unknown/new resource models
show an unavailable caption.

Open **Locations** and use the arrows beside the zone name to cycle through
zones with recorded positions for that resource. The arrows wrap from the
last zone to the first and back. Choose a zone directly from the dropdown or
use **Current Zone** to see where you are. The map has a brightness slider
and a live player arrow. Small round green herb markers and gold mineral markers show
your position when gathering, so node positions are approximate. Each marker
represents a discrete recorded position; gathering never triangulates or shades
areas between nodes. Missing map coordinates
leave the interaction and readable zone recorded without inventing a marker.

Gathering progress, notes and sort/map preferences use the active account or
character journal. `AzerothFieldbookGatheringDB` retains the character store. Location histories retain up to 256 positions per
map and 64 maps per resource, consolidating repeated coordinates. Gathering is
independent of Bestiary resets, backups and sharing. Click the field-notes area to edit and use **Save notes** to persist notes for
that entry. Saved notes are independent for every herb and mineral. Unsaved
note drafts remain when switching entries or sections during the same session.

### Importing from GatherMate2

1. Enable GatherMate2 and Azeroth Fieldbook together in WoW Forever. Open
   **Options → Data → Import from GatherMate2**.
2. Choose **Herbalism**, **Mining** or both. Click **Preview** to check the
   counts and the active account or character scope. The preview includes
   locations hidden by GatherMate2's display filters.
3. Click **Import** to keep a separate copy of those locations. You can now
   disable GatherMate2. Repeat the import to add new locations.

All imports start unconfirmed, including locations originally supplied by
GatherMate2_Data. Look for muted green or gold rings on the world map,
or blue-grey icons if you use world map resource icons. Imported minimap
rings are dashed. Hover a world map pin or hold **Shift** and hover a
minimap ring to see its source. Both imported layers start visible.

While any unconfirmed locations remain, the Compendium shows **Show GatherMate2
nodes on world map** and **Show GatherMate2 nodes on minimap** below the
corresponding controls for your own positions. These switches stay in sync
with **Options → Data** and the **GatherMate2** world map filter, even with
GatherMate2 disabled.
Selecting resources in the map drawer temporarily shows only your recorded
positions on the world map.

Imports add no Compendium entries, zone discoveries, interactions, loot or
Annals events. Hovering over a real resource can still discover its type and
zone. An interaction that records a position retires the nearest matching
import within ten yards on that map. Equally close matches stay unconfirmed.
The Compendium keeps the actual resource and your sampled position. For
example, interacting with a Poor Copper Vein can retire a GatherMate2
Copper Vein marker while recording Poor Copper Vein in your journal.

Already recorded positions take priority. Importing again skips duplicates
and remembers retired markers. **Remove imports** clears the active scope's
GatherMate2 overlay and its import history. Your Fieldbook discoveries and
GatherMate2's own data are preserved. Whole-Fieldbook backups include the overlay.

Pre-1.0 builds may use the Beta or Release channel. Beast Lore live capture and
cross-session persistence are confirmed; two-player delivery remains unverified.
The 1.0 milestone remains an explicit author decision and does not require every
future section to be complete. See [current verification](tests/VERIFICATION.md).

## Installation and opening

Options → Tracking includes **Auto-lock after X kills without recorded changes**, enabled
by default at 10. Only credited kills count. Recorded-information changes and manual
unlocking restart the count; repeated sightings, pending ability offers and restricted cast hints do not. The adjustable interval gives you time to manually record information before locking suppresses spell-ID observations. Loot is independent:
new items, repeated drops, quantities and corpse samples never restart the count,
and locked creatures continue recording all loot. Progress persists across
sessions, and automatic locking does not confirm pending abilities. Existing kills
are not counted retroactively. Automatic locks appear in the Event log.
All observed levels of the same creature contribute to one streak. Discovering a
new level expands its recorded range and restarts the count once; subsequent kills
at either known level count normally. The padlock's remaining-kills tooltip updates
while hovered, including after a reset or automatic lock.
Its **Last reset** debug line briefly explains the latest recorded restart, such as
"abilities changed" or "level range changed". The reason persists across reloads and
backups; resets from before this diagnostic was added have no recorded explanation.
Automatically locked pages use a cyan padlock matching the **[A]** tags and show
**[Auto-locked]** in cyan in the padlock tooltip. Manual locks use red. Older saved
locks are identified as automatic only when their retained kill streak still meets
the configured threshold; locks without that evidence keep the red indicator.

**Lock newly encountered critters** is also on by default under Tracking. It
records their first basic information, then locks the page. Turn it off to start
new critter pages unlocked. Existing pages and manual unlocks are respected;
shared-only pages stay available for review until a personal encounter.

Install the addon as `Interface/AddOns/AzerothFieldbook` and enable
**Azeroth Fieldbook** in the addon list.

- `/fieldbook` or `/fieldbook book` toggles the journal, reopening its last section.
- The minimap button opens or closes the journal; its visibility is optional.
- On a zone map, left-click the **Bestiary**, **Merchant’s Ledger** or **Gatherer's Compendium** button to browse the zone in one shared drawer. Right-click a button to open its full journal for that zone. Repeat the right-click for the same zone to close the Fieldbook. Under **Options > General > Appearance**, you can hide each map button independently or enable **Close map when opening a journal**.
- `/bestiary` remains available as a compatibility alias.
- On your first Bestiary visit after login or `/reload`, the book opens your
  current target's entry if you have one. Otherwise it shows the intro. To open
  a random creature instead of the intro, tick the checkbox there or under
  **Options → General → Window behavior**. This starts off for each character.
  An empty Bestiary still shows the intro. Reopening the book or returning to
  its tab keeps your selection and unfinished inputs.
- Under the **Azeroth Fieldbook** keybinding heading, **Toggle Azeroth Fieldbook**
  opens/closes the journal at its last selected tab. **Open Azeroth Fieldbook at mouseover**
  opens the Gatherer’s Compendium for a hovered herb/mining node, a matching
  remembered Merchant’s Ledger contact, or the Bestiary entry for a creature. Existing key assignments remain valid.
- Assign **Next Bestiary entry** and **Previous Bestiary entry**
  in WoW's keybinding options to browse the filtered, sorted list. They
  wrap at the ends and keep the selected entry visible. They act only while the
  Bestiary section is open and no text field has keyboard focus.

**Record Atlas survey point** adds a sub-zone survey sample at your current
position, provided all existing survey samples on that map are more than 15 yards
away. It works with the Atlas closed. Manual points survive reloads. In **Legacy fill** mode, use
**Clean Redundant Points** to simplify the displayed map, or **Ctrl+Click** it
to clean every map with saved survey points. Each map retains crossing, perimeter
and overlap-boundary evidence; your displayed map and discoveries stay unchanged.
Cleanup is paused in the default traced-fill mode so its supporting points survive.
**Toggle Automatic Mapping**, above that button, starts enabled and saves your
preference. Turning it off pauses automatic sampling but keeps the manual keybind available.

No existing keybinding is overwritten. Escape closes the primary and secondary
windows. The book and its dialogs can be dragged and are clamped to the screen.
Dragged windows remember their position per character across reloads and game
sessions. Untouched dialogs retain their book-relative defaults instead of saving
screen coordinates when closed. Full reset clears saved positions along with other settings.
Help, Options and Creature Notes start to the right of the book. The Bestiary
shows damage observations below the portrait and Rumours in the loot panel.
The Locations filter starts on the left, with Ranks beneath it and
their right edges aligned. The narrower Share window starts on the right with
its bottom edge aligned to the book. Default dialogs follow the book and stay
inside the screen; restored positions are clamped for the current screen size.
The default-on **Always attempt to anchor to main window** option rechecks even
saved positions on opening. The effect picker prefers the book's right edge,
then the right edge of the next window. Filters
prefer the book's left edge, then its bottom, then the left of another window.
Help and Options prefer the book's right edge, then its left. Disabling the option
retains saved positions unless overlap or screen bounds require adjustment.
Opening any addon window checks for
overlap with all other visible addon windows and places it beside, above or below
them when possible. Dialogs opened from the book prefer a free edge of the main
book before falling back to unrelated windows. Pinned Notes and the locked spell-ID window retain their
positions; other windows arrange around them. Screen visibility takes priority
even for pinned windows. If no free space fits, overlap is minimized; oversized
windows shrink to fit the screen. Clicking an
addon window or one of its controls brings that window to the front of the other
addon windows.

The window's tab column is included in screen clamping and auxiliary-window
placement. At large UI scales the main window fits the screen with every tab
accessible. Windows opening on the right clear the tabs, including restored
positions; when space is crowded, placement protects the tabs before minimizing
content overlap. Unpinned Bestiary panels close when changing sections; explicitly
pinned Notes and the independent spell-ID utility retain their existing lifetime.

In the Bestiary, the list button left of Options opens the **Event log**. It records timestamped discoveries, knowledge awards, observed-cast alerts and sharing activity even with chat announcements disabled. This per-character history starts on first use, survives reloads and Bestiary resets, and keeps all events with newest-first pages of 50. Earlier events cannot be reconstructed. Transfer entries record the other character, creature, rumour count, Knowledge cost and outcome, including retries and failed delivery.

The gold cog immediately left of **?** opens **Options**, containing all settings
and **Reset Bestiary**, **Backup Bestiary**, **Restore Bestiary**, and a
**Whole-Fieldbook backup and recovery** group. **?** opens instructions and About. Both buttons toggle
their page and close the other page when switching between Help and Options.
Both pages share the last top-left position, so dragging either page also sets
where the other opens. Help includes a separate **Knowledge** block with sections
for earning knowledge through discovery and kills, and using it to share creature information.

New characters start with **Dark Mode** on. Existing characters keep their
current appearance. To use regular parchment, turn off **Dark Mode** under
**Options → General → Appearance**.

**Fieldbook backups** in Options, or `/fieldbook backups`, protects all eight
journals. Choose **Save Fieldbook**, review the date, source character and record
counts, then **Export selected**. Copy every numbered part into a separate text
file. To check or restore that file, choose **New import**, paste each part and
click **Add / check part**. Parts can arrive in any order; all parts and both
checksums must pass before restoration is available. Checking a copy does not
change your journals. Keep exports private: they include personal notes and
player identities. Reports are selective sharing documents, not backups.

A whole backup contains **both** the account journals and the current character's
retained journals, even when account tracking is off. It includes settings, logs,
annotations, Lore pages and reading positions, provenance, report receipts,
identity indexes and cross-journal links. Offline characters' separate journals
are unavailable to the addon; export on each character or use the file-copy
method below. Two recent whole backups and one automatic recovery copy are kept
in the account archive; saving another replaces the oldest saved copy. In-game
copies share SavedVariables storage and must be exported for protection against
file loss. Reload or log out normally to write them to disk.

Restore on the **same character** that made the copy. **Restore / reload** asks
for confirmation, saves a recovery copy, and replaces all account journals and
this character's retained journals, settings and logs on a fresh reload. This
also changes what other characters see in account mode. Newer records will be
replaced. Current Bestiary earned milestones, spending and delivery state remain;
old offers are not replayed. Surviving identity allocation counters and completed
one-time import markers are retained, so old character journals do not import
again after an older restore. A backup predating account mode restores the local
journals without silently re-importing them. Other characters' local files are untouched.
Select **Before last restore** to return to the previous journals. Malformed or
unsupported imports are refused; preserved invalid Lore/Treasure records remain
preserved. A late initialization failure puts the original roots back and pauses
the addon. Cancel the pending restore in the backup window, then reload to resume.

`/fieldbook backups` also works when a damaged main save blocks normal startup.
You can export the raw saved data before attempting recovery. Unsupported raw
copies remain exportable but cannot be applied by an incompatible addon. The
portable whole-backup limit is 256 MiB of encoded text, with 256 KiB export parts;
no content is silently truncated. The format has independent versioning and does
not require the exact addon version used by report sharing.

**For large archives or every character at once:** exit WoW normally, then copy
the client's **WTF** folder to a separate location. For focused copies, keep the
account's `SavedVariables/AzerothFieldbook.lua` and each realm/character's
`SavedVariables/AzerothFieldbook.lua` together, including available `.lua.bak`
files. The account file contains the shared journals and the whole-backup archive;
each character file contains its settings and eight retained journals. To recover,
close WoW, preserve the damaged/current files separately, and replace the matching
files from the same backup set. Then start WoW and inspect both tracking scopes.
Do not edit or replace these files while WoW is running. A copy of the addon
folder does not contain your journals. See [recovery and verification details](tests/WHOLE_BACKUPS.md).

The older **Backup Bestiary** button saves a dated **Bestiary-only** copy and opens its window.
It keeps the five most recent manual backups for the active account-wide or
character Bestiary; saving another replaces the oldest. Backups survive Reset
Bestiary. They include creature records, abilities, damage observations, notes,
locks, rumours and knowledge history.

For a separate copy outside the game, select **Export selected**, press Ctrl+C,
and paste into a text document to save. This includes personal creature notes.
In-game backups use the addon's saved files and cannot protect against losing
those files; log out or reload normally to save them to disk.

**Restore Bestiary** opens the dated list. Select a backup and review its date,
source and record counts, then choose **Restore this backup** and confirm.
To use an exported copy, choose **Import a backup**, paste with Ctrl+V, and click
**Preview import** first. Invalid, incomplete or unsupported text is rejected
without changing the journal. Portable backups support up to 4 MiB of text.

Restore replaces creature records and saves the displaced records as **Before
last restore**, a separate recovery copy that can be selected to undo a mistake.
Current settings, Event log and active offers remain intact. Knowledge history is
combined without repeating credited milestones or refunding spent knowledge.
Restores are available outside combat and need no reload to take effect.

Use the Bestiary filter menu to narrow the list by creature type, pending review,
location or rank. Long location lists scroll within the menu.

## World map drawer

The drawer slides out on the left below the map header. Click another journal’s
button to switch lists in place. Each list keeps its own search and filters.
Left-click a row to show its recorded locations, click it again to clear them,
or right-click to open that entry in the full journal.

- **Bestiary** shows the same observation and kill overlays as **Locations**.
- **Merchant’s Ledger** lists merchants, trainers and other services. Filter by
  role, contact source, favourites, recipes or duplicates. Selecting a contact
  shows their distinct recorded stops even if their type is hidden under
  **Merchants**. The pins match the row icon. Hover for coordinates and source.
- **Gatherer's Compendium** lists herbs and minerals with at least one recorded
  position on the map you’re viewing. Each row shows the gathered item's icon,
  or the profession icon when the item is unknown. You can select several at once.
  Click a resource to toggle its gold highlight and checkmark. Selections stay
  active while you search or filter the list. **Clear All** deselects every
  resource, including hidden rows, and keeps your search and filters. The map
  uses your choice of dots or item icons under **Options → General → Appearance**.
  Hover-only discoveries remain in the full Compendium. If the selection
  exceeds 512 markers, the map shares that limit across the selected resources,
  showing the most recent positions for each.

The drawer temporarily limits each world-map layer to the selected contact or
resources. Clearing the selection restores the usual **Merchants** or **Nodes**
filter. The minimap stays unchanged. Closing and reopening the map in the same
session restores the drawer. Changing zones clears the selected overlay.

## Bestiary

Search the Bestiary drawer by name or filter by creature type, rank and pending review.
The list shows faction and rank icons alongside each creature’s level range
in the displayed zone. A question mark means the zone has no confirmed reading.
The Bestiary page labels the overall range separately and shows local levels
beside location names only for creatures found in multiple zones. Filter to
one zone to display and sort by its recorded levels. Hover over a location
to check its levels and subzones.
WoW colours each end of the range by difficulty relative to your level.
The parchment follows **Dark Mode** and **Background brightness**.
**Tracking** switches between observations and recorded kills.
Reopening the same zone restores your search, filters, scroll position and
selected overlay. Left-click the active map button again to close the drawer.

Select a creature in the book to see its portrait and **Loot** side by side.
Five standard drops fit at once. Scroll for more, hover over an item to see its
tooltip or use the funnel to filter by quality. Right-click the funnel to reset
the filter. The **Skinning** and **Pickpocket** icons beside the funnel appear
only when this creature has recorded items from that activity. Click an icon
to see just those items. It glows gold while selected. Click again to return
to the main loot list.

Click the arrow beside the loot filter to sort by **Rarity**, **Drop chance**,
**Name**, **Count** or **Item ID**. Choose **Ascending** or **Descending**.
**Count** uses the number of items. **Drop chance** compares the unrounded
percentage for each row. Each character starts with **Item ID** in ascending
order and remembers one choice across loot views. Changing the loot order
leaves the creature list unchanged.

The main loot list shows ordinary drops first, then a grey **Quest items**
heading for drops linked to a quest or classified by WoW as quest items.
Older items can appear here even if their original observations lack a quest
link. Only rows marked **on quest** use quest-specific rates.

**Show all loot sources** is on by default. It adds **Skinning** and
**Pickpocketing** after **Quest items**. Uncheck it in the loot sort menu to
show only corpse drops, still grouped into ordinary and quest items. Your
character remembers this choice. Each section appears only when it has visible
items and sorts independently. If the same item comes from two sources, each
gets its own row with an independent drop chance and reset.

Hover over an item or open its chat link to see the top five sources recorded
in your active Bestiary. Hold **Ctrl** to see them all. Each line shows the
creature, how you got the item, the observed drop rate and the number of drops
out of eligible observations. The highest unrounded rate comes first. Ties
favour larger samples. This list includes Skinning and Pickpocketing even when
the loot panel shows only corpse drops.

**Show loot sources in item tooltips** starts on for each character under
**Options → General → Tooltips and cast IDs**. Turning off **Enable all AFB
tooltips** or hiding the Bestiary also hides these lines.

In the Bestiary loot panel, each row also shows the total quantity. A stack of
three on one corpse counts as three items and one drop.

- **Loot** counts distinct, readable corpse loot sources, including money-only
  corpses. Empty or unreadable windows supply no sample. The kill counter is separate.
- **Skinning** counts a successful player Skinning cast matched to a single
  readable creature loot source. Skinning someone else's corpse adds no kill
  or ordinary loot sample. An item can appear in both lists if you found it
  both ways. Older records stay in Loot because their source was never recorded.
- **Pickpocket Loot** counts matched successful picks, including empty picks.

Rows marked **on quest** count only observations while you have a related
quest. When Fieldbook identifies the specific item objective, it stops counting
once you finish that objective. If two quests need the same item, each source
still counts once. A quest flag without a verifiable match is skipped.

While your quest log is readable, Fieldbook saves counts by creature and
loot source for your active quests. These counts survive reloads and logouts.
When an item first reveals a quest connection, its rate includes eligible
misses from that attempt, even after hundreds of other loots. Each character
keeps separate pending counts in the account Bestiary. Completing or abandoning
a quest clears that attempt's pending counts. Learned item links and recorded
drop rates remain. The tooltip lists earlier unverified drops separately.

**Ctrl+right-click** a row and confirm **Reset item** to start that item's
statistics over for this creature and loot view. The row disappears until the
item drops again. Eligible misses count from the reset, including any before
the next drop. For example, if you reset one item after four corpses and loot
four more, that row might show **3/4 corpses · 75.0%** alongside an untouched
row showing **2/8 corpses · 25.0%**. The heading still shows eight observed
corpses. Kills stay intact. The reset affects the active Bestiary, including
all characters using it when account-wide tracking is on.

The Bestiary also remembers the last 128 sources per creature and loot view
across reloads to avoid counting reopened windows twice. This limit applies
only to duplicate detection.

The six tabs below the portrait leave the loot list in place. **Locations** is
the leftmost tab. **Recorded Abilities** opens by default. The Bestiary remembers
each character's last tab across creatures, book closures and UI reloads.
If you last selected **Locations**, creatures with no recorded zones open on
**Recorded Abilities**. The next creature with a known zone opens on **Locations**.
You can still open an empty map manually. To turn off this default, uncheck
**Default to Recorded Abilities for creatures with no locations** under
**Options → Journals → Bestiary tabs**.

Spell ID window shortcuts and spell reviews from **Combat Log** open
**Recorded Abilities** with the editor expanded for editable creatures.
Your usual tab stays saved. On a locked entry, unlock the creature to make changes.

**Offenses**, **Defenses** and **Behaviour** show recorded traits.
Locked profiles dim the checkboxes on **Defenses** and **Behaviour**.
Under **Options → Journals**, **Attempt to automatically infer spell offenses
from recorded spells** starts off. Enable it to select schools on **Offenses**
when a confirmed spell's in-game English description clearly identifies the
damage it deals. Inferred schools are labeled and stay out of shared reports.
Uncheck one to dismiss it for that creature. Check it again to record it yourself.

Use **Damage** to review ranges by creature level. Click a range to inspect
individual observations. WoW limits access to individual hits and its damage
meter reports totals. Check your combat log, then use **Record damage taken**
to enter the smallest and largest hits you took from that creature.
Locked entries remain readable. Unlock a personally encountered creature to edit it.

In **Locations**, click a zone beside the map. Gold highlights the selected zone.
Your character's portrait marks the current zone when it appears in the list.
A small gold star takes its place while the portrait loads. On your current
map, the arrow shows your position and facing. Coordinates appear in the
bottom-left corner when WoW supplies them.
Use the mouse wheel to zoom toward the pointer, up to 4×. Hold the left mouse
button and drag to pan. Expanding or shrinking the map preserves the view.
Opening a different zone resets the zoom.
Changing zones while browsing leaves your selected map open.
Scroll the buttons to see more zones. Click the arrow in the top-right corner
of the map to expand it up to the top of the model and loot panels. The
creature's portrait, name, summary and header controls stay visible as you
browse the list. Selecting a creature updates its portrait and loads its
model behind the expanded map. The vertical zone list moves below the map
with the legend beside it. Click the yellow-bordered down arrow to restore
the model and loot. The map
animates between sizes. Click the arrow again during the transition to
reverse it. Opening **Rumours** also restores the loot panel.
Reopening the book restores the compact view. The map uses the client's artwork
and explored terrain. Previously saved
kill locations remain available. Kill totals alone cannot recover missing coordinates.

**Locations** defaults to cyan observations. Click the sword
beside the expand arrow to show credited kills in violet. The sword glows
gold until you switch back. Each character keeps their choice across tabs,
creatures and reloads. With no recorded locations, the Bestiary centres the
**No locations recorded yet** guide across the panel. The map background,
controls and side legend stay hidden until you have a location to view.

The Bestiary records credited kills in either view, including on locked entries.
Violet markers show the creature's position when WoW provides it. Otherwise,
an **approximate** marker shows where you stood at the time of the kill.
If neither position is available, the kill still counts and earns its usual rewards.
Kill markers leave zone discoveries, subzones, zone levels and cyan observations unchanged.

Mouse over or target a creature to discover it. Once you have personally
encountered it, the Bestiary keeps recording locations through nameplates
and WoW's automatic enemy and interaction targets as you move. A shared
page alone does not count as a personal encounter.

**Options → Journals → New discoveries allowed via nameplates** starts off.
Enable it to let eligible nameplates discover new creatures. Soft targets
can only map creatures you have already discovered, even with this option on.

With enemy nameplates off, soft targets still work when WoW provides them.
They may cover only the creature you're facing. If WoW supplies neither,
mouse over the creature or target it. Fieldbook leaves your nameplate and
targeting settings alone. The cyan point marks where you stood.
Switching layers preserves your saved locations and the zone you're viewing.

Nearby observation recording is **enabled automatically after reload for
live testing**. The creature must be alive, out of combat and positively confirmed
within 40 yards. If WoW hides the creature's combat state, the Bestiary skips
the location. Your own combat state does not affect this check.
The Bestiary checks your position and eight directions at 14, 28 and 42
yards. Normally all 25 samples must resolve to one zone. If they consistently
resolve to a neighbouring zone, the Bestiary records your player map's enclosing
zone only when the game's live zone name confirms it.
If WoW returns no zone for all 25 positions, the Bestiary accepts the sighting
only on **Zephras Isle** and only when the player map and live zone agree.
Partial results, errors, restricted data and off-map samples still block recording.
No surveying or debug commands are required.
Clicking a creature still creates its entry even when location recording is
suppressed. A newly recorded zone announces **New Location Observed** when
creature announcements are enabled. Saved zones stay silent after reload.
If you discover the creature and the zone together, the discovery message
includes the zone. Further captures in that zone stay silent.

The Bestiary remembers up to 2,048 recent individuals until reload. Each can
contribute one observation. Once the Bestiary sees an individual in combat,
it skips further observations of that individual for as long as it remembers the sighting.
This includes the run back after combat ends and the time spent back at its
spawn point. A point recorded before the fight stays intact. Another individual
of the same creature type can still add a point. Saved map points survive reload.

The Bestiary attempts observation capture at most once per second per entry.
After a successful observation, move about 10 yards or change maps to record a
different individual. An unreadable combat state or a failed range or zone check
can be retried. New captures check the current position after movement.
Previously saved points are not refreshed just to update their timestamps.
Point history is sorted for eviction only when adding beyond its 256-point limit.

`/fieldbook debug locations off` pauses nearby observations until the
next reload. Use `on` to resume. Kill recording continues and saved points are retained.

Run `/fieldbook debug locations` to see which creatures WoW is exposing through
nameplates, `softenemy` and `softinteract`. Each row shows the readable name and
NPC ID, the last scan result and its age. A pending row is waiting for a scan.
If a later scan skips an already mapped creature, the row retains any earlier
successful result for that unit. The last saved point also identifies its source.

The report is read-only and works without a selected creature. It shows the
client's nameplate and soft targeting settings when available, plus fresh target
and mouseover checks and zone samples. Run it again to refresh. `zone` (default) or `continent`
selects the lookup map until reload. The report no longer runs bypass comparisons,
world-coordinate comparisons or wider compass probes.

This is a finite sampling heuristic. UI-map classifications can differ from
terrain zone lines; live accuracy remains under test.

Hover a dot to inspect its coordinates. One or two distinct positions remain
dots. Three or more nearby positions can
form translucent triangles with a soft glow around their outer
boundary, with every edge limited to **180 yards**. The **Brightness** slider
on the left of the Locations footer adjusts the terrain (20–100%, default 80%).
Markers and areas retain their brightness. This preference is shared by all Fieldbook maps and saved per character.
Distant groups and isolated points stay separate; points in a straight line
remain dots. Areas estimate kill locations or observer positions, rather than
an exact spawn boundary. Repeated samples at the same coordinate share one marker.
Each layer keeps up to 256 recent distinct positions per creature per map, across 64 maps.
Maps without a readable yard scale display dots only.

Location history follows the active account/character Bestiary, is included in
backups, and is removed with its creature entry. It is not sent in shared reports.
Older zone names use the client's map hierarchy when the name is unique. An
ambiguous or unavailable map may need another observation in that zone.
Select another data tab to leave the map.

**Account-wide tracking** has an individual checkbox for each journal under **Options > Data**:
Bestiary, Gatherer's Compendium, Traveller’s Atlas, Angler’s Almanac,
Merchant’s Ledger, Treasure Journal and Lorekeeper's Chronicle. Uncheck a journal to use
this character’s separate data. Existing choices inherit the previous global setting;
new characters default to account-wide. Annals always remains character-specific.
Expand **Azeroth Fieldbook** in WoW’s AddOns settings for the same **General**,
**Journals** and **Data** options as the book. Each menu immediately reflects
edits made in the other. A journal’s storage scope switches after `/reload`.
Shell appearance and Bestiary display options
remain character preferences; each other section keeps its browsing state with
its active journal.

Each additional section merges the character’s existing data once into
`AzerothFieldbookAccountDB.sections`. Original character databases remain intact.
Gathering combines resource observations; Atlas preserves records and remaps
route/place links; fishing combines identities while retaining distinct catch
facts; Ledger preserves distinct contact identities and references. Lore preserves
distinct entries, pages, annotations, reader positions and original export identities;
Atlas links use their original character's saved reference mappings. Treasure
preserves kinds, encounter histories, original identities and private metadata.
Characters already migrated before Lore/Treasure support import only these newly
eligible sections once; the earlier section markers remain in place. Repeated
logins do not repeat imports. Opting out returns to the original character
journals; later edits in the two modes remain independent after their first
import. Section resets, reports and Bestiary backups retain their existing scope.
Shared storage is loaded as each character logs in; it cannot read an offline
character’s SavedVariables. Unsupported future schemas defer account migration
and leave the original data untouched.

An actual import produces one grouped chat summary naming the imported sections
and any deferred sections. It explains the one-time import and retained character
journals. Disabling confirms that account data was not copied back; re-enabling
existing journals does not announce a fresh import or re-import later character
changes. Ordinary later logins do not repeat the summary. Detailed warnings for
unsupported saved data remain available.

Each character's existing journal is merged into the account journal once, the
first time that character loads with account tracking enabled. Creature records,
kills, discoveries and earned/spent knowledge combine; repeat logins do not import
them again. Abilities, traits, locations, damage records and rumours are combined.
Notes combine within the existing editor limits; existing account decisions win
conflicts. Original character journals retain all their data, including conflicting
notes and spell IDs beyond the ten-ID limit. Switching modes after the first import
keeps the two journals independent. Sharing transactions remain owned by the
character that started them, using the active journal's knowledge balance.

Target or mouse over an attackable NPC to record its readable name, creature
type, level range, location and model. Players, pets, vehicles and
player-controlled creatures are excluded. NPCs with an explicitly readable Alliance
or Horde affiliation are excluded unless personally identified as a quest enemy:
the native tooltip must match an unfinished kill objective in your current quest
log. Quest relevance, a quest title, party progress, item drops or interaction
objectives alone do not qualify. A subtitle such as a rank or clan is allowed;
recognized service titles (including flight masters, vendors and trainers) and
readable civilian labels/flags remain excluded, even for matching kill objectives.
Service recognition uses native localized labels and English role names/suffixes.
Unrecognized subtitles on clients other than enUS/enGB remain conservatively
excluded. Missing or restricted evidence cannot grant a new exception; try
observing outside combat.
Once verified, that creature remains eligible after quest completion or abandonment,
including across reloads, account imports and Bestiary backups. Previously hidden
pages become visible again when verified, retaining their notes, loot and knowledge.
Later explicit civilian/service evidence removes the exception and hides the page
again without deleting its contents.
The Bestiary can record attackable Windshaper Guardians and Elementalists on
Zephras Isle without a kill objective. This also applies to Forsaken Seekers,
Herbalists and Thugs at Bathran's Haunt and to Blademaster Kaijo. The Windshaper
and Bathran's Haunt entries show the Horde crest even when the client omits
their faction.
Other faction entries are hidden from the list and count after live identification;
older entries without faction evidence remain visible until identified again.
Neutral or unavailable faction results keep the normal eligibility rules.

The creature list supports creature-type, location, rank, review-state and text filters.
The scrollbar arrows move up to 17 rows, keeping one creature in view between full pages.
Earned stars and crowns appear beside creature names. Personally encountered
creatures with an unknown level show a skull in that slot until a readable level
is recorded; shared-only creatures keep their question mark. Skull entries sort
above all numeric levels for maximum-level sorting (first descending, last
ascending). The information panel also uses a slightly larger skull raised by
2 pixels to align with the text.
Hover over an overflowing
name to slowly reveal the full text; leaving the row resets it to the beginning.
Bestiary **Locations** lists zones, using the client’s parent zone map when
available. Hover an individual zone name in the creature summary to see the
sorted historical subzones. New automatic observations record only the zone
and observer position; kills add no subzone evidence. Historical subzones
survive backups and account-wide merges.

Existing location data is repaired where a subzone’s parent zone is supported by
recorded evidence. This includes Sentinel Tower when Westfall is also recorded
as a location or observation/kill map. Known associations retained in saved
subzone history can repair other entries with matching zone evidence. Repairs also
update locked location snapshots and discovery-credit keys, preserving earned
Knowledge. Ambiguous old names remain intact rather than being guessed or deleted.
Reports continue to share zone names only; private subzone history is not added
to the sharing protocol.

Creature tooltips also show recorded kill counts by default, including on
unlocked entries. Toggle **Show kill count in creature tooltips** under Options
→ **Tooltips and cast IDs** to hide them; the preference is saved per character.

Search by creature name, creature type, or an item in the observed drop table.
Full and partial item names match, including items listed under **Skinning**.
Search includes pickpocketed items while **Show all loot sources** is on.
The square arrow beside Search opens **Sort**, with **Name**, **Kills**, **Max
Level**, **Min Level**, and **First Encountered** and separate **Ascending** / **Descending** choices.
It defaults to **Name / Ascending** and remembers your character's selection.
First Encountered sorts oldest first when ascending and newest first when descending.
Skulls count as the highest maximum level; other missing levels or encounter
dates stay last in either direction. Previous/Next follows the same
order as the filtered index.
Click **Index** to show or hide the A–Z shortcuts. A letter jumps to its
first matching creature. Letters with no matches are grey and unclickable.
To hide both the button and the shortcuts, enable **Hide index from the Bestiary**
under **Options → General → Appearance**. This setting starts off for each character.
Filters combine. Totems, gas clouds and entries with unreadable or unspecified
creature types share the **Other** filter.

Each creature entry can contain:

- Confirmed and pending observed abilities, optional field notes and effect tags.
- Optional spell IDs, hyperlinks or case-insensitive searches by full or partial spell name.
- Personal damage observations with separate player and creature levels. Equal-level records are recommended; other levels are supported.
- Observed offensive spell schools, resistances and immunities.
- Observed disposition, combat style and behavioural traits. A separate Tameable portrait badge records explicit game tooltip information (English clients, when revealed by the game, such as Beast Lore). Missing or unreadable data remains unknown; previous manual marks do not establish this badge.
- A deduplicated kill counter based on tag eligibility for a recently observed
  creature. Eligible deaths count regardless of who lands the killing blow,
  including pets, party and raid members, or outside help. Mob level, XP, actual
  loot drops and the group's loot distribution do not gate credit. Denied tags
  do not count. Death and readable eligibility must belong to the same creature
  GUID. First discovering an old corpse cannot add a kill. If you saw another
  player's tag during combat, a later corpse inspection alone cannot grant
  credit after that tag clears.

Magic schools are color-coded in the creature summary. Creature observations
remain manual where the client does not expose reliable addon-readable evidence.
Under **Behaviour → Traits**, check **Interrupts** when you see a creature
interrupt a spell cast.

The exact English monster emote **"attempts to run away in fear!"** can record
**Flees at low health** automatically for an existing personal entry when the
client supplies readable text and sender. A readable creature GUID identifies
the entry directly; if the GUID is absent, the sender must match a currently
watched, readable creature with no conflicting personal IDs. The summary and
Behaviour panel show it in blue with **[A]**, and its checkbox tooltip explains
the source. Player chat, ambiguous names and restricted payloads cannot establish
the behaviour. Unchecking removes the mark until fresh automatic evidence
restores it. Previously observed behaviours retain their cyan **[A]** provenance
when unchecked or rechecked. Backups and account merging preserve that history;
recipients receive normal unverified Rumours, not automatic confirmation.

The Bestiary records **Calls allies** when a creature calls for help or
reinforcements. An emote such as “Mossflayer Scout attempts to get help!”
counts even if no allies join the fight.

The English **“becomes enraged!”** emote marks **Enrages** on the speaker's entry.
With automatic ability recording enabled, observing an **Enrage** cast or buff
with spell ID **8599** records both the ability and the trait. The emote alone
records the behaviour. Seeing both sources announces the trait once.

Under **Options → Tooltips and cast IDs**, enable **Show behaviour traits in
creature tooltips** to display checked Behaviour traits on creature tooltips,
even without displayed abilities or kill counts. This separate option is on
by default and excludes Disposition, tameability and unverified Rumours.

**Hostile** and **Neutral** use Blizzard's tooltip red/yellow reaction colours
in basic information, based on
the watched creature's readable reaction to you. They have no Behaviour checkboxes
or **[A]** marker. Fresh observations quietly update the single disposition, even
on locked entries, without chat or Event log notices. Unknown, restricted and
friendly reactions are skipped. Existing client-verified marks migrate into this
field; old manual marks require a fresh client observation. Disposition reflects
your own observations and is not offered as a shared behaviour claim.

Each **Level Range** number uses Blizzard's creature-difficulty colour relative
to your effective player level: grey, green, yellow, orange or red. Range endpoints
are coloured independently and refresh when your level changes, including on
locked pages. Unknown levels retain the skull; unavailable colour data leaves
the recorded numbers readable without colour.

**Locations** use the minimap's territory colours: green for friendly, amber for
contested, red for hostile/arena and blue for sanctuary. Other readable territory
types use the minimap's normal font colour. Zone status is learned quietly as
you visit, stored separately for each faction, and retained through backups and
account merging. Older or shared locations remain uncoloured until their territory
has been observed for your faction. Subzone PvP overrides do not recolour a whole
zone; restricted or unavailable data is ignored.
Automatic behaviours and verified abilities can update locked entries; manual
editing still requires unlocking.

Each newly automatic or restored behaviour or ability produces one chat notice and one
Event log record naming the creature and observation. Repeated evidence produces
no duplicate notices, including after reload. The discovery/Knowledge chat
settings do not suppress these automatic-record notices.
If a flee message does not record, `/fieldbook debug` now reports monster-emote
counts, readable flee matches and the last decision: missing identity, restricted
data, ambiguous matches, missing personal entry or already recorded.

**Automatically record verified creature abilities** is on by default under
Options → **Ability recording**. Enemy casts with readable spell IDs are confirmed
automatically, including during combat, for an attackable target or mouseover.
Cast starts, channels, empowered casts, successful instant casts and ongoing casts
provide evidence. An interrupted cast still shows that the creature attempted
the ability. Readable buffs are also recorded, outside combat. Both receive their
spell IDs and a light-blue **[A]** marker with a tooltip explaining the source.
Pending matches become confirmed; manual notes and tooltip choices are preserved.
For buffs, the marker means the buff was present on the creature; its caster may
be unknown. Buffs with a known different caster are skipped.

Player Loss of Control effects also supply readable spell IDs. Only a matching
player aura whose public source resolves to an eligible NPC can confirm that
creature's ability. If an unknown caster is identified through a nameplate
and nameplate discoveries are off, you can still click the spell portrait
to assign the ability. Automatic records receive cyan **[A]** with a player-effect
tooltip; existing origins, notes and tooltip choices are retained. The same
automatic-recording option applies. Missing spell names use `Spell ID <number>`
until resolved manually. This does not record behaviour or immunity traits.

Buff capture requires both you and the creature outside combat.
Player-controlled units and restricted data are skipped. While enabled, a fresh
verified observation restores a removed or rejected ability, including old
name-only removal flags. Turn the option off to keep a verified ability removed.
Each newly recorded or restored ability produces a chat message and an Event log
entry with its creature, name and spell ID; repeated scans and reloads are silent.
Existing records and the setting persist across reloads; disabling the option
leaves records intact. A previously disabled buff-recording preference also disables
automatic cast confirmation. Name-only casts, historical encounter imports and
casts seen with the option off retain the existing pending-review behavior.
An ID visible in the spell window can still be restricted to display only; the
addon cannot save it or infer it from hidden data. Capture works with the window
hidden. Buff capture retries
after combat, on target/mouseover and aura changes, and once a second while watching
a creature. Editing and saving an automatic entry makes it a personal note;
verified player Loss of Control evidence remains attached to the same spell ID.

Confirmed abilities appear in NPC tooltips whether the creature entry is locked or
unlocked. Each ability checkbox toggles its tooltip display and defaults to on;
the checkbox remains available while the entry is locked. Existing OFF choices
are preserved. Pending and rejected abilities remain hidden; locking or unlocking
an entry does not change tooltip visibility. Resolved abilities include their spell
icon on the left when available. Hold Ctrl while hovering over a creature to
expand available spell descriptions beneath the ability names; release Ctrl to
collapse them. A grey **(Ctrl for details)** hint appears when a displayed ability
has readable details. Unresolved abilities remain name-only, and unavailable or
restricted descriptions are omitted.

Known defenses appear below abilities as compact **Resists: Fire, Frost** and
**Immune: Fear, Stun** lists, without holding Ctrl. Only recorded school and
effect marks appear; empty categories, expected immunities and unverified rumours
are omitted. The main tooltip toggle also controls these lines.

The ability editor starts open and remembers each character's last choice across
`/reload` and login. Click the thin divider labeled **Hide ability
editor** to give recorded abilities more room. **Show ability editor** restores
your draft. Clicking **Edit** on a recorded ability also opens the editor.

In the ability editor, enter a full or partial localized spell name, such as
`power word: shield`, and press **Enter** or **Resolve** outside combat. The
Bestiary searches the Forever spell catalog, including spells your character
has never learned. Exact names appear first. If several spells match, choose
by name, rank (when available), or ID. Hover a match for its spell tooltip.
**Confirm** saves the selected spell to the creature.

The **Last detected spells** footer beneath the optional spell ID field keeps
four numbered cast IDs for each creature, oldest first. A fifth cast replaces
the oldest; changing targets or pages preserves the history. Hover a slot for
its spell tooltip and local detection time where the client permits it.
Right-click a slot to clear it. Readable IDs already recorded are hidden. An ID
awaiting a name on a pending ability stays available for manual review.
Saving a linked ability clears a lone restricted hint; multiple restricted hints
stay available for individual dismissal because the addon cannot match them
against the typed ID. A later restricted cast can appear again. Hints last for
the current session only and disappear on reload/logout. They work with the
Spell ID window hidden and automatic recording off, and have no timeout.

Open **Combat Log** beside **Confirm** when editing or beside **Show ability editor** when collapsed. Locked creature pages and the Bestiary home page keep the button in the same position as collapsed pages.
The drawer starts on the newest **Saved spells**. Each new row identifies what was
observed, such as an enemy cast, a buff on its recipient, or your own interrupted
spell. **Debuff on you** saves the debuff name and spell ID whenever WoW makes
them readable, even with the book and spell ID window closed. It identifies the
NPC caster when possible. Otherwise the row shows **Unknown source**, and its
tooltip keeps your target at the time for review. When WoW hides the caster, **Buff on** still identifies the recipient and
the log saves the readable spell ID. Hover a spell name or ID for its tooltip and
the selected target, mouseover and target's target at the time, including any
readable NPC IDs. On **Your interrupted spell** rows, the spell belongs to you.
**Interrupted by** identifies the attacker when the event supplies a verifiable
creature. A readable control
spell on you can be saved with **Unknown source** and reviewed after a reload.
The target snapshot stays available for manual review. Encounter summaries
and death-recap damage show when Fieldbook received the record.

Choose **Live feed** to see the last 256 incoming Blizzard combat messages and
additional control effects on you from this UI session. The feed runs with the
book closed and General chat selected. It works with Advanced Combat Logging and
file logging off. Blizzard sends messages through the profile selected in its own
Combat Log tab. Outside combat, use `/fieldbook log all` to select **Fieldbook All**
for both views. It includes every event and unit group Blizzard offers, including
enemy casts, beneficial auras, refreshes, interrupts and dispels. Blizzard's
filter buttons let you switch back. Use `/fieldbook log` to check the active
filter, delivery, file logging and recent target aura activity.

Hover a live row to read the sentence. When WoW supplies a readable spell link,
hover it for its ID or left-click it to keep the ID under **Saved spells**. A
**Linked spell** keeps the time and target context of the original message.
The link alone gives no caster or recipient.

To investigate a particular buff, type `/fieldbook watchbuff Bloodlust` using
the buff's name in your game language and keep the creature targeted. Fieldbook
checks target aura updates and retries the named lookup while the watch is
active. When WoW returns a readable ID, it prints the number in chat and as an
**AFB** line in Blizzard's Combat Log tab, saves **Buff on** the creature, and
stops watching. A hidden caster stays unknown. The watch
works with the drawer and Spell ID window closed. Use `/fieldbook watchbuff off`
to cancel. For a separate disk record, toggle Blizzard's `/combatlog` before
and after the fight. Standard file logging works with Advanced Combat Logging
off. [Mage-Lord investigation and file search](tests/AURA_ACCESS_FINDINGS.md)

Hovering a spell with an observed ID asks WoW to display that exact spell. If
only a readable name is available, **Name match only** marks a possible tooltip.
Click a blue creature name to open its entry. On a spell linked to an unlocked
creature, click the name or ID to fill in an ability draft for review. Your own
interrupted spell is for reference. **Confirm** saves the edit. The journal can
keep two observed spells with the same name and different IDs.

Use **Older**, **Newer** or the mouse wheel to browse. Saved spells are per
character and survive logout and `/reload`. A pink asterisk marks a restricted
field that WoW may display during the session. After reload it reads
**Restricted**. A later readable observation can fill in the field. **Clear**
asks for confirmation before erasing the saved spell rows. The live feed expires
on reload or logout.

The **Spell ID window** shows only populated sections and grows upward from its
bottom edge. Caster names appear when available. Right-click a section to dismiss
it. Creature locking can suppress observations even when spell IDs are restricted.
Empty windows retain the header unless auto-faded.

**Options → General → Spell ID window → Ignore Dazed (spell ID 1604)** starts on.
Many creatures can daze you with a melee hit. When WoW reveals that ID, the
Bestiary skips the effect in the spell displays, **Saved spells** and automatic
ability recording. The filter leaves other spell IDs, restricted IDs and
previously saved records alone. You can still add Dazed manually.

**Options → General → Highlight restricted data in pink** marks restricted
fields in the observed spell-ID window, Last Spell ID and Bestiary footer
detected-spell slots, plus retained aura-tooltip text. It starts on and colours each field
independently without reading restricted contents.

Locking protects manual edits, pending observations and the displayed basic snapshot.
Client-verified disposition continues to update quietly.
Fresh automatic **[A]** abilities and behaviours can still be recorded or restored.
Knowledge from kills and discoveries continues while locked. Unlock to resume manual editing.
Personal ID Logs and Notes remain editable while locked.

On an unlocked entry, **Resolve** beside an ability looks up its recorded spell
ID (or exact name) outside combat and confirms it in one step. The ability adopts
the spell's canonical name and tooltip, removing its pending and automatic-origin
labels while preserving personal notes, effects and tooltip visibility choices.
Unreadable spells leave the record unchanged. Resolve is hidden once the ability
is confirmed with a spell ID; pending or unlinked abilities retain it.

Delete removes the selected creature and its saved records after you type
`delete` and press Enter. Deselect the creature before targeting or hovering over it again to add a fresh entry;
this suppression survives reloads. Historical damage-meter records can enrich
abilities on existing entries but cannot create or restore a creature. Deletion
markers also survive Bestiary backups and protect against character imports.
the Event log calls this **Entry restored**, with no repeat discovery award. Previously
credited milestones and spending survive deletion, so deleting and rediscovering
an entry cannot repeatedly earn its knowledge. Ability effects include
school-specific resistance and immunity tags, plus effect immunities including
Fear, Polymorph, Bleed, Stun, Root, Snare, Silence, Interrupt, Poison and Disease.
The **Defenses** tab shows **Effect immunities** alongside school resistances
and immunities. Check or clear an effect to update your observations. Use
**Fire → Immune** for immunity to Fire damage from burning effects.

**Options → Expected immunities → Show expected immunities** defaults to OFF.
This is optional type-based guidance, not knowledge your character has observed.
When enabled, personally encountered Mechanical creatures show expected **Bleed**
and **Fear** immunity. Known types other than Humanoid, Beast or Critter also show expected
**Polymorph** immunity. Unknown/unclassified types produce no Polymorph suggestion.
The summary says **Expected Immunities:** and checkbox labels carry **[Type]**.
Uncheck an expectation on an unlocked entry to override it; the choice survives
reloads, backups and account merges. Checking it again records your own immunity
mark. Hiding expectations preserves both recorded marks and overrides.
Expectations are excluded from shared reports; explicit marks are shared as
unverified rumours. An unmarked effect means unknown.

Mechanical guidance follows the general Classic rules described by
[Mechanical](https://warcraft.wiki.gg/wiki/Mechanical) and
[Fear effects](https://warcraft.wiki.gg/wiki/Fear_effect). Polymorph guidance follows its
[Humanoid/Beast/Critter targeting restriction](https://www.wowhead.com/classic/spell=118/polymorph), not a verified immunity result. Exceptions
and Forever changes remain possible. Burning effects such as
[Ignite](https://warcraft.wiki.gg/wiki/Ignite_%28Classic%29) deal Fire damage.

Creature and location discoveries still appear in chat and the Event log, but
award no knowledge. New levels award no knowledge either. Unknown levels display
a skull; qualifying kills can earn points regardless of readable level.
Flying and flight paths require active targeting or the mouseover-open keybinding;
passive hovering does not record observations from the air.

Each creature awards +1 for the first kill, +1 for silver (25 kills), +2 for gold
(50 kills), and +3 for a crown (100 kills). Multiply each award by 1.5 for Elite
or 2 for Rare, then round down to a whole point. Rare Elites use 2x, without
stacking. Normal creatures earn 7 total, Elites 9, and Rares 14.
Previously earned balances and spending are preserved; existing personal kills
receive any uncredited milestone rewards once on load. Deleting an entry does
not reset milestone credit. The book shows lifetime **knowledge earned**;
sharing shows **available** knowledge after spending and active reservations.

Sharing costs 1 base point for new basic information plus 1 per selected rumour.
Multiply the report total by 1.5 for Elite or 2 for Rare (including Rare Elite),
then round down. Already-known basics are excluded before multiplying. Send
reserves the maximum cost; acceptance commits the adjusted cost. Beast Lore
remains free.

## Sharing and Rumours

Choose **Compare** above the Bestiary footer to invite a player by full name.
A friendly player target fills the name for you. You can also right-click that
player's portrait and choose **Compare Bestiaries**. Both players need the same
addon build, with incoming sharing enabled, outside combat and chat restrictions.
Updated clients automatically compress catalogues and reports when doing so
saves a whisper. Transfer speed adapts to the client's chat throttle.

After the invitation is accepted, each creature has a **You** column and a
column for your friend. Select a creature name to inspect both players' basic
facts, shareable traits and Beast Lore availability. Check individual entries
to send or receive, or use **Select all to send** and **Select all to receive**
across all pages of the current search. **Propose exchange** gives the other
player the checked entries and both cost breakdowns to review together.

Each sender pays for their own outgoing reports. The totals include each
creature's rank multiplier, known-basic waiver and free Beast Lore. The balance
needed to reserve can exceed the final cost because each outgoing report
reserves its maximum until acceptance. Delivery proceeds one report at a time
in each direction. Received traits appear in **Rumours** with their source.
Stopping an exchange keeps the reports already delivered. A paid report with
an uncertain receipt can be retried through **Share**.

Options includes **Block incoming offers**, off by default and saved per character.
Enable it to automatically decline new offers and close unaccepted offers, with
no knowledge spent by the sender. Outgoing sharing and already accepted deliveries
continue normally. Turn it off to receive offers again.

The Share, incoming-report and recipient windows follow **Dark mode** and
**UI background brightness**, including changes while they are open. Use
**Save name** beside the recipient field to keep common recipients. **Names &
history** opens saved names, the 20 most recent recipients and the latest 100
report attempts. **Use name** fills the recipient field; press **Send offer**
separately. Remove saved names from the address book without removing their
history. Names and history persist in this character's sharing store; resetting
the Bestiary clears them.

To fill **Recipient character** from chat, click inside the field, then
**Shift-click a character name in chat**. This replaces the field with their
full name; sending and saving remain separate actions. Active transfers keep
their recipient locked.

Each history entry shows the creature, recipient, date, outcome and actual
knowledge spent. Only **Delivered** confirms receipt; pending, declined, failed
and uncertain deliveries remain distinct. Retries update the same entry. The
Share window also shows the last report for its captured creature and typed
recipient. Existing last-transfer data is retained when upgrading; older Event
log entries remain in the Event log.

Select a creature, press **Share**, enter one recipient's **full character name**
(including their surname if they have one), and select any existing traits you
want to share from the two-column list. Self-offers are rejected before any
knowledge are reserved; matching ignores capitalization and extra spaces. Each selected rumour costs one additional
knowledge; there is no two-rumour selection cap. Names are realm-free; no realm is required or
appended. Spaces, localized letters, apostrophes and hyphens in names are preserved.
The composer captures the creature when opened; changing targets or book pages
does not change the report. Both players need this compatible development build
and must be outside combat and chat restrictions. Both players must have the
**same installed addon version**. Sharing protocol 4 exchanges the TOC version
before offering a report and when retrying a paid transaction. A version mismatch
shows both version numbers when available, sends no report data and spends no
knowledge on a new offer. The initial compatibility check shows a **20-second
countdown**. With no reply, it explains that the addon may be missing/disabled or
the player offline, restricted or lagging, releases reserved knowledge, and enables
a fresh send attempt. Silence alone is not treated as proof of a missing addon.
Native delivery to a recipient with a surname, acknowledgement,
and separate attributed imports were confirmed in game under the earlier pricing.
The new pricing and larger selections have automated coverage; remaining live checks are listed in
[tests/SHARING.md](tests/SHARING.md).

**Send offer** enables when a valid creature report is captured, enough knowledge
are available, no outgoing report is pending or unresolved, and addon messaging
is ready outside combat and chat restrictions. The status text identifies the
current blocker. Character identity and messaging registration are retried at
login and when returning to the world or leaving combat. Recipient spelling,
self-sharing and receiver compatibility are checked when sending.

| Report | Base sender cost (before rank multiplier) |
| --- | ---: |
| Name, NPC ID, creature type, recorded levels and locations | 1 knowledge if new; otherwise free |
| Those basics plus one unverified rumour | 2 knowledge |
| Those basics plus two unverified rumours | 3 knowledge |
| Those basics plus three unverified rumours | 4 knowledge |

Base cost is **1 knowledge for basic information + 1 per selected rumour**.
Apply Elite **1.5x** or Rare/Rare Elite **2x** to the total and round down.
Selecting more rumours immediately updates the total and resulting balance;
insufficient available knowledge disable sending.

Individual pending or confirmed ability names (including manual abilities),
offensive schools, school resistances, school/effect immunities and behaviours are selectable.
An ability selection says only that the creature casts that named ability;
its private note and effect tags are excluded. Names containing sentence
separators are not selectable. ID Logs, personal Notes, damage, kills, stars,
locks and confirmations are never sent. Unverified received rumours cannot be forwarded. Once you explicitly verify a
claim, its personal journal record is eligible for sharing like your other records.
A spell ID identifies a spell; it is not proof that this creature casts it.

Opening, previewing and cancelling the composer are free. **Send offer** reserves
the maximum cost, including the rank multiplier and rounding. An unavailable or incompatible receiver, decline, cancellation, or
timeout **before commit** releases that reservation. After the recipient accepts,
their current journal determines whether the report adds any new basic information.
If those basics are already known, remove their base point before applying the
multiplier and rounding. The sender commits the adjusted total, releases
the unused reservation, and receives a chat notice and a Share status explanation.
This also applies when the recipient has broader levels or more locations; new
or conflicting basic information retains its base cost of one knowledge. Each
selected rumour adds one base point before the multiplier. A matching basics-only report settles at zero knowledge.
The sender commits the final cost before authorizing import. A receipt acknowledgement
completes the report; an API success alone does not. A missing acknowledgement
leaves delivery **unknown**, with the knowledge still spent. Reopen Share and use
**Retry status**: the same transaction can be reconciled at most three times
within 24 hours, without a second charge. After that it can be closed as
unresolved, with no refund. A new report is priced separately.

Recipients see the sender, creature, claims, conflicts and whether the report
adds information before choosing **Accept — free** or **Decline**. Acceptance
alone does not import: the sender must subsequently commit. Shared basic reports
are stored separately from personal records. The book names their sender with
**Shared by** inside the viewer until you personally encounter the creature;
hover that label for every sender and the encounter/lock status.
Each shared report in Rumours also names its source. Sender names use their
class colour after the game identifies them as a player through your target,
mouseover or party/raid roster. Full surnames must match. Verified classes are
saved locally when shared reports arrive or source names are displayed, keeping
their colours after logout or reload. Unknown classes are filled in when later
observed; until then they stay grey, as does the Shared by
label. Received reports never supply class identity. Local names
and creature types win conflicts. A locked page retains its displayed basics.
Unlock it to include additional shared information in the summary.

**Known Beast Lore** appears in a beast's header once you record or receive
lore for it. Click to read the record below the tabs. Click again to return
to the previous tab.
Locked entries also show Beast Lore. Casting Beast Lore on an identified
target or mouseover records the public native tooltip's revealed fields in a
scrollable box: damage, health, armour, resistances, diet, tameability, abilities
and other revealed text where the client provides it. The record includes the
observed creature level; values are a snapshot of that observation, not a
promise for every level or instance. The capture waits up to five seconds for
delayed fields and checks the original creature GUID. English lore labels are
currently recognized; hidden/unreadable information is never inspected or guessed.

Lore is read-only and shown as **Locked • Verified**, independently of the main
entry lock. Further client observations can update it. **Send Beast Lore** accepts
a full name including surname and sends an offer using the normal compatibility,
accept/decline, receipt and retry flow. It costs **0 Knowledge**, even for an
unknown creature and when the sender has no points. Receiving earns no points.
Both players need the same addon version. Accepted lore is stored directly with
sender attribution, rather than as an unverified rumour; personal observations
take precedence over received lore. Sender provenance comes from the message
transport; addon messages cannot independently authenticate another client's
observation. Lore survives reloads, account migration and backup/restore.

Beast Lore progression rewards remain future work. See [in-game checks](tests/BEAST_LORE.md)
for the capture and delivery checks still required on the live Forever client.

The green **Rumours** button appears beside **Notes** only while the creature
has unverified claims. Click it to review them in the loot panel. Click again
to return to loot. Verifying or rejecting the last claim restores loot
automatically and gives the creature's name more room.

Every received claim starts unverified and is attributed to the actual sender's
full character name, including any surname. Hover a row for its source details.
Click its **green tick** when you have verified the claim: it becomes a confirmed
ability or the corresponding offense, resistance, immunity or behaviour in your
personal journal. Existing ability notes, effects and tooltip preferences are
preserved. Unlock a locked entry before verifying. Confirmed abilities use the
normal ability-confirmation and tooltip-checkbox rules; accepting a report alone establishes no traits.

Recording matching data manually or confirming an observed ability removes all
matching rumours, across senders. Ability matching uses the name (ignoring case
and extra spaces) or a shared spell ID. Reports of facts already in your journal
do not add new rumours. **x** rejects a rumour and remembers that decision.
A later report of the same claim shows **Previously rejected** in the incoming
offer and the Rumours list, even from another sender. While reviewing rumours,
scroll down to inspect shared basic reports, including those on locked entries.

Receiving and rumour edits award **zero** knowledge. A later genuine encounter can
still earn the first personal discovery and previously uncredited levels/zones,
even if the report already contained them. Normal reloads preserve earned credit,
spending, accepted incoming reports and receipt deduplication. Uncommitted outgoing
offers are cancelled on reload; committed ones become unknown until retried.
Both existing full-reset paths intentionally erase the journal, credit ledger,
spending, rumours and transfer history, and cancel in-memory transfers. Normal
entry deletion retains the ledger and transaction receipts.

Reports retain the 2,048-byte and eight-location limits; an oversized report is
refused rather than silently shortened. Storage permits 500 creatures with shared
records, sixteen basic reports and 32 rumour records per creature (including
review history), three incoming transfers, and 512 recent transaction receipts.
Active duplicate claims from the same character are suppressed; different sources
keep their own attribution. A new report of a previously rejected claim reuses
its existing source record and is flagged for review. There is no copy/paste export in this first version.
SavedVariables cannot provide crash-proof delivery or resist edited saves/clients.

The ? menu includes account-wide UI scale (50–150%, default 100%), applied when the slider
is released. The minus and plus buttons beside **100%** apply five-percentage-point
changes immediately, so you can adjust scale without dragging the slider.
The account-wide Text size slider offers seven one-point steps from -3 to +3,
centred on Default (the existing fonts at 100% UI scale). It preserves the
relative sizes of headings and body text. Choose **Apply / reload** to apply it;
**Default** restores the original text sizes. UI scale remains independent.
Knowledge award chat messages are enabled by default and can be disabled. Discoveries
and their knowledge awards share one Bestiary announcement, using the creature's
resolved name and observed type, level and location; unavailable details are
omitted. Kill rewards show the name and type with 25/50/100-kill milestones.
The addon prefix is cyan, bracketed rewards are yellow and parenthesized details
are grey. With knowledge messages disabled, the separate discovery setting can still
show a discovery notice without its knowledge amount.

Sharing combines the first name and surname returned separately by Forever's
character-name API, keeping the full name for self-offer and recipient checks.

If an incoming report is rejected before its preview appears, the sender now sees
which check failed: incoming blocking, a full queue, report chunks/data, recipient
identity, timestamps or storage limits. The recipient's Event log records the
reason, including local validation details. Rejection before acceptance spends no
Knowledge. Both players need the updated build for these diagnostic replies.

The creature list shows up to 18 entries at once. An asterisk marks an
**unlocked** entry. The **Pending** filter includes unlocked entries and any
creature with a pending ability, even after a manual or automatic lock.
Green names indicate outstanding rumours. Select **Rumours** to review shared
information in the loot panel. Use the green tick to verify a claim or the
cross to reject it. Longer reports scroll within the panel. Click **Rumours**
again to return to the loot list.

The Bestiary preview first tries a matching live target or mouseover, preserving
that individual's appearance rather than choosing a model from the creature ID.
Opening at mouseover prioritizes that unit. If the unit is unavailable, restricted,
or fails to load, the preview falls back to the creature-ID model. This does not
save an appearance for later visits or enumerate all possible racial variants.

## Spell IDs and personal notes

The target cast bar can display **Last Spell ID**. It remains for up to one
minute, clearing when the target changes, another cast starts, or you right-click
it. **Display Cast IDs** is enabled by default in the book's ? menu.

A separate movable **Last observed spell IDs** window has up to four enemy-cast
slots, including channels and identifiable instant casts. It initially shows one
live slot, which updates with each new cast. **Left-click** that row or its
portrait to pin it; the next cast uses another slot. Pinned rows show **[Pinned]**
and remain until removed. Left-click an already pinned row or portrait to open
the captured creature's ability editor. **Right-click** once to unpin a row and
restart its timer. Right-click again to remove it. If all four are pinned, new
casts are ignored until you clear a slot. **Ctrl+Click** a cast row or portrait
to open the same editor without pinning it.
Under **Key Bindings > Azeroth Fieldbook**, assign **Pin latest enemy cast** to
pin the live slot and **Unpin last pinned enemy cast** to remove the most recent
pin while leaving the live slot intact. Neither action has a default key.
Separate rows retain the latest
debuff on you, player Loss of Control and buff on a non-player-controlled NPC
target. The window starts enabled and unlocked with 35% background opacity.
Unpinned entries expire two minutes after detection unless **Display Spell IDs
in the ID window indefinitely** is enabled. Pins are session-only; hiding the
ID window through its setting or reloading clears them.
Aura effect types are shown when available. Public cast tokens prevent duplicate
notifications for one cast from being captured again after pinning. Restricted
spell IDs cannot be compared, so pin the different spells you want to retain.
The tracker also consumes readable aura additions from `UNIT_AURA`, so a debuff
can appear even when a fresh scan misses it. Restricted polarity or inaccessible
event data still require the normal filtered scan. Cast observations only cover
the current enemy target; a debuff on you does not require targeting its caster.
A non-damaging effect such as Disarm cannot be assumed to appear in damage-meter
history. Displaying its ID does not automatically attribute a Disarm behaviour to
an NPC. If an effect is missed, `/fieldbook debug` reports the latest aura scan
path and access errors, the last player aura-event result and whether Disarm
the identified creature is locked. Capture it while the effect is still active when possible.

Small clickable portraits identify eligible creatures captured with each row:

- **Enemy cast** (including channels) and **Enemy instant cast** show the caster.
- **Buff on target** shows the creature carrying the buff. The tooltip explains
  that another unit may have cast it and retains the caster's name when readable.
- **Debuff on you** shows its eligible NPC source when available; otherwise it
  shows your captured target with an explicit unverified-caster explanation.
- **Loss of Control on you** shows its verified NPC caster, including after the
  ability has been automatically recorded. Left-click a recorded row or its
  portrait to open that creature's ability editor.

Hover to review the captured creature and available controls. Cast portraits use
the pin action described above. Clicking a buff, debuff or Loss of Control portrait manually confirms
the readable spell for its creature when it has not already been saved. A successful
assignment shows **Saved:** and a green rim. Left-clicking its portrait again opens
the creature's ability editor.
**Ctrl+Click** a portrait to open the captured creature's ability editor without
assigning the spell. This also works on saved rows and restricted spell IDs.

Outside combat, opening the editor from the **Spell ID window** automatically
resolves readable IDs. Check the spell name and click **Confirm** to save.
If you're in combat or WoW can't load the spell yet, the ID stays in the field.
Use **Resolve** when the spell is available outside combat. If WoW restricts
the ID, the field gets keyboard focus so you can type the displayed number.

Another shortcut can replace a previous suggestion, including a link the
editor resolved automatically. The editor keeps references you typed or
resolved manually. Clear the field and click the shortcut again to use a
different spell.

Each portrait stays with its own observation when targets change. This works in
combat and with automatic recording disabled, respects entry locks and preserves
existing notes and spell records without granting automatic [A] evidence. A **?**
keeps the named choice available if its portrait cannot be rendered. Pending
portraits retry briefly and when the client reports a portrait update, only
while the unit still matches the captured creature. Loaded portraits stay frozen.
Creatures
must pass the Bestiary's normal identity and eligibility checks. Restricted spell
IDs may still be displayed by the cast/aura rows, but cannot be saved by clicking;
the tooltip explains that the displayed ID must be entered manually instead.

**Loss of Control on you** is an independent row in that window, with the spell
ID, available name, effect label and verified creature name when attribution
succeeds. Like the other window rows, it has no redundant [A]. Every Blizzard
LOC type is eligible, including Disarm, school interrupts and future types.
When a source cannot be safely identified, chat supplies the effect and Spell ID
for manual entry. Nothing is assigned from your current target alone. A missing
or restricted aura does not discard a readable LOC spell ID; a restricted spell
ID itself is skipped until Blizzard permits reading it. Duplicate events for one
application are suppressed. The observer runs on events, independently of the
window's visibility, with no extra polling or general debuff harvesting.
`/fieldbook debug` includes LOC event counts, exact public type/ID/instance fields
and source/access decisions. See [the Forever live checklist](tests/LOSS_OF_CONTROL.md).


**Retain hovered aura tooltips** is off by default and available as an optional
fallback; existing saved choices are preserved. When enabled, it keeps a compact
historical snapshot of accessible
buff/debuff tooltips after hovering. Right-click to dismiss it; durations are
historical text, not a countdown. This option is enabled by default and shares
the ID window's expiry setting. Combat restrictions can block enemy aura queries
or protected native tooltips, so not every buff or instant ability can be shown.
Displayable secret values are passed directly to UI text; they are not inspected
or saved as observations.

Use **Notes** beside the selected creature's name, or `/fieldbook notes`,
to open its **ID Logs and Notes**. To hide the button for this character, enable
**Hide the Notes button in the Bestiary** under **Options → General → Appearance**.
The button is visible by default. Your notes and spell IDs remain available
through `/fieldbook notes` while the button is hidden.

The window heading includes the creature ID in grey,
for example `Elder Black Bear [#1234]`. **First encountered** appears beneath the
name, showing the earliest recorded personal encounter in your local date and
time. This date survives repeat sightings, locking, reloads, deletion/re-encounter,
account migration and backup restores. Older dates are recovered from scored
discovery events when available; otherwise existing personal records show
**Unknown**. Received reports show **Not personally encountered** until you
observe the creature yourself.

Enter up to ten spell IDs to create spell links;
remove rows with the red x. Each creature also has a 400-character personal notes
box. These records persist per creature and do not automatically confirm abilities.
**Show spell IDs on tooltips if possible** controls IDs on supported aura tooltips,
journal ability tooltips and these spell links. Turning it off keeps the spell
tooltips themselves available.
It starts on automatically and applies WoW's client-wide
`tooltipShowAuraSpellIDs` preference at startup and when changed in Fieldbook.
The saved Fieldbook choice survives reload; Fieldbook does not continually rewrite
external changes during play. Journal-only resets preserve the choice. The
confirmed Bestiary reset/wipe that also resets settings restores the on default.
Creature notes follow eligible target selections by default, without opening
a closed window or changing the selected Bestiary page. Disable this in Options
to follow only manual selections. Pin prevents Close and Escape from dismissing
the notes window.

See [CHANGELOG.md](CHANGELOG.md) for release notes.

## Automatic observations

Target or mouseover casts with a readable spell ID can be confirmed automatically.
With automatic recording off, they become pending field notes. The post-combat
damage meter can also add pending abilities to an existing creature entry when
the same encounter identifies the attacker, even if you had another target
during that fight. Level, type and location require direct observation. Dungeon
and raid observations
use the instance name and do not require map coordinates; map markers still
require a readable position. If live identity is restricted, post-combat recovery
depends on the game's meter retaining readable enemy IDs and names. Fieldbook
checks damage taken, including avoidable damage, for identifiable attackers.
It also checks damage dealt, healing and absorbs credited to a known enemy.
A haste buff such as Bloodlust has no meter category. A fresh cast
from an identified creature can record a readable spell ID while its name is
still loading. The journal fills in the name when spell data becomes available.

Old nameless entries stay hidden from the index and entry count until a direct
observation or attributed encounter identifies them. Their observations, notes,
review decisions and previously earned credit are preserved. Legacy ability-only
records wait for identification before creating a creature entry.

The addon does not inspect hidden spell data, ship a spell list, change damage
meter settings, or read disk combat logs.

## Commands

- `/fieldbook`: open or close the Bestiary.
- `/fieldbook status`: show observation totals and scan status.
- `/fieldbook encounters`: show encounter import diagnostics.
- `/fieldbook scan`: retry encounter imports outside combat.
- `/fieldbook log` shows the Combat Log profile, file logging status and aura diagnostics.
- `/fieldbook log all` selects the broad Blizzard Combat Log profile outside combat.
- `/fieldbook watchbuff <name>` watches your NPC target for a readable buff ID. Omit the name for status or use `off` to cancel.
- `/fieldbook notes`: open personal ID logs and notes for a creature.
- `/fieldbook debug`: open diagnostics in a foreground window with all text selected; press Ctrl+C to copy.
- `/fieldbook debug on|off`: enable or disable additional diagnostics.
- `/fieldbook alerts`: toggle local discovery messages.
- `/fieldbook wipe`: begin the destructive reset confirmation.
- `/fieldbook wipe confirm`: erase the active account or character Bestiary and
  the current character's settings within
  60 seconds of the first command.
- `/fieldbook wipe cancel`: cancel the pending reset.

The legacy `/bestiary` command accepts the same arguments.

## Data compatibility

Version 0.19.2 stores Bestiary account progress in `AzerothFieldbookAccountDB` and character
settings and separate character progress in `AzerothFieldbookDB`. Each database
keeps its journal in `bestiary`. Reset clears only the active journal and current
character's settings, preserving the tracking mode, one-time migration markers,
Event log and backups. Legacy Bestiary backup archives live alongside `bestiary`
in the active database, so account and character Bestiary backups remain separate.
Whole backups live in account-wide `AzerothFieldbookBackupDB`, outside section
reset boundaries. They include all eight knowledge/settings roots; backup
containers themselves are excluded to avoid recursive copies. Existing legacy
Bestiary archives stay in place during a whole restore.

Merchant’s Ledger adds schema 1 in per-character `AzerothFieldbookLedgerDB`.
Account-wide tracking selects the shared Ledger store; the character store
remains intact. Ledger resets and reports remain independent of other journals. Contact knowledge, private notes, favourites and browsing
preferences survive reloads. A newer unknown Ledger schema stays untouched
and opens read-only. No existing character database is repurposed or cleared.

Treasure adds schema 1 in `AzerothFieldbookTreasureDB`, or
`AzerothFieldbookAccountDB.sections.treasure` when account tracking is enabled.
Other journals' resets and backups remain independent. Kinds, encounters, provenance,
notes, bookmarks and browsing state persist. Active loot correlation is session
only. Malformed records are preserved but excluded from the view with a notice;
an unknown future schema uses a detached read-only view. Capacity limits refuse
new records without discarding detailed history or notes.

Lore adds schema 1 in `AzerothFieldbookLoreDB`, or
`AzerothFieldbookAccountDB.sections.lore` when account tracking is enabled.
Other journals' resets and backups remain independent. Preserved pages, provenance,
annotations, reports and browsing positions survive reloads. Capture sessions
are temporary and never resume against stale text after reload. Loading missing
settings defaults preserves explicit OFF choices; Bestiary reset preserves both
Lore capture preferences. Unknown future Lore schemas open read-only without
rewriting their saved data. See [Lore data and validation boundaries](tests/LORE.md).

The previous binding action IDs remain registered behind the newly branded
binding labels, preserving assigned keys across the rename.

## Verification

On 2026-09-27, the author confirmed that pet kills award credit correctly and
that the Forever SavedVariables bug is fixed: data and settings persist across
reloads/logins. Earlier research notes describing those checks as blocked or
unverified are historical. In-session sharing delivery and attribution were
also verified during Beta development.

**Lorekeeper's Chronicle has not been verified in the actual Forever client.** Its
capture state machine, journal, reports and widgets have automated coverage and
static review. The Classic ItemText reference is compatibility research, not a
Forever live pass. Whole-book traversal, source attribution, reader restoration,
dialogue surfaces and native layout still require the [Lore checklist](tests/LORE.md).

**Beast Lore live capture and persistence between sessions are confirmed** by
the author on 2026-10-11. Supplied screenshots show the Fieldbook matching the
native tooltip's level-5 Mangy Wolf information: Tameable, Specialization:
Default, and Diet: Meat. The author suspects a beta-client bug omits additional
expected fields; that cause is not independently established. Missing native
fields are not a demonstrated addon capture failure.
**Two-player Beast Lore delivery remains unverified in the live client.**
Automated protocol tests and confirmed local capture/persistence do not replace
that check; no broader edge-case or backup/restore pass is claimed.
See the [current verification record](tests/VERIFICATION.md) and
[Beast Lore acceptance checklist](tests/BEAST_LORE.md).

Python/lupa tests run the addon using Lua 5.1. They cover observation boundaries,
kill attribution, discovery credit, account migration, notes, abilities,
backups/restoration, sharing and retries, Rumours, window controls, positions,
scaling and section navigation. Native rendering and client restrictions still
require in-game observation. The shell extraction preserves the current Bestiary
layout; its final visual smoke check remains an in-game check.

To run the complete suite from the repository root with Python 3.12:

```text
python -m pip install -r tests/requirements.txt
python -B -X utf8 tests/run_tests.py
```

The runner validates Lua syntax, TOC contents, bindings and release-version
consistency, then runs every `test_*.py` script in a separate process. GitHub
runs the same checks on `main` pushes and pull requests. A release tag runs them
again on the tagged commit; packaging and GitHub/CurseForge publication start
only after they pass.

Section integration is described in [the architecture notes](tests/ARCHITECTURE.md).

## About

Created by Spinkler

Developed with AI-assisted coding tools.
Design, direction, testing and final development decisions by the author.

Gathering map positions for the same resource and map are kept more than 10 yards
apart. Existing nearby positions are merged on load where map dimensions are
available, retaining a stable position and the latest observation time. Different
resources remain distinct; counts and notes are unchanged.
