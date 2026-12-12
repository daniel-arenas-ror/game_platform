# CLAUDE.GAME-DRAW-IMPOSTOR.md

Draw Impostor (Dibujante Impostor in Spanish) is a drawing + deduction game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. Everyone sees the same secret sentence (held-to-view on phones)
2. ONE secret impostor sees only some letters (10%→60% by time elapsed)
3. Everyone draws the sentence on their phone
4. Impostor can peek at ONE other player's drawing once per round (4 seconds)
5. Gallery reveal (TV replays each drawing)
6. Discussion + vote
7. Sole top-voted = accused; caught → players win; wrong vote → chance used

**Scoring:**
- **Team win:** Players vs. Impostor
- **Win conditions:**
  - **Players win:** Catch the impostor (vote them out)
  - **Impostor wins:** Run out of chances without being caught

**Settings:**
- **Chances:** 1 / 2 / 3 (default: 3)
- **Draw time:** 45 / 60 / 90 seconds

**Players:** 4–10 (5 recommended). **Accent:** rose. **Completion:** All 4 phases done, November 24, 2026. **Status:** `listed: false` (hidden until tried).

## Key Decisions

- **Secret sentence:** Everyone draws the same sentence; impostor sees only some letters
- **Same phone layout:** All phones look identical (hold-to-see, decoy peek button)
- **Hidden drawings:** Only revealed after drawing phase ends
- **Peek once per round:** Impostor can spy on one player once each round
- **New sentence each round:** No elimination between rounds
- **Staged verdict:** Timing on TV and phones stays in sync (~6s reveal)
- **Minimum players:** Under 3 → game ends
- **Impostor leaving:** Players win at once

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "drawing",         # drawing / revealing / discussion / vote / verdict / game_over
  round: 1,
  sentence: "a cat on the moon",
  impostor_id: player_id,
  impostor_letters: "a _ a _ _ _ _ _",  # 10%→60% by time
  peeks: [ { peeker: impostor_id, target: player_id, at_round: 1 } ],  # peek history
  votes: { player_id => voted_id },
  chances_left: 3,
  drawings: [ { player_id, turn, image: jpeg } ],
  scores: { player_id => points }
}
```

### Streams

- `draw_impostor_room_CODE` (all players + host)
- `draw_impostor_room_CODE_player_PID` (private: sentence, letters, is_impostor)

### Actions

- `stroke_end(stroke)` — finalize a stroke
- `undo` — remove last stroke
- `clear` — clear canvas
- `done` — mark drawing done (fake_done on impostor's first Done)
- `peek(target_player_id)` — impostor peeks at a drawing
- `vote(player_id)` — vote to eliminate
- `sync` — request full state

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, impostor selection, vote logic
- `DrawImpostor::Drawing` model for storing drawings
- `config/draw_impostor/sentences.{en,es}.yml` — 100 sentences per language
- 12 starter sentences + tests

### Phase 2: Screens

- **TV:** Gallery during reveal phase, vote results
- **Phones:** Canvas for drawing (hold-to-see sentence), all phones identical layout
- Fake Peek button on all phones (only impostor's works)
- Settings picker: chances, draw time
- Staged verdict screen (TV & phones synchronized)

### Phase 3: Polish

- Smooth canvas rendering, stroke management
- Gallery replays strokes
- Sounds: TV only (no phone sounds, so roles stay hidden)
- Verdict staggered reveal (`draw_impostor/verdict.js`, 6.2s duration)
- Peek duration: 4 seconds

### Phase 4: Content & Assets

- **Sentences:** 100 per language in `config/draw_impostor/sentences.{en,es}.yml`
- `db/seeds/games/draw_impostor.yml` — name, slug (`draw-impostor`), Spanish name ("Dibujante Impostor"), game page content
- **Accent:** rose (shared with Matching Pairs)
- **Instruction image:** ElevenLabs gpt-image-2, low quality, reframed for card crop
- **Text-free image:** Yes
- **Game status:** `listed: false` (hidden until tried)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js` (whole winning team)
- **Drawing canvas:** Reuses Doodle Dash helpers (`controllers/doodle_dash/drawing.js`)
- **Privacy patterns:** `public_state` lists keys one by one so secrets don't slip
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Balance Notes

- **Letter reveal:** 10% at start, up to 60% at 80% of draw time
- **Peek balance:** Changed 2026-11-26 to once-per-round (was once-per-game)
- **Early capture:** Impostor too easy to catch initially; monitor balance after real play

## Files

- **Service:** `app/services/game_services/draw_impostor.rb`
- **Model:** `app/models/draw_impostor/drawing.rb`
- **Channel:** `app/channels/games/draw_impostor_channel.rb`
- **Views:** `app/views/rooms/games/draw_impostor/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/draw_impostor_host_controller.js`, `draw_impostor_player_controller.js`
- **Verdict timing:** `app/javascript/controllers/draw_impostor/verdict.js`
- **Config:** `config/draw_impostor/sentences.{en,es}.yml`
- **Seeds:** `db/seeds/games/draw_impostor.yml`
