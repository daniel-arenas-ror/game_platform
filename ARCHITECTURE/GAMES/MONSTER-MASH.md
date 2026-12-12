# CLAUDE.GAME-MONSTER-MASH.md

Monster Mash is an exquisite-corpse drawing relay game for Halloween. See `CLAUDE.md` for shared patterns (Get Ready Countdown, Winner Celebration, shared Reactions, etc.).

## Game Rules

**Core flow:**
1. 3 drawing rounds (heads → bodies → legs)
2. Each player draws on a rotating monster (every player draws on every monster)
3. Each round: artist sees only a thin guide strip (15%) of the previous part (neck/waist)
4. All Done or timer ends the round
5. Reveal phase: TV shows completed monsters one at a time (slide animation, drumroll)
6. TV announces artist names per part + funny auto-generated monster name
7. Phone vote for favorite (can't vote for the monster you started)
8. Points: each vote = 1 point to all 3 artists who drew it

**Scoring:**
- Each vote to a monster = 1 point divided among its 3 artists
- Everyone ties when everyone draws on every monster (3 players = all draw all)
- Winner: most points (host setting can override for celebration)

**Players:** 3–12. **Accent:** green. **Completion:** All 4 phases done, October 26, 2026.

## Key Decisions

- **Format:** Relay (head → body → legs), not teams
- **Scoring:** Vote-based; artists share points; can't vote for your own monster
- **Random theme:** ~30 spooky themes per language, shown to everyone
- **Auto-generated names:** No typing; funny name parts pulled from word lists (both languages)
- **Drawings stored externally:** Own collection to keep `game_state` small
- **Canvas code reused:** From Doodle Dash (`controllers/doodle_dash/drawing.js`)
- **Sounds reused:** From Haunted House (`controllers/haunted_house/common.js`)
- **Drawings hidden during drawing:** TV never shows them live; reveal only at end

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "drawing",         # drawing / revealing / voting / game_over
  round: 1,                  # 1–3
  part: "head",              # head / body / legs
  artist_id: player_id,      # current artist (rotation)
  monster_id: uuid,          # which monster (1–N)
  turn: N,                   # turn number
  draw_end_at: timestamp,    # when drawing must stop
  votes: { player_id => voted_monster_id },
  scores: { player_id => points },
  loop_id: uuid,             # claim ownership
  loop_heartbeat: timestamp
}

# Drawings stored separately in MonsterMash::Drawing collection
# { room_id, game_id, monster_id, part, artists: [id, id, id], image: jpeg }
```

### Streams and Actions

**Channels:**
- `monster_mash_room_CODE` (all players + host)
- `monster_mash_room_CODE_host` (draw/undo/clear — TV only)
- `monster_mash_room_CODE_player_PID` (private state)

**Player actions:**
- `stroke_end(stroke)` — finalize a stroke
- `undo` — remove last stroke
- `clear` — clear canvas
- `done` — mark drawing done
- `vote(monster_id)` — vote for favorite
- `sync` — request full state

**Server broadcasts:**
- `state` — full state to each screen
- `progress` — artist IDs who acted
- `monster` — revealed monster at the end of its reveal phase

### Monster Rotation

Round rotation: `monster = (player_position - round) mod N`

This ensures each player draws on every monster and no player draws twice on the same monster (when N ≥ 3).

### Guide Strip

Bottom 15% of the previous part is shown as a guide, remapped to 0–1 coordinates on the new canvas.

### Drawing Persistence

- Strokes saved with IDs
- `undo` sends stroke ID; `clear` sends `upto` point
- Server keeps `removed_strokes` and `cleared_upto` to prevent late resurrections
- TV redraws from final stroke order on reload

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- `GameServices::MonsterMash` — turn logic, rotation, win detection
- `MonsterMash::Drawing` model — own collection (keeps `game_state` small)
- `config/monster_mash/words.yml` — 30 themes + name parts (English + Spanish)
- 16 tests with shrunk timers

### Phase 2: Channel Loop

- `Games::MonsterMashChannel` — WebSocket management
- Phases: draw (room time, early when all Done) → passing (4s) → draw → passing → draw → reveal (9s, host skip) → vote (40s, early) → results (12s, skip) → game_over + gallery
- `ApplicationCable::ClaimedLoop` — extracted for shared use (Haunted House also uses it)
- 8 channel tests
- Full game tested in 4 headless Chromes (English + Spanish)

### Phase 3: Views & Stimulus

- **`app/views/rooms/games/monster_mash/_index.html.erb`** — game view
- **`app/javascript/controllers/monster_mash_host_controller.js`** — TV view
- **`app/javascript/controllers/monster_mash_player_controller.js`** — phone view
- **`app/javascript/controllers/monster_mash/monster.js`** — drawMonster (stacks 3 canvases for reveal)
- Reuses `doodle_dash/drawing.js` for pen and stroke logic
- Reuses `haunted_house/common.js` for Sounds and countdown
- **`app/views/rooms/games/monster_mash/_edit.html.erb`** — draw time picker
- Locale files: `config/locales/games/monster_mash.{en,es}.yml`
- Spanish name: "Monstruos Mezclados"
- Played full games with real mouse drags in 4 Chromes (en + es)

### Phase 4: Content & Assets

- `db/seeds/games/monster_mash.yml` — name, slug (`monster-mash`), Spanish name ("Monstruos Mezclados"), game page content
- **Accent:** green (`GamePagesHelper::ACCENTS`)
- **Instruction image:** ElevenLabs gpt-image-2, low quality (kids each holding their part)
- **Text-free image:** Yes, so lobby shows steps
- **OG image:** `bin/rails games:og_images ONLY=monster_mash` (fixed `-interline-spacing` inheritance bug here)
- **Game status:** `listed: true` (Halloween game)
- **Position:** 2 for Halloween season (remove after Oct 31)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js` (all 3 artists of winning monster celebrate)
- **Reactions:** Shared reactions button available
- **Loop management:** Uses `ApplicationCable::ClaimedLoop` (shared with Haunted House)
- **Drawing canvas:** Reuses Doodle Dash helpers
- **Sounds:** Reuses Haunted House Web Audio (drumroll, chime)
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Files

- **Service:** `app/services/game_services/monster_mash.rb`
- **Model:** `app/models/monster_mash/drawing.rb`
- **Channel:** `app/channels/games/monster_mash_channel.rb`
- **Views:** `app/views/rooms/games/monster_mash/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/monster_mash_host_controller.js`, `monster_mash_player_controller.js`
- **Shared drawing:** `app/javascript/controllers/monster_mash/monster.js`
- **Config:** `config/monster_mash/words.{en,es}.yml`
- **Seeds:** `db/seeds/games/monster_mash.yml`
- **Tests:** `test/channels/games/monster_mash_channel_test.rb`, etc.
