# Changelog

## 0.38.1

### Fixed

- **No more dark bars down the sides of a 3D battle.** With a voxel mod
  drawing the battle and the game's own **BATTLE BG** on `WORLD`, everything
  outside the middle of the screen was darkened, the HP boxes included. `WORLD`
  dims the overworld around a flat battle; under a 3D battle there is no
  overworld there, only the rest of the scene, so the dimming landed on that.
  It is now lifted whenever a 3D battle is what is on screen. A flat battle on
  `WORLD` keeps its dim, and your setting is not changed.

## 0.38.0

### Fixed

- **FireRed, LeafGreen and Emerald: the mod works when installed on its own.**
  The 0.37.0 and 0.37.1 release zips were missing `gen3.lua`, the half of the
  mod that runs on a GBA game: the release packed a hand-kept list of files,
  and `gen3.lua` was never added to it. On a Gen 3 game `main.lua` handed
  over to that file, found nothing, and stopped, so there were no backdrops,
  no **BACKDROPS** row, and nothing in the mod manager's errors to say why.
  Red, Blue, Yellow, Gold, Silver and Crystal were not affected, and nor was
  the copy inside Gen1Wild UI, which has always carried the file.
  Releases are now packed by `tools/pack.sh`, which takes every top-level
  `.lua` instead of a list, and it refuses to build an archive that lacks a
  file the code reads by name. The test job builds the same zip and boots the
  Gen 3 suite from the unpacked copy.
- **An install missing `gen3.lua` says so.** Instead of a line only the log
  saw, the mod now fails to load on FireRed, LeafGreen and Emerald with
  *"gen3.lua is missing from this install ... reinstall Gen1Arena from its
  latest release"* on its **VIEW ERROR..** page and in the manager's errors.

### Changed

- **Every backdrop fills the screen, like the route's.** The pictures end in
  a flat band of colour, the strip the message box covers on the cart. The
  side bars stopped at that band, so on a 4:3 screen the bottom quarter of
  each side bar was black beside the message box, and with no box up the
  field showed the band itself as a flat slab. Only the route backdrop
  (`field`), which is drawn without a band, filled the screen. Now, when a
  picture loads, its band is filled with the ground just above it mirrored
  downward, so every scene runs to the bottom of the screen in the field and
  in both side bars. Rows the art drew stay where they were.
  With **CLEAR BOXES** turned up, the picture's ground now shows through the
  message box where the flat band used to, as it always has on route battles
  -- on a few scenes with the reflection of what stands at the bottom of the
  picture, such as a gym's platform or a rock.

### Docs

- The install steps name the real file, say where the options are (START ->
  MODS -> Gen1Arena -> OPTIONS..), and list every option on each game.

## 0.37.1

### Fixed

- **The backdrop covers the edges again on BATTLE BG = WORLD** (Gold, Silver,
  Crystal). 0.37.0 left the whole surround of a WORLD battle to the world,
  which took the picture out of the side bars as well: on a 4:3 screen the
  dimmed overworld showed either side of the field. The picture goes into
  the side bars again (classic layout, where the wide art reaches them), with
  the letterbox colour beside the message box where the art stops, exactly
  as on the other settings. The world keeps every part of the surround the
  picture never covers (on the classic layout, above and below the battle)
  instead of the black 0.36.0 put there. **EDGE TO EDGE** off leaves all of
  it to the world.
- **BATTLE HUD = EXTENDED keeps its HUD** (Gold, Silver, Crystal, wide). A
  docked battle has its HUD at the top of the window and the message box and
  menus at the bottom, in what were the bars above and below the field, and
  the bars were painted over them. A docked battle's bars are now only the
  two either side, and its field is painted inside the battle: the 256-wide
  route art no longer runs onto the paper above and below it.
- **A touch skin's screen, or a viewport layout, gets its bars where its
  battle is** (Gold, Silver, Crystal). With a skin whose screen is a cutout
  (the bundled `gb_anim`, `gba_purple` and `tv_crt`), or a `render.viewport`
  mod drawing the game into part of the window, the battle was measured
  against the whole window and a bar could be painted across it. The battle
  is measured where the engine places it now (`Playfield.dimensions()`).

## 0.37.0

### Added

