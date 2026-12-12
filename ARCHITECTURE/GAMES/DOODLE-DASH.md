# CLAUDE.GAME-DOODLE-DASH.md

Doodle Dash is a Pictionary-style drawing + guessing game. See `CLAUDE.md` for shared patterns (Get Ready Countdown, Winner Celebration, shared Reactions, etc.).

## Game Rules

**Core flow:**
1. Artist picks 1 of 3 words (10s, else random)
2. Artist draws on phone canvas (draw time configurable: 60/80/100s)
3. Guessers type on phone; correct → private "You got it!" + TV "Name guessed it!" (never the word)
4. Hint letters at 50% and 75% of the draw time
5. 1 letter off → private "So close!"
6. Turn ends early when all guessed
7. Each player becomes artist in turn (1/2/3 turns per player configurable)

**Scoring:**
- Guessers: 50–100 points by speed (fastest = 100)
- Artist: +25 points per correct guesser
- Settings: draw time (60/80/100s), turns (1/2/3 per player), words (easy/medium/hard/mixed)

**Players:** 2–12. **Accent:** lime. **Hidden:** `listed: false` until tried with real players.

## Key Decisions

- **Drawing shows ONLY on the TV.** Guessers' phones have only the guess input ("the phone is only for writing the word").
- **Wrong-guesses feed on the TV** is a host setting (default on), with a small bad-word mask.
- **Artist picks from 3 words** (not random, choice within 10s).
- **English words only** (~300 family-friendly words in `config/doodle_dash/words.yml`), plus optional host custom words and word packs.

## Technical Details

### Streams and Actions

**Channels:**
- `doodle_dash_room_CODE` (all players + host)
- `doodle_dash_room_CODE_host` (draw/undo/clear/feed — TV only)
- `doodle_dash_room_CODE_player_PID` (choose_word, your_word — private to player)

**Player actions:**
- `choose_word(id)` — pick one of the 3 offered words
- `draw(points, color, size, start)` — draw stroke in real-time
- `stroke_end` — finalize the stroke with full data (strokes are replayed in order)
- `undo` — remove last stroke (server keeps `removed_strokes` ID list to prevent late resurrections)
- `clear` — clear canvas (server keeps `cleared_upto` to prevent late stroke resurrections)
- `guess(text)` — submit a guess

**Host actions:**
- `start_game_loop` (from connected host)

**Server broadcasts:**
- `choosing` — artist chosen, 3 words offered
- `drawing` — artist started drawing (draw time, pattern for the TV canvas)
- `hint` — letters revealed at 50% and 75% of draw time
- `guessed` — someone guessed correctly (name, points)
- `turn_over` — this round ended (why: all guessed / time up / artist left)
- `game_over` — game finished

### Game State Structure

```ruby
game_state = {
  status: "drawing",           # choosing / drawing / revealing / game_over
  artist_id: player_id,        # current artist
  word: "cat",                 # only sent to artist via _player_PID stream
  turn: 1,                     # turn number
  draw_end_at: timestamp,      # when drawing must stop
  guessed: { player_id => true }, # who got it right
  removed_strokes: [stroke_ids], # undo history
  cleared_upto: stroke_id,     # clear history
  drawings: [                  # for game-over gallery + vote
    { turn: 1, artist_id: p1, word: "cat", image: jpeg_snapshot }
  ],
  scores: { player_id => points },
  game_state.drawings also comes from TV-side sessionStorage JPEG snapshots (not from strokes)
}
```

### Drawing Rendering

**Palette & brush sizes:** `DoodleDash::PALETTE` (colors) and `BRUSH_SIZES` (scaled per 1000px viewport width).

**Stroke format:**
```javascript
{
  id: uuid,
  points: [ [x, y], [x, y], ... ],  // 0–1 normalized coordinates
  color: "#abc123",
  size: 4,
  fill: false                        // fill bucket strokes have fill: true
}
```

**TV rendering:** `controllers/doodle_dash/drawing.js` has shared helpers. Host redraws from the final `game_state.strokes` on reload.

**Artist rendering:** Artist gets own strokes on reconnect/reload (from `game_state`). Smooth local rendering with quadratic midpoints (`createPen`), split strokes at 2000 points.

