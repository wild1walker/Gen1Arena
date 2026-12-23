-- Gen1Arena -- 2D battle backdrops for Gen1Recomp.
--
-- The engine paints an opaque paper field over the whole battle canvas
-- (BattleState:drawClassic and WideBattle.draw both open with a full-surface
-- rectangle fill).  Everything else in the battle -- HUDs, text box, mon
-- pics, animation OAM -- draws on top of that field.  So the insertion point
-- for a backdrop is exactly that one fill: replace it with an image and the
-- rest of the battle composites over the image unchanged.
--
-- This mod does that by wrapping the two draw entry points and, for the
-- duration of the original call, swapping in a shim for
-- love.graphics.rectangle that recognizes the field fill by its geometry and
-- substitutes a backdrop draw.  Every other rectangle the battle draws --
-- HP bars, the minimize blob, menu chrome -- passes straight through.
--
-- Why the shim rather than copying the function body: the body is ~90 lines
-- and changes between engine releases.  Matching on "a fill of the full
-- battle surface at the origin" is a much smaller thing to be wrong about,
-- and when it stops matching the mod degrades to vanilla rather than
-- crashing or drawing a stale half-frame.

-- ------- FireRed, LeafGreen and Emerald: gen3.lua, and nothing below
--
-- Before any require in this file, because every one of them names a Red or
-- Gold module, and on a GBA boot a require of one is not a nil -- it is a
-- line on the error list the player reads in MODS.  The GBA arm is its own
-- file and shares nothing with this one but the pictures.  Inside the
-- Gen1WildUI bundle this file is not reached on Gen 3 at all (features.lua
-- names gen3.lua directly); this is the door for the standalone mod.
do
  local self = ...
  local third = type(self) == "table" and self.generation == 3
  if not third then
    local okV, GameVersion = pcall(require, "src.core.GameVersion")
    if okV and type(GameVersion) == "table"
        and type(GameVersion.generation) == "function" then
      local okCall, generation = pcall(GameVersion.generation)
      third = okCall and generation == 3
    end
  end
  if third then
    local source = self:read("gen3.lua")
    -- Its own statement, not `source and load(...)`: an `and` keeps only
    -- load's first value, and the compiler's file:line is the second.
    local chunk, problem
    if source then
      chunk, problem = load(source, "@" .. tostring(self.path) .. "/gen3.lua")
    end
    -- An error, not a log line.  0.37.0 and 0.37.1 shipped without this file
    -- and said so only to the log, so the mod read as loaded, with no
    -- options, no backdrops, and an empty ERRS: *"I don't even get a
    -- backdrops option in the menu."*  Raised, the loader marks the mod
    -- failed, and the sentence is on its VIEW ERROR.. page and in ERRS.
    if not chunk then
      error(source
        and ("gen3.lua did not load: %s"):format(tostring(problem))
        or "gen3.lua is missing from this install, so FireRed, LeafGreen and "
           .. "Emerald get no backdrops; reinstall Gen1Arena from its latest "
           .. "release", 0)
    end
    local install = chunk()
    if type(install) == "function" then install(self) end
    return {}
  end
end

local ok_bs, BattleState = pcall(require, "src.battle.BattleState")
local ok_wb, WideBattle = pcall(require, "src.battle.WideBattle")
local ok_rend, Renderer = pcall(require, "src.render.Renderer")

local mod = ...

-- ------- and the one case where a backdrop is the wrong answer entirely
--
-- A voxel mod draws the battle over the MAP.  There is a whole diorama behind
-- the fight already, so a picture painted into the field is at best a second
-- background nobody asked for and at worst a fight with the mod drawing the
-- first one: DRAMALESS_SHAPE suppresses the engine's field fill by shimming
-- `love.graphics.rectangle`, which is the same call this mod shims to REPLACE
-- that fill.  Two mods swapping one function for the length of one draw is a
-- coin toss decided by load order.
--
-- So this stands down, and the test is the renderer rather than a list of mod
-- ids.  Every voxel fork -- the Dramatic Shape lineage, DRAMALESS_SHAPE,
-- potato_voxel -- presents its battle the same way, through
-- `Renderer:setWorldOverride`, and the renderer clears that in `beginFrame`.
-- So a non-nil `worldOverride` is exactly "something has replaced the world
-- image on THIS frame", which is the question, asked of the engine, with no
-- mod named.  A fork with its 3D battles switched off never sets it and this
-- never fires -- which is right: then there IS no diorama and the backdrop is
-- wanted.
--
-- Read at draw time and not cached: the forks set it from their own
-- `BattleState:draw` wrap before calling through to the engine's, so it is
-- already there when this mod's wrap around drawClassic runs.
--
-- Two conditions, and the first one is not optional.  A world override ALONE
-- is not a voxel mod: the engine sets one for its OWN render pipelines
-- (OverworldController -> Pipelines.drawWorld -> Renderer:setWorldOverride),
-- so reading the override by itself would stand this mod down for a pipeline
-- mod, or for the engine's own world-background battle, neither of which puts
-- a diorama behind the fight.  The first draft of this did exactly that.
--
-- So: a voxel mod is installed AND something replaced the world image on this
-- frame.  With no voxel mod the first test fails and nothing else is even
-- asked, which makes this change inert for the overwhelming majority of
-- installs -- the ones with no voxel mod at all.
local function worldTaken()
  local voxel = mod.voxel
  if not (voxel and voxel.id()) then return false end
  if not (ok_rend and type(Renderer) == "table") then return false end
  return Renderer.worldOverride ~= nil
end

local OG_W, OG_H = 160, 144
local WIDE_W, WIDE_H = 304, 144

-- ------------------------------------------------------------ the dev rows
--
-- DIAGNOSTIC and FIELD TEST are maintenance tools, not settings.  One writes
-- an audit of every map in the game to mod storage; the other paints the
-- battlefield flat magenta.  Neither answers a question a player has, and
-- FIELD TEST in particular is a trap on a shipped cart: the row says nothing
-- about what it does, and flipping it to find out leaves every battle magenta
-- until it is found again.
--
-- So they are only offered in developer mode -- POKEPORT_DEV=1, or
-- --developer.  Nothing is lost: the person those two rows are for is the
-- person already running the game that way, and both work there exactly as
-- they always did.
--
-- mod.developer is the engine's own answer, and the only one reachable from
-- here.  A mod runs in a sandbox whose `_G` is its own table
-- (src/mods/Sandbox.lua sets env._G = env) and whose `os` is four clock
-- functions, so neither the POKEPORT_DEV_MODE global nor os.getenv can be
-- seen from inside one -- reading the global answers nil for everybody,
-- developer included, which is a row nobody can reach rather than a row a
-- player cannot.  The loader resolves the environment once at construction
-- and copies the verdict onto the handle as plain data, for exactly this.
--
-- Asked through this rather than straight off the option set, because rows
-- that go away have to take their stored values with them.  A player who
-- turned FIELD TEST on once to see what it did, and then took an update,
-- would otherwise keep a magenta battlefield with no row left to turn it off.
--
-- So they are only offered in developer mode -- POKEPORT_DEV=1, or
-- --developer.  `mod.developer` is the engine's own answer and the only one
-- reachable from a sandboxed mod: neither the POKEPORT_DEV_MODE global nor
-- os.getenv is, so a row nobody can reach is the alternative.
--
-- The nightly channel sets this to `true` outright, because that channel IS
-- the developer build and a toggle behind a flag nobody running a nightly has
-- set is a toggle nobody running a nightly can use.  On a release build --
-- this one -- both rows go with `mod.developer`.
local DEV = mod.developer == true

local function devOption(key)
  if not DEV then return false end
  return mod.options:get(key) and true or false
end

-- ------- which generation
--
-- Asked once and cached: a boot cannot change generation.  Declared up here
-- rather than beside the selection tables because `loadImage` below reads it,
-- and a local read above its own declaration is not that local at all -- it
-- is a global fetch, and nil.
local isGen2
local function gen2()
  if isGen2 == nil then
    isGen2 = false
    local okV, GameVersion = pcall(require, "src.core.GameVersion")
    if okV and type(GameVersion) == "table"
        and type(GameVersion.generation) == "function" then
      local okCall, generation = pcall(GameVersion.generation)
      isGen2 = okCall and generation == 2
    end
  end
  return isGen2
end

-- ------------------------------------------------- the same art, renamed
--
-- Every one of the twenty backdrops in this pack is a FireRed TERRAIN scene.
-- FireRed itself assigns six of them to Kanto bosses -- and that assignment,
-- not the art, is what is Kanto-specific:
--
--     14 Snow          -> Giovanni      17 Desert   -> Agatha
--     15 Snow Cave     -> Lorelei       18 Volcano  -> Lance
--     16 Snow Mountain -> Bruno         19 Space    -> Champion
--
-- Giovanni, Lorelei and Agatha are not in Gold, Silver or Crystal at all, so
-- on a Gen 2 boot three finished scenes -- a snowfield, an ice cave and a
-- desert -- would otherwise sit in the package unreachable.  Johto has a use
-- for two of them immediately, and one of those is exact: the ICE PATH is an
-- ice cave, which is what 15 is a painting of.
--
-- So a Gen 2 slot may name a file drawn for something else.  The alias is
-- here rather than in the tables so that the tables can say what a place IS
-- ("ice_path") instead of which Kanto character happens to own the picture of
-- it, and so the provenance is recorded in one place.
--
-- Nothing is copied and no file is renamed on disk: the credit in CREDITS.md
-- is for the art, and the art has not changed.
local GEN2_SLOT_FILE = {
  -- places
  ice_path = "lorelei",        -- 15 Snow Cave -- the Ice Path, exactly
  -- The plain 10 Indoors room under a name with no trainer scene beside it.
  -- See TILESET_SLOT_GEN2's note on the Lighthouse.
  hall = "indoor",
  -- the Elite Four, the Champion, and the fight on Mt Silver
  will = "champion",           -- 19 Space -- Will is the psychic
  koga = "agatha",             -- 17 Desert
  karen = "lorelei",           -- 15 Snow Cave -- shares with the Ice Path
  red = "giovanni",            -- 14 Snow -- Mt Silver's summit is snow
  -- BRUNO keeps 16 Snow Mountain and LANCE keeps 18 Volcano: both are in this
  -- game, and both keep the scene the art was drawn for them.
}

-- ---------------------------------------------------------------- assets

local BACKDROP_DIR = "assets/backdrops/"

-- Backdrop images, keyed by the name they are looked up under.  Loaded once
-- and cached; a missing file is a nil here, not an error, so a partial pack
-- works and simply falls back for the slots it has not filled.
local images = {}
local loaded = false

-- ------- the flat band along the bottom of a backdrop
--
-- Every backdrop is authored with its last rows in ONE flat colour, because
-- those rows are the ones the cart's message box sits on: 48 of them on the
-- 160-wide art, which is exactly the box's six tiles, and 40 on the 304-wide
-- art.  On the game screen they are never seen.
--
-- They ARE seen in the bars.  On the classic surface this mod bleeds the WIDE
-- art into the wings either side (see `artLayout`), and out there the cart has
-- no message box -- so the band arrives as a slab of flat colour across the
-- bottom of both wings, which was the first report: *"there is still a bar of
-- solid color at the bottom, can we make it so those are cut off?"*
--
-- Cutting them off -- each bar's source stopped at this row, the rest of the
-- bar left the letterbox colour -- answered that and made the second: on a
-- 4:3 handheld the bottom quarter of both side bars went black beside the
-- message box, and with no box up the field showed the slab itself.  Route
-- battles never did, because field.png is the one picture drawn with no band:
-- *"This is the only background that properly fills the screen."*
--
-- So every picture is made to be one.  At load the band is filled with the
-- picture's own ground, the rows above it mirrored down into it (`fillBand`),
-- before the pixels become a texture.  The bars then run the full height like
-- field.png's, and there is no flat slab anywhere to see.  Mirrored, because
-- it adds nothing that is not in the picture and leaves every row the art
-- drew where it was -- and it is how the pack padded this art sideways.  The
-- trim below stays for a picture the fill could not reach -- an ImageData
-- that can be neither pasted into nor set, or a texture that had to be made
-- from the path rather than the decoded pixels: the band is cut off rather
-- than shown.
--
-- Measured off the file rather than declared, so re-authored art is measured
-- rather than trimmed on an assumption.  A band under eight rows is not a
-- band (a one-row edge is ordinary art), and a "band" over half the picture
-- is a flat backdrop that has nothing to trim.
local BAND_MIN, bandTop = 8, setmetatable({}, { __mode = "k" })

-- `source` is the file's ImageData when the caller already decoded it, or its
-- path, which costs a second decode of the same PNG.
local function measureBand(source, iw, ih)
  local data = source
  if type(source) == "string" then
    if not (love.image and type(love.image.newImageData) == "function") then
      return nil
    end
    local ok, decoded = pcall(love.image.newImageData, source)
    if not ok or not decoded then return nil end
    data = decoded
  end
  if type(data) ~= "table" and type(data) ~= "userdata" then return nil end
  local okDim, dw, dh = pcall(data.getDimensions, data)
  if not okDim or dw ~= iw or dh ~= ih then return nil end
  local top = ih
  for y = ih - 1, 0, -1 do
    local r0, g0, b0, a0 = data:getPixel(0, y)
    local flat = true
    for x = 1, iw - 1 do
      local r, g, b, a = data:getPixel(x, y)
      if r ~= r0 or g ~= g0 or b ~= b0 or a ~= a0 then flat = false break end
    end
    if not flat then break end
    top = y
  end
  local rows = ih - top
  if rows < BAND_MIN or rows > ih / 2 then return nil end
  return top
end

-- The band's rows, `top` down, each the row as far above `top` as it is
-- below: row top+k is row top-1-k.  measureBand never returns a band over
-- half the picture, so every source row is above the band and none is
-- written before it is read.  A row at a time through a one-row strip
-- rather than pixel by pixel -- 40 rows of 304 is twelve thousand calls the
-- other way, on the frame a battle opens -- and never `data:paste(data)`:
-- an ImageData as its own source is nothing LOVE promises to handle.  true
-- when every row was filled.
local function fillBand(data, iw, ih, top)
  if type(data.paste) == "function" and love.image
      and type(love.image.newImageData) == "function" then
    local okFormat, format = pcall(data.getFormat, data)
    local okStrip, strip = pcall(love.image.newImageData, iw, 1,
                                 okFormat and format or nil)
    if okStrip and strip and pcall(function()
          for k = 0, ih - top - 1 do
            strip:paste(data, 0, 0, 0, top - 1 - k, iw, 1)
            data:paste(strip, 0, top + k, 0, 0, iw, 1)
          end
        end) then
      return true
    end
    -- a paste that failed part way leaves rows the pixel route rewrites whole
  end
  if type(data.setPixel) ~= "function" then return false end
  return (pcall(function()
    for k = 0, ih - top - 1 do
      for x = 0, iw - 1 do
        data:setPixel(x, top + k, data:getPixel(x, top - 1 - k))
      end
    end
  end))
end

-- Where the picture stops being a picture, for the bars.  nil when the whole
-- of it is one -- which, once `fillBand` has run, is every picture.
local function pictureBottom(img)
  local mark = bandTop[img]
  if mark == nil or mark == false then return nil end
  return mark
end

local function loadImage(layout, name)
  -- On Gold a slot may be an alias for a file drawn under another name; see
  -- GEN2_SLOT_FILE below.  Resolved here so every caller in the chain --
  -- variant, place, water, boss, fallback -- gets it without asking.
  if gen2() and GEN2_SLOT_FILE[name] then name = GEN2_SLOT_FILE[name] end
  local key = layout .. "/" .. name
  if images[key] ~= nil then return images[key] or nil end
  local path = mod.path .. "/" .. BACKDROP_DIR .. key .. ".png"
  -- ONE DECODE.  The flat band below is measured off the file's pixels, and
  -- that used to be a second `newImageData(path)` -- the whole PNG decoded
  -- twice, on the first frame of the first battle each backdrop is in, which
  -- on a handheld is a frame you see.  Decoding to ImageData and making the
  -- texture out of it is the same picture for half the work.
  local img, data
  if love.image and type(love.image.newImageData) == "function" then
    local okData, decoded = pcall(love.image.newImageData, path)
    local okDim, dw, dh = false, nil, nil
    if okData and decoded and type(decoded.getDimensions) == "function" then
      okDim, dw, dh = pcall(decoded.getDimensions, decoded)
    end
    if okDim and type(dw) == "number" then
      -- The band filled with the picture's own ground before the pixels are
      -- a texture; see the band note above.  measureBand below then reads
      -- the filled pixels, so the bars are told the truth either way.
      local band = type(dh) == "number" and measureBand(decoded, dw, dh)
      if band then fillBand(decoded, dw, dh, band) end
      local okImage, made = pcall(love.graphics.newImage, decoded)
      if okImage and made then img, data = made, decoded end
    end
  end
  if not img then
    local ok, made = pcall(love.graphics.newImage, path)
    if ok and made then img = made end
  end
  if img then
    -- Nearest filtering: these are pixel backdrops sitting behind pixel
    -- sprites, and the whole composite is integer-scaled afterwards.
    img:setFilter("nearest", "nearest")
    -- Once per file, off the file: see measureBand.
    local iw, ih = img:getDimensions()
    bandTop[img] = measureBand(data or path, iw, ih) or false
    images[key] = img
  else
    images[key] = false
  end
  return images[key] or nil
end

-- ------------------------------------------------------------- selection

-- Both combined: encounter kind narrows first, then the map's tileset.
-- Lookup order for a wild battle in a cave is:
--   wild_cave -> cave -> wild -> default
-- so a pack can be as coarse or as fine as its author wants.  Only
-- "default" is required.

local TILESET_SLOT = {
  OVERWORLD   = "field",
  PLATEAU     = "plateau",
  FOREST      = "forest",
  FOREST_GATE = "indoor",
  CAVERN      = "cave",
  UNDERGROUND = "cave",
  CEMETERY    = "tower",
  MANSION     = "mansion",
  GYM         = "gym",
  DOJO        = "gym",
  CLUB        = "club",
  -- FireRed picks a battle scene by terrain, and every one of these is a
  -- building: a wild battle inside gets the generic Indoors scene, a trainer
  -- battle inside gets the Indoor Trainer scene. Routing them to `indoor`
  -- gets both for free, because `trainer_indoor` outranks `indoor` in the
  -- lookup. Pokemon Mansion and the Power Plant are the two that actually
  -- have wild encounters, and they were showing the Indoor Trainer scene to
  -- a wild Ditto.
  FACILITY    = "indoor",
  SHIP        = "ship",
  SHIP_PORT   = "port",
  LAB         = "indoor",
  MUSEUM      = "museum",
  POKECENTER  = "indoor",
  MART        = "indoor",
  HOUSE       = "indoor",
  INTERIOR    = "indoor",
  -- Found by the audit, not by the palette data: Red's and Copycat's houses
  -- carry their own tilesets, which are not in palettes_gbc.lua.
  REDS_HOUSE_1 = "indoor",
  REDS_HOUSE_2 = "indoor",
  LOBBY       = "indoor",
  GATE        = "indoor",
}

-- Gen 1 stores no battle terrain, but the ENGINE knows how the encounter
-- started, which is the thing that actually matters. Four distinguishable
-- flavours of wild battle:
--
--   fishing  BattleState.newWild(..., { hooked = true }) from goFishing.
--            The flag is not kept on the battle -- it only picks introText --
--            so newWild is wrapped below to stash it.
--   surf     the overworld player is still flagged surfing underneath the
--            battle; the flag survives the fight because you resume surfing.
--   static   the scripted NPC encounters (Snorlax, the birds, Mewtwo, the
--            Vermilion Machop). These come through newWild with no opts and
--            never get a checkpointOrigin, which is what separates them from
--            a rolled grass encounter.
--   wild     everything else -- a normal roll in grass or a cave.
--
-- Water kinds outrank the tileset in the lookup (see pickBackdrop): fishing
-- on a route has to show water, not the route's grass.
local WATER_KIND = { fishing = true, surf = true, trainer_surf = true }

-- Which water you are on, not what you are doing on it. FireRed picks Sea vs
-- Pond per map, and so does this: surfing and fishing on the same water get
-- the same backdrop.
--
-- Kanto's open sea is the south and east coast. Everything else -- the
-- Cerulean and Viridian ponds, the Nugget Bridge river, Route 4's pool, the
-- Safari Zone, the Power Plant pond -- is inland and gets the Lake.
--
-- This list is hand-classified from Kanto's geography, NOT read out of the
-- game data; nothing in the map tables distinguishes a sea tile from a pond
-- tile. DIAGNOSTIC logs the resolved slot per map, so a wrong call here is
-- visible rather than silent.
local OCEAN_MAP = {
  PALLET_TOWN = true,      -- the south shore
  VERMILION_CITY = true,   -- the harbour
  VERMILION_DOCK = true,
  CINNABAR_ISLAND = true,
  FUCHSIA_CITY = true,     -- opens onto the Route 19 coast
  ROUTE_12 = true,         -- the east coast, the long fishing route
  ROUTE_13 = true,
  ROUTE_19 = true,         -- the southern sea routes
  ROUTE_20 = true,
  ROUTE_21 = true,
}

-- FireRed keeps separate battle scenes for a gym's junior trainers and its
-- leader, and gives Giovanni, each Elite Four member and the Champion one of
-- their own -- see "Backgrounds Table.txt" in the source pack. The patch we
-- took the art from collapses all of those onto the Gym scene; these
-- assignments restore the vanilla split, which is what the art was drawn for.
local BOSS_CLASS = {
  OPP_BROCK = "leader", OPP_MISTY = "leader", OPP_LT_SURGE = "leader",
  OPP_ERIKA = "leader", OPP_KOGA = "leader", OPP_SABRINA = "leader",
  OPP_BLAINE = "leader",
  -- Giovanni keeps his own scene in all three fights: Rocket Hideout,
  -- Silph Co. 11F and Viridian Gym.
  OPP_GIOVANNI = "giovanni",
  OPP_LORELEI = "lorelei", OPP_BRUNO = "bruno",
  OPP_AGATHA = "agatha", OPP_LANCE = "lance",
  -- RIVAL3 is the Champion and nothing else; RIVAL1 and RIVAL2 are the
  -- earlier fights and stay on their room's backdrop.
  OPP_RIVAL3 = "champion",
}

-- ---------------------------------------------------------------- Gold
--
-- Gold, Silver and Crystal pick a backdrop the same way, out of different
-- facts.  Everything below replaces the four INPUTS to `pickBackdrop`; the
-- chain itself -- kind narrows, then place, then the town's colour, with
-- water and a boss outranking the room -- is the same code and is not
-- duplicated.
--
-- Three of the inputs are better here than on Red, because Gold's map header
-- carries what Red made this file guess:
--
--   `tileset`      the same idea, different names and twenty-eight of them
--                  (thirty-six on Crystal).
--   `environment`  TOWN / ROUTE / INDOOR / CAVE / GATE / DUNGEON, straight
--                  off the header.  Red has no such field, which is why its
--                  arm needs NOT_A_BUILDING to guess whether an unmapped
--                  tileset is a room; here an unmapped tileset still gets a
--                  right answer.
--   `landmark`     which town you are in, by name.  Red's arm hand-lists the
--                  eleven city maps and tests a map index against them; Gold
--                  says so itself, so a town variant is a table lookup and a
--                  romhack's new town is one row.