- **FireRed, LeafGreen and Emerald.** The art is FireRed battle-field art in
  the first place, and on a Gen 3 boot it goes back onto that field 1:1
  (`gen3.lua`, through `BattleBg.draw`). The cart's own terrain picks the scene
  and the map narrows it — Viridian Forest and Petalburg Woods, Kanto's towns
  in their roof colours, Icefall and Shoal Cave, Mt. Ember and the Magma
  Hideout, the Pokémon Tower and Mt. Pyre, the S.S. Anne and the S.S. Tidal,
  Route 111's desert, water underground. Underwater, link battles, Route
  113's ash and Emerald's own scenes (the Frontier, the legendaries, the
  Hoenn Elite Four, Wallace's room) keep the cart's background, and so does
  any failure in the paint — said once in the log, never an error in the
  battle's draw. The cart's platform layers stay off the picture: they are
  opaque tiles of the cart's own ground, not cut-out ovals. On a Gen 3 boot `main.lua` hands over to `gen3.lua` before it requires
  anything, so no Red or Gold module is reached for.
- **TIME OF DAY** (Gold, Silver, Crystal; on). The backdrop is drawn through
  the map's own night and morning: a colour map fitted to the cart's `DAY` and
  `NITE` (or `MORN`) palettes for the map, run as one small shader, or a tint
  on a host without shaders. Outdoor places only.
- **CLEAR BOXES** (Gold, Silver, Crystal; OFF). The bottom strip's boxes —
  the message box and the command and move menus — lay their paper at 90%
  down to 0% in steps of ten; border and ink stay. Boxes the cart draws over
  the HUD and the pics (FIGHT's type and PP, the YES/NO, the level-up stats)
  keep their paper. A menu opened over the message box still hides the
  message under it, as on the cart, and is one layer of paper, not two; the
  continue arrow replaces the border it sits on. A line's own paper cell goes
  only inside a see-through box. Only while a backdrop is up.
- `tools/audit_gen2_arena.py` replays every map header in pret's Crystal
  disassembly through the Gold tables, to read for the wrong kind of place.

### Fixed

- **BATTLE BG = WORLD keeps the world round a Gold battle.** With a backdrop
  up the surround went black on every layout: the backdrop's own letterbox was
  painted over the world. On `WORLD` it is the world; the bars are for the
  other settings.
- **The Olivine Lighthouse, Sprout Tower, the Tin Tower and traditional
  houses** take the indoor hall, not the gym trainers' sports floor. The Tin
  Tower's roof and Mt. Moon Square are open ground; the Lake of Rage is a field.
- **Sea or lake by the map's fishing group** on Gold — `OCEAN`,
  `WHIRL_ISLANDS`, `QWILFISH`, `REMORAID` are the sea; `LAKE`, `POND`,
  `GYARADOS`, `DRATINI` inland; `SHORE` (also an unset header) falls back to
  the coastal list, which now has Cherrygrove.
- **A trainer battle no longer stalls as it opens on a handheld.** Each
  backdrop was decoded twice; a pic was read back from the GPU in the middle
  of the battle draw; its paper was built in that same frame. One decode now,
  read-backs and paper between frames on `core.update`, two pictures an
  update (so the frame a battle's pics first appear in has none yet, and the
  next has both), and a battle's likely backdrops are prepared one at a time
  while you walk.
- **White inside the player's back stays white.** The Gold cut-out flooded
  inward from every edge pixel, so Kris's white shirt, which runs into the
  bottom of her back pic, went with the square. A back pic's bottom edge now
  seeds only past the figure; every other edge, and every trainer facing you,
  is cut exactly as before (checked over all 67 of Crystal's trainer pics).

- **A Substitute doll shakes and slides with the screen on Red.** The engine
  hands the enemy's pic draw the screen's shake and the intro's slide as two
  more arguments, and those are what move a Substitute doll, and the faint of
  a doll or a minimised blob, with everything else. The MON PAPER wrap passed
  on only the first four, so with this mod installed the doll stood still
  while the screen shook round it. Every argument goes through now.

## 0.32.0

- **Reverted 0.31.0's FILL zoom.** It made the backdrop reach every edge of the
  window, and the arithmetic for that is right in isolation — but on a real
  handheld it lands beside a battle surface the engine has scaled by a
  different rule, so the screen ends up carrying the scene at two
  magnifications with the surface's edge as the join. A picture-in-picture,
  which is worse than the bars it removed.

  The cause is that under FILL the letterbox viewport the mod is handed does
  not describe the scale the surface was actually drawn at, so the two halves
  cannot be made to agree from here on the numbers available. Out until that
  is settled against a real frame rather than reasoned about.

## 0.31.0

- **BATTLE SIZE = FILL fills the screen.** FILL means "no bars", and the
  engine's own FILL only gets half of that: it scales the battle surface to the
  window's height, which closes the bands above and below and leaves the ones
  at the sides, because a 10:9 or 19:9 surface is not the shape of a display.

  The backdrop can close them, because unlike the surface it is allowed to hang
  off the edge — nothing outside the surface is interactive, so the only cost
  of overflowing is the part of the scene nobody sees. Under FILL it is now
  drawn big enough to reach every edge of the window, on both cartridges and
  both layouts. No bars, and no band of flat colour anywhere.

  **The battlers still land where they belong.** A uniform zoom keeps exactly
  one line registered with the scene the art was composed against, and that
  line is the surface's own centre — so the displacement anywhere is
  `(zoom − 1)` times the distance from it, and it is smallest exactly where the
  battlers and the HUD are. The picture only slides off that centre when the
  surface itself sits off-centre in the window (a handheld puts it high), and
  then by the minimum distance that covers and never past it.

  Under FIXED nothing changes. There the gap is whatever the integer scale left
  over, which can be a quarter of the screen, and zooming the scene that far to
  chase it really would move the ground out from under them — so FIXED keeps
  its bars.

## 0.30.0

- **Reverted 0.29.0's bottom band.** It filled everything below the picture
  with the backdrop's own bottom row, on the reasoning that the row is a flat
  field colour so extending it is seamless. On a phone it is a flat slab of
  yellow-green across the bottom quarter of the display, next to a white
  surround — which is worse than the plain surround it replaced, and worse
  than what it was trying to fix.

  The band above and below the picture is the surround's colour again. The art
  is 144 rows; reaching the top and bottom edges of a modern display needs
  rows that exist, not a colour invented from the ones that do.

## 0.29.0

- **The ground runs on to the bottom of the display.** "It just doesn't go to
  the full top or bottom of my display." Below the picture there is no more
  picture — the art is 144 rows and that is all there is — so 0.28.0 left the
  band under it as the surround's colour.

  It doesn't have to be. Every one of the 58 wide backdrops has a **perfectly
  flat bottom row**, because that is the field the cart's text box sits on. So
  that row carries on downwards: it is the same colour it already is, which
  makes it an extension of the picture rather than a smear of it, and no seam
  can show because there is nothing in the row to smear.

  Only downwards, and only from that row. The top row is sky or ceiling on
  every one of the 58 — the commonest colour covers a median of 43% of it — so
  pulling *that* up would be exactly the stretching 0.28.0 removed. The band
  above the picture keeps the surround's colour, and the honest fix for it is
  art with more sky in it.

### Fixed

- **A backdrop that vanished after the first frame.** 0.28.0's letterbox
  placement returned one more value than its own cache did, so the first frame
  of a battle was right and every frame after it threw — inside the hook's
  `pcall`, which turned it into a log line and a battle with no bars at all.
  Caught by a test written for the band above, which is the only reason it is
  in this release and not in a report.

## 0.28.0

- **One photograph, at one scale.** Reported with a Crystal battle at BATTLE
  SIZE = FILL: a crisp rectangle of backdrop in the middle of the screen and a
  visibly bigger, blurrier copy of the same scene around it, with a hard seam
  between them. It reads as a cut-out, and the cause was arithmetic.

  The field is painted **on the battle surface** — 160×144 or 304×144 — and
  the engine then scales that surface to the window. The bars around it were
  being filled by cover-fitting the *same picture to the whole window*, which
  is a different and always larger scale. So the screen carried one photograph
  at two magnifications with the surface's edge as the join, and the wider the
  window the worse it got.

  The bars take the surface's own scale and the surface's own alignment now,
  so the composite is one continuous image and the seam cannot exist. Nothing
  is stretched to reach: a bar the picture does not cover keeps the surround's
  colour rather than a blown-up smear of the field.

- **The art is picked for the shape of the screen, not for the setting.**
  BATTLE LAYOUT picks the *surface*; the art used to be picked to match it.
  That is right only while the surface is the whole picture. The moment the
  window is wider — which is what BATTLE SIZE = FILL does on any normal
  monitor — there are side bars, and a 160-wide picture has nothing outside
  itself to put in them.

  A 304×144 backdrop has 72 authored columns to spare on each side of a
  160-wide surface, so that is what gets asked for as soon as there are bars,
  on the classic surface too. It is centred at 1:1, so the field is exactly
  the picture it always was and the bars are the rest of the same photograph.

  Every slot has both sizes — all 31 scenes and all 27 town variants — so this
  changes which file is loaded and nothing else. Gold's recoloured town roofs
  have no wide version and fall through to the plain scene, as they already do
  when their folder is absent.

## 0.27.0

- **EDGE TO EDGE off left the backdrop standing in a white frame.** Reported
  with two screenshots side by side, every other mod disabled, on a PC window
  and on a handheld both.

  The white was never this mod's paint. `Renderer:endFrame` fills the void
  around the screen with the paper shade for any state that sets
  `letterboxWhite`, and a battle sets it *because its field is white paper* —
  so the paper reads as running off the edges of the screen instead of
  stopping at a rectangle. Put a photograph in the field and the paper is
  gone: the surround is then the only white left, and a white rectangle
  around a picture is a frame, not an edge.

  So turning the toggle off no longer means "leave the bars alone". The
  picture stops at the surface and the bars go where the engine puts them for
  a screen that never asked for paper — flat black, the same thing BATTLE BG
  = BLACK and FAITHFUL RATIO's mobile lock already give. EDGE TO EDGE is back
  to meaning the one thing it says: whether the picture reaches the edges.

  Through UI LETTERBOX rather than over it. The bar colour is composed with
  `Letterbox.fill` handed BLACK as the authored colour instead of the paper
  shade, so AUTO — the mode that was deducing white from `letterboxWhite` —
  comes back black, while BLACK, WHITE and PALETTE still come back as
  whatever the player asked for. Only the deduction changes.

  A battle the backdrop did not take is untouched: white paper running off
  the edge of the screen is right when the field really is white paper, and
  blacking that out would be this mod changing a battle it never entered.

## 0.26.0

- **A full-colour trainer is cut out of its square too.** Reported as "some
  trainers didn't appear with the background removed", with a screenshot of a
  SAILOR in a white box beside a player whose box was gone.

  The gate was a colour **count**: four is a 2bpp cart pic exactly, and a
  replacement trainer — skin, bandana, shirt, shading — has a dozen. Every one
  was refused, and the refusal was cached, so it kept its square for the whole
  battle while the cart's own pics were cut beside it.

  The count was standing in for a question it only answers by accident: *is
  this a figure in a field?* The **border** answers it directly — a figure
  standing in a square has the field, and only the field, all the way round
  it. Art that bleeds to its own edge does not, and is still left alone. The
  count stays as the free first gate, so nothing about the cart's own pics
  changes.

## 0.25.1

- **CI is green again.** `arenagen2paper_test.lua` asserted that an engine
  checkout is present, so on a runner that has none — which is every runner —
  it reported a failure instead of a skip. The reads that actually need a tree
  were already behind `if ENGINE`; the reads of this repo's own `main.lua`
  never needed one. No shipped behaviour changes.

## 0.25.0

- **The backdrop is painted with no shader bound.** Reported three times as
  "the battle is all greyscale", and the screenshot said it in one line: every
  pixel of the game screen was one of three DMG shades, and the one thing
  still in colour was the EXP bar — which is the one thing that calls
  `love.graphics.setShader()` before it paints.

  These draws are substituted *into* the cart's own draw, from a shim on
  `love.graphics.rectangle`, so whatever shader the caller had bound was still
  bound. For a flat fill that changes nothing. For a photograph it is the whole
  picture: the palette shader answers every pixel with one of four entries
  chosen off its red channel, so a FireRed terrain scene came back as four
  greys and the mod read as if it had never run. The bars around a wide battle
  carried the same picture and the same bug.

  The shader is put down for the length of the paint and handed back exactly
  as it was — this is the middle of the cart's draw, and the shade remap after
  it is the cart's.