**Rate limiting:** 40 strokes/second per artist.

### Gotchas

**ActionCable message ordering:** Messages on the private `_player_` stream can arrive BEFORE the room-stream `choosing` broadcast — the phone stashes early `choose_word` actions and calls `sync` (reloads room) if words don't arrive in 1 second.

**Stroke resurrection:** `undo` sends only the stroke ID, `clear` sends the `upto` point; server keeps `removed_strokes` and `cleared_upto` so a late save from an old phone can't resurrect. TV redraws the final stroke order.

**Artist leaving:** Ends the turn at once. `player_removed!` hook clears the artist if they leave.

## Game Features (Phase 2–4 Complete)

### Phase 2: Views & Stimulus

- **`app/views/rooms/games/doodle_dash/_edit.html.erb`** — host settings pickers
- **`app/views/rooms/games/doodle_dash/_index.html.erb`** — game view (TV canvas + overlay/reveal banner, sidebar scores + wrong-guess feed; phone panels for waiting/choose/draw/guess/reveal)
- **`app/javascript/controllers/doodle_dash_host_controller.js`** — TV canvas rendering, turn management, gallery vote
- **`app/javascript/controllers/doodle_dash_player_controller.js`** — artist draw canvas, guesser input, word choice

### Phase 3: Polish

- Smooth drawing with quadratic midpoints (`createPen`)
- Stroke IDs per turn to prevent resurrection on reconnect
- Cascade reveal (letters one by one)
- Confetti on correct guess
- Wake lock (keep screen on during artist's turn)
- Short-landscape custom Tailwind variant (`application.css`) for side-by-side drawing (canvas + hint/timer on phone)
- Timer pulse animation
- Presence dimming (artist's avatar glows)

### Phase 4: Content & Assets

- `db/seeds/games/doodle_dash.yml` — name, slug (`doodle_dash`), description, game page content, Spanish translations
- **Accent:** Lime (`GamePagesHelper::ACCENTS`)
- **Instruction image:** ElevenLabs gpt-image-2, low quality (36 credits)
- **OG image:** `bin/rails games:og_images ONLY=doodle_dash`
- **Game status:** `listed: true` (complete)

## Post-Launch Improvements (Completed Nov 7, 2026)

### Phase 1: Reactions + First-Guess Bonus

- Players who guessed get a reaction bonus
- First guesser gets a speed bonus (guessers score 50–100 by speed)
- Artist paid by guess speed (scales with how many guessed fast)
- 40-second draw time option added

### Phase 2: Game-Over Gallery + Vote

- TV-side JPEG snapshots stored in sessionStorage (not in `game_state`)
- Gallery shows all drawings at game-over
- Best-drawing vote (host setting, requires 2+ drawings, 3+ players)

### Phase 3: Word Packs + Custom Words

- Word packs (Christmas, etc.) in `config/doodle_dash/packs.yml`
- Host can add custom words (always open as one of the 3 choices)
- **Subject setting:** `words` / `players` / `mix` (default: words)
- White paint (#f8fafc) added for contrast (next to eraser)

### Phase 4: "Guess the Player" Mode

- `subject: "player"` — artist draws a connected player's nickname instead of a word
- Guessers type the player's name (normalized via `WordMatch.bare`)
- UI note on TV and phones: "Draw nicely"
- Requires 3+ players

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js` (5-second intro)
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js` (confetti + pop)
- **Reactions:** Doodle Dash has its own reactions (doesn't use the shared `shared/_room_reactions` button)
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Languages:** English + Spanish; words in `config/doodle_dash/words.{en,es}.yml`; blocked_words covers both

## Files

- **Service:** `app/services/game_services/doodle_dash.rb`
- **Channel:** `app/channels/games/doodle_dash_channel.rb`
- **Views:** `app/views/rooms/games/doodle_dash/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/doodle_dash_host_controller.js`, `doodle_dash_player_controller.js`
- **Shared drawing helpers:** `app/javascript/controllers/doodle_dash/drawing.js`
- **Config:** `config/doodle_dash/words.{en,es}.yml`, `packs.yml` (optional)
- **Seeds:** `db/seeds/games/doodle_dash.yml`
- **Tests:** `test/channels/games/doodle_dash_channel_test.rb`, etc.
