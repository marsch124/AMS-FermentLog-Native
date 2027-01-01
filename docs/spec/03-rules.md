# 03 — Rules

Every rule in `Logic.swift`, `AlarmPlan.swift`, `Alarms.swift`, `SettingsListEdit` and the web import, in words with numbers. All dates and clock times are the device's local ones (the web app used universal time in a few places). `Logic` is Foundation only, so everything here is covered by the data tests.

## Lists built into the app

- Vegetables: Carrot, Cabbage, Cucumber, Beetroot, Cauliflower, Green beans, Radish, Garlic, Onion, Pepper.
- Forms (cuts): Sticks, Slices, Rounds, Cubes, Spears, Wedges, Shredded, Grated, Chopped, Florets, Whole, Halved.
- Lids: Airlock, Burping / self-venting lid, Plain lid, Cloth / open. Weights: Glass weight, Ceramic weight, Cabbage leaf, Smaller jar, None.
- Spices: Garlic, Dill, Mustard seed, Black pepper, Bay leaf, Ginger, Chilli.
- Jar problems: Mould, Kahm yeast, Mushy / soft, Too salty, Not sour enough, Off smell. Bake problems: Dense crumb, Gummy, Flat / didn’t rise, Over-proofed, Under-proofed, Burnt, Pale crust.
- Bake categories: Sourdough, Bread, Other. Recipe categories: Sourdough, Vegetable ferment, Drink / kombucha, Dairy, Other.
- His own vegetables, cuts and spices are kept in `AppSettings` beside the built-in ones; a new one is added when a jar that uses it is saved. `splitVegForm` splits an old combined name ("Carrot sticks") into vegetable and form only when the last word is a known form.

## Brine

`brine % = salt ÷ (salt + water) × 100` (1 ml of water counts as 1 g). Nothing if salt or water is missing, negative, or both are 0. The sweet spot is from 2.0 % to 3.0 %, both ends included (`BRINE_MIN`, `BRINE_MAX`); outside it is only a hint ("typical range is 2–3%"), never an error. New jar defaults: salt 25 g, water 1000 ml (2.4 %), 20 °C, jar 1000 ml, Carrot, Sticks, Glass jar, Glass weight, Burping / self-venting lid, remind every 3 days.

## Days and status

- `daysBetween(start, end)`: whole calendar days, never negative, nothing when the start is missing or unreadable; the end is the given day or today.
- `fermentDays` (jar page, Insights, exports): start to the fridge day; else to the day the outcome was recorded; else to today.
- **Day number** (6.1 build 4): `Logic.dayNumber(_ batch)` = `fermentDays + 1`, so the start day is Day 1 (before: Day 0). `Logic.dayNumber(of: day, start:)` gives the same for any day (start day = 1, nil before the start). Used by the head card's big "Day N", the list pill, `Logic.timelineDays` (the "DAY N" headings) and the two texts of `AlarmPlan` ("Morning burp · day N", "Day N — time to taste and write a line"). `fermentDays` (whole days gone by) stays for Insights, the charts and the spreadsheet column "Days fermented"; the taste-test due day is unchanged.
- **Status**: Done when an outcome is recorded; else In fridge when the fridge day is set; else Fermenting. The list's pill and the jar page both use `Logic.dayNumber`, so they show the same day number.
- **Overall rating of a jar**: the explicit Overall, else the average of Taste, Sourness and Crunch that are set; nothing when none. A bake: the explicit Overall, else the average of Crust, Crumb and Flavour. Stars are the rating rounded to a whole number, 0–5, "★" filled and "☆" empty; no rating shows "—".

## Taste-test reminder

`nextCheckDue`: only for a Fermenting jar with `remindEveryDays` above 0: the day of the newest Taste line (or the start date when there is none) plus `remindEveryDays` days. Only Taste lines move it; Did lines never do. A jar is **due** when today is the due day or later. In the list, due jars come first inside Fermenting, the most overdue first, the rest newest start first.

Notification (`AlarmPlan`): one per due jar, id `taste.<jarid>.<due day>`, at the due day at the morning burp time (`burpMorning`, "08:00" unless changed), only when that moment is still in the future and this device's "Remind on this …" switch is on. Title "Taste test: <jar>", body "Day N — time to taste and write a line." (N = days from the start to the due day). A due day whose morning time has passed gets no notification (the jar still shows "Taste test due" in the app).

## Timeline

- `timelineEntries`: all Did lines (steps) and Taste lines (check-ins) in one list, oldest first by "date time"; a line without a time sorts as 99:99 (the end of its day); equal keys keep their entry order (Did before Taste).
- `parseStepLines` (adding a Did line): one step per line; leading bullets and dashes ("•", "·", "*", "-", "–", "—") and list numbers like "3." or "4)" up to 3 digits are removed; empty lines are dropped; "2% salt" and "2.5 kg" stay. All lines get the same date and time (the When box). A Taste line is one note: line breaks are turned into single spaces.
- Changing a line: day, time (or none), words and (6.7) pictures; the line must have words or at least one picture (before 6.7 words could not be empty); line breaks become spaces; removing a picture only takes its name off the line.
- `stepsText` (for Share and the spreadsheet's "What I did"): each Did line as "date time — words"; since 6.7 a line with pictures gets " (1 picture)" / " (2 pictures)" after its words and a picture-only line reads "date time — (1 picture)". The pictures themselves are not in the text or the spreadsheet. The same suffix is used in the Share text's Timeline.

- **Day summary (7.5, `JarLook.daySummary`)**: the count under a day's band, parts joined with " · " in this order and left out when 0: burps (Did lines with `kind` "burp"), taste tests (check-ins), steps (Did lines that are not burps); "1 burp" / "2 burps", "1 taste test" / "2 taste tests", "1 step" / "2 steps"; a day always has at least one line, so it is never empty. Example: "1 burp · 1 taste test · 2 steps".
- **Notes of pictures (7.5)**: `photoNote(entry, name)` is the trimmed words for that picture, "" when none. When a line is saved (Change this line), `cleanedPhotoNotes(notes, photos)` keeps only notes whose picture is still on the line and whose trimmed words are not empty: removing a picture drops its words; a field left empty (or only spaces/line breaks) stores nothing. Deleting a line deletes its notes with it. The picture files are kept as before. A note never changes a line's words, so a picture-only line stays picture-only. Photo story captions are unchanged (they use the line's words, not the picture notes).