local TILESET_SLOT_GEN2 = {
  -- The three overworld tilesets.  Routes and towns share them exactly as
  -- OVERWORLD is shared on Red, so `environment` is what separates the two
  -- below -- Red has to use a map index for the same job.
  TILESET_JOHTO = "field",
  TILESET_JOHTO_MODERN = "field",
  TILESET_KANTO = "field",

  -- Buildings.  All of these route to `indoor`, which gets the wild scene and
  -- the Indoor Trainer scene together, because `trainer_indoor` outranks
  -- `indoor` in the lookup -- the same trick the Gen 1 arm plays with
  -- FACILITY and the rest.
  TILESET_HOUSE = "indoor",
  TILESET_PLAYERS_HOUSE = "indoor",
  TILESET_PLAYERS_ROOM = "indoor",
  -- The Dance Theater and the Wise Trio's room: the Kimono Girls and the
  -- three sages fight on tatami, not in front of a counter.  See `hall`.
  TILESET_TRADITIONAL_HOUSE = "hall",
  TILESET_POKECENTER = "indoor",
  TILESET_MART = "indoor",
  TILESET_LAB = "indoor",
  TILESET_GATE = "indoor",
  TILESET_FACILITY = "indoor",
  TILESET_TRAIN_STATION = "indoor",
  TILESET_RADIO_TOWER = "indoor",
  -- ------- the Lighthouse, and every other building that is not an office
  --
  -- Reported from Gold: "Lighthouse misses battle background, instead it
  -- renders a bar/playground".  The wild scene and the trainer scene of
  -- `indoor` are different pictures, and the trainer one -- `trainer_indoor`,
  -- FireRed's Indoor Trainer scene -- is a room with a counter, a PC and a
  -- glass door: a Poke Center or an office.  Right for the Radio Tower, a
  -- lab, the Rocket base.  Wrong for the six floors of a stone lighthouse,
  -- every one of which is a trainer fight, and just as wrong for the sages of
  -- Sprout Tower and the Kimono Girls.
  --
  -- So those take `hall`: the same plain 10 Indoors room `indoor` is, under a
  -- name with no trainer scene beside it, so a trainer battle there lands on
  -- the room rather than on the counter.  It is a FILE alias (GEN2_SLOT_FILE),
  -- not new art.  The Fast Ship shares this tileset and keeps its own deck and
  -- cabins through MAP_SLOT_GEN2.
  TILESET_LIGHTHOUSE = "hall",
  -- The rooms the Elite Four and the Champion stand in.  A boss outranks the
  -- room (BOSS_KIND, below), so these only decide what a battle in one of
  -- those rooms that is NOT the boss looks like -- which on the cart is
  -- nothing, and on a romhack is a hallway rather than a grass field.
  TILESET_ELITE_FOUR_ROOM = "indoor",
  TILESET_CHAMPIONS_ROOM = "indoor",

  TILESET_PORT = "port",
  TILESET_MANSION = "mansion",
  -- Goldenrod's and Celadon's Game Corners.  `club` is the Fighting Dojo art
  -- on Red, which is the closest thing in the pack to a room full of people.
  TILESET_GAME_CORNER = "club",
  -- Sprout Tower, the Tin Tower and the Burned Tower -- and they take the
  -- PLAIN interior, not the `tower` slot.
  --
  -- `tower.png` is not a picture of a tower.  It is the same 10 Indoors art
  -- as `indoor`, `club`, `mansion`, `museum` and `ship` -- byte for byte --
  -- with one thing done to it: GRAYMON, at 0.80 strength, baked in by
  -- recolor.py.  And GRAYMON is a Gen 1 fact.  Red routes its tower by
  -- `FieldDefaults.byTileset = { CEMETERY = "GRAYMON" }`, so the Pokemon
  -- Tower wears a mourning palette rather than Lavender's roofs.
  --
  -- Gold has neither a CEMETERY tileset nor a GRAYMON, and does not give a
  -- tower a palette of its own at all: its map colours come from
  -- `environments[environment][daytime]` (RomExtractorGen2:678-701), which
  -- is shared by every INDOOR map on the cart.  So the faithful answer for
  -- Sprout Tower really is the same room a Pokemon Center gets -- and
  -- Lavender's grey-violet on a Johto pagoda is just wrong.
  --
  -- Crystal's `specialTilesets` is the list of tilesets the cart DOES give
  -- their own colours to, and it is six: the Ice Path, the mansion, the
  -- Radio Tower, houses, the Battle Tower and the PokeCom Center.  No tower
  -- is on it.
  --
  -- And the plain interior for its TRAINERS too, which is the `hall` slot --
  -- see the Lighthouse above.  The roof of the Tin Tower is not inside at
  -- all and has its own row in MAP_SLOT_GEN2.
  TILESET_TOWER = "hall",

  TILESET_CAVE = "cave",
  TILESET_DARK_CAVE = "cave",
  -- The Ice Path takes 15 Snow Cave rather than the plain cave: the art is
  -- an ice cave, and on this cart nobody else is using it.
  TILESET_ICE_PATH = "ice_path",
  TILESET_UNDERGROUND = "cave",
  TILESET_RUINS_OF_ALPH = "cave",

  -- The National Park, which is outdoors and has grass in it.
  TILESET_PARK = "field",
  TILESET_FOREST = "forest",

  -- Crystal's eight extra tilesets.  The five WORD_ROOMs are the Ruins of
  -- Alph puzzle chambers, which are underground.
  TILESET_BATTLE_TOWER_OUTSIDE = "town",
  TILESET_BATTLE_TOWER_INSIDE = "indoor",
  TILESET_POKECOM_CENTER = "indoor",
  TILESET_BETA_WORD_ROOM = "cave",
  TILESET_HO_OH_WORD_ROOM = "cave",
  TILESET_KABUTO_WORD_ROOM = "cave",
  TILESET_OMANYTE_WORD_ROOM = "cave",
  TILESET_AERODACTYL_WORD_ROOM = "cave",
}

-- Per-map overrides, checked before the tileset -- Gold's twin of MAP_SLOT.
--
-- Four things the header cannot say, each of which left a finished backdrop
-- with nothing pointing at it:
--
--   the gyms       Gold has no GYM tileset.  A gym sits on whatever tileset
--                  its town uses, so without this a gym TRAINER got the
--                  town's field and the Gym scene went unreached.  (The
--                  LEADER was always fine: a boss outranks the room.)
--   the Fast Ship  the S.S. Aqua, which is the S.S. Anne's counterpart and
--                  the reason a `ship` and a `deck` scene exist at all.
--   Mt Silver      `SILVER_CAVE_OUTSIDE` is the mountainside, not a cave --
--                  which is what 6 Craggy is a painting of, and the only
--                  outdoor crag in the game now that Indigo Plateau has no
--                  outdoor map of its own.
--   the Den        Clair's second test is a cave with water in it.
--
-- Gym names are listed rather than matched on a `_GYM` suffix: Blackthorn's
-- two floors are `BLACKTHORN_GYM_1F` / `_2F` and Blaine's is `SEAFOAM_GYM`,
-- so a suffix rule would miss three of the sixteen and silently.
local MAP_SLOT_GEN2 = {
  -- Johto's eight
  VIOLET_GYM = "gym", AZALEA_GYM = "gym", GOLDENROD_GYM = "gym",
  ECRUTEAK_GYM = "gym", CIANWOOD_GYM = "gym", OLIVINE_GYM = "gym",
  MAHOGANY_GYM = "gym",
  BLACKTHORN_GYM_1F = "gym", BLACKTHORN_GYM_2F = "gym",
  -- Kanto's eight.  Blaine's gym moved to the Seafoam Islands.
  PEWTER_GYM = "gym", CERULEAN_GYM = "gym", VERMILION_GYM = "gym",
  CELADON_GYM = "gym", FUCHSIA_GYM = "gym", SAFFRON_GYM = "gym",
  SEAFOAM_GYM = "gym", VIRIDIAN_GYM = "gym",

  -- The S.S. Aqua.  1F is the deck level -- open air, and the reason the
  -- Gen 1 arm gives the S.S. Anne's bow and top walkway their own slot --
  -- while the cabins and the hold below are the panelled interior.
  FAST_SHIP_1F = "deck",
  FAST_SHIP_B1F = "ship",
  FAST_SHIP_CABINS_NNW_NNE_NE = "ship",
  FAST_SHIP_CABINS_SW_SSW_NW = "ship",
  FAST_SHIP_CABINS_SE_SSE_CAPTAINS_CABIN = "ship",

  -- The mountainside outside Silver Cave, where RED is.
  SILVER_CAVE_OUTSIDE = "plateau",

  -- Water in a cave, which is neither sea nor pond: no sky, so the Sea scene
  -- (mostly sky) is wrong and the Lake is wrong for the same reason.  Red
  -- reaches 3 Underwater through Seafoam and Cerulean Cave; Johto has rather
  -- more of it, and it was going unused.
  DRAGONS_DEN_B1F = "water_cave",
  TOHJO_FALLS = "water_cave",
  SLOWPOKE_WELL_B1F = "water_cave",
  SLOWPOKE_WELL_B2F = "water_cave",
  UNION_CAVE_B2F = "water_cave",
  -- The Whirl Islands are a sea cave throughout, and the chamber at the
  -- bottom of them is where Lugia is.
  WHIRL_ISLAND_B1F = "water_cave",
  WHIRL_ISLAND_B2F = "water_cave",
  WHIRL_ISLAND_LUGIA_CHAMBER = "water_cave",
  WHIRL_ISLAND_CAVE = "water_cave",

  -- The Ruins of Alph's outside is a walled dig under open sky, not a
  -- chamber: `TILESET_RUINS_OF_ALPH` sends the whole landmark underground,
  -- and this is the one map of it that is not.
  RUINS_OF_ALPH_OUTSIDE = "field",

  -- The Burned Tower's basement is where the three beasts are, and it is a
  -- collapsed pit rather than a room -- the floor above it is the interior.
  BURNED_TOWER_B1F = "cave",

  -- ------- found by replaying these rules over every map header in Crystal
  --
  -- "Some locations have mismatched background" -- so every map the cart has
  -- was run through this file's own lookup (tools/audit_gen2_arena.py), and
  -- these were the ones whose answer was the wrong kind of place:
  --
  --   the Lake of Rage   a TOWN on the header, so its grass came up against
  --                      Lake of Rage's own cobblestones -- a town plaza in
  --                      the middle of the grass where the red GYARADOS is.
  --   the Tin Tower roof the TILESET_TOWER rule made Ho-Oh's perch a room.  It
  --                      is the top of the tallest thing in Johto, under the
  --                      sky: the crag is the nearest scene to that.
  --   Mt. Moon Square    open ground on top of Mt. Moon, rock rather than
  --                      grass, which is what 6 Craggy is.
  LAKE_OF_RAGE = "field",
  TIN_TOWER_ROOF = "plateau",
  MOUNT_MOON_SQUARE = "plateau",
}

-- The header's own classification, used when the tileset is not in the table
-- above -- a romhack's tileset, or one a later engine adds.  Red has nothing
-- like this: its arm falls back to NOT_A_BUILDING, which is a guess.
local ENVIRONMENT_SLOT_GEN2 = {
  TOWN = "town",
  ROUTE = "field",
  INDOOR = "indoor",
  CAVE = "cave",
  GATE = "indoor",
  DUNGEON = "cave",
}

