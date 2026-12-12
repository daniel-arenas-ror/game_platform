# CLAUDE.GAME-DRAW-MY-WORDS.md

Draw My Words (Dibuja Mis Palabras in Spanish) is a describe-and-draw game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow (one turn):**
1. One player (the describer) gets a secret picture on their phone, built from random parts (see *Pictures* below)
2. They describe it out loud; everyone else draws what they hear on their phone (pen, colours, eraser, paint bucket, undo, clear)
3. The drawing ends when the time runs out or every artist taps Done
4. The TV shows the picture next to the drawings, numbered and without names; everyone votes on their phone for the closest one (never their own; the describer votes too)
5. Reveal: names, votes per drawing, the closest one highlighted

**Scoring:** each vote = 1 point for the drawing's artist. Most points after the last turn wins (ties share the win).

**Turns:** every player describes once per round (`turns` = order × rounds, fixed at setup).

**Settings:**
- **Rounds:** 2–8 (default 2)
- **Drawing time:** 60 / 90 / 120 seconds (default 90)
- **Difficulty:** easy / medium / hard (default medium)

## Pictures

`GameServices::DrawMyWords::Figures` builds each picture from parts, 400×300 (4:3 like the canvas), only in colours on the players' palette (plus window glass and grey hubs/smoke).

- **Objects:** house (roof shape, door side, 1–4 windows, small/big, square/round), tree (round/pine/cloud crown, leaf colour), vehicle (car/bus/truck, wheel size), sailboat (1–2 sails), animal (cat/dog/rabbit/bear/mouse/fox), snowman (2–3 balls, buttons), flower (4–8 petals). Each has optional extras (chimney, flag, fence, flowers; fruit, bird, swing, hole; stripe, roof rack, headlights; spots/stripes, hat/bow, scarf/collar…).
- **easy:** one big object, 0–1 extras, no scenery · **medium:** one object, 2 extras, sun/cloud/grass · **hard:** 2–3 different objects side by side, 2–3 extras each, two of sun/clouds/grass/mountains.
- `Figures.generate(difficulty, random:)` returns `{ category, svg_code, traits }`; traits list every choice (tests and debugging). A seeded `Random` gives the same picture.

**Players:** 2–12 (best 3–8). **Accent:** sky (shared with Count Birds; every Tailwind hue is taken). **Status:** `listed: false` (hidden until tried).

## Key Decisions

- **Everything over ActionCable:** no per-game Rails controllers or routes (an earlier version had them and was rebuilt, 2026-12-12)
- **Anonymous vote:** drawings go to the vote shuffled with numbers only (`candidates`); names only at the reveal
- **Picture secret until the vote:** only the describer's `player_state` has it while drawing; the TV and phones get it from the vote on
- **Empty drawings skip the vote:** only drawings with strokes are candidates; none → straight to the reveal
- **Describer leaves mid-turn:** the turn ends at once and doesn't count (`:void`); a describer who left is skipped later
- **Sole artist:** if one drawing is the only candidate, its artist has nothing to vote for and doesn't hold the vote up
- **Late joiners (QR):** watch the current turn, draw and vote from the next one, never describe
- **Fewer than 2 players left:** game over (`ended: "too_few"`)

## Technical Details

### Game State Structure

```ruby
game_state = {
  phase: "drawing",        # waiting / get_ready / drawing / vote / counting / reveal / game_over
  rounds: 2, draw_time: 90,
  order: [ids], turns: [describer ids], turn: 3, round: 1,
  describer: player_id,
  figure: { category, svg_code, traits },   # secret until the vote
  used_figures: [svg_code],
  drawers: [ids], done: { id => true },
  candidates: [ids],        # shuffled; drawing number n is candidates[n - 1]
  votes: { voter_id => number },
  results: [ { player_id, number, votes } ],
  scores: { player_id => points },
  ended: nil                # "too_few"
}
```

Strokes live in `DrawMyWords::Drawing` (room_id, game_id, turn, player_id), not in game_state.

### Streams

- `draw_my_words_room_CODE` (everyone: get_ready, progress, drawings, game_restarted)
- `draw_my_words_room_CODE_host` (TV state)
- `draw_my_words_room_CODE_player_PID` (each phone's state; the describer's has `my_figure`)

### Actions

- Phone: `stroke_end(stroke)` (a paint bucket tap is a one-point stroke with `fill: true`, max 30 per drawing), `undo`, `clear`, `done`, `vote(number)`, `sync`
- Host: `start_game_loop`, `skip` (reveal only), `restart_game`

### Loop (channel, `ApplicationCable::ClaimedLoop`)

get_ready (first turn) → per turn: drawing (draw_time, early when all done or describer gone) → vote (30 s, early when all voted) → reveal (12 s, host Next) → … → game_over.

## Files

- **Service:** `app/services/game_services/draw_my_words.rb`
- **Figures:** `app/services/game_services/draw_my_words/figures.rb`
- **Model:** `app/models/draw_my_words/drawing.rb`
- **Channel:** `app/channels/games/draw_my_words_channel.rb`
- **Views:** `app/views/rooms/games/draw_my_words/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/draw_my_words_host_controller.js`, `draw_my_words_player_controller.js`
- **Sounds:** `app/javascript/controllers/draw_my_words/sounds.js` (extends Draw Impostor's, TV only)
- **Locales:** `config/locales/games/draw_my_words.{en,es}.yml`
- **Seeds:** `db/seeds/games/draw_my_words.yml`
- **Tests:** `test/services/draw_my_words_test.rb`, `test/services/draw_my_words/figures_test.rb`, `test/channels/games/draw_my_words_channel_test.rb`

## Image

`public/games/draw_my_words/instructions.png`: text-free (in `GamePagesHelper::TEXT_FREE_IMAGES`), ElevenLabs gpt-image-2 low, 640×960, about 18 credits with the MCP launch discount (36 at full price), 2026-12-12. Blob characters around a table: the sky-blue describer with a phone and the secret red house in a thought bubble, four artists drawing funny versions of it, a paint bucket on the table. WebP copies and `og.png` made with `games:webp` / `games:og_images ONLY=draw_my_words`.

## Not done yet

- Not tried with real players