## Burp alarm

- **On** for a jar: it is Fermenting and its own choice (`burpAlarm`) says so; with no choice made, on only for the lid "Plain lid". So moving to the fridge, recording an outcome or deleting ends it.
- **Burped** (`Logic.burped`): adds a Did line "Burped the jar" with kind "burp", today's date and the time of the tap. A burp counts only when it has this kind (a Did line typed by hand does not).
- **Slots** (`burpSlots`): for the next 7 days from now, the morning and evening time of each day (today and the next 7), keeping only those after now and not later than now + 7 days; a slot is skipped when a burp was logged at or before it and not more than 3 hours before it. Seen at 09:00 a plain-lid jar has 14 slots: the evening of today, 6 whole days, and the morning of the 8th day.
- **Plan** (`AlarmPlan.plan`): for every live jar: its burp slots when this device rings (`burpAlarmHere`), plus its taste reminder when `tasteAlarmHere`; sorted by time (then id); cut to 60 (iOS keeps 64 waiting). Burp id `burp.<jarid>.<yyyyMMddHHmm>`; title "Burp: <jar>"; body "Morning burp · day N. Tap Burped when it is done." or "Evening burp · …" (morning = the slot whose clock time equals the morning setting; N = days from the start to the slot's day).
- **When it is re-planned** (`Alarms.reschedule`, after 0.5 s of quiet): at launch, each time the app becomes active, after any change to the data or to this device's settings, and after each action on a jar. It does nothing in UI tests, or in a test store. It removes waiting `burp.`/`taste.` requests that are no longer wanted, adds the missing ones, and removes delivered burp notifications older than the jar's last burp.
- **Permission**: `apply` asks the system by itself, once, the first time the plan is not empty while permission was never asked; also when a jar's switch is turned on, when "Ring on this …" is turned on while still not asked, and by the button "Allow notifications". Without permission nothing is planned.
- **The button**: "Burped" on the notification adds the burp (as above), saves at once to disk, and re-plans; since 6.5 it then plays a burp: `Alarms.handle` for the action `BURPED`, when at least one burp is on, takes `BurpSounds.next()` and adds at once (no trigger) the note from `AlarmPlan.burpedNote(batchID:jarTitle:at:sound:)` — pure; request id `burped.<jarid>`, title "Burped: <jar>", body "Written in the Timeline at HH:mm. Burp: <name>.", category "BURPED" (no actions), sound = that burp's file (`UNNotificationSound(named:)`) — and removes it after 8 seconds (iPhone and iPad keep running for those seconds with a background task). A burped note still showing is also removed at the next re-plan. With all burps off: no note, no sound. While the app is open the note is sound only. The sound follows the device's own settings: silent switch, a Focus, or notification sounds off mean no burp. A tap on the notification itself opens the jar (a waiting route is handed over when the window is ready).
- **Burp sounds** (6.5 build 8): `App/Resources/burp-01.caf` … `burp-10.caf` (22 050 Hz mono, 16-bit, 0.25 to about 1.6 s), made by `tools/make-burp.py` (pure Python, no extra packages; one recipe per burp; the same file every time). `BurpSounds.swift`: `BurpSound` (number 1–10, `file` "burp-NN.caf", `name`, `line`); `BurpSounds.all`; the order and lines: 1 Classic (a cheerful little burp), 2 Short pop (quick and bubbly), 3 Chuckle (burps like a happy laugh), 4 Long one (takes its time, with a smile), 5 Squeaky (high and small), 6 Double (two in a row, the second one higher), 7 Bubbles (fizzy, like a fresh jar), 8 Rising (ends going up, like a question), 9 Tiny (a polite little one), 10 Ta-da (proud, ends on a high note). 6.6: all ten remade happier (higher pitch about 150–330 Hz instead of 45–200, brighter mouth shapes, less growl; small bubble pops on some); three renamed (3 Chuckle, 7 Bubbles, 10 Ta-da); stored numbers unchanged, so the switches carry over. Per device, in UserDefaults: `burpSoundsOff` (comma list of the numbers switched OFF; empty or missing = all on, so a burp added later starts on) and `burpSoundLast` (the number played last). Pure `BurpSounds.on(off:)` and `BurpSounds.pick(on:last:roll:)` (nil when none is on; never `last` when two or more are on; the only one when one is on); `BurpSounds.next()` picks and remembers. All off = Burped is quiet. Every Burped plays one: the notification's (above) and the jar page's button, through `BurpPlayer` (AVAudioPlayer; audio category "ambient": follows the silent switch, mixes with music). Play in Settings uses "playback" mixed with others, so it sounds on silent. The choice is not synced.

## Look rules added in 6.0 build 2

- **Moving recipe steps** (`Logic.moveStep(steps, moving, onto)`): a step dropped on another step takes that step's place and the others shift by one; dropping a step on itself, or on a step that is not in the list, changes nothing. iPhone and iPad use the list's own move handle; the Mac drags the step by its own handle (a plain drag gesture) and tints the step it is held over in the Recipes colour.
- **Cancel and Save on the Mac**: Cancel is a pale pill, Save is a full-colour button in the colour of its part (jars orange, bakes gold-brown, recipes purple); Escape is Cancel.
- **Settings window on the Mac** (⌘,): follows Settings › Appearance (System / Light / Dark).
- **Edit bake / Log a bake**: section headings in the Bakes colour; "Delete this bake" red.
- **Rating trend axis** (Bake insights): whole numbers only, one per bake.

## Look rules added in 6.1 (build 3)

- **`Human.day(iso)`**: an ISO day "2026-11-25" is written "Wed 25 Nov"; the year is added ("Wed 25 Nov 2025") only when it is not this year. Text that is not an ISO day comes back unchanged. Used on read pages only; edit pages, exports and share text keep ISO days.
- **`Human.fromNow(iso)`**: today / tomorrow / in N days / yesterday / N days ago, counted in whole calendar days from today.
- **`Human.minutes(text)`**: reads a step's time words ("3 min", "2 h", "1 day", "10-15 min"): h / min / days are understood; a range counts as its middle ("10-15 min" = 12.5 min); no time words = nothing (the step has no length).
- **Long wait**: a step of 120 minutes or more is a long wait (pale piece in the recipe time ribbon); a shorter one is full colour. The ribbon shows only when at least one step has a time.
- **`Human.amount(line)`**: splits a leading amount from an ingredient line ("100 g active sourdough starter" gives "100 g" and "active sourdough starter"); a line with no leading amount keeps all its words and an empty amount column.
- **Success ring**: the share of finished jars that were a success (same number as Success rate).
- **Brine chart band**: 2-3 % is shaded (the same range as the brine hint).

## Insights

- `summarizeStats(batches, vegetable)`: vegetables seen; total jars; active (not Done); finished (Done); success rate = successful finished ÷ finished; rated = finished jars with an overall rating, oldest start first; average rating (one decimal); points for rating against brine %, room temperature and days fermented; rating over time (attempt number 1, 2, 3 …); averages by vegetable, form and lid (sorted high to low, one decimal; empty labels skipped); problem counts (most frequent first); best jar = the highest rating (the first one on a tie).
- `recommendation`: needs at least 2 Done jars with an overall rating of 4 or more; brine, temperature and days are the middle value (median) of those jars (one decimal; days rounded), lid and vegetable the most frequent (the first seen on a tie).
- Charts show only with at least 2 rated finished jars (bakes: 2 rated bakes).
- `summarizeBakes`: total, rated, average overall, averages by recipe and by category, problems, trend, best bake.

## Search

Words split on spaces; every word must appear (lower-case match, anywhere) in the record's text. Jar text: name, vegetable, form, vessel, lid, weight, notes, spices, taste notes, Did lines, plan step titles. Bake: name, category, recipe name, notes, problems. Recipe: title, category, description, storage, ingredients, equipment, each step's title and detail. No words, no results.

## Creating, copying

- **New jar**: today as start date. **Template → jar** (`batchFromPreset`): takes vegetable, form (when not empty), salt, water, temperature, jar size, spices, vessel, weight, lid (when not empty), remind days; the picker keeps the name, date, photos, notes, logged by of the page.
- **Jar → template** (`presetFromBatch`): the same fields.
- **Duplicate jar**: a template-style copy (fresh id, today, no lines, plan, photos, outcome, notes or burp choice), name + " (copy)" (empty stays empty); opens at once.
- **Duplicate recipe**: copy with new id and new step ids, title + " (copy)", times now. **Duplicate bake**: copy with new id, today's date, name + " (copy)", removed mark cleared.
- **Sourdough example recipe**: "Everyday Sourdough Loaf", 7 steps (Feed the starter … Bake).

## Steps → recipe (`Logic.recipe(fromStepsOf:)`)

Title = the jar's name (else its vegetable). Category "Vegetable ferment". Description "From the jar started <start date>.". Ingredients, in order: vegetable (with ", <form in lower case>" when there is a form), "<salt> g salt", "<water> ml water" (numbers without needless decimals), then the spices. Equipment: vessel, weight (not when "None"), lid, empty ones left out. Steps: every Did line that is not a burp and (6.7) has words (picture-only lines are skipped), in Timeline order, each as a step whose title is the line's words (no detail, no time). The recipe is a draft in the form; nothing is saved before Save.

## Recipe → jar (`Logic.batch(from:)`)

A new jar named after the recipe. Vegetable: the first built-in vegetable (list order) whose name, or whose first word, is in the title in lower case; otherwise the default (Carrot). Spices: every built-in or own spice found in the ingredients text (case-insensitive, once each). Notes: "From recipe: <title>". `recipeID` and `recipeTitle` set. **Plan**: each recipe step becomes a To-do step: its title (when the title is empty, the detail becomes the title and the detail is empty; a step with neither is dropped), detail and time hint, all trimmed.

## To-do ticks

- **Tick** (`Logic.tick`): when the step is not yet done, `doneAt` = now and a Did line (kind "") with the step's title, today's date and the time is added; ticking a done step does nothing.
- **Untick**: clears `doneAt` and removes the first Did line with the same words, the same day and the same time and no kind; if that line was changed by hand it is not found and stays.
- **Progress**: "N of M done".

## Share and export text

- Jar share text: see `02-screens.md`.
- **Spreadsheet** (`Xlsx.swift`, a real zip): tabs Ferments (Name, Vegetable, Form, Start date, Days fermented, Brine %, Salt (g), Water (ml), Room temp (°C), Vessel, Weight, Lid, Spices, Status, Success, Taste, Sourness, Crunch, Overall, Problems, Notes, Logged by, What I did), Bakes, Recipes, Lessons; removed records left out.
- **CSV**: "# Ferments (batches)", "# Bakes", "# Recipes", "# Lessons learned & improvements", each with a header line (or "(none yet)"); text with commas, quotes or line breaks is quoted.

## Your lists (`SettingsListEdit`)

Names listed = his remembered names plus those used by jars, not built in, sorted. Rename: in his list, in every live jar and in every template (a spice also keeps its place without duplicates). Remove: a vegetable or cut only when no jar uses it; a spice always, and it is taken off every jar and template that has it. Counts "used in N jar(s) and N template(s)".

## Backups and imports (`ImportApply`)

- **Counts line**: "7 jars, 2 bakes, 3 recipes, 4 lessons, 1 template, 12 pictures" — only kinds with at least one.
- **Web import**: write "Before import", add the pictures, then `WebImport.merge`. **Own backup restore**: `parseBackup` accepts only a JSON object that has `format` and `batches`; a web backup (`app` = "fermentlog") is refused with "This backup comes from the old web app. Use “Bring your jars over from the web app” for it."; a higher format with "A newer FermentLog made this backup. Update this device first."; anything else "This is not a FermentLog backup."; then "Before restore" and `AppData.merged` (joined, not replaced).
- **Logged by**: a new jar starts with the person who is logging, as bakes and lessons do.
- **People**: the first name added becomes the person who is logging; removing the one who is logging makes the first of the rest the one.

## Jars filter and picture viewer (6.3)

- **`JarsFilter`**: `Logic.jars(_ batches:, showing: JarStatus?)` returns all live jars when `showing` is nil, otherwise only the jars whose `batchStatus` equals the choice. `JarsScreen` keeps the choice in `@State` (never stored, so every start shows all jars). Tapping the chosen tile again, or "Show all", sets it back to nil. Identifiers: `jars-filter-fermenting`, `jars-filter-fridge`, `jars-filter-done`, `jars-filter-showall`, `jars-filter-hint`.
- **`PhotoViewer(names:start:)`** (`Photos.swift`): shows `names[start]` first; "N of M" counts from 1; identifiers `photo-viewer`, `photo-viewer-done`, `photo-viewer-previous`, `photo-viewer-next`, `photo-viewer-count`. Opened from `jar-head-photo` and from `photo-open-<n>` (n from 0) of `PhotoStrip(editable: false)`; iOS `.fullScreenCover`, Mac `.sheet` at least 720×560.
- **`JarsFind`** (6.4): `Logic.jars(_ batches:, matching text: String)` keeps the jars whose `title` or `vegetable` contains the text, compared with `.caseInsensitive` and `.diacriticInsensitive` ("surkal" finds "Surkål"); empty or spaces-only text keeps all. It is applied together with `Logic.jars(_:showing:)` (a chosen tile). `JarsScreen` keeps the text in `@State find` (never stored). Identifiers: `jars-find`, `jars-find-clear`, `jars-find-empty` ("No jar matches “xyz”."). The Search page is unchanged and still looks in jars, bakes, recipes and lessons.
- **`JarSort`** (6.4): `Logic.sortJars(_ batches:, by: JarSort)`. `.startDate` is the old rule: in Fermenting the jars due for a taste test come first, the most overdue first, then the newest start; In the fridge and Done newest start first. `.name` compares `title` with `localizedStandardCompare`, A to Z in every group in the order of the device's language (Swedish: Å Ä Ö after Z), big/small letters ignored, "2" before "10"; the taste-test-due order does not apply. `jars-due` (the box on top) is the same for both. The choice is `@AppStorage("jarsSort")`, remembered per device (iPhone, iPad and Mac each keep their own). Identifiers: `jars-sort`, `jars-sort-Start date`, `jars-sort-Name`.

## Pictures on Timeline lines (6.7)

- **Adding**: the Add button works when the text is not empty or at least one picture is picked (up to 6 per press from Photos, or one from the camera on iPhone and iPad; each is stored with `Store.addPhoto`). Did with several lines of words: `parseStepLines` makes one step per line as before and all picked pictures go on the LAST new step. Did with pictures only: one step with empty words. Taste with pictures only: one check-in with an empty `tasteNote`. A Taste line is still one note. A Taste line still moves the next taste-test reminder (the picture-only one too); burps and the 3-hour rule are unchanged. After Add the text and the picked pictures are cleared.
- **Timeline pictures** (`Logic.photoStory(batch)` → `[StoryPhoto]`: name, entryID, caption): for each line in `timelineEntries` order, each of its `photos` in order; the same list feeds the photo story. Each entry has a caption `Day N · <weekday> <d MMM> [<HH:mm>][ — <words>]`, N = `Logic.dayNumber(of:start:)` (the start day is Day 1), words = the step text, or "Taste: " + the note for a check-in; no words part when empty; no time when the line has none.
- **Head picture** (`Logic.headPhoto(batch)`): the last picture of the latest line (in Timeline order) that has pictures; when no line has one, `photos.first`; else nil (drawn jar). Used by the jar page head card and `JarRow`. Tapping the head card picture opens the photo story at that picture when it came from the Timeline, else a viewer of the jar's own `photos` at index 0.
- **Change this line**: Save needs words or pictures; Remove only takes the name off the line.
- **Save steps as a recipe**: picture-only Did lines are skipped; the button shows when there is a Did line with words besides burps.
- **Duplicate jar**: the copy has no lines, so no line pictures. Deleting a line keeps the picture files (like all removed pictures).
- **Unchanged**: the jar's own `photos` (Edit jar › Photos and the picture row), recipe and bake pictures, Burped lines, the To do list.


## Home Screen quick actions (6.9)

- **Burp set**: the jars with status Fermenting and the burp alarm switched on (the set the burp reminder is scheduled for). Not the device switch: the sound and the reminders follow this device's own Settings, the jar choice does not.
- **Burp result text**: 0 jars "No jar has its burp alarm on, so nothing was burped."; 1 jar "Burped <name> at HH:mm"; n jars "Burped n jars at HH:mm". The time is the local time of the burp lines.
- **Taste test pick**: among fermenting jars, the one with the earliest next taste-test time; with no planned test, the newest start. None fermenting: "No jar is fermenting."
- **Sound**: one random burp from those switched on in Settings › Burp sounds, never the same twice in a row; stored per device, not in iCloud.
- **Stored data**: nothing new; the burp lines are ordinary "Burped the jar" Timeline lines.


## Live ferments, salt, safety, day by day (7.0, `LogicSpector.swift`)

- **Week**: Monday to Sunday (`mondayOf`); `Logic.week(servings, now:)` gives seven true/false days, the number of days with a serving, the kinds (different foods, capitals ignored, the first spelling kept, in the order first eaten) and the count; removed servings are ignored. The goal is 7 of 7 days (`LIVE_DAYS_GOAL`). `servingsThisWeek` lists this week's servings newest first (date, then time).
- **Choices of "I had some"** (`servingChoices`): the jars that are not removed and not done (by name; the vegetable when unnamed), then Sauerkraut, Kimchi, Pickles, Kefir, Yoghurt, Kombucha, Miso, Cheese, Sourdough; a name already there (capitals ignored) is not repeated; empty names are left out. A serving has the date and time of the moment chosen, `food` trimmed, and `batchID` of the jar or "".
- **Salt needed** (`saltNeeded`): In brine = strength ÷ (100 − strength) × water (ml): 2 % of 1000 ml = 20.4 g; 2.5 % = 25.6 g; 3 % = 30.9 g; 3.5 % = 36.3 g (the same measure as the brine figure, salt ÷ (salt + water)). Dry-salted = strength % × vegetables (g): 2 % of 1000 g = 20 g. Rounded to one decimal. No figure when the weight it needs is missing or 0, or the strength is not between 0 and 100. Strengths offered: 2, 2.5, 3, 3.5 (`SALT_STRENGTHS`). "Use" only fills Salt (g); nothing else changes.
- **Salt as share of the vegetables** (`saltPercentOfVeg`) = salt ÷ vegetables × 100, none when a figure is missing or the weight is 0. The jar page shows the tile "Salt 2.0 % of veg" when the jar has no water (`saltMethod` = dry when water is missing or 0, else brine) and a vegetable weight.
- **Acid reading**: safe at 4.6 or lower (`PH_SAFE`, `isAcidSafe`). The jar's reading is the newest taste test (Timeline order) that has a pH (`latestPH`). Written "pH 4.1" (one decimal).
- **Safety verdict** (`safetyVerdict(top:smell:covered:)`): fuzzy spots, whatever the smell = red "Mould: throw it out"; else a rotten smell = red "Rotten smell: throw it out"; else a flat white film = amber "Kahm yeast: skim it off"; else green "All is well" (the lines differ for bubbles or cloudy, clear, and a yeasty or sour smell). Vegetables sticking out add one line ("Push the vegetables back under the brine…") to a green or amber card, never to a red one. The Timeline words: "Safety check: mould — thrown out", "…: rotten smell — thrown out", "…: kahm yeast — skimmed off", "…: all is well", with ", vegetables pushed under" added when they stuck out.
- **Day by day** (`photoFlip`): every Timeline picture of the jar, oldest first (the photo story order), each with its day number (start day = Day 1) and caption; shown when there are 2 or more.
- **Format 3**: see `01-data.md`.


## Live session and recipe for a friend (7.3)

- **Time of a new line**: the moment Add or Save is pressed (`Date()` then), not the moment the page opened; "When" still lets the person set another time. Before 7.3 the form kept the time of opening unless changed.
- **Log bar** (jars not done): Picture, Step, Taste, Burped. A picture makes a Did line at once with the time; if the newest Did line of the jar was written less than 10 minutes before, the picture is added to that line instead. Burped = the Burped button's rule (line, sound, Undo). Step buttons: Weighed, Cut, Salted, Massaged, Rested, Rinsed, Made the paste, Mixed, Packed the jar, Weighed down, Topped up brine, Closed the lid, plus the person's last 6 different step texts from other jars (newest first, no repeats, not a button word). Several chosen buttons and the typed words each become a line. Taste writes a taste test with words, pH and pictures; Save is off with nothing entered.
- **Screen on**: while a jar page is open and the jar's start day is today and the jar is not done, and `keepScreenOn` is true, the device's idle timer is off (iPhone/iPad; the Mac keeps itself awake the same way). Released when the page closes.
- **Spice amounts**: each chosen spice has a free-text amount in the jar form; removing the spice drops its amount.
- **Make a recipe** (`RecipeFromJar`): title = jar name (vegetable when unnamed); cover = `Logic.headPhoto`; ingredients = vegetable weight ("Cabbage, 1000 g"), salt with its % of the vegetables or brine, water, each spice with its amount; equipment = vessel, weight, lid, jar size; steps = every Did line that is not a burp, oldest first, each with its pictures; a step's `time` = minutes to the next step the same day, and "Day N" when the next step is on a later day, none for the last; `activeTime` = hands-on total; `totalTime` = days fermenting; `makes` = jar size; `salt` = salt %; `whileFermenting` = burps (filled "did"), each taste test with words and pH (kind "taste"), and the day it went into the fridge; `tips` = room warmth, the weight, "burp it every day" for plain lids, and the jar's notes. The recipe opens unsaved in the recipe form; Save keeps it (Cancel keeps nothing); `fromJarID` is the jar's id. Needs at least one Did line.
- **Recipe page**: steps show their pictures (tap = `PhotoViewer`), then blocks "While it ferments" (filled purple dot = did, green ring = taste test, as on the Timeline) and "Tips"; facts Jar, Hands-on, Fermenting, Salt (a fact with no value is left out).
- **Send to a friend**: card with switches "Show the times", "Show taste tests + pH", "Show my name" (all remembered per device) and buttons "Send as PDF" (A4 pages, pictures inside, breaks between steps) and "Send as web page" (one self-contained .html file, pictures embedded as data, readable on a phone, no script needed). Off switches leave those parts out; the name is the active person ("Logged by" when set). Handed to the system share sheet (Messages, Mail, AirDrop); nothing is stored or uploaded by the app.
- **Format 4**: see `01-data.md`.


## Simpler (7.4)

- **Send a link** (recipe page › Send to a friend): the recipe's PDF is written into the app's own folder in the owner's iCloud Drive (ubiquity container, "Documents"), then Apple is asked for a public download link (`url(forPublishing:)`); the share sheet sends that link. The friend gets Apple's download page first, then the PDF. No cost, no account. Errors, each shown in red on the card: device not signed in to iCloud (no ubiquity container); upload or link took too long (time limit). The PDF button works regardless.
- **Step kind** (`Logic.guessKind`): from the jar's name, vegetable and spices: kimchi (name or spice such as gochugaru, or vegetable napa cabbage with kimchi words) -> Kimchi; sauerkraut / kraut or plain Cabbage dry-salted -> Sauerkraut; a jar in brine -> Pickles; anything else -> Other. The person's chip choice wins and is kept per jar on that device only (`UserDefaults` key `stepKind-<jar id>`); nothing is written to the data file.
- **Ready-made steps** (`Logic.steps(for:)`): Kimchi: Salt the leaves, Rest 2 h, Rinse 3 times, Made the paste, Mixed in the paste, Packed the jar. Sauerkraut: Cut, Weighed, Salted, Massaged, Packed, Weighed down. Pickles: Cut, Made the brine, Packed the jar, Poured in the brine, Weighed down, Closed the lid. Other: Weighed, Cut, Salted, Packed the jar, Weighed down, Closed the lid. Before: 12 built-in buttons plus 6 own = 18.
- **Own last steps** (`Logic.recentOwnSteps`): up to 3 (was 6) different step texts from other jars, newest first, no repeats, not one of the shown ready-made words.
- **Taste words** (`Logic.tasteLine`): six words Salty, Sour, Crunchy, Soft, Fizzy, Ready; chosen ones are joined with ", " in the tap order, first letter capital, the rest lower case ("Salty, crunchy"); the person's own words follow after them. The line is stored as ordinary text; nothing new is stored. pH and pictures work as before.
- **One way to add a line**: iPhone and iPad have no add box under the Timeline; the Log bar (Picture, Step, Taste, Burped) is the way. The Mac keeps the box. Changing a line's time: tap the line.
- **Jar page**: the Burp block is gone (Burped lives in the Log bar; the last burp is a Timeline line; the burp alarm switch is in Edit jar › Reminders). The Safety block shows only when a taste test has a pH. Day by day is folded by default. I had some of this jar and Is this safe? are in More.
- **Facts line** (`Logic.factsParts`): parts joined with " · ", left out when empty: Vegetable, Form, vegetable weight "1200 g", "salt 2.5 % of veg" (dry-salted) or the brine figure, with a green tick when the % is 2 to 3, and "19 °C" room. Lid, weight and Logged by are only in Edit.
- **Dry-salted by itself** (`Logic.looksDrySalted`): the name contains kimchi, sauerkraut or kraut (any case), or the vegetable is Cabbage -> New jar sets the salt calculator to Dry-salted and hides Water (ml); the "In brine" switch brings Water back. A dry-salted jar is saved with water 0 (before: 1000 ml was the default).
- **New jar** folds everything except Name, Vegetable, Vegetables (g) / Water (ml), the calculator and Salt (g) under "More details"; Edit jar opens it open.
- **Colour**: Insights is plum, day `9C3F74`, night `D27BAA` (was teal-blue, against the no-teal rule).
- **Data**: no format change (`currentFormat` stays 4). A device on 7.3 reads 7.4 files without any update.

## Seen at a glance (7.6)

- **Kind and colour** (`JarColour.swift`): `Batch.fermentKind` = the kind chosen in the Step sheet on this device (`stepKind-<jar id>` in the device's settings), else `Logic.guessKind` from the jar's name, vegetable and spices. `Batch.color`: kimchi red (day 0xC8402E, night 0xF0705C), sauerkraut golden (0xB7860B, 0xE8B83A), pickles green (0x3F8A35, 0x7CC46E), other plum (0x8A4A8C, 0xC88BCB). Never teal. The kind is not stored in the data (format stays 5) and each device can therefore differ.
- **Picture joins a burp** (`Logic.addingPicture`): the pictures join the newest Did line, a "Burped the jar" line too, when it is on the same day, has a time, and was written 0 to 600 seconds (10 minutes) ago; else a picture-only line is made. Before 7.6 a burp line never took pictures.
- **Message with a button** (`Store.showToast(_:action:undo:)`): 4 seconds without a button, 7 seconds with one. After Burped: "Burp logged HH:mm" with Add picture (`toast-add-picture`, opens the jar's camera) and Undo.
- **A few words?** (`PhotoWordsSheet`): after pictures from the Log bar's Picture button, a sheet lists each picture with a field (`photo-words-<n>`); Save (`photo-words-save`) writes them with `settingPhotoWords` into `photoNotes` of whichever line now holds the picture, empty words change nothing; Skip (`photo-words-skip`, Escape) writes nothing.
- **Burp alarm buttons** (`Alarms.swift`): category BURP has two actions: BURPED "Burped" (as before) and BURPED_PICTURE "Burped + picture" (opens the app): logs the burp with `Logic.burped`, opens the jar and then its camera.
- **Newest first** (`Logic.newestFirst`): the Timeline's days newest first and each day's lines newest first. Flip book, photo story and Day by day keep oldest first.
- **Activity** (`Logic.activityDays`, `activityWord`): one point per day, Day 1 to the last line (to today while the jar ferments), at most 30 days; score = burps + 2 for every line whose words contain "bubbl", "fizz", "foam", "hiss" or "active". Word: needs 2 or more days and a peak above 0; last day at the peak and above the day before = "Rising", at the peak otherwise = "At its peak", above the day before = "Rising", else "Settling — taste soon". Arrow: up-right Rising, right At its peak, down-right Settling.
- **What happens today** (`Logic.whatHappens(day:kind:)`): kimchi: day 1 "Salt and chilli draw out the juice.", 2 to 3 "Fizzy and tangy already — kimchi is quick.", 4 to 5 "A good time to move it to the fridge.", later "Sourer every day; the fridge keeps it as you like it." Pickles: 1 to 2 "The brine turns cloudy — that is normal.", 3 to 5 "Cucumbers turn from bright to olive green.", 6 to 10 "Taste: sour and crunchy means ready.", later "Softer from now on; the fridge slows it down." Sauerkraut and other: day 1 "Salt pulls water from the vegetables; brine forms.", 2 to 4 "Bubbles are at their busiest — burp often.", 5 to 7 "Sourness grows and the bubbles slow down.", 8 to 14 "The flavour deepens; taste every few days.", later "Slow and steady — fridge it when you like the taste."
- **Flip book** (`Logic.flipBookFrames`): every Timeline picture, oldest first, caption "Day 3 · Saturday 12 December" (day number, weekday, date) and the picture's own words (`photoNote`). Fewer than 2 pictures: "Take a picture on two or more days to see the jar change." Plays one picture per 0.5, 0.8 (default) or 1.5 seconds, stops on the last. Share makes a video (`FlipBookExport`), then Share video; on failure "The video could not be made." and the button reads Try again.
- **Compare** (`Logic.compareRows`): rows by day number (Day 1 = start day) for every day on which either jar has a picture, taste words, a pH or a burp, oldest first. A cell: the first picture of the day, the taste lines' words joined with ", ", the last pH of the day, the burp count; "–" when that jar has nothing that day. Header: name, "started <date>", and the verdict ("Worked · 4.5 of 5" or "Did not work") when an outcome is recorded.
- **Widget** (`Widget/JarsWidget.swift`, `WidgetSync.swift`, `Shared/WidgetBridge.swift`): the app publishes a snapshot of the fermenting jars (id, name, kind, start date, next burp times, last burp). Jars are ordered by the soonest next burp, then by name. Small = the first jar; medium = up to 3. A Burped button runs `BurpedIntent`, which only queues a pending burp (no app opened); `Store.drainWidgetBurps` writes each pending burp as a "Burped the jar" line (kind "burp") when the app next opens or becomes active, skipping a jar that is gone and a burp already written for the same minute. A tap on a row opens the jar (`jarURL`).

## Tab-bar pictures drawn once (7.7.1)
- `Mark.image(kind, size)` and `Mark.newButtonImage(size)` draw with `ImageRenderer` once per kind and size and keep the picture (`Mark.drawn`). A fresh picture on every pass looked "new" to the Mac and can make SwiftUI rebuild the bar without end (seen in AMS Subscriptions 1.42.4: 105 % processor, menus closing).
- Test: Pictures771Tests (50 calls draw nothing new).

## Walk Through Board file (7.8.1)
- `WalkGlance` (`App/Sources/WalkGlance.swift`) writes `Documents/Glance/ferment.json` in the iCloud container `iCloud.com.schabbauer.AMSWalkThrough` (iPhone and iPad; quietly nothing without the container, logged). Called from `Store.publishWidgetSnapshot` (app start, coming forward, every save); written only when the content changed (the time stamp is ignored in the comparison); the content is remembered only after a successful write, so a failure is retried, off the main thread, atomically. Both container keys are in `project.yml` and the entitlements file.
- Fields: `tile` "ferment"; `figure` "5 jars" / "1 jar" / "No jars" (fermenting jars: not in the fridge, not done, not removed); `line` by priority: "<jar> is ready", "Taste test: <jar>", "Burp: <jar>", else "Next burp HH:mm" (next alarm slot within 2 days), else "Next taste test <date>", else "Nothing due" ("No jar going" with none); `dots` [jars going, jars ready]; `needsYou` true when any jar is ready, taste-test due (`Logic.isCheckDue`) or burp due; `details` up to 5 jars, ready first, then taste due, burp due, then the rest, each longest-running first: "<name> day N" + ", ready" / ", taste test due" / ", burp due"; `needsYouFrom` ISO 8601 = the earliest burp time still to come today (Walk Through shows Needs you when `needsYou` or now is past it; absent when none); `updated` ISO 8601; `day` local yyyy-MM-dd. No `doneToday`, bar, week, `change` or `trend` (yesterday's and today's counts would use different rules).
- Ready = the newest taste test has the whole word "ready" not right after "not", "never", "almost" or "nearly", and not followed by "?", "in", "soon" or "tomorrow". Burp due = the alarm is on and the newest morning/evening time of today has passed with no burp since 3 hours before it.
- `amsfermentlog://` (bare) is not a jar link: `WidgetBridge.jarID` returns nil and the app only opens, with no message.
- Test: WalkGlance781Tests.

## A tap on an alarm (7.8.2)
The notification delegate uses the forms with a completion handler and calls it on the main thread. The `async` forms answered from a background thread and UIKit stopped the app (seen in AMS Stop Complaining, 24 and 26 Dec 2026). Nothing else changed. No data rule changed, so no new data test.

## Reminder buttons with the app closed (7.8.3)
The notification delegate and the "Burped" buttons are set in `AMSFermentLogApp.init`, with the Store already loaded; before, a scene change set them, which a background start may never reach. A press is first kept in UserDefaults (`Alarms.presses`), then the newest file is read, the burp is written with the moment of the press, and it is dropped only after a write without a problem (or after 14 days without its jar). Plans run one after another (`Alarms.apply`). A route from a tap waits until a main window is open; on the Mac one is opened when there is none. Planned reminders are taken away on a background line, in order, never on the main thread (that call waits for the system's notification service).

## The start never waits for iCloud (7.8.4)
- `Opening` (Opening.swift): `find` (the iCloud folder and its subfolders), `here` (the version on this device; a file that is only a name here is not opened) and `newest` (a coordinated read, waits for iCloud). All three run away from the main thread; `Store.init` returns at once.
- `Store.isOpen`: there is something to show. `Store.settled`: the newest file has been read. `StartGate` shows the app when `isOpen`, until then `StartWaiting` (`start-waiting`): nothing in the first second, then "Opening your …", after 5 seconds "iCloud is slow to answer. …"; "Your … are in iCloud, not on this device yet. …" while `notHereYet`.
- Before `settled` nothing is written to the shared file and no reminder is planned, no button press or widget/Control Center press is taken in, no restore is possible. A change made in that time is kept in `Application Support/…/Waiting changes.json` (only the records that differ from what was opened, `AppData.changes(since:)`), merged in at `settle`, and removed after a proven write. It survives a closed app.
- `settle`: the newest file replaces what was shown (so something removed for good elsewhere does not come back), then held and new changes are merged on top. No newer version to be had (no internet): the one on this device counts. No file at all, or one that cannot be understood: as before (empty; the bytes are parked in Safety copies at the first write).
- Copies iCloud set aside are read away from the screen; only those really taken in are cleared (before: all of them, also unreadable ones).
- `Store.load` and `Store.saveNow` read and write in the background, one write at a time; a change during a write is written next; a read that began before a write is done again; `saveAndWait` says whether the file was really written (reminder and widget presses are dropped only then).
- Unsaved changes: `base` is what the shared file held at the last read or write. On leaving the app (and on the Mac when quitting) the records that differ from it are kept in the waiting file at once, then written; the waiting file goes when nothing newer waits. It is per place ("Waiting changes.json" for iCloud, "Waiting changes here.json" when iCloud is off), and shows at the next start at once.
- When waiting changes go in, the file as it was is kept as the safety copy "Before waiting changes …" (another device may have changed the same item).
- Limit: finding the iCloud folder itself comes first; while iCloud is slow at that, only the waiting line shows.
- `Store.write` drops items removed more than 30 days ago after the merge (before: the merge brought them back and the app purged, saved and read without end).
- Home Screen action Burp before `settled`: kept as presses (`Alarms.keep`) for the newest jars.
- Test: SlowStart784Tests.

## A restore holds when it is cut off (7.8.5)
- `AppData.restored(over:)` (Opening.swift): the safety copy as a set of changes made now. Each item that differs from what is there gets a change date one second past now and past the version it replaces (whole seconds; another device's clock may run ahead); an item the copy does not have is marked removed, like by hand (gone for good after 30 days; there is no list of removed items, the way back is the copy "Before restore"). The same for the settings.
- `Store.restore`: refuses a copy from a newer format, and stops when "Before restore" cannot be written; then `restored(over:)`, `hold()` (the waiting file on this device) and an ordinary merged save: what another device added and this one had not read yet stays, and so do its changes to items the restore did not touch (an item the restore changes wins over an unread edit). The format number is never lowered. If the app ends before the write is done, the next start merges the waiting file and the restore wins.
- `Date.change(after:)`: saving, removing and undoing stamp past the version they replace, so an edit holds although another device's clock runs ahead.
- Pictures the copy needs are brought back from `Safety copies/Photos` right after the restore; `settle` does it again for a waiting file, in case the app ended before they were back.
- Test: SlowStart784Tests.testRestoreCutOffWhileSavingHolds.

## Every change holds when a clock runs ahead (7.8.6)
- The newest change per item wins, so a change must never carry an older date than the version it replaces. `Date.change(after:now:)` gives now, or one second past the replaced version when that one lies in the future. Records get it in `Store.upsert`, `tombstone` and `untombstone`, the settings in `updateSettings`, and since 7.8.6 also Rename and Remove in Your lists (`SettingsListEdit`: the settings and every jar and template they touch) and the names a web import adds to the settings (`WebImport.merge`). Equal dates: the second argument of `merged` wins, so on a save this device's own change does (before: the file's). Limit: the date only looks at the version this device knows; a version with a future date that has not arrived yet still wins when it does.
- Tests: SlowStart784Tests.testListEditsHoldWhenAClockRunsAhead, testImportedNamesSurviveTheFirstSave, testSameDateKeepsTheChangeMadeHere.

## Every box to type in is seen (7.8.7)
- One box: `SeenBox` / `.textFieldStyle(.seen)` (`SeenBox.swift`), set on the root view, the Mac Settings window and in `NamedField` (a Mac sheet does not take it from the page behind); the four recipe TextEditors and the AI sheet's editor use the modifier. The same on Mac, iPhone and iPad.
- `fieldBox()` is the same `SeenBox` since 7.8.8 (before: a pale line on a pale fill). The search boxes keep their own frame. A tap on a box's edge starts typing.
- `NamedField` (`NamedField.swift`): in a form on the Mac the name stands left of the box and typing starts at the left edge; a box whose section already names it shows the words inside. On iPhone and iPad the grey words inside the empty box are the same as before.
- Accessibility identifiers are unchanged.

## A search in every long list (7.8.9)
- The shared list `SearchPick` (`App/Sources/SearchPick.swift`, copied unchanged: search field on top, ready to type; popover on iPad and Mac, sheet on iPhone). What stands on each list is built in `App/Sources/PickItems.swift` (`AppPicks`); tests: `AppPicksTests`, `SearchPickTests`, `testVegetableIsPickedFromTheSearchList`.
- Jar form: Vegetable (`jar-vegetable`) and Form (`jar-form`, "None" on top): the words, then "Add your own…"; a typed new word offers Add, which picks "Add your own" with that word in the box. "Start from a template" (`jar-template-pick`, "None" on top, vegetable underneath a named template).
- Bake form: Recipe (`bake-recipe`, A to Z, category underneath). Lesson: Recipe (`lesson-recipe`) and "From a jar or bake" (`lesson-from`, "Jar: …" then "Bake: …" with the day). A chosen recipe that was removed stays listed.
- Insights: vegetable filter (`insights-vegetable`, "All vegetables" on top).
- Above 12 (`AppPicks.many`): "Find a spice" under the spice chips (`jar-spice-find`, several ticks, can add), "Find a food" under the "I had some" chips (`serving-find`, one, can type another), and Compare with… shows the search list (`compare-find`) instead of its rows.
- While a list is open on a page with Cancel and Save, both wait.
- Not changed: category (3 and 6 choices), weight, lid, who logged it, problem chips (7), speed, appearance.
- Identifiers on a list: `<key>-search`, `<key>-row-<name>`, `<key>-none`, `<key>-cancel`, `<key>-add`.