-- Which town's colour a map takes.
--
-- Keyed on the map's GROUP, not on its landmark, and that is not an
-- implementation detail -- it is what the cart does.  A town variant is a
-- roof recolour (see recolor.py), and Gold's roofs come from
-- `RoofPals[group]`: one morn/day pair and one night pair per map group,
-- copied over PAL_BG_ROOF's colours 1 and 2
-- (src/import/RomExtractorGen2.lua:718-726, Palettes.bgSet's roof block).
-- So a group IS a roof colour, and every map in it -- the town, its gym, its
-- routes -- shares one.
--
-- Red does the same thing one level down: `roofByMapIndex` is per city map,
-- because Red's eleven cities are eleven maps.  Gold has 26 groups, 22 of
-- which contain a named town, and those 22 are these.
--
-- The four groups with no town in them (9, 15, 19, 20 -- route and dungeon
-- groups) have no entry and take the plain scene, which is right: there is no
-- town there to be the colour of.
local GROUP_VARIANT_GEN2 = {
  -- Johto
  [24] = "new_bark",     [26] = "cherrygrove",  [10] = "violet",
  [8]  = "azalea",       [11] = "goldenrod",    [4]  = "ecruteak",
  [1]  = "olivine",      [22] = "cianwood",     [2]  = "mahogany",
  [5]  = "blackthorn",
  -- Kanto
  [13] = "pallet",       [23] = "viridian",     [14] = "pewter",
  [7]  = "cerulean",     [12] = "vermilion",    [21] = "celadon",
  [17] = "fuchsia",      [25] = "saffron",      [6]  = "cinnabar",
  [18] = "lavender",     [16] = "indigo",
}

-- Where a Gen 2 town's recoloured art lives.
--
-- Under `gen2/` rather than beside Red's eleven folders, because the roofs
-- really are different colours: Gold repaints Kanto, so its Cerulean is not
-- Red's Cerulean, and a shared folder would put Red's roof pair on Gold's
-- town.  recolor.py writes this set from a Gold import's own palette data.
--
-- Absent is the ordinary case and is handled rather than guarded: a folder
-- that is not there loads nothing, the variant block falls through, and the
-- town gets the plain scene.  Dropping the folders in is then the whole
-- change -- no edit here.
local GEN2_VARIANT_DIR = "gen2/"

-- Sea or pond -- asked of the cart first (`waterIsSea`, below), and of this
-- hand-made list only when the cart cannot say.  Everything not named here is
-- inland and gets the Lake.
--
-- Johto's coast is the west and the south: Olivine and Cianwood face the open
-- water, Routes 40 and 41 are the crossing between them, and Routes 26 to 28
-- run along the sea back to Kanto.  Kanto's is the same south and east coast
-- the Gen 1 arm names, because it is the same coast.
local OCEAN_LANDMARK_GEN2 = {
  -- Johto
  LANDMARK_CHERRYGROVE_CITY = true,
  LANDMARK_OLIVINE_CITY = true,
  LANDMARK_ROUTE_40 = true,
  LANDMARK_ROUTE_41 = true,
  LANDMARK_CIANWOOD_CITY = true,
  LANDMARK_ROUTE_27 = true,
  LANDMARK_ROUTE_28 = true,
  LANDMARK_FAST_SHIP = true,
  -- Kanto -- the same coast OCEAN_MAP names, by landmark instead of by map
  LANDMARK_PALLET_TOWN = true,
  LANDMARK_VERMILION_CITY = true,
  LANDMARK_CINNABAR_ISLAND = true,
  LANDMARK_FUCHSIA_CITY = true,
  LANDMARK_ROUTE_12 = true,
  LANDMARK_ROUTE_13 = true,
  LANDMARK_ROUTE_19 = true,
  LANDMARK_ROUTE_20 = true,
  LANDMARK_ROUTE_21 = true,
}

-- ------- the cart says which water it is, by what lives in it
--
-- The note above said nothing in the map data tells a sea from a lake.  On
-- Gold that was never quite true: every map header carries a FISHING GROUP,
-- and most groups are named for the water -- OCEAN for the open sea, LAKE and
-- POND inland, and the species ones for the places they live (Qwilfish off
-- Route 32 and Routes 12 and 13, Gyarados in the Lake of Rage and Fuchsia's
-- pond, Dratini in the Dragon's Den and Route 45, the Whirl Islands' own).  A
-- sea is where the cart puts sea fish.
--
-- SHORE is the one group that does not say.  It is the coast's -- Olivine,
-- Cianwood, Route 40 -- and it is also what the header carries when nobody
-- picked one, inland ponds included (Route 2's).  So SHORE, like NONE, falls
-- back to the list.
--
-- Where the groups do say, they disagree with the list where the list was
-- wrong: New Bark Town, Route 26 and Route 32 face the sea and were getting
-- the Lake; Route 28's water and Fuchsia's are ponds and were getting the Sea.
local SEA_FISH = {
  OCEAN = true, WHIRL_ISLANDS = true,
  QWILFISH = true, QWILFISH_SWARM = true, QWILFISH_NO_SWARM = true,
  REMORAID = true, REMORAID_SWARM = true,
}
local LAKE_FISH = {
  LAKE = true, POND = true, GYARADOS = true, DRATINI = true, DRATINI_2 = true,
}

local function fishWater(group)
  if type(group) ~= "string" then return nil end
  local name = group:gsub("^FISHGROUP_", "")
  if SEA_FISH[name] then return true end
  if LAKE_FISH[name] then return false end
  return nil
end

-- The bosses, by trainer class.
--
-- Sixteen gym leaders take the Leader scene and their town's colour, which is
-- the whole point of a town variant: Falkner's gym is Violet's and Whitney's
-- is Goldenrod's, the same way Misty's is Cerulean's on Red.
--
-- The Elite Four is a different four people, and the six boss scenes are six
-- FireRed TERRAIN paintings that FireRed happened to hand to Kanto's -- so
-- they are simply re-dealt.  Bruno and Lance are in both games and keep the
-- scene each was drawn for; the three whose owners do not exist here
-- (Giovanni's snowfield, Lorelei's ice cave, Agatha's desert) are free, and
-- go to the three fights that had none.  See GEN2_SLOT_FILE for which file
-- each of these names.
--
--     WILL      Space          the psychic gets the starfield
--     KOGA      Desert
--     BRUNO     Snow Mountain  his own, in both games
--     KAREN     Snow Cave
--     CHAMPION  Volcano        Lance's own; he is the Champion here
--     RED       Snow           the summit of Mt Silver
--
-- So every one of the twenty backdrops has a home on a Gen 2 boot, exactly as
-- it does on a Gen 1 one, and no new art was needed for any of it.
local BOSS_CLASS_GEN2 = {
  -- Johto's eight
  FALKNER = "leader", BUGSY = "leader", WHITNEY = "leader",
  MORTY = "leader", CHUCK = "leader", JASMINE = "leader",
  PRYCE = "leader", CLAIR = "leader",
  -- Kanto's eight.  BLUE is one of them: he has Viridian's gym here.
  BROCK = "leader", MISTY = "leader", LT_SURGE = "leader",
  ERIKA = "leader", JANINE = "leader", SABRINA = "leader",
  BLAINE = "leader", BLUE = "leader",
  -- the Elite Four, then the Champion
  WILL = "will", KOGA = "koga", BRUNO = "bruno", KAREN = "karen",
  CHAMPION = "lance",
  -- the fight at the top of Mt Silver
  RED = "red",
}

-- A boss slot whose file is missing falls to the Leader scene rather than to
-- the room behind them -- a hallway would read as the mod having missed them.
--
-- Nothing reaches this today: every boss slot on both generations resolves to
-- a file that ships. It is the guard for a partial pack, which the asset
-- loader is built to allow.
local BOSS_FALLBACK = {
  will = "leader", koga = "leader", karen = "leader", red = "leader",
  lorelei = "leader", bruno = "leader", agatha = "leader",
  lance = "leader", giovanni = "leader", champion = "leader",
}

-- A boss's own scene outranks the room, the same way water does.
local BOSS_KIND = {
  leader = true, giovanni = true, lorelei = true, bruno = true,
  agatha = true, lance = true, champion = true,
  -- Gen 2's own four, plus the fight on Mt Silver.
  will = true, koga = true, karen = true, red = true,
}

-- Gold's live world.  `game.overworld` is Red's singleton and does not exist
-- here; `game.world` is the World instance, and it is read fresh every time
-- because a battle outlives none of it.
local function gen2World(battle)
  local game = battle and battle.game
  return game and game.world or nil
end

-- What the world was doing when the battle STARTED, recorded there rather
-- than asked here.
--
-- Both facts are stable for the length of a fight and neither is readable
-- once it has begun: `playerState` keeps saying "surfing" (which is right --
-- you resume surfing afterwards) but a fished encounter leaves no trace at
-- all, because Gold's fishing goes through `World:startBattle({ wild = ... })`
-- with nothing to say it was fished.  This is the same thing the Gen 1 arm
-- does by stashing `kaHooked` on the battle at `newWild` time, moved to the
-- one call Gold builds every battle through.
local ARENA_ENCOUNTER = "__gen1ArenaEncounter"

local function gen2Encounter(battle)
  local world = gen2World(battle)
  return world and rawget(world, ARENA_ENCOUNTER) or nil
end

local function kindSlotGen2(battle)
  local model = battle and battle.battle
  local encounter = gen2Encounter(battle)

  if model and model.trainer then
    local class = model.trainer.class or model.trainer.classId
    local boss = class and BOSS_CLASS_GEN2[class]
    if boss then return boss end
    if encounter and encounter.surfing then return "trainer_surf" end
    return "trainer"
  end

  -- Gold has no Safari Zone and no link battle on this path, so the two kinds
  -- the Gen 1 arm answers for them cannot arise and are not tested for.
  if encounter then
    if encounter.fished then return "fishing" end
    if encounter.surfing then return "surf" end
    -- A battle the world started without rolling one -- a script's Sudowoodo,
    -- the roamers, a legendary -- is the same thing Red calls `static`.
    if not encounter.rolled then return "static" end
  end
  return "wild"
end

local function currentMapDefGen2(battle)
  local world = gen2World(battle)
  local map = world and world.map
  return map and map.def or nil
end

local function currentLandmarkGen2(battle)
  local world = gen2World(battle)
  if not (world and type(world.currentLandmarkId) == "function") then
    return nil
  end
  local ok, id = pcall(world.currentLandmarkId, world)
  return ok and id or nil
end

-- Sea or lake for a water battle on Gold: the map's own fishing group, and the
-- landmark list only where the header has no answer.  See `fishWater`.
local function waterIsSeaGen2(battle)
  local def = currentMapDefGen2(battle)
  local byFish = fishWater(def and def.fishGroup)
  if byFish ~= nil then return byFish end
  return OCEAN_LANDMARK_GEN2[currentLandmarkGen2(battle) or ""] == true
end

-- The place slot, from the header rather than from a guess.  Tileset first,
-- because it is the more specific of the two; the environment behind it, so
-- an unmapped tileset still lands somewhere sensible instead of on `default`.
local function slotForGen2(def)
  if not def then return nil end
  local override = def.id and MAP_SLOT_GEN2[def.id]
  if override then return override end
  local slot = def.tileset and TILESET_SLOT_GEN2[def.tileset]
  if slot then
    -- Routes and towns share the three overworld tilesets exactly as they
    -- share OVERWORLD on Red.  Red separates them with a map index; Gold's
    -- header says which it is.
    if slot == "field" and def.environment == "TOWN" then return "town" end
    return slot
  end
  return def.environment and ENVIRONMENT_SLOT_GEN2[def.environment] or nil
end

local function kindSlot(battle)
  if gen2() then return kindSlotGen2(battle) end
  local kind = battle and battle.kind
  if kind == "trainer" then
    local boss = battle.oppClass and BOSS_CLASS[battle.oppClass]
    if boss then return boss end
    local overworld = battle.game and battle.game.overworld
    local player = overworld and overworld.player
    if player and player.surfing then return "trainer_surf" end
    return "trainer"
  end
  if kind == "safari" then return "safari" end
  if kind == "link" then return "link" end

  if battle.kaHooked then return "fishing" end
  local overworld = battle.game and battle.game.overworld
  local player = overworld and overworld.player
  if player and player.surfing then return "surf" end
  local origin = battle.checkpointOrigin
  if not (origin and origin.kind == "wild_encounter") then return "static" end
  return "wild"
end

-- The tileset of the map the battle was started from.  A link battle has no
-- meaningful map, and a battle entered from a script may run while the world
-- is mid-transition, so every step here is defensive: no tileset simply
-- means the kind-only and default slots are used.
-- game.world is the world DATA (text, map table). The live overworld -- and
-- with it the map you walked in from -- is game.overworld. Getting this wrong
-- is silent: every battle just resolves to `default`.
local function currentTileset(battle)
  if gen2() then
    local def = currentMapDefGen2(battle)
    return def and def.tileset or nil
  end
  local game = battle and battle.game
  local overworld = game and game.overworld
  local map = overworld and overworld.map
  local def = map and map.def
  return def and def.tileset or nil
end

local seen = {}

-- Per-map overrides, checked before the tileset. Some maps are the wrong
-- shape for their tileset: the S.S. Anne's open decks carry the SHIP tileset
-- along with the cabins and corridors, so a tileset-only rule puts you in a
-- panelled room while you are standing outside on the sea.
--
-- These ids come from the extracted ROM data (data.maps), not from anything
-- shipped with the engine, so if one is wrong it fails silently back to the
-- tileset. DIAGNOSTIC logs the map id on every first-seen tileset so a
-- mismatch is visible.
local MAP_SLOT = {
  SS_ANNE_BOW   = "deck",   -- the foredeck, and the rival fight
  SS_ANNE_3F    = "deck",   -- top-deck walkway, open to the sky
  VERMILION_DOCK = "port",

  -- All four found by the audit; every one of these carries a tileset that
  -- belongs to a different kind of building.
  OAKS_LAB      = "indoor",    -- DOJO tileset. The rival fight that opens the
                               -- game was resolving to a gym; as a building it
                               -- gets the Indoor Trainer scene like any other.
  CINNABAR_GYM  = "gym",       -- FACILITY tileset, so Blaine looked like Silph
  SAFFRON_GYM   = "gym",       -- FACILITY tileset, same for Sabrina
  SILPH_CO_11F  = "indoor",    -- INTERIOR tileset, so Giovanni's floor did not
                               -- match the ten floors below it

  -- Roofs. Both are open air on an interior tileset. Neither hosts a battle
  -- today, but a mod that adds one should not get a living room.
  CELADON_MART_ROOF    = "town",
  CELADON_MANSION_ROOF = "town",
}

local CITY_MAPS = {
  pallet = { "PALLET_TOWN" },
  viridian = { "VIRIDIAN_CITY", "VIRIDIAN_GYM" },
  pewter = { "PEWTER_CITY", "PEWTER_GYM" },
  cerulean = { "CERULEAN_CITY", "CERULEAN_GYM" },
  lavender = { "LAVENDER_TOWN",
    "POKEMON_TOWER_1F", "POKEMON_TOWER_2F", "POKEMON_TOWER_3F",
    "POKEMON_TOWER_4F", "POKEMON_TOWER_5F", "POKEMON_TOWER_6F",
    "POKEMON_TOWER_7F" },
  vermilion = { "VERMILION_CITY", "VERMILION_GYM" },
  celadon = { "CELADON_CITY", "CELADON_GYM" },
  fuchsia = { "FUCHSIA_CITY", "FUCHSIA_GYM" },
  cinnabar = { "CINNABAR_ISLAND", "CINNABAR_GYM" },
  saffron = { "SAFFRON_CITY", "SAFFRON_GYM" },
  indigo = { "INDIGO_PLATEAU" },
}

-- map id -> recolour directory. Only the town exteriors and the gyms: those
-- are the only things that differ between towns in the GBC overworld, where
-- the roofs change and nothing else does. Interiors are untouched, because a
-- Pokemon Center looks the same in every city.
local MAP_VARIANT = {}
for tag, ids in pairs(CITY_MAPS) do
  for _, id in ipairs(ids) do MAP_VARIANT[id] = tag end
end

-- Map.isFlyTown's test: the eleven city maps are indices 0..10. Towns and
-- routes share the OVERWORLD tileset, so without this every battle in Pallet
-- or Cerulean would come up against open route grass.
local NUM_CITY_MAPS = 11

local function currentMapId(battle)
  if gen2() then
    local def = currentMapDefGen2(battle)
    return def and def.id or nil
  end
  local game = battle and battle.game
  local overworld = game and game.overworld
  local map = overworld and overworld.map
  return map and map.id or nil
end

-- Pure: mapId + def -> place slot. Kept free of the live battle so the audit
-- below can run it over every map in the game without starting a fight.
local function slotFor(mapId, def)
  local tileset = def and def.tileset
  if not tileset then return nil end
  local override = mapId and MAP_SLOT[mapId]
  if override then return override end
  if tileset == "OVERWORLD" and def.index and def.index < NUM_CITY_MAPS then
    return "town"
  end
  return TILESET_SLOT[tileset]
end

local function tilesetSlot(battle)
  local tileset = currentTileset(battle)
  if not tileset then return nil end
  local mapId = currentMapId(battle)
  local def, slot
  if gen2() then
    def = currentMapDefGen2(battle)
    slot = slotForGen2(def)
  else
    local game = battle.game
    local overworld = game and game.overworld
    def = overworld and overworld.map and overworld.map.def
    slot = slotFor(mapId, def)
  end
  if devOption("diagnostic") and not seen[mapId or tileset] then
    seen[mapId or tileset] = true
    mod.log:info("map %s (tileset %s) -> %s", tostring(mapId), tileset,
      slot or "(unmapped, using default)")
  end
  return slot
end

-- Tilesets that are not the inside of a building. Everything else falls back
-- to `indoor` rather than to `default`, so an unmapped interior gets a room
-- instead of a grass field. Caves and forests are listed here because they are
-- not buildings either -- they have their own art, but if that art is ever
-- missing, grass is a better wrong answer for them than a hallway.
local NOT_A_BUILDING = {
  OVERWORLD = true, PLATEAU = true, SHIP_PORT = true,
  FOREST = true, CAVERN = true, UNDERGROUND = true,
}

local function pickBackdrop(battle, layout, kindOverride)
  local kind = kindOverride or kindSlot(battle)
  local place = tilesetSlot(battle)
  -- Which town's colour, if any.  Red asks the map id; Gold asks the header's
  -- landmark, which answers for every map in the town rather than for the two
  -- that were hand-listed.
  local variant
  if gen2() then
    local def = currentMapDefGen2(battle)
    local tag = def and def.group and GROUP_VARIANT_GEN2[def.group]
    variant = tag and (GEN2_VARIANT_DIR .. tag) or nil
  else
    variant = MAP_VARIANT[currentMapId(battle) or ""]
  end
  local img

  -- A gym leader DOES take their town's colour -- the whole point is that
  -- Misty's gym is blue and Blaine's is red. The Elite Four, Giovanni and the
  -- Champion do not: their scenes are deliberately their own.
  --
  -- Water is excluded for the same reason it outranks the tileset below. The
  -- eleven city maps carry OVERWORLD and resolve to `town`, so without this a
  -- Tentacool surfed into off Cinnabar came up against Cinnabar's rooftops --
  -- the town variant answered before the water rule was ever reached. There is
  -- no per-town water art for it to have meant instead: a variant folder holds
  -- town, gym and gym-trainer scenes and nothing else.
  if variant and not WATER_KIND[kind]
      and (kind == "leader" or not BOSS_KIND[kind]) then
    local function tinted(name)
      return loadImage(layout, variant .. "/" .. name)
    end
    if place then
      img = tinted(kind .. "_" .. place) or tinted(place)
      if img then return img end
    end
    img = tinted(kind)
    if img then return img end
  end

  if place then
    img = loadImage(layout, kind .. "_" .. place)
    if img then return img end
  end

  -- On water, the water wins: a hooked Goldeen on Route 4 must not come up
  -- against a grass field just because Route 4's tileset is OVERWORLD. A boss
  -- wins for the same reason -- Agatha's room is CEMETERY, and she should get
  -- her own scene rather than the Pokemon Tower's.
  if WATER_KIND[kind] then
    -- Water inside a cave is neither sea nor pond: Seafoam and Cerulean Cave
    -- have no sky, and the Sea backdrop is mostly sky.
    if place == "cave" then
      img = loadImage(layout, "water_cave")
      if img then return img end
    end
    local open
    if gen2() then
      open = waterIsSeaGen2(battle)
    else
      open = OCEAN_MAP[currentMapId(battle) or ""]
    end
    img = loadImage(layout, open and "sea" or "lake")
    if img then return img end
  elseif BOSS_KIND[kind] then
    img = loadImage(layout, kind)
    if img then return img end
    -- A boss whose own scene has not been drawn takes the Leader scene rather
    -- than the room behind them.  Nothing on Red reaches this -- every boss
    -- slot there has a file -- but Will, Koga, Karen and RED have none yet,
    -- and a hallway would read as the mod having missed them.
    local instead = BOSS_FALLBACK[kind]
    if instead then
      img = loadImage(layout, instead)
      if img then return img end
    end
  end

  if place then
    img = loadImage(layout, place)
    if img then return img end
  end
  img = loadImage(layout, kind)
  if img then return img end
  -- The last guess before `default`: is this the inside of a building?
  --
  -- Red has to infer it from the tileset, because nothing in its map data
  -- says.  Gold's header does say -- so on a Gen 2 boot this asks the
  -- environment and gets an answer rather than a guess, and a tileset nobody
  -- has mapped still puts a wild encounter in the right kind of room.
  if gen2() then
    local def = currentMapDefGen2(battle)
    local env = def and def.environment
    if env == "INDOOR" or env == "GATE" then
      img = loadImage(layout, "indoor")
      if img then return img end
    end
  else
    local tileset = currentTileset(battle)
    if tileset and not NOT_A_BUILDING[tileset] then
      img = loadImage(layout, "indoor")
      if img then return img end
    end
  end
  return loadImage(layout, "default")
end

-- ------------------------------------------------------------------ draw

-- Cover the surface with the backdrop without distorting it: scale to the
-- larger of the two axis ratios and centre the overflow.  A backdrop authored
-- at exactly 160x144 or 304x144 lands 1:1 and this is a no-op.
-- ------- WHERE A BACKDROP SITS ON THE BATTLE SURFACE
--
-- One function, because two callers need the same answer and a battle where
-- they disagree is the picture-in-picture bug: `drawCover` paints the
-- picture ON the surface and `surfaceFit` carries the same placement out into
-- the bars, and the moment those two arithmetics drift the screen carries one
-- photograph at two magnifications with the surface's edge as the join.
--
-- Two cases, and which one applies is a fact about the FILE:
--
--   The art is SMALLER than the surface, or the same size.  Cover-fit: scale
--   to the larger of the two axis ratios and centre the overflow, so the
--   field is covered and nothing is stretched.  Art authored at exactly
--   160x144 or 304x144 lands 1:1 and this is a no-op.  Every backdrop
--   shipped so far is this case.
--
--   The art is BIGGER than the surface on BOTH axes.  Then it is oversized on
--   purpose -- authored on a canvas with the battle surface in the middle and
--   scenery all round it for the letterbox -- and cover-fitting it would
--   scale it back DOWN to the surface and throw every one of those extra
--   pixels away.  So it goes down at 1:1 with its centre on the surface's
--   centre, and the display crops whatever does not fit.  The middle
--   304x144 (or 160x144) lands exactly where the old art did, which is what
--   keeps the mon standing where they stand.
--
-- The origin is floored so a picture with an odd margin still lands on the
-- pixel grid rather than half a pixel off it.
local function placeOn(iw, ih, surfW, surfH)
  if iw >= surfW and ih >= surfH and not (iw == surfW and ih == surfH) then
    return 1, math.floor((surfW - iw) / 2), math.floor((surfH - ih) / 2)
  end
  local scale = math.max(surfW / iw, surfH / ih)
  return scale, (surfW - iw * scale) * 0.5, (surfH - ih * scale) * 0.5
end

-- The colour a backdrop is drawn in: white, except under TIME OF DAY on a
-- host with no shader, where it is the period's own tint (see `daytimeTint`).
local WHITE = { 1, 1, 1 }
local pictureColor = WHITE

local function drawCover(img, w, h)
  local iw, ih = img:getDimensions()
  local c = pictureColor
  if iw == w and ih == h then
    love.graphics.setColor(c[1], c[2], c[3], 1)
    love.graphics.draw(img, 0, 0)
    love.graphics.setColor(1, 1, 1, 1)
    return
  end
  local scale, dx, dy = placeOn(iw, ih, w, h)
  love.graphics.setColor(c[1], c[2], c[3], 1)
  love.graphics.draw(img, dx, dy, 0, scale, scale)
  love.graphics.setColor(1, 1, 1, 1)
end

-- ------------------------------------------------------------- the patch

local active = false          -- inside a wrapped battle draw
local pendingImage = nil      -- backdrop chosen for this frame
-- ...and the one to carry into the bars around it, claimed by the letterbox
-- pass at the end of the same frame.  See the note over bleedInto.
local bleedImage, bleedW, bleedH = nil, OG_W, OG_H
-- ...and WHERE the engine put that surface on screen this frame.  See
-- `panelRect` for why the letterbox payload cannot be asked.
local bleedPanel = nil
-- ...and whether the battle that drew it is standing on the WORLD (BATTLE BG
-- = WORLD).  See `surroundIsWorld`.
local bleedWorld = false
-- ...and whether it was drawn DOCKED, with its HUD out in the bars above and
-- below it (BATTLE HUD = EXTENDED).  See `dockedNow`.
local bleedDocked = false
local pendingW, pendingH = OG_W, OG_H
local outerCanvas = nil       -- the canvas bound when the battle draw began
local consumed = false        -- the field fill has already been replaced
local realRectangle = love.graphics.rectangle

-- Draw the backdrop, or a flat magenta field when FIELD TEST is on. Magenta
-- answers one question: if the field turns magenta the patch is running and
-- the image is being lost downstream; if it stays white the patch never fired.
--
-- This used to share the DIAGNOSTIC toggle with the logging and the audit,
-- which meant anyone running the audit had to play through a magenta game to
-- get it. Separate toggles: DIAGNOSTIC logs, FIELD TEST paints.
-- ------- and it is painted with NO SHADER BOUND
--
-- Reported three times as "the battle is all greyscale", and the screenshot
-- says it in one line: every pixel on the screen is one of three DMG shades,
-- and the ONE thing still in colour is the EXP bar -- which is the one thing
-- that calls `love.graphics.setShader()` before it paints (Gen1BattleUI
-- xpbar.lua, "exempt from the palette pass").
--
-- These draws are substituted INTO somebody else's draw, from a shim on
-- `love.graphics.rectangle`, so whatever shader the caller had bound is still
-- bound when they run.  For a fill that does not matter -- a flat colour
-- through the shade remap is still a flat colour.  For a PHOTOGRAPH it is the
-- whole picture: PaletteFX's shader answers every pixel with one of four
-- palette entries chosen off its RED channel, so a FireRed terrain scene
-- comes back as four greys and this mod reads as if it never ran.
--
-- So the shader is put down for the length of the paint and handed back
-- exactly as it was.  Not cleared and left cleared: this is the middle of the
-- cart's own draw, and the shade remap after it is the cart's.
local function withoutShader(draw)
  local g = love.graphics
  local had = g.getShader and g.getShader() or nil
  if had then g.setShader() end
  local ok, err = pcall(draw)
  if had then g.setShader(had) end
  if not ok then error(err, 0) end
end

-- ------- TIME OF DAY, on Gold
--
-- "Gen1arena on gen2 lacks night version for backgrounds, when playing after
-- sunset."  Gold has a clock, and the overworld a battle starts from is
-- painted for the hour: MORN, DAY or NITE, out of `environments[env][daytime]`
-- (src/world/gen2/Palettes.lua, `bgSet`).  The backdrop was always DAY.
--
-- Nothing is redrawn for it.  A night version of a picture is a function of
-- the picture and of what the cart does to colour at night, and the cart says
-- exactly what that is: the same eight palettes, once for DAY and once for
-- NITE.  So the backdrop is put through the TRANSFORM that takes one to the
-- other -- an affine map of RGB, fitted by least squares to the live map's
-- own pairs (`fitDaytime`) -- which is why the result reads as Gold at night
-- rather than as a picture with the lights turned down: the cart's night is
-- not darker so much as BLUER, light grey 27,31,27 becoming 15,14,24 and the
-- greens turning teal, and a transform fitted to those pairs carries that.
-- MORN is the same fit to the morning set, which on the cart is a warmer day.
--
-- It runs on the GPU, as a four-uniform shader over the same draw.  A host
-- with no shaders gets the transform's answer for white as a plain tint,
-- which is the same mood without the hue shift.
--
-- Only OUTDOORS.  `world.daytime` is the period the map is painted in, and a
-- building's header pins DAY, so a gym or a Center never reaches here; a cave
-- pins NITE on the cart, but a cave scene is already a cave and a night
-- version of it is just a darker cave.  The forest is the exception the cart
-- itself makes: Ilex Forest is pinned to night, and the forest scene takes it.
local OUTDOOR_PLACE = {
  field = true, town = true, forest = true, plateau = true, port = true,
  deck = true, safari = true,
}

-- What pokecrystal's own bg_tiles.pal fits to, for an engine whose palettes
-- cannot be read: rows of the 3x3 and the offset, RGB in 0..1.
local DAYTIME_FALLBACK = {
  NITE = { r = { 0.3894, 0.2101, 0.0979 }, g = { -0.0207, 0.5635, -0.0246 },
           b = { -0.0179, 0.7363, 0.2468 },
           bias = { -0.1095, -0.0581, -0.1147 } },
  MORN = { r = { 1.0038, 0.0132, 0.0085 }, g = { 0, 1, 0 },
           b = { -0.0423, -0.1456, 0.9066 }, bias = { -0.009, 0, 0.0994 } },
}

-- Solve the 4x4 normal equations by elimination.  nil when they are singular
-- -- a palette set whose colours are all one, which leaves nothing to fit.
local function solve4(a, b)
  local m = {}
  for i = 1, 4 do m[i] = { a[i][1], a[i][2], a[i][3], a[i][4], b[i] } end
  for col = 1, 4 do
    local best, at = 0, nil
    for row = col, 4 do
      if math.abs(m[row][col]) > best then best, at = math.abs(m[row][col]), row end
    end
    if not at or best < 1e-9 then return nil end
    m[col], m[at] = m[at], m[col]
    for row = 1, 4 do
      if row ~= col then
        local f = m[row][col] / m[col][col]
        for k = col, 5 do m[row][k] = m[row][k] - f * m[col][k] end
      end
    end
  end
  return { m[1][5] / m[1][1], m[2][5] / m[2][2], m[3][5] / m[3][3],
           m[4][5] / m[4][4] }
end

-- The transform from one eight-palette set to another, fitted to every
-- colour pair the two share.  Pure: two `bgSet` answers in, rows and offset
-- out.  The text palette (slot 8) never changes and is left out; and at night
-- a LIT WINDOW is left out too -- PAL_BG_YELLOW's colour 0 is 30,30,11 after
-- dark, a light switched on rather than the sky going dark.  It is told apart
-- by the one thing night never does to anything else: it gets REDDER, and
-- ends up warm.  (Night does raise blue, all over -- the grass going teal is
-- the point -- so "brighter in some channel" would throw away the fit.)
local function fitDaytime(daySet, otherSet, period)
  if type(daySet) ~= "table" or type(otherSet) ~= "table" then return nil end
  local ata = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }
  local aty = { { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 } }
  local pairs_ = 0
  for slot = 1, 7 do
    local dayPal, otherPal = daySet[slot], otherSet[slot]
    for i = 1, 4 do
      local d = type(dayPal) == "table" and dayPal[i]
      local o = type(otherPal) == "table" and otherPal[i]
      if type(d) == "table" and type(o) == "table" then
        local x = { (d[1] or 0) / 255, (d[2] or 0) / 255, (d[3] or 0) / 255, 1 }
        local y = { (o[1] or 0) / 255, (o[2] or 0) / 255, (o[3] or 0) / 255 }
        local lit = period == "NITE"
          and y[1] > x[1] + 1 / 31 and y[1] >= y[3]
        if not lit then
          pairs_ = pairs_ + 1
          for r = 1, 4 do
            for c = 1, 4 do ata[r][c] = ata[r][c] + x[r] * x[c] end
            for ch = 1, 3 do aty[ch][r] = aty[ch][r] + x[r] * y[ch] end
          end
        end
      end
    end
  end
  if pairs_ < 8 then return nil end
  local rows = {}
  for ch = 1, 3 do
    local w = solve4(ata, aty[ch])
    if not w then return nil end
    rows[ch] = w
  end
  return {
    r = { rows[1][1], rows[1][2], rows[1][3] },
    g = { rows[2][1], rows[2][2], rows[2][3] },
    b = { rows[3][1], rows[3][2], rows[3][3] },
    bias = { rows[1][4], rows[2][4], rows[3][4] },
  }
end

local function applyTransform(tf, r, g, b)
  local function ch(row, bias)
    local v = row[1] * r + row[2] * g + row[3] * b + bias
    return math.max(0, math.min(1, v))
  end
  return ch(tf.r, tf.bias[1]), ch(tf.g, tf.bias[2]), ch(tf.b, tf.bias[3])
end

local DAYTIME_GLSL = [[
extern vec3 rowR;
extern vec3 rowG;
extern vec3 rowB;
extern vec3 offset;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 px = Texel(tex, tc);
  vec3 rgb = vec3(dot(rowR, px.rgb), dot(rowG, px.rgb), dot(rowB, px.rgb))
    + offset;
  return vec4(clamp(rgb, 0.0, 1.0), px.a) * color;
}
]]

-- Built once, on an update rather than in a draw, and false for good on a
-- host that cannot compile it -- the tint then goes through setColor.
local daytimeShader = nil
local function ensureDaytimeShader()
  if daytimeShader ~= nil then return daytimeShader or nil end
  daytimeShader = false
  local g = love and love.graphics
  if not (g and type(g.newShader) == "function") then return nil end
  local ok, shader = pcall(g.newShader, DAYTIME_GLSL)
  if ok and shader then daytimeShader = shader end
  return daytimeShader or nil
end

-- Per map environment, roof group and period: the fit reads the live map's
-- palettes, and those change only with those three.
local daytimeFits = {}

-- The transform this battle's backdrop should be drawn through, or nil for
-- the picture as authored.  Gold only, TIME OF DAY on, outdoors.
local function daytimeTint(battle, place)
  if not gen2() or mod.options:get("daytime") == false then return nil end
  if not (place and OUTDOOR_PLACE[place]) then return nil end
  local world = gen2World(battle)
  local period = world and world.daytime
  if period ~= "NITE" and period ~= "MORN" then return nil end
  local def = world.map and world.map.def
  local key = tostring(def and def.environment) .. "|"
    .. tostring(def and def.group) .. "|" .. period
  local fit = daytimeFits[key]
  if fit == nil then
    fit = false
    local okP, Palettes = pcall(require, "src.world.gen2.Palettes")
    if okP and type(Palettes) == "table" and type(Palettes.bgSet) == "function"
        and world.palettes then
      local okD, daySet = pcall(Palettes.bgSet, world.palettes, def, "DAY")
      local okO, otherSet = pcall(Palettes.bgSet, world.palettes, def, period)
      if okD and okO then fit = fitDaytime(daySet, otherSet, period) or false end
    end
    fit = fit or DAYTIME_FALLBACK[period] or false
    daytimeFits[key] = fit
  end
  return fit or nil
end

-- The transform for THIS frame's picture, set by the Gen 2 arm before it
-- paints and kept for the bars at the end of the same frame.
local pendingTint, bleedTint = nil, nil

-- Draw the picture through the period's transform, or through no shader at
-- all when there is none -- the same guard `withoutShader` is, plus the tint.
local function paintPicture(tint, draw)
  if not tint then return withoutShader(draw) end
  local g = love.graphics
  local had = g.getShader and g.getShader() or nil
  local shader = ensureDaytimeShader()
  if shader then
    local okSend = pcall(function()
      shader:send("rowR", tint.r)
      shader:send("rowG", tint.g)
      shader:send("rowB", tint.b)
      shader:send("offset", tint.bias)
    end)
    if not okSend then shader = nil end
  end
  if shader then
    g.setShader(shader)
  else
    if had then g.setShader() end
    local r, gg, b = applyTransform(tint, 1, 1, 1)
    pictureColor = { r, gg, b }
  end
  local ok, err = pcall(draw)
  pictureColor = WHITE
  g.setShader(had)
  if not ok then error(err, 0) end
end

mod.exports.arenaFitDaytime = fitDaytime
mod.exports.arenaDaytimeTint = daytimeTint
mod.exports.arenaApplyTransform = applyTransform
mod.exports.arenaDaytimeFallback = DAYTIME_FALLBACK

local function paintField()
  if devOption("field_test") then
    love.graphics.setColor(1, 0, 1, 1)
    realRectangle("fill", 0, 0, pendingW, pendingH)
    love.graphics.setColor(1, 1, 1, 1)
    return
  end
  paintPicture(pendingTint, function()
    drawCover(pendingImage, pendingW, pendingH)
  end)
end

local function rectangleShim(mode, x, y, w, h, ...)
  if active and not consumed and mode == "fill"
     and x == 0 and y == 0 and w == pendingW and h == pendingH then
    consumed = true
    local current = love.graphics.getCanvas()
    if current ~= outerCanvas then
      -- Classic colorized path: this fill is going into BattleState.bgCanvas,
      -- which drawZonePass then re-shades through the 4-colour palette shader
      -- -- an image baked in here would be crushed to four shades.  So clear
      -- that canvas to TRANSPARENT instead and paint the backdrop on the
      -- canvas underneath.  The shader returns vec4(mapped, p.a), so the
      -- transparency survives the zone pass and the backdrop shows through
      -- everywhere the HUD and text box do not paint.
      love.graphics.clear(0, 0, 0, 0)
      love.graphics.setCanvas(outerCanvas)
      paintField()
      love.graphics.setCanvas(current)
    else
      -- WIDE, and the flat no-shader fallback: the fill goes straight to the
      -- surface everything else composites onto, so substitution is enough.
      paintField()
    end
    return
  end
  return realRectangle(mode, x, y, w, h, ...)
end

-- ------------------------------------------------- the bars around it
--
-- A battle asks the renderer for a WHITE surround.  `Renderer:endFrame`
-- clears the void around the blit to `PaletteFX.paperShade` for any state
-- that sets `letterboxWhite`, and a battle sets it -- which is exactly right
-- for the game it was written for.  The battle field is white paper, so a
-- white surround makes that paper look like it runs off the edges of the
-- screen instead of stopping at a rectangle.
--
-- Put a picture in the field and that reasoning inverts.  The paper is gone
-- and the surround is the only white left, so instead of disappearing it
-- becomes a bright frame around the art -- and the wider the surface, the
-- more of it there is.  A WIDE battle is 304x144: very wide and no taller, so
-- in an ordinary window the bars above and below it are the biggest thing on
-- the screen.  That is the white bar at the top of a wide arena.
--
-- So the backdrop is carried into the bars.  `render.letterbox` is the seam
-- the engine documents for exactly this ("SGB borders / custom void art in
-- the bars around the 160x144 (or world) blit"), and it runs after the void
-- is cleared and before the game canvas is drawn, so the playfield still
-- lands on top and nothing here can cover the battle.
--
-- It is drawn by EDGE CLAMP rather than by scaling the picture up to the
-- window.  The bars have to continue the field, and a magnified copy of the
-- same image behind a 1:1 copy of it meets at a visible seam -- two different
-- scales of the same tree.  Stretching the outermost row of pixels instead
-- gives the bars the colour the field already has where it meets them: sky at
-- the top, ground at the bottom, and no seam at all, which is what a backdrop
-- painted to the edge of its frame is asking for.
-- ------- how a bar is filled
--
-- It was the picture's one-pixel edge, stretched outward: the left column
-- into the left bar, the top row into the top bar, a corner pixel into each
-- corner.  That is exact where the bars are thin -- the colour at the seam is
-- the colour the field ends on, so there is no line -- and it falls apart
-- where they are not.  On a landscape phone the bars are wider than the
-- surface between them, and a backdrop with sky, hill and grass in it becomes
-- a field of horizontal stripes: one band per source row, six screen pixels
-- tall, for two thirds of the window.  A player called it broken and was
-- right.
--
-- So the bars show the SAME PICTURE, scaled to cover the window, and each bar
-- shows the part of it that falls where that bar is.  What that buys:
--
--   * the bars carry real detail rather than a smear of one column;
--   * the cover scale is max(ww/iw, wh/ih) and the surface's is vpw/iw, so as
--     the bars shrink the two converge and the seam closes by itself.  Thin
--     bars look exactly as continuous as the stretch did; wide ones degrade
--     into a zoomed backdrop instead of stripes.
--
-- Cover means cover, so every bar's source rectangle is inside the picture
-- and there is nothing to clamp.  Quads rather than a scissor because a
-- scissor is in physical pixels and this pass is not the only thing that
-- decides the transform -- a quad is exact whatever the display is doing.
--
-- Cut once per (picture, window) rather than once per frame: the eight of
-- them only change when the window does.
local quadCache = setmetatable({}, { __mode = "k" })

-- Where the picture lands when it is scaled to cover (ww, wh).
local function coverFit(iw, ih, ww, wh)
  if not (iw > 0 and ih > 0 and ww > 0 and wh > 0) then return nil end
  local scale = math.max(ww / iw, wh / ih)
  return scale, (ww - iw * scale) * 0.5, (wh - ih * scale) * 0.5
end

-- ------- the bars are the SAME photograph, at the SAME scale
--
-- Reported with a screenshot of a Crystal battle at BATTLE SIZE = FILL: a
-- rectangle of crisp backdrop in the middle of the screen and a visibly
-- bigger, blurrier copy of the same scene around it, with a hard seam between
-- them.  It reads as a cut-out, and the cause is arithmetic rather than art.
--
-- The field is painted ON the battle surface: `drawCover` lays the picture
-- over 160x144 (or 304x144) and the engine then scales that surface to the
-- window by `view.scale`.  The bars used to be filled by cover-fitting the
-- same picture to the WHOLE WINDOW, which is a different and always larger
-- scale.  So the screen carried one photograph at two magnifications with the
-- surface's edge as the join -- and the wider the window, the worse the
-- mismatch.
--
-- One scale now, the surface's, with the picture aligned to the surface
-- exactly as `drawCover` aligned it there.  Then the composite is one
-- continuous image and the seam cannot exist: the bars are the parts of the
-- picture that fall outside the surface, at the size they are drawn inside it.
--
-- Which is also why the picture has to be the WIDE one whenever there are
-- side bars -- 304x144 against 160x144 is 72 real authored pixels either side
-- of the surface, and a 160-wide picture has nothing outside itself to show.
-- See `artLayout`.
local function surfaceFit(iw, ih, surfW, surfH, view)
  if not (iw > 0 and ih > 0 and surfW > 0 and surfH > 0) then return nil end
  local vpw, vph = view.vpw or 0, view.vph or 0
  if vpw <= 0 or vph <= 0 then return nil end
  -- The scale the engine actually put the surface on screen at, read off the
  -- viewport rather than taken from `view.scale`: under BATTLE SIZE = FILL it
  -- is fractional and the two can disagree.
  local sx, sy = vpw / surfW, vph / surfH
  -- `drawCover`'s own placement on the surface, in surface pixels -- the same
  -- call it makes, not a copy of its arithmetic.  See placeOn.
  local cover, dx, dy = placeOn(iw, ih, surfW, surfH)
  -- ...carried out to the window.
  return cover * sx, cover * sy,
         (view.ox or 0) + dx * sx, (view.oy or 0) + dy * sy
end

local function coverQuads(img, iw, ih, view, rects, surfW, surfH, docked)
  local sx, sy, dx, dy = surfaceFit(iw, ih, surfW, surfH, view)
  if not sx then return nil end
  local scale = sx
  -- The bars run the picture's full height: its band was filled at load (see
  -- the band note at measureBand).  Only a band the load could not fill stops
  -- them -- in the wings there is no message box, and a slab of flat colour is
  -- not scenery.
  local floorV = pictureBottom(img) or ih
  -- `docked` is in the key because it changes which bars there are on the
  -- same view (see bleedRects), and the quads are cached by the bar's index.
  local key = ("%d:%d:%d:%d:%d:%d:%d:%d:%d:%d")
    :format(view.ww or 0, view.wh or 0, view.ox or 0, view.oy or 0,
            view.vpw or 0, view.vph or 0, surfW or 0, surfH or 0, floorV,
            docked and 1 or 0)
  local cached = quadCache[img]
  -- Every value the caller needs, on the cached path too.  Dropping `sy` here
  -- made the FIRST frame right and every frame after it throw -- inside the
  -- hook's pcall, so it came back as a warning and a battle with no bars.
  if cached and cached.key == key then return cached, scale, dx, dy, sy end
  cached = { key = key, quads = {} }
  for i, r in ipairs(rects) do
    -- Clamped to the picture.  Outside it there is nothing authored, and a
    -- quad that runs off the source is the stretch this is here to stop -- so
    -- the bar is trimmed to the part the picture can actually answer for and
    -- whatever is left keeps the letterbox colour.
    local u0 = math.max(0, (r.x - dx) / sx)
    local v0 = math.max(0, (r.y - dy) / sy)
    local u1 = math.min(iw, (r.x + r.w - dx) / sx)
    local v1 = math.min(floorV, (r.y + r.h - dy) / sy)
    if u1 > u0 and v1 > v0 then
      cached.quads[i] = love.graphics.newQuad(u0, v0, u1 - u0, v1 - v0, iw, ih)
      cached.at = cached.at or {}
      cached.at[i] = { x = dx + u0 * sx, y = dy + v0 * sy }
    end
  end
  quadCache[img] = cached
  return cached, scale, dx, dy, sy
end

-- FAITHFUL RATIO's mobile lock, asked the way the renderer asks it.
local function faithfulLocked()
  local ok, FaithfulRes = pcall(require, "src.core.FaithfulRes")
  if not ok or type(FaithfulRes) ~= "table" then return false end
  if type(FaithfulRes.scaleCap) ~= "function" then return false end
  local capped, value = pcall(FaithfulRes.scaleCap)
  return capped and value and true or false
end

-- Which bars there are, and where each one goes.  Pure: `view` in, a list of
-- { slice, x, y, w, h } out, in the order they are drawn.  `slice` names which
-- one-pixel edge of the picture is stretched into that rectangle.
--
-- Separated from the drawing because this is the whole of what can be wrong
-- here -- a bar an edge short, a corner left as paper, a rectangle with a
-- negative width -- and none of it needs a window to check.  tests/
-- arenableed_test.lua drives it directly.
--
-- `docked` is a wide Gold battle with its HUD out in the bars above and below
-- it (see `dockedNow`).  Those two are not surround, they are the battle's own
-- HUD on the engine's own paper, so the bars are only the two either side of
-- the surface, each the full height of the window.
local function bleedRects(view, docked)
  if type(view) ~= "table" then return nil end
  local ox, oy = view.ox or 0, view.oy or 0
  local vpw, vph = view.vpw or 0, view.vph or 0
  local ww, wh = view.ww or 0, view.wh or 0
  if vpw <= 0 or vph <= 0 or ww <= 0 or wh <= 0 then return nil end

  local right = ww - (ox + vpw)      -- the bar to the right of the surface
  local below = wh - (oy + vph)      -- ...and under it
  local out = {}
  local function add(slice, x, y, w, h)
    if w > 0 and h > 0 then
      out[#out + 1] = { slice = slice, x = x, y = y, w = w, h = h }
    end
  end

  if docked then
    add("left", 0, 0, ox, wh)
    add("right", ox + vpw, 0, right, wh)
    return out
  end

  -- The four sides first, each the full length of the surface it borders,
  -- then the corners, which the sides do not reach.
  add("top", ox, 0, vpw, oy)
  add("bottom", ox, oy + vph, vpw, below)
  add("left", 0, oy, ox, vph)
  add("right", ox + vpw, oy, right, vph)
  add("tl", 0, 0, ox, oy)
  add("tr", ox + vpw, 0, right, oy)
  add("bl", 0, oy + vph, ox, below)
  add("br", ox + vpw, oy + vph, right, below)
  return out
end

-- ------- what the bars are when the picture does NOT go into them
--
-- EDGE TO EDGE off never meant "leave the bars alone", and leaving them alone
-- is what the report is: a backdrop standing in a bright white frame, on a PC
-- window and on a handheld alike, with every other mod disabled.
--
-- The white is the engine answering a question this mod has changed the answer
-- to.  `Renderer:endFrame` fills the void with the paper shade for any state
-- that sets `letterboxWhite`, and a battle sets it BECAUSE ITS FIELD IS WHITE
-- PAPER -- so the paper reads as running off the edges of the screen rather
-- than stopping at a rectangle.  Put a photograph in the field and the paper
-- is gone.  The surround is then the only white left on the screen, and a
-- white rectangle around a picture is a frame, not an edge.
--
-- So with the picture stopping at the surface the bars go where the engine
-- puts them for a screen that never asked for paper: flat black, the same
-- thing BATTLE BG = BLACK and FAITHFUL RATIO's mobile lock already give.
--
-- Through the player's UI LETTERBOX rather than over it.  `Letterbox.fill` is
-- handed BLACK as the authored colour instead of the paper shade, so AUTO --
-- the mode that was deducing white from `letterboxWhite` -- comes back black,
-- and BLACK, WHITE and PALETTE still come back as whatever the player asked
-- for.  Only the deduction changes, which is the only part that was wrong.
local function barColor()
  local ok, Letterbox = pcall(require, "src.render.Letterbox")
  if not ok or type(Letterbox) ~= "table"
     or type(Letterbox.fill) ~= "function" then
    return 0, 0, 0
  end
  -- The same two lines `Renderer:endFrame` uses to read the paper, including
  -- where it gets the data from: the palette is per-generation and per-pack,
  -- and PALETTE mode is a promise about THIS game's ramp.
  local got, r, g, b = pcall(Letterbox.fill, 0, 0, 0, function()
    local okFx, PaletteFX = pcall(require, "src.render.PaletteFX")
    if not okFx or type(PaletteFX) ~= "table"
       or type(PaletteFX.paperShade) ~= "function" then
      return nil
    end
    local okGame, Game = pcall(require, "src.core.Game")
    return PaletteFX.paperShade(okGame and Game and Game.data or nil)
  end)
  if not got or type(r) ~= "number" then return 0, 0, 0 end
  return r, g, b
end

-- ------- which SIZE of the art this screen wants
--
-- Not which layout the player set: which shape has to be covered.
--
-- BATTLE LAYOUT picks the SURFACE -- 160x144 classic, 304x144 wide -- and the
-- art used to be picked to match it.  That is right only when the surface is
-- the whole picture.  The moment the window is wider than the surface there
-- are side bars, and a 160-wide picture has nothing outside itself to put in
-- them: every honest answer is either black or a blown-up copy of the field,
-- and the blown-up copy is what was reported (BATTLE SIZE = FILL, a crisp
-- rectangle in the middle and a bigger blurry one around it).
--
-- A 304x144 picture has 72 authored columns to spare on each side of a 160
-- surface.  So when there are side bars the WIDE art is asked for even on the
-- classic surface: `drawCover` centres it at 1:1, which puts its middle 160
-- columns on the field exactly as before, and the bars get the rest of the
-- same photograph at the same scale.
--
-- Safe for every slot.  All 31 top-level scenes and all 27 town variants
-- exist in both sizes; the only og-without-wide files are Gold's recoloured
-- town roofs, which already fall through to the plain scene when their folder
-- is absent (see GEN2_VARIANT_DIR).
--
-- ------- WHERE THE BATTLE SURFACE ACTUALLY IS
--
-- The bars are the window minus the battle surface, so everything in this
-- file stands on one rectangle: where the engine drew the surface, and at
-- what scale.  `render.letterbox` hands one over, and on Gen 2 IT IS NOT
-- THAT RECTANGLE.
--
-- src/core/Game2.lua:1424 builds the payload as
--
--     local scale, ox, oy = self:frameFit(w, h)      -- Chrome.fitScale
--     vpw = 160 * scale, vph = 144 * scale
--
-- -- the CLASSIC 160x144 panel at the CLASSIC integer scale, with no
-- reference to the battle, its layout or its BATTLE SIZE.  The battle is
-- drawn somewhere else entirely: src/ui/gen2/WideBattle.lua:50 places a
-- 304x144 surface at `battle:battlePanelScale(w, h)` and
-- `Chrome.fitOriginFor(w, h, scale, 38, 18)`, and that scale is FRACTIONAL
-- under FILL.
--
-- On a 1600x900 window with BATTLE LAYOUT = WIDE and BATTLE SIZE = FIXED the
-- two are:
--
--     the battle      40,90   1520x720   (scale 5)
--     the payload    320,18    960x864   (scale 6)
--
-- so the "bars" computed from the payload run from x 0 to 320 -- 280 pixels
-- of which are ON the battle -- while the 90 rows of real surround above the
-- battle are left to whatever painted them.  Which is exactly the report:
-- *"a giant white box around the top"*, and *"the background filled, but then
-- a square pasted on top of a zoomed in background and zoomed in ui"*.
-- tools/arenaview renders both, side by side, from these same numbers.
--
-- The one case where the payload is right is CLASSIC + FIXED, which is why
-- this went unnoticed: that is the shape the payload describes.
--
-- So the rectangle is asked of the engine directly, through the two calls
-- WideBattle.draw itself uses, at the moment the battle draws -- which is
-- also the only moment the live BattleState is in hand to ask.  Anything
-- missing and this returns nil and the payload is used, which is still right
-- on Gen 1 (src/render/Renderer.lua:822 builds vpw/vph from `uiSize`, the
-- real surface) and on Gen 2's classic fixed battle.
local function panelRect(state, surfW, surfH)
  if not gen2() then return nil end
  if type(state) ~= "table" then return nil end
  if type(state.battlePanelScale) ~= "function" then return nil end
  local okC, Chrome = pcall(require, "src.ui.gen2.Chrome")
  if not okC or type(Chrome) ~= "table"
     or type(Chrome.fitOriginFor) ~= "function" then
    return nil
  end
  -- The size Game2 handed drawScene, which this runs inside.  That is the
  -- window only when nothing else claims it: a viewport layout
  -- (render.viewport) draws the game into a canvas of its own, a touch skin
  -- with a screen cutout draws it into the cutout, and FAITHFUL RATIO into
  -- its box -- and the battle is placed in THAT (src/core/Game2.lua,
  -- `drawContained`), and so are the bars.  `Playfield.dimensions()` is the
  -- engine's own answer while a frame is inside one, and the viewport's or
  -- the window's when it is not.
  local ww, wh
  for _, name in ipairs({ "src.render.Playfield", "src.render.GameViewport" }) do
    local okM, M = pcall(require, name)
    if okM and type(M) == "table" and type(M.dimensions) == "function" then
      local okD, vw, vh = pcall(M.dimensions)
      if okD and type(vw) == "number" and type(vh) == "number" then
        ww, wh = vw, vh
        break
      end
    end
  end
  if not (type(ww) == "number" and type(wh) == "number") then
    ww, wh = love.graphics.getDimensions()
  end
  if not (ww and wh and ww > 0 and wh > 0) then return nil end
  local okS, scale = pcall(state.battlePanelScale, state, ww, wh)
  if not okS or type(scale) ~= "number" or scale <= 0 then return nil end
  local okO, ox, oy = pcall(Chrome.fitOriginFor, ww, wh, scale,
                            surfW / 8, surfH / 8)
  if not okO or type(ox) ~= "number" or type(oy) ~= "number" then return nil end
  return { ox = ox, oy = oy, vpw = surfW * scale, vph = surfH * scale,
           ww = ww, wh = wh, scale = scale }
end

-- Read off the LAST frame's letterbox rather than measured here, because this
-- runs inside the battle's draw and the view is the renderer's answer at
-- composite time.  One frame of lag on a window resize, which is a frame
-- nobody sees.
local lastView = nil
-- The last frame's `panelRect`, which is the same question asked of the
-- engine rather than of the payload.  Preferred when there is one: on a wide
-- Gen 2 battle the payload's 160-wide rect says there are side bars on a
-- window where the 304-wide panel leaves none.
local lastPanel = nil

local function wantsWideArt()
  local view = lastPanel or lastView
  if type(view) ~= "table" then return false end
  local ww, vpw = view.ww or 0, view.vpw or 0
  if ww <= 0 or vpw <= 0 then return false end
  -- A bar at all, rather than a rounding remainder.
  return (ww - vpw) >= 2
end

-- The directory to load this battle's backdrop from, given the surface it is
-- being drawn on.  A wide surface always wants the wide art; a classic one
-- wants it too as soon as there is anywhere for the extra to go.
local function artLayout(layout)
  if layout ~= "og" then return layout end
  return wantsWideArt() and "wide" or "og"
end

-- ------- BATTLE BG = WORLD, on Gold
--
-- Reported as *"with the mod enabled, the background is always black"*, beside
-- a screenshot of the same phone with the mod off and the overworld showing
-- all round the battle.  That player had BATTLE BG set to WORLD.
--
-- Red tells this mod about WORLD in the letterbox payload: its battle goes
-- non-opaque, the world pass runs, and `render.letterbox` arrives once with
-- `worldActive` set -- which `bleedInto` has always stood down on.  Gold raises
-- the hook TWICE on a WORLD frame (src/core/Game2.lua, `drawScene`): once with
-- `worldActive = true` before `world:draw()`, and again with `worldActive =
-- false` after the battle -- and that second call is the one that comes after
-- the battle drew and so is the one holding a picture.  So on Gold the test
-- never fired, and 0.34.0's "the bars stop where the picture does" painted
-- the letterbox colour over the world wherever the picture could not reach.
-- On a portrait phone that is everything under the battle.
--
-- So the question is put to the battle itself, which is where the engine
-- keeps the answer: `BattleState:bgMode()` is what Game2 asks to decide
-- whether to draw the world at all.
--
-- What it decides is only the part the picture never covers.  0.37.0 handed
-- the WHOLE surround to the world, and that took the backdrop out of the side
-- bars as well -- reported from a 4:3 handheld as *"I can't make the edges get
-- covered up by the arena background anymore"*, with the dimmed overworld
-- showing either side of a forest.  Those bars are what EDGE TO EDGE is for,
-- and on the classic layout the wide art reaches them.  So on WORLD the
-- picture still goes wherever it reaches, its own footprint reads as it does
-- on every other setting (see bleedInto for the strip under its band), and
-- the world keeps everything else -- above and below the battle, where 0.34.0
-- put black.  EDGE TO EDGE off leaves every bar to the world.
local function surroundIsWorld(state)
  if not gen2() or type(state) ~= "table" then return false end
  if type(state.bgMode) ~= "function" then return false end
  local ok, mode = pcall(state.bgMode, state)
  return ok and mode == "world"
end

mod.exports.arenaSurroundIsWorld = surroundIsWorld

-- ------- BATTLE HUD = EXTENDED, on Gold
--
-- A wide battle with the extended HUD is drawn DOCKED (src/ui/gen2/
-- WideBattle.lua, `WideBattle.docked` and `drawDocked`): the engine paints a
-- paper column the full height of the playfield, lifts the enemy's HUD to the
-- top of it and drops the bottom strip -- the message box, FIGHT, the moves --
-- to its bottom edge.  On a 16:9 window that is 18 rows up and 18 rows down,
-- right out of the surface and into what the payload calls the bars.
--
-- So above and below a docked battle is not surround, it is the battle's HUD,
-- and painting the bars there put black over the HUD and the menus.  The bars
-- of a docked battle are the two either side of the column; see bleedRects.
-- Asked through the engine's own predicate, at the moment the battle draws,
-- for the same reason as `panelRect`: it is the only moment the live battle
-- is in hand, and docking changes with the stack (a menu over the battle
-- undocks it).
local function dockedNow(state)
  if not gen2() or type(state) ~= "table" then return false end
  local ok, WideBattle = pcall(require, "src.ui.gen2.WideBattle")
  if not ok or type(WideBattle) ~= "table"
     or type(WideBattle.docked) ~= "function" then
    return false
  end
  local okD, docked = pcall(WideBattle.docked, state)
  return okD and docked == true
end

mod.exports.arenaDocked = dockedNow

local function bleedInto(view)
  local img = bleedImage
  local panel, world, docked = bleedPanel, bleedWorld, bleedDocked
  local tint = bleedTint
  bleedTint = nil
  -- Claimed, not read: the hook runs once per frame after the battle drew,
  -- and a frame with no battle draw in it must not inherit the last one's
  -- picture.  Clearing on the way past is what makes that true without a
  -- frame counter.
  bleedImage, bleedPanel, bleedWorld, bleedDocked = nil, nil, false, false
  if not img then return end
  local edge = mod.options:get("bleed") ~= false
  -- BATTLE BG = WORLD on Gold.  The overworld is already drawn round the
  -- battle and dimmed by the engine, and that is what the player asked to
  -- see there wherever the picture is not -- so with EDGE TO EDGE off the
  -- bars are left to it, exactly as the `worldActive` test below leaves them
  -- on Red.  Asked of the battle rather than of the payload because Gold's
  -- payload cannot say: see `surroundIsWorld`.
  if world and not edge then return end
  -- The rectangle this whole file is about.  `panelRect` asked the engine
  -- where the battle really went; the payload only knows where a classic
  -- panel would have gone.  Everything else in the payload -- the window,
  -- the dpi, worldActive -- is still the frame's own.
  if panel and type(view) == "table" then
    view = {
      ww = view.ww, wh = view.wh, pw = view.pw, ph = view.ph,
      ox = panel.ox, oy = panel.oy, vpw = panel.vpw, vph = panel.vph,
      scale = panel.scale, dpiX = view.dpiX, dpiY = view.dpiY,
      worldActive = view.worldActive,
    }
  end
  -- Nothing painted the field this frame, so there is no edge to stretch.
  -- The bars belong to whatever took the world.
  if worldTaken() then return end
  -- BATTLE BG "world" runs the world pass, which takes the whole window and
  -- leaves no bars to fill.
  if view and view.worldActive then return end
  -- FAITHFUL RATIO's mobile lock promises the display outside the GB screen
  -- stays black (src/core/FaithfulRes.lua), and the renderer honours that
  -- ahead of the paper surround.  A backdrop in the bars would break the same
  -- promise, so it stands down for the same reason the paper does -- and the
  -- bars are already black, so there is nothing for the branch below to do
  -- either.
  if faithfulLocked() then return end

  local rects = bleedRects(view, docked)
  if not rects or not rects[1] then return end

  if not edge then
    local r, g, b = barColor()
    -- Inside the guard like every other full-colour paint in this file: the
    -- palette shader answers a pixel by its RED channel, so a flat black fill
    -- through it comes back as the page's shade 3 -- which under a reversed
    -- DARK ramp is WHITE.  The one colour this is trying not to paint.
    withoutShader(function()
      local g2 = love.graphics
      g2.setColor(r, g, b, 1)
      for _, rect in ipairs(rects) do
        realRectangle("fill", rect.x, rect.y, rect.w, rect.h)
      end
      g2.setColor(1, 1, 1, 1)
    end)
    return
  end

  local iw, ih = img:getDimensions()
  if iw <= 0 or ih <= 0 then return end
  local cut, sx, dx, dy, sy = coverQuads(img, iw, ih, view, rects, bleedW,
                                         bleedH, docked)
  if not cut then return end

  -- The bars the picture cannot reach get the surround's own colour first, so
  -- a picture that does not span the whole window leaves the engine's black
  -- rather than a stretched smear of itself.
  --
  -- On WORLD that surround is the world, already drawn, so it keeps every
  -- part of the bars the picture never covers.  A picture whose band was
  -- filled at load covers its whole footprint and nothing more is painted.
  -- What is left is the fallback, a band the load could not fill: the part
  -- the picture DOES cover but is cut off from, which `coverQuads` stops each
  -- bar above.  Left to the world, that is a block of overworld tiles beside
  -- the message box, under a hard edge where the art stops.  It gets the
  -- colour every other setting gives it, so the picture's own footprint reads
  -- the same on WORLD as anywhere else and only the world is round it.
  local band = world and pictureBottom(img) or nil
  local g = love.graphics
  local r0, g0, b0 = barColor()
  withoutShader(function()
    g.setColor(r0, g0, b0, 1)
    for _, r in ipairs(rects) do
      local x0, y0, x1, y1 = r.x, r.y, r.x + r.w, r.y + r.h
      if world then
        -- the picture's footprint below its band, or nothing at all
        x0, x1 = math.max(x0, dx), math.min(x1, dx + iw * sx)
        y0 = math.max(y0, dy + (band or ih) * sy)
        y1 = math.min(y1, dy + ih * sy)
      end
      if x1 > x0 and y1 > y0 then
        realRectangle("fill", x0, y0, x1 - x0, y1 - y0)
      end
    end
    g.setColor(1, 1, 1, 1)
  end)
  -- Then the picture, at the SURFACE's scale and the surface's alignment, so
  -- the bars and the field are one continuous photograph with no seam.
  -- Through no palette shader, for the reason under paintField: this is the
  -- same picture, and bars in four greys beside a field in colour would be
  -- worse than either -- and through the same TIME OF DAY as the field, or the
  -- seam comes back as a day picture round a night one.
  paintPicture(tint, function()
    local c = pictureColor
    g.setColor(c[1], c[2], c[3], 1)
    for i in ipairs(rects) do
      local quad, at = cut.quads[i], cut.at and cut.at[i]
      if quad and at then g.draw(img, quad, at.x, at.y, 0, sx, sy) end
    end
    g.setColor(1, 1, 1, 1)
  end)
end

-- Published for tests/arenavoxel_test.lua: the one decision that stands this
-- whole mod down, and the one that is silent when it is wrong.
-- Published for tests/arenashader_test.lua: the guard every full-colour paint
-- in this file goes through, and the one whose absence is invisible until a
-- screenshot comes back in four greys.
mod.exports.paintsWithoutShader = withoutShader

mod.exports.worldTaken = worldTaken
mod.exports.bleedRects = bleedRects
mod.exports.bleedCover = coverFit
-- The arithmetic the seam was in: where the picture sits, and at what scale,
-- once the engine has put the surface on screen.  Pure -- four numbers and a
-- view in, a scale and an origin out -- and separated for the same reason
-- `bleedRects` is.
mod.exports.bleedSurfaceFit = surfaceFit
-- Published for tests/arenableed_test.lua: which of the two placements a file
-- gets, and where it lands.  The field and the bars both go through this, so
-- it is the one place they can be proved to agree.
mod.exports.bleedPlaceOn = placeOn
-- Which SIZE of the art a screen wants, and the view it reads that from.
-- Exposed together because the decision is only as good as what it is given.
mod.exports.arenaArtLayout = artLayout
-- Published for tests/arenagen2paper_test.lua: the rectangle the bars are the
-- complement of.  It is the one number in this file that cannot be read off
-- the hook's payload, and the one that was wrong on every Gen 2 battle that
-- was not CLASSIC + FIXED.
mod.exports.arenaPanelRect = panelRect
-- Published for tests/arenableed_test.lua: where the picture stops being a
-- picture.  See measureBand -- the rows below it are the cart's message box's
-- paper, and the bars have no message box.
mod.exports.arenaBandTop = measureBand
-- ...and what is done about it: the band's rows, the picture's own ground
-- mirrored into them, so the bars have no band to stop at.
mod.exports.arenaFillBand = fillBand
mod.exports.arenaSeeView = function(view) lastView = view end

-- The Gen 2 selection, for tests.  All of it is pure -- a map header and a
-- battle in, a slot name out -- which is exactly the part that can be wrong
-- and exactly the part a headless harness can drive.
mod.exports.gen2SlotFor = slotForGen2
mod.exports.gen2KindSlot = kindSlotGen2
mod.exports.gen2Tilesets = TILESET_SLOT_GEN2
mod.exports.gen2Environments = ENVIRONMENT_SLOT_GEN2
mod.exports.gen2GroupVariant = GROUP_VARIANT_GEN2
mod.exports.gen2SlotFile = GEN2_SLOT_FILE
mod.exports.gen2BossClass = BOSS_CLASS_GEN2
mod.exports.gen2Ocean = OCEAN_LANDMARK_GEN2
mod.exports.gen2MapSlots = MAP_SLOT_GEN2
mod.exports.gen2FishWater = fishWater
mod.exports.gen2WaterIsSea = waterIsSeaGen2

-- ------------------------------------------------------- the paper behind

-- Gen 1 pics are matted: the extractor floods colour 0 (white) in from the
-- image border and turns it transparent (ImageWriter.matteColor0), so a pic
-- can sit on a non-white surface without a white box around it.  The flood is
-- 4-connected and stops only at ink, so wherever a mon's own white touches
-- the edge of the box -- or reaches it through a gap in the outline -- the
-- flood pours into the BODY and hollows it out.  On hardware that is
-- invisible: the field behind is the same white, so a hollow pic and a solid
-- one look identical.  Put a backdrop there instead and the hole is a window.
--
-- It is worst exactly where it is least wanted.  A pale mon is nearly all
-- colour 0, so almost nothing of it survives the flood: Mew's back pic keeps
-- 145 of the 400 pixels in its own bounding box and reads as a bare outline
-- with the lava showing through it.  A dark mon keeps its body and is fine.
-- That is why it is SOME POKéMON and not all of them, and why it looks like
-- the mon went invisible rather than like the mod drew it wrong.
--
-- So put the paper back, under the pic and nowhere else: fill the pic's own
-- content box with the field shade it was matted against, then let the engine
-- draw the pic over it.  That is the composition the Game Boy showed, and the
-- box is the mon's own bounding box rather than the whole 32x32 or 56x56 pic
-- rect, so it is as tight as the art allows.
--
-- Only pics that ACTUALLY lost something get it, which keeps this off every
-- surface that does not need it:
--
--   * more than 4 opaque colours means true-colour art -- a sprite mod's
--     Crystal replacement, which carries its own honest alpha and must not be
--     boxed.  A four-shade pic, plain or palette-baked, is the matted kind.
--   * under 30% of the content box transparent means the flood took nothing
--     but the corners of a round mon.  Measured art splits cleanly here:
--     unmatted mod pics score 0.00, and the matted pics that break score
--     0.47 (a front) and 0.64 (Mew's back).
--
-- Measured once per image and cached weakly, so a species costs one readback
-- the first time it is on screen and nothing after that.
local PAPER_MAX_COLORS = 4
-- How much of the pic's box is transparency the mon's own ink is on both
-- sides of, in both axes -- a hole through the body rather than the space
-- around it.
--
-- This used to be plain emptiness: how much of the bounding box was not
-- opaque.  That reads a shape as damaged for being an irregular shape.  A
-- Crystal Koffing with a gas plume measures 0.51 empty on the frames the
-- plume is out and 0.26 on the frames it is not, so a solid, undamaged sprite
-- crossed a 0.30 line three times per animation cycle and the paper blinked
-- on and off behind it.
--
-- Enclosure does not care what silhouette the mon has, only whether there is
-- a window through it -- which is the whole complaint: "the mon went
-- invisible", the backdrop showing where the body should be.
--
-- The line is set off the art rather than guessed.  All 8563 images in the
-- Crystal sprite pack were measured: the highest is 0.282, an Unown O, which
-- is a ring and honestly has a hole in it; the Koffing above runs 0.00 to
-- 0.05, and only 67 images reach 0.20 at all.  A pic the flood reduced to a
-- bare outline is 0.47 to 0.64.  0.35 sits in the gap with room on both
-- sides.
local PAPER_MIN_ENCLOSED = 0.35
local PAPER_MAX_SIDE = 128
-- A mon is not eight pixels across.  The smallest Gen 1 front pic is 5x5
-- tiles and its content fills most of that, so a box under this is a piece of
-- something rather than a whole pic -- which is what both of the ways this has
-- gone wrong produced.  A floor on the COLOUR count would catch the same
-- fragments and is deliberately not here: a pale mon the flood ate can be
-- reduced to a bare black outline, one colour and nothing else, and that pic
-- is exactly the one the paper exists for.
local PAPER_MIN_SIDE = 8

local paperBox = setmetatable({}, { __mode = "k" })

-- ------- where a pic came FROM, so it can be read off the disk
--
-- Reading a pic back off the GPU is a full pipeline flush: the driver has to
-- finish every draw queued ahead of it before it can hand pixels back.  On a
-- desktop that is invisible.  On a handheld GPU it is a stall you can see,
-- and the battle intro is where every one of them landed -- "there is some
-- lag in the animation that switches from world view to battle view, not
-- when encountering a wild pokemon but when engaging into a trainer battle".
-- A trainer battle is the one with a trainer's pic in it, which is one more
-- picture to measure for its paper and one more to cut out of its square.
--
-- Gold loads every battle pic from a file, and keeps the path: the trainer's
-- is `enemyTrainerPath`, the player's back pic `playerBackPath`, and every
-- mon's is the key it is cached under in `picCache` (src/ui/gen2/
-- BattleState.lua).  `Assets.imageData` reads the same file as pixels, on the
-- CPU, with no GPU in it.  So the pic shim notes where each image it is
-- handed came from, and a pic with a known file is read from the file.
-- Red's pics are coloured in code (BattleState:picImage) and have no file;
-- those are still read back, but never inside a draw any more (see the queue
-- below `cutoutFor`).
local picPaths = setmetatable({}, { __mode = "k" })

local function notePicPath(state, image)
  if type(state) ~= "table" or image == nil or picPaths[image] then return end
  local path
  if image == rawget(state, "enemyTrainerImage") then
    path = rawget(state, "enemyTrainerPath")
  elseif image == rawget(state, "playerBackImage") then
    path = rawget(state, "playerBackPath")
  else
    local cache = rawget(state, "picCache")
    if type(cache) == "table" then
      for key, cached in pairs(cache) do
        if cached == image then path = key break end
      end
    end
  end
  if type(path) == "string" then picPaths[image] = path end
end

mod.exports.arenaPicPath = function(image) return picPaths[image] end
mod.exports.arenaNotePicPath = notePicPath

local function readFromFile(img, w, h)
  local path = picPaths[img]
  if not path then return nil end
  local okA, Assets = pcall(require, "src.render.Assets")
  if not (okA and type(Assets) == "table"
          and type(Assets.imageData) == "function") then
    return nil
  end
  local ok, data = pcall(Assets.imageData, path)
  if not (ok and data and type(data.getDimensions) == "function") then
    return nil
  end
  local okDim, dw, dh = pcall(data.getDimensions, data)
  -- The file is the picture only if it is the picture's size: a mod that
  -- swaps the art in the texture and not on disk is read back instead.
  if not okDim or dw ~= w or dh ~= h then return nil end
  return data
end

-- One scratch canvas per pic size, kept: a readback used to allocate a fresh
-- canvas every time, which is a texture made and thrown away per picture.
local scratch = {}

-- The pic's pixels: off its file when the file is known, otherwise read back
-- off a scratch canvas.  "replace" so the alpha arrives exactly as the pic
-- carries it rather than blended.
local function readPic(img)
  local w, h = img:getDimensions()
  local fromFile = readFromFile(img, w, h)
  if fromFile then return fromFile end
  -- DPISCALE IS LOAD-BEARING.  love.graphics.newCanvas(w, h) takes the
  -- window's DPI scale unless it is told otherwise, so on a phone at scale 3
  -- a 56x56 request is a 168x168 canvas, the pic is drawn into it three times
  -- the size, and newImageData hands back 168x168.  The measurement below
  -- then read the first 56x56 of that -- the top-left EIGHTEEN pixels of the
  -- sprite, magnified -- and answered on a corner: one colour, mostly empty,
  -- which passes both tests and lays paper in a box that is nowhere near the
  -- mon.  On a desktop at scale 1 none of it happens, which is why this
  -- shipped twice.
  --
  -- Pinned here, and the measurement checks what actually came back as well,
  -- so a host that ignores the request is measured correctly rather than
  -- measured wrong.
  local size = w .. "x" .. h
  local canvas = scratch[size]
  if not canvas then
    local ok, pinned = pcall(love.graphics.newCanvas, w, h, { dpiscale = 1 })
    canvas = (ok and pinned) or love.graphics.newCanvas(w, h)
    scratch[size] = canvas
  end
  local prevCanvas = love.graphics.getCanvas()
  -- push("all") carries the colour, blend mode, shader and scissor; the canvas
  -- is not part of that state, so it is saved and put back by hand.
  love.graphics.push("all")
  -- ORIGIN IS LOAD-BEARING.  This runs inside the battle draw, where the
  -- engine has a translate and a scale in effect for the letterboxed surface,
  -- and a draw at 0,0 under that transform lands somewhere other than 0,0 --
  -- mostly outside a canvas the size of one pic.  Measuring what came back
  -- then answered on a handful of stray pixels: too few colours, so
  -- full-colour replacement art passed the four-shade test, and mostly empty,
  -- so it passed the hollow test as well.  The result was paper laid under a
  -- Crystal sprite that needed none, in a box that was not where the sprite
  -- was.  The scissor goes for the same reason: the battle clips to its own
  -- rect, and a clip in outer coordinates would cut this canvas to nothing.
  love.graphics.origin()
  love.graphics.setScissor()
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setShader()
  love.graphics.setBlendMode("replace")
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(img, 0, 0)
  love.graphics.setCanvas(prevCanvas)
  love.graphics.pop()
  return canvas:newImageData()
end

local function measurePic(img)
  local w, h = img:getDimensions()
  if w < 1 or h < 1 or w > PAPER_MAX_SIDE or h > PAPER_MAX_SIDE then
    return false
  end
  local data = readPic(img)

  -- What came back, not what was asked for.  A canvas carries a DPI scale and
  -- the readback is in ITS pixels, so this can be a whole-number multiple of
  -- the pic even with the scale pinned above.  Reading the pic's own w by h
  -- out of a bigger image reads one CORNER of it and answers on that; measure
  -- all of what arrived and divide the box back down instead.  Anything that
  -- is not a clean square multiple is a geometry this cannot reason about, and
  -- painting a white rectangle on a guess is the failure being fixed.
  local dw, dh = w, h
  if type(data.getDimensions) == "function" then
    local ok, gw, gh = pcall(data.getDimensions, data)
    if ok and tonumber(gw) and tonumber(gh) then dw, dh = gw, gh end
  end
  if dw < w or dh < h or dw % w ~= 0 or dh % h ~= 0 or dw / w ~= dh / h then
    return false
  end
  local ratio = dw / w

  local opaque = {}
  local minX, minY, maxX, maxY = dw, dh, -1, -1
  local colors, nColors = {}, 0
  for y = 0, dh - 1 do
    local row = y * dw
    for x = 0, dw - 1 do
      local r, g, b, a = data:getPixel(x, y)
      if a > 0.5 then
        opaque[row + x] = true
        if x < minX then minX = x end
        if x > maxX then maxX = x end
        if y < minY then minY = y end
        if y > maxY then maxY = y end
        if nColors <= PAPER_MAX_COLORS then
          local key = math.floor(r * 255 + 0.5) * 65536
                    + math.floor(g * 255 + 0.5) * 256
                    + math.floor(b * 255 + 0.5)
          if not colors[key] then
            colors[key] = true
            nColors = nColors + 1
          end
        end
      end
    end
  end
  if maxX < minX or nColors > PAPER_MAX_COLORS then return false end

  local bw, bh = maxX - minX + 1, maxY - minY + 1
  if bw / ratio < PAPER_MIN_SIDE or bh / ratio < PAPER_MIN_SIDE then
    return false
  end

  -- How far the ink reaches along each row and each column.  A transparent
  -- pixel with ink on both sides of it in its row AND in its column is inside
  -- the mon; one that runs out to the edge of the box in either axis is the
  -- space around the mon, whatever shape that space happens to be.
  local rowFirst, rowLast, colFirst, colLast = {}, {}, {}, {}
  for y = minY, maxY do
    local row = y * dw
    for x = minX, maxX do
      if opaque[row + x] then
        if not rowFirst[y] then rowFirst[y] = x end
        rowLast[y] = x
      end
    end
  end
  for x = minX, maxX do
    for y = minY, maxY do
      if opaque[y * dw + x] then
        if not colFirst[x] then colFirst[x] = y end
        colLast[x] = y
      end
    end
  end

  local enclosed = 0
  for y = minY, maxY do
    local row = y * dw
    local rf, rl = rowFirst[y], rowLast[y]
    if rf then
      for x = rf + 1, rl - 1 do
        if not opaque[row + x] then
          local cf, cl = colFirst[x], colLast[x]
          if cf and y > cf and y < cl then enclosed = enclosed + 1 end
        end
      end
    end
  end
  if enclosed / (bw * bh) < PAPER_MIN_ENCLOSED then return false end

  return { x = minX / ratio, y = minY / ratio,
           w = bw / ratio, h = bh / ratio }
end

-- Exposed for the headless suite: it is a pure question about one image --
-- which box of it is the mon rather than the space around it -- and getting
-- it wrong lays a white rectangle in the wrong place over a picture.
local function picPaperBox(img)
  if paperBox[img] == nil then
    local ok, box = pcall(measurePic, img)
    paperBox[img] = (ok and box) or false
    if not ok then
      mod.log:warn("could not measure a pic for its paper: %s", tostring(box))
    end
  end
  return paperBox[img] or nil
end

mod.exports.picPaperBox = picPaperBox

-- ------- the paper as the PIC'S OWN SHAPE
--
-- A rectangle is the wrong shape for this and shipping one is what produced
-- the second half of the report: "there shouldn't be the big black or white
-- box behind all that stuff".  A mon is not a rectangle, so paper the size of
-- its bounding box is a sticker with the mon printed in the middle of it.
--
-- What is actually wanted is the paper the CART had under the pic and nowhere
-- else: the holes inside the silhouette filled, and the space around it left
-- as the picture.  So the shape is measured off the art and drawn as an
-- image, not as a fill.
--
-- ------- why there are holes at all
--
-- Gen 2's pics are matted on the way out of the ROM
-- (ImageWriter.matteColor0, called by RomExtractorGen2:writeCompressedPic):
-- the white AROUND the mon is flooded to transparent from the four edges of
-- the frame, and the white INSIDE it is meant to survive.  That flood leaks
-- wherever the art runs off the edge of its own frame -- the player's
-- back-pic is bottom-aligned and cut by the frame, so a white pixel on the
-- bottom row is a seed, and the flood walks up through the trainer and takes
-- his shirt with it.  The result is a trainer you can see the arena through,
-- which is exactly what was reported and exactly what a white field used to
-- hide.
--
-- ------- so the frame closes the silhouette
--
-- The flood is run again here, backwards, with one rule the extractor's did
-- not have: a border pixel is only OUTSIDE if it lies past the ink on its own
-- edge.  Wherever the art runs into the frame, the frame is treated as the
-- art's own edge and the flood does not start there.
--
--   * the back-pic, cut off at the bottom: the bottom row has ink at both
--     ends, so nothing between them seeds, and the shirt comes back.
--   * a pic with padding under it: the bottom row has no ink at all, so the
--     whole row seeds and the padding stays picture.
--
-- Everything transparent the flood does not reach is inside the mon, and that
-- is the paper.  A pic with no holes builds no image and costs one readback.
--
-- Drawn through whatever palette the engine has bound for the pic, as white,
-- so it lands on colour 0 -- the mon's own white, which is what the hole was.
local paperImage = setmetatable({}, { __mode = "k" })

-- The first and last index along one edge that carries ink, or nil when the
-- edge is empty.  `at(i)` answers whether index i is opaque.
local function edgeSpan(count, at)
  local first, last
  for i = 0, count - 1 do
    if at(i) then
      if not first then first = i end
      last = i
    end
  end
  return first, last
end

local function buildPaperImage(img)
  if not (love.image and type(love.image.newImageData) == "function") then
    return false
  end
  local w, h = img:getDimensions()
  if w < 1 or h < 1 or w > PAPER_MAX_SIDE or h > PAPER_MAX_SIDE then
    return false
  end
  local data = readPic(img)

  -- Same readback geometry check measurePic makes, and for the same reason: a
  -- host that ignored the pinned dpiscale hands back a whole-number multiple
  -- of the pic, and reading the pic's own w by h out of it reads a corner.
  local dw, dh = w, h
  if type(data.getDimensions) == "function" then
    local ok, gw, gh = pcall(data.getDimensions, data)
    if ok and tonumber(gw) and tonumber(gh) then dw, dh = gw, gh end
  end
  if dw < w or dh < h or dw % w ~= 0 or dh % h ~= 0 or dw / w ~= dh / h then
    return false
  end
  local ratio = dw / w
  local half = math.floor(ratio / 2)

  local opaque, colors, nColors = {}, {}, 0
  for y = 0, h - 1 do
    local row = y * w
    for x = 0, w - 1 do
      local r, g, b, a = data:getPixel(x * ratio + half, y * ratio + half)
      if a > 0.5 then
        opaque[row + x] = true
        if nColors <= PAPER_MAX_COLORS then
          local key = math.floor(r * 255 + 0.5) * 65536
                    + math.floor(g * 255 + 0.5) * 256
                    + math.floor(b * 255 + 0.5)
          if not colors[key] then
            colors[key] = true
            nColors = nColors + 1
          end
        end
      end
    end
  end
  -- Replacement art that is already coloured needs none of this: its colour 0
  -- is not a hole, it is a colour.  The same four-shade test the Gen 1 arm
  -- uses, and the same reason.
  if nColors == 0 or nColors > PAPER_MAX_COLORS then return false end

  local outside, qx, qy, head = {}, {}, {}, 1
  local function push(x, y)
    if x < 0 or y < 0 or x >= w or y >= h then return end
    local key = y * w + x
    if outside[key] or opaque[key] then return end
    outside[key] = true
    qx[#qx + 1], qy[#qy + 1] = x, y
  end
  local function seedRow(y)
    local first, last = edgeSpan(w, function(x) return opaque[y * w + x] end)
    for x = 0, w - 1 do
      if not first or x < first or x > last then push(x, y) end
    end
  end
  local function seedColumn(x)
    local first, last = edgeSpan(h, function(y) return opaque[y * w + x] end)
    for y = 0, h - 1 do
      if not first or y < first or y > last then push(x, y) end
    end
  end
  seedRow(0)
  seedRow(h - 1)
  seedColumn(0)
  seedColumn(w - 1)
  while head <= #qx do
    local x, y = qx[head], qy[head]
    head = head + 1
    push(x - 1, y)
    push(x + 1, y)
    push(x, y - 1)
    push(x, y + 1)
  end

  local filled = 0
  local out = love.image.newImageData(w, h)
  for y = 0, h - 1 do
    local row = y * w
    for x = 0, w - 1 do
      if not (opaque[row + x] or outside[row + x]) then
        out:setPixel(x, y, 1, 1, 1, 1)
        filled = filled + 1
      end
    end
  end
  if filled == 0 then return false end
  local image = love.graphics.newImage(out)
  if type(image.setFilter) == "function" then
    pcall(image.setFilter, image, "nearest", "nearest")
  end
  return image
end

-- ------- cutting a pic out of its square
--
-- The paper above is for art that ALREADY has transparency around it: it puts
-- back the holes the mon's own white left inside its body.  A cart pic is the
-- other case entirely, and it is the one behind "trainers have white box
-- around them in battle intros".
--
-- Gold's extracted trainer and mon pics are 2bpp with the field BAKED IN: the
-- whole square is opaque and the space around the figure is shade 0.  The
-- remap keeps that (`vec4(rgb, px.a)` -- shade 0 becomes colour 0, which is
-- white for a trainer palette, and stays OPAQUE), so on the cart it is
-- invisible against the white battle field and over a BACKDROP it is a white
-- box.
--
-- The fix asked for is to CUT THE FIGURE OUT of the square rather than
-- recolour the square: "can you just cut them out of that square. Not replace
-- the color."  Which is right -- a recoloured square is still a square, and
-- picking its colour means guessing at the picture behind it.
--
-- So: the same flood fill, seeded on the pic's own FIELD SHADE instead of on
-- transparency.  What the flood reaches from the edges is the space around the
-- figure and is cut to alpha 0; what it cannot reach is enclosed -- a
-- trainer's white shirt, the white of an eye -- and is left exactly as it is.
-- That is the whole difference between this and keying the shader, which would
-- take the shirt with it.
--
-- Only for art that is the cart's: fully opaque, and few enough colours to be
-- a 2bpp pic.  Replacement art already carries its own alpha and its colour 0
-- "is not a hole, it is a colour", so it is left alone by the same test the
-- paper uses.
local cutoutImage = setmetatable({}, { __mode = "k" })

-- Back pics: the frame cuts the figure off at the bottom.  Set by the draw
-- shim, which knows which side it is drawing; read by `buildCutout`.
local framedBelow = setmetatable({}, { __mode = "k" })

local function buildCutout(img)
  if not (love.image and type(love.image.newImageData) == "function") then
    return false
  end
  local w, h = img:getDimensions()
  if w < 1 or h < 1 or w > PAPER_MAX_SIDE or h > PAPER_MAX_SIDE then
    return false
  end
  local data = readPic(img)
  local dw, dh = w, h
  if type(data.getDimensions) == "function" then
    local ok, gw, gh = pcall(data.getDimensions, data)
    if ok and tonumber(gw) and tonumber(gh) then dw, dh = gw, gh end
  end
  if dw < w or dh < h or dw % w ~= 0 or dh % h ~= 0 or dw / w ~= dh / h then
    return false
  end
  local ratio = dw / w
  local half = math.floor(ratio / 2)

  -- One pass: every pixel's colour, and the lightest of them.  The remap keys
  -- off the RED channel (GbcPalette's shader reads `px.r`), so lightest by red
  -- is the same shade the hardware would call 0.
  local px, colors, nColors = {}, {}, 0
  local field, fieldRed = nil, -1
  local tooMany = false
  for y = 0, h - 1 do
    local row = y * w
    for x = 0, w - 1 do
      local r, g, b, a = data:getPixel(x * ratio + half, y * ratio + half)
      -- A pic that already has transparency is not this case: it is either
      -- replacement art or a pic the paper arm above already handles.
      if a <= 0.5 then return false end
      local key = math.floor(r * 255 + 0.5) * 65536
                + math.floor(g * 255 + 0.5) * 256
                + math.floor(b * 255 + 0.5)
      px[row + x] = key
      if not (colors[key] or tooMany) then
        colors[key] = true
        nColors = nColors + 1
        if nColors > PAPER_MAX_COLORS then tooMany = true end
      end
      if r > fieldRed then field, fieldRed = key, r end
    end
  end
  -- A single-colour square is not a picture with a field around it.
  if nColors < 2 or not field then return false end

  -- ------- and the same square, in art that is not 2bpp
  --
  -- Reported as "some trainers didn't appear with the background removed",
  -- with a screenshot of a SAILOR in a white box beside a player whose box
  -- was gone.  The count above is why: four colours is a cart pic exactly,
  -- and a replacement trainer -- skin, bandana, shirt, shading -- has a dozen.
  -- Every one of them was refused and cached as refused, so it kept its
  -- square for the whole battle while the cart's own pics were cut.
  --
  -- The count was standing in for a question it only answers by accident:
  -- IS THIS A FIGURE IN A FIELD.  A cart pic is, and has four colours; a
  -- photograph is not, and has hundreds.  Asked directly, the answer is the
  -- BORDER -- a figure standing in a square has the field, and only the
  -- field, all the way round it.  Replacement art that bleeds to its own edge
  -- does not, and is still left alone.
  --
  -- Kept as a second gate rather than replacing the first, because the first
  -- is free and true of every pic the cart ships: a 2bpp pic is let through
  -- on the count alone, exactly as before, and nothing about those changes.
  if tooMany then
    for x = 0, w - 1 do
      if px[x] ~= field or px[(h - 1) * w + x] ~= field then return false end
    end
    for y = 0, h - 1 do
      local row = y * w
      if px[row] ~= field or px[row + w - 1] ~= field then return false end
    end
  end

  -- `opaque` here means "part of the figure", so the flood fill below is the
  -- one above with transparency swapped for the field shade.
  local opaque = {}
  for i = 0, w * h - 1 do
    if px[i] ~= field then opaque[i] = true end
  end

  local outside, qx, qy, head = {}, {}, {}, 1
  local function push(x, y)
    if x < 0 or y < 0 or x >= w or y >= h then return end
    local key = y * w + x
    if outside[key] or opaque[key] then return end
    outside[key] = true
    qx[#qx + 1], qy[#qy + 1] = x, y
  end
  -- ------- and where the FRAME closes the figure: a back pic's bottom edge
  --
  -- "There are sprites where white areas are being ignored and/or cropped
  -- incorrectly."  The flood starts from every field pixel on the border,
  -- and a back pic -- the player's own -- is cut off by its frame at the
  -- bottom: the body carries on below it.  So a white shirt that reaches the
  -- bottom edge is field-coloured AND on the border, the flood poured in
  -- through it, and the backdrop showed through Kris's back.
  --
  -- On that one edge a border pixel is OUTSIDE only if it lies past the
  -- figure, which is the paper arm's rule.  Not on the other three, and not
  -- on a front pic at all: a trainer facing you stands on the bottom edge,
  -- and the field between two feet that reach it IS outside.  The first
  -- version of this used the span on every edge of every pic, and over
  -- Crystal's 67 trainer pics that kept the white between the legs of the
  -- Lass, Picnicker, Biker, Bruno and Red (and five more) while fixing only
  -- Kris's back -- which this narrower rule fixes pixel for pixel the same.
  local function seedRow(y, closed)
    local first, last
    if closed then
      first, last = edgeSpan(w, function(x) return opaque[y * w + x] end)
    end
    for x = 0, w - 1 do
      if not first or x < first or x > last then push(x, y) end
    end
  end
  local function seedColumn(x)
    for y = 0, h - 1 do push(x, y) end
  end
  seedRow(0)
  seedRow(h - 1, framedBelow[img] == true)
  seedColumn(0)
  seedColumn(w - 1)
  while head <= #qx do
    local x, y = qx[head], qy[head]
    head = head + 1
    push(x - 1, y)
    push(x + 1, y)
    push(x, y - 1)
    push(x, y + 1)
  end

  -- Nothing reachable is nothing to cut: a pic whose field the edges cannot
  -- see is not sitting in a square and is left alone.
  local cut = 0
  for i = 0, w * h - 1 do
    if outside[i] then cut = cut + 1 end
  end
  if cut == 0 then return false end

  local out = love.image.newImageData(w, h)
  for y = 0, h - 1 do
    local row = y * w
    for x = 0, w - 1 do
      local r, g, b = data:getPixel(x * ratio + half, y * ratio + half)
      -- Colour is copied even where it is cut, so a host that ignores alpha
      -- shows the pic it always did rather than a black hole.
      out:setPixel(x, y, r, g, b, outside[row + x] and 0 or 1)
    end
  end
  local image = love.graphics.newImage(out)
  if type(image.setFilter) == "function" then
    pcall(image.setFilter, image, "nearest", "nearest")
  end
  return image
end

-- ------- asked in the draw, built between frames
--
-- Building a cut-out READS the pic (a scratch canvas, bound and drawn into)
-- and then makes a WHOLE NEW TEXTURE.  Both of those inside `drawPic` -- with
-- the battle's canvas bound and the frame half-painted -- is what 0.32.62
-- shipped, and it is what a GLES driver refuses: "on iOS, the image gets
-- flipped, on android it just crashes".  A readback that disagrees about
-- orientation stops being a misplaced hole and becomes the whole sprite upside
-- down; a mid-pass render-target switch is a crash outright.
--
-- So the two halves are separated in time, which is what the note at the draw
-- site said the right build was:
--
--   in the draw   `cutoutFor` is a CACHE READ.  A pic it has not seen is
--                 remembered as wanted and the original is drawn, so the very
--                 first frame a trainer appears on is the cart's own square
--                 and nothing else changes.
--   between       `Arena.buildQueuedCutouts` runs on `core.update`, where no
--   frames        canvas is bound and no transform is in effect, and builds
--                 what was asked for.  From the next frame the cut-out is
--                 there.
--
-- One pic per update, deliberately.  A battle asks for at most two and a
-- readback is not free; draining a whole queue on one frame is a stutter at
-- the exact moment the intro is sliding.
local cutoutWanted, cutoutQueue = setmetatable({}, { __mode = "k" }), {}

local function cutoutFor(img, back)
  if back then framedBelow[img] = true end
  local hit = cutoutImage[img]
  if hit ~= nil then return hit or nil end
  if not cutoutWanted[img] then
    cutoutWanted[img] = true
    cutoutQueue[#cutoutQueue + 1] = img
  end
  return nil
end

-- Exposed for the headless suite for the same reason picPaperImage is: it is a
-- pure question about one image -- which of its pixels are the square around
-- the figure -- and getting it wrong cuts a hole in a picture.  This is the
-- BUILD, and calling it is what the update below does; the draw calls
-- `cutoutFor` instead and never reaches here.
local function picCutoutImage(img, back)
  if back then framedBelow[img] = true end
  if cutoutImage[img] == nil then
    local ok, built = pcall(buildCutout, img)
    cutoutImage[img] = (ok and built) or false
    if not ok then
      mod.log:warn("could not cut a pic from its square: %s", tostring(built))
    end
  end
  return cutoutImage[img] or nil
end

-- ------- the paper, asked in the draw and built between frames too
--
-- MON PAPER used to be built where it was first wanted: inside `drawPic` on
-- Gold and `drawBattlerPic` on Red, with the battle's canvas bound -- a
-- readback, a scratch canvas made for it, and on Gold a new texture, on the
-- first frame each pic was on screen.  That is the same mid-draw work the
-- cut-out was moved out of in 0.32.65, and on a handheld it is the stutter at
-- the start of a battle.  It is a cache read now, with the same queue: the
-- first frame a pic is on screen it stands without its paper, and from the
-- next one it has it.
local paperWanted, paperQueue = setmetatable({}, { __mode = "k" }), {}

local function want(kind, img)
  local key = paperWanted[img]
  if key and key[kind] then return end
  key = key or {}
  key[kind] = true
  paperWanted[img] = key
  paperQueue[#paperQueue + 1] = { kind = kind, img = img }
end

local picPaperImage

local function paperFor(img)
  local hit = paperImage[img]
  if hit ~= nil then return hit or nil end
  want("image", img)
  return nil
end

local function paperBoxFor(img)
  local hit = paperBox[img]
  if hit ~= nil then return hit or nil end
  want("box", img)
  return nil
end

-- Called from `core.update`: ONE picture per call, cut-outs first.  Returns
-- the image it built for, or nil when there was nothing waiting -- which is
-- what the tests drive.
local function buildQueuedCutouts()
  local img = table.remove(cutoutQueue, 1)
  if img then
    cutoutWanted[img] = nil
    picCutoutImage(img)
    return img
  end
  local job = table.remove(paperQueue, 1)
  if not job then return nil end
  local wanted = paperWanted[job.img]
  if wanted then wanted[job.kind] = nil end
  if job.kind == "box" then
    picPaperBox(job.img)
  else
    picPaperImage(job.img)
  end
  return job.img
end

mod.exports.picCutoutImage = picCutoutImage
-- The two halves, published for the headless suite: the test drives them in
-- the order the game does -- ask in a draw, build on an update -- and asserts
-- that the draw itself never builds.
mod.exports.cutoutFor = cutoutFor
mod.exports.buildQueuedCutouts = buildQueuedCutouts
mod.exports.cutoutQueued = function() return #cutoutQueue end
mod.exports.paperQueued = function() return #paperQueue end

-- ------- the backdrops a map may need, loaded before a battle needs them
--
-- A backdrop is decoded the first time a battle asks for it, which is the
-- first frame of that battle -- and a trainer battle asks for its own scene
-- (`trainer_town`, `trainer_field`, a gym's) as well as walking the wild
-- chain, so the first trainer in each new place paid for files the wild
-- battles there never touched.  On a handheld that is the stutter at the
-- start of the fight.
--
-- So on entering a map, the scenes its battles would pick are loaded ahead,
-- ONE PER UPDATE and only on updates with nothing owed to a pic: a wild
-- battle, a trainer battle, and water, each walked through the same
-- `pickBackdrop` a battle walks -- so what is loaded is exactly what will be
-- asked for, and a slot with no file costs its failed lookup now rather than
-- in the intro.  The art in use is cached the way it always was; this only
-- moves WHEN the decode happens.
--
-- `prewarmJobs` is nil when there is nothing to do, false when a map was
-- just entered and the list has not been built, and a list while it drains.
local PREWARM_KINDS = { "wild", "trainer", "surf" }

local prewarmJobs = nil

local function prewarmBattle(game)
  if gen2() then
    return { game = game, battle = { wild = true } }
  end
  return { game = game }
end

local function prewarmStep(game)
  if prewarmJobs == nil then return false end
  if mod.options:get("enabled") == false or not game then
    prewarmJobs = nil
    return false
  end
  if prewarmJobs == false then
    prewarmJobs = {}
    for _, kind in ipairs(PREWARM_KINDS) do
      prewarmJobs[#prewarmJobs + 1] = kind
    end
    return true
  end
  local kind = table.remove(prewarmJobs, 1)
  if not kind then
    prewarmJobs = nil
    return false
  end
  pickBackdrop(prewarmBattle(game), artLayout("og"), kind)
  return true
end

mod.exports.arenaPrewarmStep = function(game) return prewarmStep(game) end
mod.exports.arenaPrewarmPending = function() return prewarmJobs end
mod.exports.paperFor = function(img) return paperFor(img) end

-- Exposed for the headless suite the same way picPaperBox is: it is a pure
-- question about one image -- which pixels of it are a hole through the mon
-- -- and getting it wrong paints over a picture.
function picPaperImage(img)
  if paperImage[img] == nil then
    local ok, built = pcall(buildPaperImage, img)
    paperImage[img] = (ok and built) or false
    if not ok then
      mod.log:warn("could not shape a pic's paper: %s", tostring(built))
    end
  end
  return paperImage[img] or nil
end

mod.exports.picPaperImage = picPaperImage

-- Whether drawBattlerPic is about to draw the pic whole, at the x/y/scale it
-- was handed.  Every other path it can take -- the substitute doll, the faint
-- sink, a minimize blob, an fx offset -- draws something else or somewhere
-- else, and paper laid at the base position would sit behind none of it.  A
-- fade is the one exception: same pic, same place, just dimmer.
local function drawsPlainPic(battle, battler)
  if battler.fainted then return false end
  local faintFx = false
  if type(battle.fxFaintActive) == "function" then
    local ok, active = pcall(battle.fxFaintActive, battle, battler)
    faintFx = ok and active or false
  end
  if faintFx then return false end
  if battler.substituteHP then return false end
  local pf = battle.picFx and battle.picFx[battler]
  if not pf then return true end
  if pf.fade then return true end
  if pf.kind or pf.hidden or pf.minimized then return false end
  return (pf.ox or 0) == 0 and (pf.oy or 0) == 0
end

-- White, because that is the shade the engine's own field fill lays down and
-- the shade the pic was matted against.  It goes onto the same canvas the pic
-- does, so the zone pass shades the paper and the mon together and the patch
-- lands on the display mode's paper rather than beside it.
local function drawPicPaper(battle, battler, x, y, scale)
  local img = battle:picImage(battler.sprite)
  if not img then return end
  -- A cache read: built on the next update, never in this draw.
  local box = paperBoxFor(img)
  if not box then return end
  local r, g, b, a = love.graphics.getColor()
  love.graphics.setColor(1, 1, 1, a)
  realRectangle("fill", x + box.x * scale, y + box.y * scale,
                box.w * scale, box.h * scale)
  love.graphics.setColor(r, g, b, a)
end

-- One wrapper for both layouts.  `surface` gives the dimensions of the fill
-- to match, which is the only thing that differs between OG and WIDE.
local function wrap(original, surfaceW, surfaceH, layout)
  return function(...)
    local battle = ...
    if not mod.options:get("enabled") then return original(...) end
    -- A voxel mod is already drawing a world behind this battle; see
    -- worldTaken.
    if worldTaken() then return original(...) end
    -- The nickname prompt deliberately blanks the field to white; leave it.
    if battle and battle.blankForAskName then return original(...) end

    local img = pickBackdrop(battle, artLayout(layout))
    if not img then return original(...) end

    pendingImage, pendingW, pendingH = img, surfaceW, surfaceH
    outerCanvas = love.graphics.getCanvas()
    consumed, active = false, true
    love.graphics.rectangle = rectangleShim

    local ok, err = pcall(original, ...)

    love.graphics.rectangle = realRectangle
    -- Only when a backdrop actually replaced the field.  With BACKDROPS off,
    -- or on a battle no slot answered, the engine's own white field is still
    -- there and the white bars around it are the right colour for it.
    if consumed then
      bleedImage, bleedW, bleedH = pendingImage, surfaceW, surfaceH
    end
    active, pendingImage, outerCanvas = false, nil, nil

    if not ok then error(err, 0) end
    return nil
  end
end

-- ------------------------------------------- what started this battle, on Gold
--
-- Red keeps three of these facts on the battle already: `kind`, `oppClass`
-- and a `checkpointOrigin` that says whether the encounter was rolled, plus
-- the surfing flag still set on the player underneath.  This mod only has to
-- add the fourth, which it does by stashing `hooked` on the way through
-- `newWild`.
--
-- Gold keeps none of them past the moment the battle opens.  `World:
-- startBattle({ wild = ... })` is the one call every wild encounter goes
-- through -- rolled, fished, scripted and roaming alike -- and it is handed a
-- built Mon and nothing about where it came from.  So the facts are recorded
-- there, at the one instant all of them are still true, and read back off the
-- world for the length of the fight.
--
-- Two are read directly at that instant:
--   surfing  `FieldMoves.isSurfing(world.playerState)`, which is Gold's own
--            test and the one its field-move code uses.
--   rolled   whether the world got here through its own encounter roll.
--
-- The third has to be caught earlier.  A fished encounter is indistinguishable
-- at `startBattle` -- both the animated cast (`useRod` -> `beginFishing`) and
-- the direct path (`tryFishing`) call it with a plain wild Mon -- so
-- `rollFishing`, which both go through and nothing else does, leaves a flag
-- for the next battle to claim.
local function installGen2Encounter()
  local okWorld, World = pcall(require, "src.world.gen2.World")
  if not (okWorld and type(World) == "table") then
    mod.log:warn("no src.world.gen2.World -- every battle will read as a "
      .. "plain wild one")
    return
  end
  if rawget(World, "__gen1arenaEncounter") then return end
  World.__gen1arenaEncounter = true

  local FieldMoves
  do
    local okFM, found = pcall(require, "src.world.gen2.FieldMoves")
    if okFM and type(found) == "table" then FieldMoves = found end
  end

  local function surfing(world)
    if not (FieldMoves and type(FieldMoves.isSurfing) == "function") then
      return false
    end
    local ok, yes = pcall(FieldMoves.isSurfing, world.playerState)
    return ok and yes or false
  end

  -- The fishing flag.  Set on the roll, claimed by the next battle to start,
  -- and cleared either way -- so a cast that hooks nothing, or one the player
  -- walks away from, cannot colour a battle they walk into afterwards.
  local PENDING_FISH = "__gen1ArenaFished"

  local rollFishing = World.rollFishing
  if type(rollFishing) == "function" then
    World.rollFishing = function(self, ...)
      local outcome, wild = rollFishing(self, ...)
      rawset(self, PENDING_FISH, outcome == "battle")
      return outcome, wild
    end
  end

  -- Whether the world rolled this encounter itself, rather than a script or a
  -- roamer handing it one.  `tryWildEncounter` is Gold's roll, and it is the
  -- only caller that means "you walked into this".
  local PENDING_ROLL = "__gen1ArenaRolled"

  local tryWild = World.tryWildEncounter
  if type(tryWild) == "function" then
    World.tryWildEncounter = function(self, ...)
      rawset(self, PENDING_ROLL, true)
      local ok, a, b = pcall(tryWild, self, ...)
      rawset(self, PENDING_ROLL, nil)
      if not ok then error(a, 0) end
      return a, b
    end
  end

  local startBattle = World.startBattle
  if type(startBattle) ~= "function" then
    mod.log:warn("src.world.gen2.World has no startBattle -- every battle "
      .. "will read as a plain wild one")
    return
  end

  World.startBattle = function(self, opts, ...)
    rawset(self, ARENA_ENCOUNTER, {
      fished = rawget(self, PENDING_FISH) == true,
      surfing = surfing(self),
      -- A trainer battle is never "rolled", and never asks.
      rolled = rawget(self, PENDING_ROLL) == true,
    })
    rawset(self, PENDING_FISH, nil)
    return startBattle(self, opts, ...)
  end
end

-- ------------------------------------------------------- the patch, on Gold
--
-- Simpler than Red's by a long way, and worth saying why rather than leaving
-- the asymmetry looking like an oversight.
--
-- Red's field is a `love.graphics.rectangle` fill buried inside a draw that
-- may or may not be going to a canvas the zone pass will re-shade, so this
-- mod shims `rectangle` itself, matches the fill by its exact geometry, and
-- has two arms for where the paint has to land.  Gold's field is a PALETTE
-- FILL of the whole surface, and there are exactly three of them:
--
--     Chrome.clear()                        -- BattleState:drawPanel
--     Chrome.paletteFill(0,0,304,144)       -- WideBattle.drawSurface
--     Chrome.paletteFill(0,0,160,144)       -- BattleAnimView:fillBackground
--
-- all three of which are `Chrome.paletteFill` at the origin, so one shim on
-- that one function is the whole seam.  Gold's colour is already in the
-- picture too, so there is no shade pass to dodge and no second canvas to
-- choose between.
--
-- ------- and the field is painted BEFORE the scene, not instead of the fill
--
-- This is the part that changed in 0.32.32, and it is the answer to
-- Gen1NightlyIndex#2 -- *"Battle background is tied to the pokemon sprite, so
-- any attack moves the whole background"*.
--
-- An attack does not move the background on hardware.  It moves the BG
-- SCROLL: `BattleAnimView:present` bakes the whole panel into a canvas and
-- blits it back one scanline at a time at each row's own SCX, which is what
-- a shake, a wobble and the intro's sliding bands all are.  On the cart the
-- field inside that canvas is flat white, so a scrolled scanline of it is
-- indistinguishable from an unscrolled one and nothing appears to move.  Put
-- a photograph in the same canvas and every one of those effects drags the
-- photograph across the screen.
--
-- So the field is not painted inside the panel at all any more.  It goes down
-- FIRST, on the surface the scene composites onto, and the panel above it is
-- left transparent where the fill would have been -- the bake canvas is
-- cleared to transparent already (`BattleAnimView:bake`), so the shaken rows
-- carry the mons, the HUD and the boxes and nothing else, and the picture
-- underneath them stays where it is.
--
-- `drawScene` is the one place that works for both layouts: `draw`,
-- `drawWidescreen` and `WideBattle.draw` all reach the scene through it, each
-- having already set up its own transform, and the overlay hook is raised at
-- the end of it -- so a field painted at the top of `drawScene` is under
-- everything and in the right coordinates whichever way the battle is drawn.
--
-- The one thing the picture gives up by leaving the bake is the per-effect
-- rBGP byte, which is how a move's white flash reaches the background.  The
-- fade at the END of a battle is reproduced instead, because it is long
-- enough to notice: `exitFadeBgp` is read at paint time and turned into a
-- veil with the engine's own approximation of a palette byte's brightness
-- (`BattleAnimView.palVeil`, which exists for the shaderless path and says
-- exactly this).  A one-frame attack flash does not reach the picture, and
-- that is the trade: a still background that does not flash, against one that
-- flashes and slides.
local function installGen2()
  local okChrome, Chrome = pcall(require, "src.ui.gen2.Chrome")
  if not (okChrome and type(Chrome) == "table"
          and type(Chrome.paletteFill) == "function") then
    mod.log:warn("no src.ui.gen2.Chrome to patch -- backdrops will not appear")
    return
  end

  local baseScene = BattleState.drawScene
  if type(baseScene) ~= "function" then
    mod.log:warn("src.ui.gen2.BattleState has no drawScene -- backdrops will "
      .. "not appear")
    return
  end

  -- The engine's own approximation of what a DMG palette byte does to the
  -- brightness of a whole screen: +1 solid black, -1 solid white, 0 nothing.
  -- Borrowed rather than re-derived -- it is the same question the shaderless
  -- animation path asks, and a second answer here would drift from it.
  local palVeil
  do
    local okView, BattleAnimView = pcall(require, "src.ui.gen2.BattleAnimView")
    if okView and type(BattleAnimView) == "table"
        and type(BattleAnimView.palVeil) == "function" then
      palVeil = BattleAnimView.palVeil
    end
  end

  local function veilOver(self)
    if not palVeil then return end
    local okGbc, GbcPalette = pcall(require, "src.render.GbcPalette")
    if not (okGbc and type(GbcPalette) == "table") then return end
    local byte
    if type(self.exitFadeBgp) == "function" then
      local okByte, found = pcall(self.exitFadeBgp, self)
      if okByte then byte = found end
    end
    byte = byte or GbcPalette.bgp
    if not byte then return end
    local okVeil, veil = pcall(palVeil, byte)
    if not (okVeil and type(veil) == "number") or veil == 0 then return end
    local shade = veil > 0 and 0 or 1
    local r, g, b, a = love.graphics.getColor()
    love.graphics.setColor(shade, shade, shade, math.min(1, math.abs(veil)))
    realRectangle("fill", 0, 0, pendingW, pendingH)
    love.graphics.setColor(r, g, b, a)
  end

  -- The three whole-surface fills, and only those.  A partial fill is a real
  -- piece of chrome -- the START menu's own block, a text box's arrow cell --
  -- and swallowing one would put a hole in it.
  local realFill = Chrome.paletteFill

  Chrome.paletteFill = function(px, py, pw, ph, ...)
    if active and consumed and px == 0 and py == 0
       and (pw or 0) >= Chrome.SCREEN_W * 8
       and (ph or 0) >= Chrome.SCREEN_H * 8 then
      return
    end
    return realFill(px, py, pw, ph, ...)
  end

  -- ------- WHAT A BACKDROP TAKES AWAY, AND HAS TO PUT BACK
  --
  -- Gold's battle screen is drawn against PAPER.  `drawPanel` opens with
  -- `Chrome.clear()`, and everything after it -- the HUDs, the pics, the
  -- boxes -- is drawn in the knowledge that whatever it does not paint is
  -- white.  Two of those things stop being true the moment a picture is
  -- there instead, and both were reported as soon as anyone played a battle
  -- on Gold:
  --
  --   * the HUD arrives in WHITE BLOCKS.  Every string paints its own paper
  --     cell (`Chrome.printThrough` fills `width x 8` with the palette's
  --     colour 0 before it draws a glyph, because a tilemap cell is opaque),
  --     and the HP and exp bars are 2bpp sheets written OPAQUE, colour 0 and
  --     all (RomExtractorGen2:extractMenuGfx -- "the bar's rule is shade 3
  --     while its fill is shade 1/2"), so the bar cells are a white slab with
  --     a bar drawn on it.  Neither is a dark-mode bug and neither is right
  --     in LIGHT; it is the tilemap showing.
  --   * the pics have holes in them.  See picPaperImage above.
  --
  -- ------- and the answer is to take the paper away, not to add more
  --
  -- The first shipped fix put a PLATE behind each HUD block -- one rectangle
  -- through the box palette, so the ragged cells became one clean one.  That
  -- was the wrong instinct and it was rejected on sight: "there shouldn't be
  -- the big black or white box behind all that stuff.  Look gen 1 looks much
  -- cleaner."  Which is exactly right, and the reason Red looks cleaner is
  -- that Red's HUD has no paper at all -- `Font.draw` puts black glyphs on
  -- transparent straight onto whatever is behind them.
  --
  -- So Gold's HUD is given the same nothing, with the engine's own switches:
  --
  --   the text   `Chrome.printThrough` draws its glyphs from a page that is
  --              already ink-on-transparent, so the block is ONLY that paper
  --              rect.  It is swallowed for the length of a HUD draw and the
  --              glyphs land on the picture, exactly as Red's do.
  --   the tiles  `GbcPalette` already has a shader for "colour 0 is
  --              transparent" -- the hardware OBJ-behind-BG rule, keyedShader
  --              -- so the HUD's tiles are bound through THAT instead.  The
  --              bar keeps its two hues and its black rule and loses the slab
  --              around it; the empty half of the bar shows the picture, the
  --              way the empty half of a bar on white paper shows the paper.
  --
  -- Nothing is repainted, reordered or re-placed: the HUD is still the
  -- cart's, drawn by the cart, in the cart's own order and its own colours.
  -- The only thing taken away is the white the cart was entitled to assume.
  --
  -- And it is taken away ONLY while a backdrop is up.  On a battle with no
  -- backdrop the field is still Gold's white fill and the paper is invisible
  -- against it, so nothing is touched and the screen is the cart's exactly.
  local keying = false

  -- ------- and the HUD does NOT take the theme
  --
  -- The first cut of this drew the HUD through the LIVE box palette, so under
  -- UI THEME > DARK the names, the levels, the HP numbers and the border came
  -- out WHITE.  Reported immediately: *"the stuff over the arena shouldn't
  -- turn to white font when dark mode is on.  That stuff should stay the same
  -- so it doesn't make it hard to read."*  Which is the right call and the
  -- rule is worth naming, because it decides every case like it:
  --
  --   A THEME IS FOR BOXES.  Dark ink on dark paper is the problem a theme
  --   exists to solve, and it solves it by owning both -- so the bottom
  --   strip, the YES/NO box and the four command buttons all go dark
  --   together and stay legible.  The HUD over a backdrop has no paper at
  --   all: it is ink on a PHOTOGRAPH, which the theme does not own and
  --   cannot reason about.  Flipping that ink to white is not theming it,
  --   it is guessing at the picture -- and half the backdrops in this mod
  --   are bright.
  --
  -- Red settles it the same way and always has: its battle HUD is black
  -- whatever else the theme is doing, because `Font.draw` is black.  So while
  -- a backdrop is up, the HUD is drawn through the CART's own four numbers --
  -- white paper (swallowed anyway) and black ink -- and the theme reaches the
  -- boxes and stops there.
  --
  -- `gen1wildUnthemed` is how that survives the OTHER half of the suite.
  -- UI THEME reaches a page that prints through its own palette by
  -- substituting the paper and the ink into it (runtime/theme2.lua), and a
  -- battle over a backdrop is exactly the shape it looks for: a palette that
  -- is not the box palette, on a page the theme has claimed.  Without the
  -- mark, whichever of the two wraps ended up outermost would decide, and the
  -- HUD would go white again on the frames the theme won.  With it, the
  -- answer does not depend on load order.
  local CART_PALETTE = {
    { 255, 255, 255 }, { 255, 255, 255 }, { 255, 255, 255 }, { 0, 0, 0 },
    gen1wildUnthemed = true,
  }

  -- The HUD BORDER is the one part drawn with no palette at all: `placeBorder`
  -- calls `drawTile` without one, so its 1bpp black-on-transparent tiles come
  -- out flat black.  That is already the ink this wants, and it is given one
  -- explicitly rather than left to the default so it cannot drift from the
  -- text beside it.
  local function hudInk() return CART_PALETTE[4] end

  -- The two HUD draws.  Wrapped rather than switched from `drawPanel`
  -- because the window has to close over the HUD and nothing else: the pics
  -- are drawn between them (drawHud is enemy HUD, pics, player HUD) and a pic
  -- keyed to transparent would lose its own colour 0 -- which is the hole
  -- picPaperImage just filled.
  local function unpapered(name)
    local base = BattleState[name]
    if type(base) ~= "function" then
      mod.log:warn("src.ui.gen2.BattleState has no %s; that HUD keeps its "
        .. "white blocks over a backdrop", name)
      return
    end
    BattleState[name] = function(self, ...)
      if not (active and consumed
              and mod.options:get("hud_clear") ~= false) then
        return base(self, ...)
      end
      keying = true
      local ok, err = pcall(base, self, ...)
      keying = false
      if not ok then error(err, 0) end
    end
  end

  unpapered("drawEnemyHud")
  unpapered("drawPlayerHud")

  -- ------- CLEAR BOXES: the boxes' own paper, see-through
  --
  -- "Consider adding option to enable the white background for text/UI in a
  -- transparent mode -- full white can be a bit aggressive on the colored
  -- battle background ... a menu option that switches between 0-100%
  -- transparency with steps of 10%."
  --
  -- CLEAR HUD took the paper away from the HUD outright, because the HUD has
  -- no box and its paper was only ever the tilemap showing.  The bottom strip
  -- IS a box -- the message box, the command and move menus, the YES/NO --
  -- and a box with no paper at all is ink on a photograph, which is legible on
  -- some backdrops and not on others.  So this is a dial rather than a switch:
  -- the box keeps its border, its ink and its paper, and the paper is laid at
  -- the strength the player picks.
  --
  -- Every box Gold draws goes through `Chrome.paletteBox`, and the paper is
  -- the one `rectangle("fill")` in it; the palette shader multiplies by the
  -- draw colour (`vec4(mapped, px.a) * tint`), so an alpha on that fill
  -- survives the remap with the theme's own colour.  The paper cell every
  -- string and every cursor paints under itself is dropped outright while a
  -- box is see-through, because the box under it is already its paper and a
  -- second translucent layer would print a band behind every line.
  --
  -- Only while a backdrop is up, like everything else in this arm: on Gold's
  -- own white field there is nothing behind a box to see.
  --
  -- And only the BOTTOM STRIP -- the message box and the command and move
  -- menus, every one of which sits on the field and nothing else.  Gold also
  -- draws boxes OVER the HUD and the pics: the move's type and PP over the
  -- player's back (box 0,8), the YES/NO over the player's HUD (box 14,7), the
  -- level-up stats down the right (textbox 9,0).  On the cart each of those
  -- hides what is under it, and made see-through they printed their text
  -- across the HUD numbers and the mon.  They keep their paper.
  --
  -- The strip's boxes NEST: the command menu (8,12) and the move list (4,12)
  -- are drawn inside the full-width message box (0,12).  Paper laid twice is
  -- twice as opaque, so a strip read 50% on the left and 75% on the right.
  -- But the inner box's paper is also what HIDES the outer one's text: the
  -- menu opens over a message that is still up ("the tail of a long name is
  -- simply covered", drawBottom), and a menu with no paper of its own let
  -- the tail print through FIGHT and PKMN at full strength.  So a box inside
  -- one already cleared this frame first puts back what was under the panel
  -- there -- the backdrop, clipped to the inner box, see `repaintUnder` --
  -- and then lays its one layer.  The same goes for a string on a cleared
  -- box's BORDER, which on the cart replaces the border tile: the continue
  -- arrow at (18,17).  Rects are kept in tiles and emptied at the top of
  -- every battle draw.
  local STRIP_TOP = 12
  local cleared = {}
  -- Where this frame's field went down, for `repaintUnder`: the surface it
  -- was painted on and its corners in that surface's pixels.  Filled in by
  -- drawScene, one table for the life of the session.
  local sceneAt = { live = false }

  local function boxAlpha()
    if not (active and consumed) then return nil end
    local clear = tonumber(mod.options:get("box_clear")) or 0
    if clear <= 0 then return nil end
    return math.max(0, 1 - math.min(100, clear) / 100)
  end

  local function insideCleared(x1, y1, x2, y2)
    for _, r in ipairs(cleared) do
      if x1 >= r[1] and y1 >= r[2] and x2 <= r[3] and y2 <= r[4] then
        return true
      end
    end
    return false
  end

  -- Where a paper rect, in tiles, sits among this frame's see-through boxes:
  -- nil in none of them, "border" if it touches the frame of one it is in,
  -- "inside" otherwise.
  local function clearedCell(x1, y1, x2, y2)
    local where = nil
    for _, r in ipairs(cleared) do
      if x1 >= r[1] and y1 >= r[2] and x2 <= r[3] and y2 <= r[4] then
        if x1 == r[1] or y1 == r[2] or x2 == r[3] or y2 == r[4] then
          return "border"
        end
        where = "inside"
      end
    end
    return where
  end

  -- Put back, inside a rect in the current transform, what was under the
  -- panel there before the panel was drawn: the backdrop and its veil.  True
  -- when it could.
  --
  -- The field went down in drawScene's transform, and the panel is not
  -- always drawn in that one -- WideBattle draws the strip under a translate
  -- of its own -- so the rect is taken to the surface's pixels as a scissor
  -- and the field is painted again where drawScene painted it.  Under an
  -- animation the panel is baked into a canvas of its own and laid over the
  -- surface (BattleAnimView:bake), so the backdrop is already underneath and
  -- the rect is cleared back to nothing instead.  Only the part of the rect
  -- over the field is put back: WideBattle's docked strip can hang below the
  -- field -- by 18 rows on a 16:9 screen, 28 on a 16:10 one -- onto the
  -- playfield's own opaque paper, and there one more layer of paper over
  -- paper changes nothing.
  local warnedRepaint = false
  local function repaintUnder(x, y, w, h)
    local G = love.graphics
    local at = sceneAt
    if not (at.live and G.transformPoint and G.intersectScissor and G.push
            and G.pop and G.origin and G.translate and G.scale) then
      return false
    end
    if not (w > 0 and h > 0) then return true end
    local paint
    if G.getCanvas() ~= at.canvas then
      paint = function()
        G.setShader()
        G.setBlendMode("replace")
        G.setColor(0, 0, 0, 0)
        realRectangle("fill", x, y, w, h)
      end
    else
      local ax, ay = G.transformPoint(x, y)
      local bx, by = G.transformPoint(x + w, y + h)
      local left = math.max(math.min(ax, bx), at.left)
      local right = math.min(math.max(ax, bx), at.right)
      local top = math.max(math.min(ay, by), at.top)
      local bottom = math.min(math.max(ay, by), at.bottom)
      if right <= left or bottom <= top then return true end
      -- Rounded the way a fill's edges are: a pixel is in when its centre is.
      local sx, sy = math.floor(left + 0.5), math.floor(top + 0.5)
      local sw = math.floor(right + 0.5) - sx
      local sh = math.floor(bottom + 0.5) - sy
      if sw <= 0 or sh <= 0 then return true end
      paint = function()
        G.intersectScissor(sx, sy, sw, sh)
        G.origin()
        G.translate(at.left, at.top)
        G.scale(at.sx, at.sy)
        paintField()
        veilOver(at.scene)
      end
    end
    -- "all": the scissor, the transform, the shader, the blend mode and the
    -- colour all come back, and they come back even if the paint raises.
    G.push("all")
    local ok, err = pcall(paint)
    G.pop()
    if not ok then
      if not warnedRepaint then
        warnedRepaint = true
        mod.log:warn("CLEAR BOXES could not repaint under a box: %s",
          tostring(err))
      end
      return false
    end
    return true
  end

  -- `base` with every rectangle("fill") in it -- a box's paper, a string's
  -- cell, a cursor's cell -- laid at `alpha`.  `pick`, when given, decides
  -- each one first from its rect: "as is" leaves it alone, "drop" swallows
  -- it, and "repaint" puts back what is under it before it is laid.
  local function throughFills(alpha, pick, base, ...)
    local realRect = love.graphics.rectangle
    love.graphics.rectangle = function(mode, x, y, w, h, ...)
      if mode ~= "fill" then return realRect(mode, x, y, w, h, ...) end
      local how = pick and pick(x, y, w, h)
      if how == "as is" then return realRect(mode, x, y, w, h, ...) end
      if how == "drop" then return end
      if how == "repaint" then repaintUnder(x, y, w, h) end
      if alpha <= 0 then return end
      local r, g, b, a = love.graphics.getColor()
      love.graphics.setColor(r, g, b, (a or 1) * alpha)
      realRect(mode, x, y, w, h, ...)
      love.graphics.setColor(r, g, b, a)
    end
    local ok, result = pcall(base, ...)
    love.graphics.rectangle = realRect
    if not ok then error(result, 0) end
    return result
  end

  local function repaint() return "repaint" end

  -- A string's or a cursor's own cell, by where it lands: outside every
  -- see-through box it is the cart's; inside one, the box under it is
  -- already its paper and it goes; on a border it stands in for the border
  -- tile, so the border is taken out from under it and the cell is laid at
  -- the box's strength.
  local function cellPick(x, y, w, h)
    x, y, w, h = tonumber(x), tonumber(y), tonumber(w), tonumber(h)
    if not (x and y and w and h and w > 0 and h > 0) then return "as is" end
    local where = clearedCell(math.floor(x / 8), math.floor(y / 8),
      math.ceil((x + w) / 8) - 1, math.ceil((y + h) / 8) - 1)
    if where == "inside" then return "drop" end
    if where == "border" then return "repaint" end
    return "as is"
  end

  local basePaletteBox = Chrome.paletteBox
  if type(basePaletteBox) == "function" then
    Chrome.paletteBox = function(tx, ty, tw, th, ...)
      local alpha = boxAlpha()
      tx, ty, tw, th = tonumber(tx), tonumber(ty), tonumber(tw), tonumber(th)
      if not (alpha and tx and ty and tw and th) or ty < STRIP_TOP then
        return basePaletteBox(tx, ty, tw, th, ...)
      end
      local x2, y2 = tx + tw - 1, ty + th - 1
      local nested = insideCleared(tx, ty, x2, y2)
      cleared[#cleared + 1] = { tx, ty, x2, y2 }
      return throughFills(alpha, nested and repaint or nil, basePaletteBox,
        tx, ty, tw, th, ...)
    end
  else
    mod.log:warn("src.ui.gen2.Chrome has no paletteBox; CLEAR BOXES has "
      .. "nothing to reach")
  end

  -- A cell's own paper goes only where a see-through box is already its
  -- paper.  A string on the HUD, or in a box that kept its paper, keeps its
  -- cell -- which is what CLEAR HUD = OFF asks for.  See `cellPick`.
  local baseCursor = Chrome.cursorThrough
  if type(baseCursor) == "function" then
    Chrome.cursorThrough = function(tx, ty, ...)
      local alpha = boxAlpha()
      if keying or not alpha or #cleared == 0 then
        return baseCursor(tx, ty, ...)
      end
      return throughFills(alpha, cellPick, baseCursor, tx, ty, ...)
    end
  end

  -- ------- the text's paper cell
  --
  -- Swallowed by shimming the fill for the length of the call rather than by
  -- reimplementing the two print functions: the glyph loop, the TTF arm, the
  -- rBGP fold and the invert reversal are all Chrome's, they are all still
  -- wanted, and a second copy of them here would be wrong the first time any
  -- of it moved.  `love.graphics.rectangle` is captured per call for the same
  -- reason the pic shim captures `draw` per call -- another mod may have
  -- wrapped it since install, and restoring a snapshot taken before it would
  -- take that mod's wrapper off for good.
  for _, name in ipairs({ "printThrough", "printRightThrough" }) do
    local base = Chrome[name]
    if type(base) == "function" then
      -- Both signatures put the palette fourth (`text, tx, ty, palette` and
      -- `text, txEnd, ty, palette`), so one substitution serves both: the
      -- cart's own numbers in place of the themed ones, for the reason under
      -- CART_PALETTE.
      Chrome[name] = function(text, a, b, palette, ...)
        if not keying then
          -- CLEAR BOXES: inside a see-through box the string's own paper
          -- cell goes, its ink is the box's; on the box's border the cell
          -- stands in for the border tile.  Sorted by the cell the string
          -- actually paints, which a printRightThrough's `a` is one past the
          -- end of.  See `cellPick`.
          local alpha = boxAlpha()
          if alpha and #cleared > 0 then
            return throughFills(alpha, cellPick, base, text, a, b, palette,
              ...)
          end
          return base(text, a, b, palette, ...)
        end
        local realRect = love.graphics.rectangle
        love.graphics.rectangle = function() end
        local ok, width = pcall(base, text, a, b, CART_PALETTE, ...)
        love.graphics.rectangle = realRect
        if not ok then error(width, 0) end
        return width
      end
    else
      mod.log:warn("src.ui.gen2.Chrome has no %s; the HUD text keeps its "
        .. "white cells over a backdrop", name)
    end
  end

  -- ------- the tiles' colour 0
  --
  -- `GbcPalette.use` rather than the call sites: BattleHud draws every tile
  -- it lays through `GbcPalette.with`, and `drawExpBarEnd` -- which does not
  -- go through `drawTile` at all -- through the same.  One substitution
  -- covers the bar cells, the end cap, the "HP:" badge, the exp bar, the
  -- caught mark, the party-icon corner and the ball rows.
  --
  -- The balls and the end cap were written transparent already (they are OBJ
  -- sheets), so for those this is the shader they were drawn through anyway.
  local okGbc, GbcPalette = pcall(require, "src.render.GbcPalette")
  if okGbc and type(GbcPalette) == "table"
      and type(GbcPalette.use) == "function"
      and type(GbcPalette.useKeyed) == "function" then
    local realUse = GbcPalette.use
    GbcPalette.use = function(colors, ...)
      if keying then return GbcPalette.useKeyed(colors, ...) end
      return realUse(colors, ...)
    end
  else
    mod.log:warn("no src.render.GbcPalette keyed shader; the HP and exp bars "
      .. "keep their white slab over a backdrop")
  end

  local okHud, BattleHud = pcall(require, "src.ui.gen2.BattleHud")
  if okHud and type(BattleHud) == "table"
      and type(BattleHud.drawTile) == "function" then
    local baseTile = BattleHud.drawTile
    BattleHud.drawTile = function(self, key, firstTile, tile, tx, ty, colors,
                                  mirror, ...)
      if colors == nil and keying then
        local ink = hudInk()
        -- Colours 0 to 2 are never drawn: the sheet is 1bpp, so its only two
        -- shades are 0 (keyed away) and 3.
        if ink then colors = { ink, ink, ink, ink } end
      end
      return baseTile(self, key, firstTile, tile, tx, ty, colors, mirror, ...)
    end
  else
    mod.log:warn("no src.ui.gen2.BattleHud; the HUD border stays flat black "
      .. "under UI THEME")
  end

  -- ------- paper under the pics
  --
  -- The placement is the ENGINE's, read off the blit rather than re-derived:
  -- `drawPic` works out the box, the centring, the ground line, the resize
  -- square and the slide, and a second copy of that arithmetic here would be
  -- wrong the first time any of it moved.  So `love.graphics.draw` is shimmed
  -- for the length of one `drawPic` call and every image it lays is preceded
  -- by its own paper, at the same coordinates, the same quad and the same
  -- scale -- which covers the plain blit, the faint sink's crop, a Crystal
  -- animation frame and the substitute doll without knowing which one it is
  -- looking at.
  local basePic = BattleState.drawPic
  if type(basePic) == "function" then
    BattleState.drawPic = function(self, mon, back, ...)
      if not (active and consumed and mod.options:get("pic_paper") ~= false) then
        return basePic(self, mon, back, ...)
      end
      -- ------- who may be cut
      --
      -- TRAINERS ONLY.  The report this feature came back for was "trainers
      -- still have white squares behind them", and a trainer's class pic is
      -- the one battle picture that is a figure standing in a white field and
      -- nothing else.
      --
      -- A MON's pic is not.  Crystal animates it -- the frames come out of a
      -- sheet, the substitute doll and the faint slide's crop come through
      -- quads of their own -- and every one of those is the same texture seen
      -- through a different window.  Cutting any of it means the animation is
      -- no longer the cart's, and "they don't play their animation every time
      -- you click on them" is what that costs.  A mon over a backdrop is
      -- already answered by MON PAPER, which paints and never replaces.
      --
      -- Read off the same two flags `BattleState:drawPic` itself branches on
      -- for the trainer boxes, rather than guessed at from the image.
      local trainerPic = (back and self.showPlayerTrainer)
        or ((not back) and self.showEnemyTrainer)
      -- Captured per call, not at install: another mod may have wrapped the
      -- draw since, and restoring a snapshot taken before it would take that
      -- mod's wrapper off for good.
      local realDraw = love.graphics.draw
      local shim
      shim = function(image, first, ...)
        -- Shaping a pic READS it, and reading it draws it to a scratch canvas
        -- -- through this very function.  The shim stands down for the length
        -- of that so the readback is the engine's own draw and not a recursion.
        love.graphics.draw = realDraw
        -- The cart's own pics come first: they have no transparency at all, so
        -- there is no hole for the paper to fill and the whole square is the
        -- thing to deal with.  A cut-out is the SAME image with the space
        -- around the figure taken to alpha 0, so it goes through the engine's
        -- own remap exactly as the original did.
        --
        -- 0.32.62 shipped this on and it broke the one thing it needed to
        -- work with -- a battle over a BACKDROP: "on iOS, the image gets
        -- flipped, on android it just crashes".  Only over a backdrop,
        -- because that is the only time this arm runs at all, which is why
        -- exactly one mod appeared to be at fault.  0.32.65 switched it off.
        --
        -- The cause was never the cut-out.  It was building one HERE: a
        -- readback binds a scratch canvas and `newImage` makes a whole new
        -- texture, both inside the draw with the battle's canvas bound and
        -- the frame half-painted.  A mid-pass render-target switch is what a
        -- GLES driver refuses, and a readback that disagrees about
        -- orientation is the sprite upside down rather than a misplaced hole.
        -- `picPaperImage` did the same readback but bailed before `newImage`
        -- for any pic with no holes, which is every cart pic, so it almost
        -- never reached the texture and the difference never showed.
        --
        -- `cutoutFor` is now a CACHE READ.  A pic it has not seen is
        -- remembered as wanted and the original is drawn this frame; the
        -- build happens on `core.update`, between frames, with nothing bound.
        -- So the first frame a trainer appears on is the cart's own square
        -- and every frame after it is the cut-out -- and no texture is ever
        -- made inside a draw.
        -- A QUAD IS NOT A PICTURE IN A SQUARE.
        --
        -- The engine draws through one for exactly three things -- a Crystal
        -- animation frame out of a sheet, the substitute doll, and the faint
        -- slide's crop -- and cutting the sheet those come out of stopped the
        -- animation playing.  None of them is a lone figure standing in a
        -- field: a sheet is a strip of frames whose "field" runs between them,
        -- and the frame the quad picks is a window onto it.
        --
        -- So a quad draw is handed straight through, and the paper arm keeps
        -- the case it always had.  The cut is for the plain blit, which is the
        -- one that was ever a square.
        -- A QUAD DRAW IS LEFT ENTIRELY ALONE -- no cut, and no paper either.
        --
        -- Cutting one stopped the animation (0.32.76 answered that half), but
        -- the PAPER arm was still reading the sheet back through a scratch
        -- canvas, mid-draw, the first time it saw one -- the same bind that
        -- flipped and crashed the pics in 0.32.62, done to the very texture
        -- the animation is being drawn out of, on the frame it starts.  "They
        -- still aren't playing their animation every time" is what that costs,
        -- and "every time" is the tell: it is the FIRST sight of a sheet that
        -- pays for the readback, not the later ones.
        --
        -- Nothing is owed here anyway.  A frame out of a sheet, the substitute
        -- doll and the faint slide's crop are all windows onto a texture whose
        -- box already had its paper laid by the plain blit.
        local quad = first ~= nil and type(first) ~= "number"
        if quad then
          love.graphics.draw = shim
          return realDraw(image, first, ...)
        end
        -- Where this picture came from, so the build can read it off the
        -- disk rather than off the GPU.  See `notePicPath`.
        notePicPath(self, image)
        local cut = trainerPic and mod.options:get("pic_cutout") ~= false
          and cutoutFor(image, back) or nil
        -- A cache read too, the same as the cut-out: see `paperFor`.
        local paper = (not cut) and paperFor(image) or nil
        love.graphics.draw = shim
        -- Through whatever the engine has bound for this pic, so the paper is
        -- the mon's own colour 0 -- deliberately NOT the page's paper, which
        -- in a dark game would print black patches through a white mon.
        if paper then realDraw(paper, first, ...) end
        return realDraw(cut or image, first, ...)
      end
      love.graphics.draw = shim
      local ok, err = pcall(basePic, self, mon, back, ...)
      love.graphics.draw = realDraw
      if not ok then error(err, 0) end
    end
  else
    mod.log:warn("src.ui.gen2.BattleState has no drawPic; the pics keep the "
      .. "backdrop showing through them")
  end

  BattleState.drawScene = function(self, bodyFn, ...)
    -- A battle with no sides yet draws "NO BATTLE" on a cleared screen; there
    -- is nothing to put a backdrop behind, and picking one would ask the
    -- world for a map that is halfway through changing.
    local sides = type(self.hasBattleSides) == "function"
      and self:hasBattleSides()
    if not (self and self.battle and sides) then
      self.gen1wildArenaField = nil
      return baseScene(self, bodyFn, ...)
    end
    if mod.options:get("enabled") == false then
      self.gen1wildArenaField = nil
      return baseScene(self, bodyFn, ...)
    end

    -- Gold has a wide layout of its own -- `battleLayout = "wide"`, which
    -- WideBattle draws at 304x144 through this same call -- so the slot is
    -- picked off the layout rather than assumed to be `og`.  The mod has
    -- always shipped both sets of art; the Gold arm just never asked for the
    -- wide one.
    local wide = type(self.wideLayout) == "function" and self:wideLayout()
    local layout = wide and "wide" or "og"
    local width = wide and WIDE_W or OG_W
    local height = wide and WIDE_H or OG_H

    local chosen
    local okPick, problem = pcall(function()
      chosen = pickBackdrop(self, artLayout(layout))
    end)
    if not okPick then
      mod.log:warn("no backdrop this frame: %s", tostring(problem))
    end
    if not chosen then
      -- With BACKDROPS off, or on a battle no slot answered, Gold's own white
      -- field is still there and everything below is the cart's.
      self.gen1wildArenaField = nil
      return baseScene(self, bodyFn, ...)
    end

    active, consumed = true, true
    -- CLEAR BOXES: no box has been cleared on this frame yet.
    for i = #cleared, 1, -1 do cleared[i] = nil end
    pendingImage, pendingW, pendingH = chosen, width, height
    -- TIME OF DAY: the place this battle is in decides whether the clock
    -- reaches the picture at all.  See `daytimeTint`.
    local okTint, tint = pcall(function()
      return daytimeTint(self, tilesetSlot(self))
    end)
    pendingTint = okTint and tint or nil

    -- Down FIRST, on the surface the scene composites onto, so an attack's
    -- scanline scroll moves the panel over it instead of moving it.
    --
    -- Inside the surface.  Every layout but one draws the scene inside its
    -- panel's clip already; a DOCKED battle (see `dockedNow`) clips each of
    -- `drawDocked`'s groups instead and nothing round the scene, so a picture
    -- cover-scaled past the surface -- the 256-wide route art on the 304-wide
    -- one -- ran 13 rows above and below it, onto the paper column the HUD is
    -- docked on.
    local docked = wide and dockedNow(self) or false
    local okPaint, paintProblem = pcall(function()
      local G = love.graphics
      local clipped, cx, cy, cw, ch = false, nil, nil, nil, nil
      if docked and G.transformPoint and G.intersectScissor
         and G.getScissor and G.setScissor then
        -- Rounded the way the engine rounds its own clips (Chrome.clipTo):
        -- a scissor is whole pixels, LÖVE truncates what it is handed, and a
        -- FILL scale puts the surface's edge between two -- truncated, that
        -- is a line of the paper column down the field's right edge.
        local x0, y0 = G.transformPoint(0, 0)
        local x1, y1 = G.transformPoint(width, height)
        cx, cy, cw, ch = G.getScissor()
        G.intersectScissor(math.floor(math.min(x0, x1)),
                           math.floor(math.min(y0, y1)),
                           math.ceil(math.abs(x1 - x0)),
                           math.ceil(math.abs(y1 - y0)))
        clipped = true
      end
      local okIn, problemIn = pcall(function()
        paintField()
        veilOver(self)
      end)
      if clipped then
        if cx then G.setScissor(cx, cy, cw, ch) else G.setScissor() end
      end
      if not okIn then error(problemIn, 0) end
    end)
    if not okPaint then
      mod.log:warn("the field was not painted: %s", tostring(paintProblem))
    end
    -- ...and where it went, for CLEAR BOXES to paint it again under a box
    -- that hides what an earlier box printed.  See `repaintUnder`.
    sceneAt.live = false
    local G = love.graphics
    if okPaint and G.transformPoint then
      local x0, y0 = G.transformPoint(0, 0)
      local x1, y1 = G.transformPoint(width, height)
      if x1 > x0 and y1 > y0 then
        sceneAt.live, sceneAt.scene = true, self
        sceneAt.canvas = G.getCanvas()
        sceneAt.left, sceneAt.top, sceneAt.right, sceneAt.bottom =
          x0, y0, x1, y1
        sceneAt.sx, sceneAt.sy = (x1 - x0) / width, (y1 - y0) / height
      end
    end

    bleedImage, bleedW, bleedH = chosen, width, height
    bleedTint = pendingTint
    -- Where the engine is about to put that surface, asked of the engine
    -- while the live battle is in hand.  See `panelRect`: the letterbox
    -- payload describes a classic panel and this one does not.
    bleedPanel = panelRect(self, width, height)
    bleedWorld = surroundIsWorld(self)
    bleedDocked = docked
    lastPanel = bleedPanel
    -- What UI THEME needs to know about this frame, on the instance rather
    -- than through an export, because it is a fact about ONE battle screen
    -- on ONE frame: is the field a picture, or is it the four numbers the
    -- theme owns?
    --
    -- The theme excludes battles outright, and the reason it gives is exact:
    -- Gold's field IS a whole-screen fill through the box palette, so theming
    -- a battle would paint every field black.  That is true of a battle the
    -- backdrop did not take, and false of one it did -- there the fill never
    -- happens and the field is art, which no palette reaches.  So the boxes
    -- and the bottom strip can go dark while the picture stays a picture.
    self.gen1wildArenaField = true

    local okDraw, err = pcall(baseScene, self, bodyFn, ...)
    active, consumed, pendingImage, pendingTint = false, false, nil, nil
    for i = #cleared, 1, -1 do cleared[i] = nil end
    sceneAt.live, sceneAt.scene, sceneAt.canvas = false, nil, nil
    if not okDraw then error(err, 0) end
  end

  mod.log:info("patched Gold's battle field (og, wide)")
end

local function install()
  if not (ok_bs and BattleState) then return end
  if BattleState.__gen1arena then return end
  BattleState.__gen1arena = true

  if gen2() then
    installGen2()
    installGen2Encounter()
    return
  end

  -- goFishing passes { hooked = true } but newWild only uses it to choose
  -- introText, so the fact is lost by the time we draw. Keep it.
  local newWild = BattleState.newWild
  if newWild then
    BattleState.newWild = function(game, species, level, opts, ...)
      local battle = newWild(game, species, level, opts, ...)
      if battle then battle.kaHooked = opts and opts.hooked or nil end
      return battle
    end
  end

  local classic = BattleState.drawClassic
  if classic then
    BattleState.drawClassic = wrap(classic, OG_W, OG_H, "og")
  end

  -- The paper under the pics.  Wrapped here rather than shimmed inside the
  -- draw because this is the one call both layouts and both sides go through
  -- for a mon that is simply standing there, and it arrives with the battler,
  -- the placement and the scale already resolved -- so the paper lands where
  -- the pic is going to land, at whatever size the engine picked, with no
  -- second copy of backPlacement here to drift out of step with the engine's.
  --
  -- `consumed` gates it: paper is only wanted where a backdrop actually
  -- replaced the field this frame.  With BACKDROPS off, or on a battle no
  -- slot answered, the engine's own white field is still there and there is
  -- nothing to put back.
  local battlerPic = BattleState.drawBattlerPic
  if battlerPic then
    -- Everything after the scale goes through as it came: the engine draws
    -- the enemy as `drawBattlerPic(enemy, dx, dy, s, sx - slide, sy)`, and
    -- the shake and slide in those two are what move a Substitute doll, and
    -- the faint's blob and its clip, with the rest of the screen.  Kept to
    -- four, a doll stood still while the screen shook round it.
    BattleState.drawBattlerPic = function(self, battler, x, y, scale, ...)
      if active and consumed and battler
         and mod.options:get("pic_paper") then
        local ok, err = pcall(function()
          if drawsPlainPic(self, battler) then
            drawPicPaper(self, battler, x, y, scale or 1)
          end
        end)
        if not ok then
          mod.log:warn("the pic paper was not laid: %s", tostring(err))
        end
      end
      return battlerPic(self, battler, x, y, scale, ...)
    end
  end

  if ok_wb and WideBattle and WideBattle.draw then
    local wide = WideBattle.draw
    WideBattle.draw = wrap(wide, WIDE_W, WIDE_H, "wide")
  end
end

-- --------------------------------------------------------------- options

local optionRows = {
  { key = "enabled", type = "toggle", label = "BACKDROPS", default = true },
  { key = "pic_paper", type = "toggle", label = "MON PAPER", default = true },
  -- Cuts the cart's own pics out of their baked white square instead of
  -- letting it show as a box over a backdrop.  OFF until it is built outside
  -- the draw: see the note in the pic shim.  On a host where it works it is
  -- the better picture; on one where it does not it is a crash, and a crash
  -- is not a trade.
  -- Trainers as well as mons -- the report that brought it back was
  -- "trainers still have white squares behind them", and a trainer's class
  -- pic goes through the very same `drawPic`.  On, now that the build is out
  -- of the draw and the crash it caused is gone with it.
  { key = "pic_cutout", type = "toggle", label = "PIC CUTOUT", default = true },
  -- The bars around the battle.  On, the backdrop's own edge is stretched
  -- into them so the picture runs off the screen; off, the picture stops at
  -- the surface and the bars go black -- the engine's own default, and what
  -- UI LETTERBOX says instead when the player has set it.
  --
  -- What OFF used to do was leave them as the paper white the engine gives a
  -- battle, which with a backdrop up is a bright frame around the art and in
  -- a WIDE battle a big white bar above and below it.  That was reported as
  -- the toggle being broken, and it was right: nobody turns this off to ask
  -- for a white frame.  See bleedInto.
  { key = "bleed", type = "toggle", label = "EDGE TO EDGE", default = true },
}

-- Gold only, and the other half of MON PAPER: appended rather than declared
-- above, the same way the DEV rows are, because a row that cannot do anything
-- is worse than a missing one.
--
-- Gold's battle HUD assumes the white field it is drawn on.  Every string
-- paints its own paper cell first (a tilemap cell is opaque), and the HP and
-- exp bars are opaque 2bpp sheets whose colour 0 is a white slab around the
-- bar.  On a white field none of that is visible; over a backdrop the name,
-- the level, the HP numbers and both bars each arrive in a white block.  ON
-- takes the paper away and leaves the glyphs and the bars on the picture,
-- which is what Red's HUD has always looked like.  OFF is the cart's own
-- blocks, in case one of them turns out to be load-bearing.
--
-- Red needs no row: its HUD glyphs are drawn with no paper under them at all,
-- which is why this was never a Gen 1 bug.
if gen2() then
  optionRows[#optionRows + 1] =
    { key = "hud_clear", type = "toggle", label = "CLEAR HUD", default = true }
  -- The clock reaches the picture: a battle outdoors after sunset is fought
  -- against the backdrop as Gold paints the world at night, and in the
  -- morning against its warmer morning.  See `daytimeTint`.  Live: read on
  -- every frame, so it takes no relaunch.
  optionRows[#optionRows + 1] =
    { key = "daytime", type = "toggle", label = "TIME OF DAY", default = true }
  -- How much of the battle's boxes' paper the backdrop shows through: OFF is
  -- the cart's solid boxes, 100% is border and ink on the picture.  Live.
  -- See `boxAlpha`.
  local clearSteps = { { "OFF", 0 } }
  for pct = 10, 100, 10 do clearSteps[#clearSteps + 1] = { pct .. "%", pct } end
  optionRows[#optionRows + 1] = { key = "box_clear", type = "choice",
    label = "CLEAR BOXES", default = 0, choices = clearSteps }
end

if DEV then
  optionRows[#optionRows + 1] =
    { key = "diagnostic", type = "toggle", label = "DIAGNOSTIC", default = false }
  optionRows[#optionRows + 1] =
    { key = "field_test", type = "toggle", label = "FIELD TEST", default = false }
end

mod.options:define(optionRows)

-- Full audit: every map in the game, with the backdrop it resolves to and
-- what kinds of battle it can host.
--
--   G  rolled grass encounters      (data.encounters[map].grass)
--   W  rolled water encounters      (data.encounters[map].water)
--   T  trainer NPCs                 (objects carrying trainerClass)
--   S  static wild encounters       (objects carrying pokemon -- Snorlax,
--                                    the birds, Mewtwo, the Machop)
--
-- Every map is walked, not just the ones with encounters, because a map can
-- host a battle with none of the four marks: the rival in Oak's Lab, Oak in
-- Pallet Town and the Chief in Celadon are script `start_battle` rows with no
-- trainer object behind them. Those maps would be invisible to an
-- encounter-driven audit and are exactly the ones worth checking.
--
-- Script battles need no special handling at draw time -- the script runs
-- while the player is still standing on the map, so game.overworld.map is
-- already right.
local function audit(game)
  local data = game and game.data
  local maps = data and data.maps
  if not maps then
    mod.log:warn("audit: no map data loaded")
    return
  end
  local encounters = data.encounters or {}

  -- Which slots actually have art, resolved once per distinct slot.
  local haveArt = {}
  local function artExists(slot)
    if haveArt[slot] == nil then
      haveArt[slot] = (loadImage("wide", slot) ~= nil)
        or (loadImage("og", slot) ~= nil)
    end
    return haveArt[slot]
  end

  local rows, problems = {}, {}
  for mapId, def in pairs(maps) do
    local enc = encounters[mapId] or {}
    local trainers, statics = 0, 0
    for _, obj in ipairs(def.objects or {}) do
      if obj.trainerClass then trainers = trainers + 1 end
      if obj.pokemon then statics = statics + 1 end
    end
    -- encDef.grass / .water are { rate, slots, buckets } records, NOT arrays.
    -- The first version of this audit tested #enc.grass, which is 0 for a
    -- record, so every map in Kanto reported no wild encounters.
    local function rolls(t)
      return t and (t.rate or 0) > 0 and #(t.slots or {}) > 0
    end
    local marks =
      (rolls(enc.grass) and "G" or "-") ..
      (rolls(enc.water) and "W" or "-") ..
      ((trainers > 0) and "T" or "-") ..
      ((statics > 0) and "S" or "-")

    local slot = slotFor(mapId, def)
    local note = ""
    if not slot then
      -- pickBackdrop falls a building back to `indoor`; the audit has to
      -- model that or it reports (default) for maps that resolve fine.
      local tileset = def.tileset
      if tileset and not NOT_A_BUILDING[tileset] then
        slot = "indoor"
        note = "  <-- unmapped tileset " .. tileset .. ", using indoor fallback"
      else
        note = "  <-- UNMAPPED TILESET " .. tostring(tileset)
      end
    end
    if slot and not artExists(slot) then
      note = "  <-- NO ART FOR SLOT"
    end
    if note ~= "" then problems[#problems + 1] = mapId .. note end

    rows[#rows + 1] = {
      id = mapId,
      tileset = def.tileset or "?",
      marks = marks,
      slot = slot or "(default)",
      note = note,
      battles = (marks ~= "----"),
    }
  end

  table.sort(rows, function(a, b)
    if a.tileset ~= b.tileset then return a.tileset < b.tileset end
    return a.id < b.id
  end)

  -- Logger keeps only the last 200 lines and prints to stdout, which on iOS
  -- is nowhere useful. So the full table goes to a file and the log gets just
  -- the problems, which always fit.
  local encCount = 0
  for _ in pairs(encounters) do encCount = encCount + 1 end

  local out = { ("gen1arena audit -- %d maps, %d encounter tables")
                  :format(#rows, encCount),
                "flags: G=grass W=water T=trainers S=static", "" }
  for _, r in ipairs(rows) do
    out[#out + 1] = ("%-30s %-12s %s -> %s%s")
      :format(r.id, r.tileset, r.marks, r.slot, r.note)
  end
  out[#out + 1] = ""
  out[#out + 1] = ("%d problems"):format(#problems)
  for _, p in ipairs(problems) do out[#out + 1] = "  " .. p end

  local body = table.concat(out, "\n")
  local ok, code, message = mod.storage:writeBytes(game, "audit", body)
  if ok then
    mod.log:info("audit written: mod_storage/<version>/<playthrough>/"
      .. "gen1arena/audit.bin (%d maps, %d problems)", #rows, #problems)
  else
    mod.log:warn("audit file failed (%s: %s) -- dumping problems only",
      tostring(code), tostring(message))
  end

  if #problems == 0 then
    mod.log:info("audit: no unmapped tilesets, no missing art")
  else
    mod.log:warn("audit: %d problems", #problems)
    for _, p in ipairs(problems) do mod.log:warn("  %s", p) end
  end
end

-- The bars, every frame, after the void is cleared and before the playfield
-- is drawn over the middle of it.
-- ------- where a cut-out is actually built
--
-- `core.update` runs before anything is drawn: no canvas is bound, no
-- transform is in effect, and a texture made here is made the way any other
-- asset is.  That is the whole of the fix for the crash 0.32.62 caused --
-- the readback and the `newImage` are the same code, in a different place.
--
-- One per frame, and only while the feature is on: a battle asks for at most
-- two pics and a readback is not free, so draining a queue in one go would be
-- a stutter at exactly the moment the intro is sliding.  Its failure costs a
-- cut-out and nothing else -- the pic that could not be cut is drawn as the
-- cart drew it, square and all.
mod.hooks:wrap("core.update", function(nextLink, game, dt)
  -- TIME OF DAY's shader, compiled between frames the first time there is a
  -- Gold boot to want it; one attempt, and nothing after it either way.
  if daytimeShader == nil and gen2() and mod.options:get("daytime") ~= false then
    pcall(ensureDaytimeShader)
  end
  -- Whatever a draw asked for -- a cut-out, a pic's paper -- up to two per
  -- update: a battle has two sides, and the frame a battle's pics first
  -- appear in queues both, so both have what they asked for by the next
  -- frame rather than the player's a frame after the enemy's.  Not behind
  -- PIC CUTOUT any more, because the paper rides the same queue and is its
  -- own row; a queue nothing asked for costs two table reads.
  local ok, problem = pcall(buildQueuedCutouts)
  if ok and problem then
    local okMore, more = pcall(buildQueuedCutouts)
    if not okMore then ok, problem = false, more end
  end
  if not ok then
    mod.log:warn("a pic could not be cut from its square: %s",
                 tostring(problem))
  elseif not problem then
    -- Nothing owed to a pic this frame, so the frame is free for the next
    -- backdrop this map may need.  See `prewarmStep`.
    local okWarm, warmProblem = pcall(prewarmStep, game)
    if not okWarm then
      prewarmJobs = nil
      mod.log:warn("backdrops were not loaded ahead: %s", tostring(warmProblem))
    end
  end
  return nextLink(game, dt)
end)

mod.events:on("map.entered", function()
  -- A new map is the moment to start: see `prewarmStep`.  The jobs are made
  -- on the next update, where the world has finished arriving.
  prewarmJobs = false
end)

-- ------- BATTLE BG = WORLD over a 3D battle
--
-- WORLD keeps the frozen overworld round the battle and dims it, so the
-- battle reads as the foreground: the engine paints 55% black over everything
-- outside the 160x144 panel (Renderer.battleDim, off BattleState:bgMode).
-- Under a voxel mod's staged battle there is no overworld round the panel.
-- The scene runs to the edges of the window, HUD and all, and that veil lands
-- on it as a dark bar down each side.  Reported as "keep getting these black
-- bars", with a photo of exactly that.
--
-- The forks know WORLD cannot work with a 3D battle and put the setting back
-- to WHITE, but only from their own menu, load and update hooks, so a battle
-- can still be drawn with it on.  This hook runs inside the frame, after the
-- engine has decided to dim and before it paints, which makes it the one
-- place the answer is always right -- and it leaves the setting alone.
--
-- Asked of the frame, not of a mod list: a battle on the stack is presenting
-- a 3D shot, and that shot's canvas is what replaced the world on THIS frame.
-- A voxel overworld behind a flat battle is a real surround and keeps its dim.
-- Zero rather than nil, because the engine reads non-nil as "a world-backed
-- battle" elsewhere.
local function liftDimOffScene()
  if not (ok_rend and type(Renderer) == "table") then return false end
  local override = Renderer.worldOverride
  if override == nil or (tonumber(Renderer.battleDim) or 0) <= 0 then
    return false
  end
  local okGame, Game = pcall(require, "src.core.Game")
  local stack = okGame and type(Game) == "table" and Game.stack
  local states = type(stack) == "table" and stack.states or nil
  for i = #(states or {}), 1, -1 do
    local state = states[i]
    local shot = type(state) == "table" and rawget(state, "dramaticShapeShot")
    if type(shot) == "table" and shot.canvas == override then
      Renderer.battleDim = 0
      return true
    end
  end
  return false
end

mod.exports.arenaLiftDim = liftDimOffScene

mod.hooks:wrap("render.letterbox", function(nextLink, view)
  -- Kept for the NEXT frame's `artLayout`; see wantsWideArt.
  if type(view) == "table" then lastView = view end
  pcall(liftDimOffScene)
  local ok, err = pcall(bleedInto, view)
  if not ok then
    bleedImage = nil
    mod.log:warn("the backdrop did not reach the bars: %s", tostring(err))
  end
  return nextLink(view)
end)

mod.events:on("game.ready", function(ev)
  loaded = true
  install()
  if BattleState and BattleState.__gen1arena then
    mod.log:info("patched battle draw (og + wide)")
  else
    mod.log:warn("could not patch BattleState -- backdrops will not appear")
  end
  if devOption("diagnostic") then
    local ok, err = pcall(audit, ev and ev.game)
    if not ok then mod.log:warn("audit failed: %s", tostring(err)) end
  end
end)

return {}
