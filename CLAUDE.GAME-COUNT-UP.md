# CLAUDE.GAME-COUNT-UP.md

Count Up (Conteo Veloz in Spanish) is a concentration race game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. Every player gets the same shuffled grid (3×3 / 4×4 / 5×5)
2. Tap numbers 1→N in order (N = grid size)
3. TV shows a live race with each player's avatar and completion %
4. Wrong tap: 1 second freeze + red flash
5. Round ends when everyone finishes or time runs out
6. New grid each round

**Scoring:**
- Points by finishing order (10, 8, 6, 4, 2, 1 for placement)
- Most points across all rounds wins

**Settings:**
- **Grid:** 3×3 (9) / 4×4 (16) / 5×5 (25, default)
- **Rounds:** 1 / 3 (default) / 5
- **Hard mode:** Found numbers not marked (default: marked)
- **Time per round:** Scaled by grid size (~60s for 5×5)

**Players:** 1–12. **Accent:** fuchsia. **Completion:** All 4 phases done, November 22, 2026. **Status:** `listed: false` (hidden until tried).

## Key Decisions

- **Server checks taps:** Live progress, no faking answers
- **Optimistic tapping:** Phones can tap ahead; server validates in real-time
- **Freeze on wrong:** 1 second freeze prevents spam tapping
- **Race visualization:** TV shows lanes with avatars moving by completion %
- **Hard mode:** Removes marking, increases difficulty

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",         # showing / playing / game_over
  round: 1,
  grid: [ [1, 5, 3], ... ],  # shuffled numbers
  next_number: { player_id => 1 },  # what each player should tap next
  frozen: { player_id => until_time },  # freeze until this time
  scores: { player_id => points },
  time_remaining: seconds
}
```

### Streams

- `count_up_room_CODE` (all players + host)

### Actions

- `tap(number)` — player taps a number on their grid

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, tap validation, scoring
- `ClaimedLoop` for game loop management
- Tests with shrunk timers

### Phase 2: Screens

- **TV:** Lanes for each player showing progress %; results overlay
- **Phones:** Grid of numbers, optimistic tap feedback + server validation
- Settings picker: grid size, rounds, hard mode
- Mid-game joiner: broadcast so TV adds lane

### Phase 3: Polish

- Sounds: tap pitch climbs, wrong buzz, finish run; TV go signal, finisher chime, win tune
- 🔊 toggle for sound
- Taps sent one at a time (prevents ActionCable concurrency reordering)
- Compact lanes for 12 players
- Results stagger animation

### Phase 4: Content & Assets

- `db/seeds/games/count_up.yml` — name, slug (`count-up`), Spanish name ("Conteo Veloz"), game page content
- **Accent:** fuchsia
- **Instruction image:** ElevenLabs gpt-image-2, low quality (640×960)
- **Text-free image:** Yes
- **Game status:** `listed: false` (hidden until tried)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js` (before first round)
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Solo version:** Count Up can be played solo (needs time-based scoring via [[solo-mode]])
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Loop management:** Uses `ClaimedLoop` for game loop

## Files

- **Service:** `app/services/game_services/count_up.rb`
- **Channel:** `app/channels/games/count_up_channel.rb`
- **Views:** `app/views/rooms/games/count_up/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/count_up_host_controller.js`, `count_up_player_controller.js`
- **Sounds:** `app/javascript/controllers/count_up/sounds.js`
- **Seeds:** `db/seeds/games/count_up.yml`
