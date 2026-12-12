# CLAUDE.GAME-HAUNTED-HOUSE.md

Haunted House is a Werewolf-style social deduction game for Halloween. See `CLAUDE.md` for shared patterns (Get Ready Countdown, Winner Celebration, shared Reactions, etc.).

## Game Rules

**Roles:**
- **Ghosts** (1 for 4–7 players, 2 for 8+): They know each other, pick a victim each night
- **Medium**: Checks if one player is a ghost each night, learns the result at once
- **Trick-or-treaters**: Everyone else; tap a "hide in a room" decoy so all phones look busy

**Flow:**
1. Night (30s): Ghosts pick victims privately; Medium checks a player
2. Morning: TV shows who was scared out (if any)
3. Discussion (setting: 1/2/3 min, host can skip)
4. Vote (everyone votes; tie = nobody out)
5. Win condition: All ghosts out → trick-or-treaters win; ghosts ≥ living → ghosts win
6. Eliminated players become spectators (watch, don't vote)

**Game Over:** All roles revealed. Play Again deals new roles (no points leaderboard, team win per game).

**Players:** 4–12 (best 6–12). **Accent:** orange.

## Key Decisions

- **Roles:** Ghosts + Medium (no Priest)
- **Eliminated players are spectators** (they watch but don't vote)
- **Team win per game** — no individual scoring across rounds
- **Spooky sounds on TV only** (no phone sounds, so roles stay hidden)
- **Medium learns at once** when checking a player
- **Game starts with Night 1**

## Technical Details

### Streams and Actions

**Channels:**
- `haunted_house_room_CODE` (all players + host)
- `haunted_house_room_CODE_host` (TV-only state broadcasts)
- `haunted_house_room_CODE_player_PID` (private role info, choices, results)

**Player actions:**
- `ghost_pick(victim_id)` — ghost picks a victim (can change until night ends)
- `medium_check(player_id)` — Medium checks if a player is a ghost
- `hide` — trick-or-treater taps hide (decoy action on all phones)
- `vote(player_id)` — vote to eliminate a player
- `sync` — request full state (e.g., after reconnect)

**Server broadcasts:**
- `state` (per-player stream) — full private state for that player
- `acted` (room stream) — IDs of players who acted, to sync progress

**Loop management:** Loop ID + heartbeat stored in `game_state`. A TV reload won't double the loop, and Play Again stops it.

### Game State Structure

```ruby
game_state = {
  status: "night",           # night / morning / discussion / vote / verdict / game_over
  round: 1,
  roles: { player_id => "ghost" },  # private per player
  victims: { ghost_id => victim_id }, # ghosts' picks (changed until night ends)
  medium_checks: { medium_id => player_id }, # one per night max
  scared: [player_id],       # who was scared out this night
  eliminated: [player_id],   # players out of the game (spectators)
  votes: { player_id => voted_for_id }, # discussion vote
  result: nil,               # vote outcome: eliminated_id or nil
  loop_id: uuid,             # claim ownership
  loop_heartbeat: timestamp,
  scores: { player_id => points } # team score
}
```

### Settings

- **Discussion time:** 1/2/3 minutes (host can skip)
- **Number of ghosts:** auto (1 for 4–7, 2 for 8+) / 1 / 2
- **Medium on/off:** whether the Medium role is in the game
- **Reveal role on elimination:** show/hide role when voted out

### Sounds

All Web Audio (no MP3 files), TV only: `controllers/haunted_house/common.js`
- Night drone
- Scream (when someone is scared)
- Drumroll (before vote result)
- Chime (round transition)

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- `GameServices::HauntedHouse` — role assignment, turn logic, win detection
- `PlayerRemover` hook — re-checks win condition when a player leaves
- `public_state` and `player_state` helpers for role privacy
- 22 tests with shrunk timers

### Phase 2: Channel Loop

- `Games::HauntedHouseChannel` — WebSocket management
- Phases: roles (10s) → night (30s) → morning (7s) → discussion (setting) → vote (30s) → verdict (7s)
- Night/vote end early when all acted
- Each screen gets its own state via private streams (`_host`, `_player_PID`)
- Room stream only carries "acted" IDs for progress
- 9 channel tests

### Phase 3: Views & Stimulus

- **`app/views/rooms/games/haunted_house/_index.html.erb`** — game view
- **`app/javascript/controllers/haunted_house_host_controller.js`** — TV view
- **`app/javascript/controllers/haunted_house_player_controller.js`** — phone view
- **`app/javascript/controllers/haunted_house/common.js`** — shared styles, countdown, Web Audio sounds
- Locale files: `config/locales/games/haunted_house.{en,es}.yml`
- Spanish role names: Fantasma / Médium / Buscadulces (kept gender-neutral on TV)
- Full E2E tested in 5 headless Chromes (English + Spanish)

### Phase 4: Content & Assets

- `db/seeds/games/haunted_house.yml` — name, slug (`haunted-house`), description, Spanish name ("Casa Embrujada"), game page content
- **Accent:** orange (`GamePagesHelper::ACCENTS`)
- **Instruction image:** ElevenLabs gpt-image-2, low quality (36 credits)
- **Text-free image:** Yes (`GamePagesHelper::TEXT_FREE_IMAGES`), so lobby shows steps under it
- **OG image:** `bin/rails games:og_images ONLY=haunted_house`
- **Game status:** `listed: true` (published for Halloween)
- **Position:** 1 for Halloween season (can be removed after Oct 31)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js` (before first night)
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js` (whole winning team celebrates)
- **Reactions:** Shared reactions button available (bottom-right on player phones)
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Languages:** English + Spanish; role names in both languages

## Files

- **Service:** `app/services/game_services/haunted_house.rb`
- **Channel:** `app/channels/games/haunted_house_channel.rb`
- **Views:** `app/views/rooms/games/haunted_house/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/haunted_house_host_controller.js`, `haunted_house_player_controller.js`
- **Shared utilities:** `app/javascript/controllers/haunted_house/common.js`
- **Config:** `config/haunted_house/` (sounds)
- **Seeds:** `db/seeds/games/haunted_house.yml`
- **Tests:** `test/channels/games/haunted_house_channel_test.rb`, etc.
