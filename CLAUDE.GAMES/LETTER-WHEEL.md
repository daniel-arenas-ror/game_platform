# CLAUDE.GAME-LETTER-WHEEL.md

Letter Wheel is a Pasapalabra-style alphabet clue game. Original name and design (never references the TV show). See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. TV shows a ring of alphabet letters (A–Z, Spanish adds Ñ)
2. Host reads a clue for the current letter ("Starts with A" / "Contains X")
3. Every phone types an answer at the same time (one try per word)
4. All answers evaluated; correct answers earn points + speed bonus
5. Next letter, repeat

**Scoring:**
- Base points per correct answer (varies by difficulty)
- Speed bonus: faster answerers earn more
- **Winner:** Most words correct; points break ties

**Settings:**
- **Level:** Everyday / General knowledge / Mix (default: Everyday)
- **Time per word:** 10/15/20 seconds (default: 15s)
- **Rounds:** 5/10/15 letters

**Players:** 1–12. **Accent:** teal. **Completion:** All 4 phases done, November 12, 2026. **Status:** `listed: false` (hidden until tried).

## Key Decisions

- **Original design:** Own look, never the TV show's name/board/style
- **One try per word:** No multiple guesses
- **Partial points:** Speed bonus scales with how fast you answered
- **Word matching:** Ignores accents, case, plurals (via `WordMatch`)
- **Two difficulty levels:** Everyday + General knowledge words

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",         # showing / answering / revealing / game_over
  round: 1,
  letters: ["A", "B", "C", ...],  # current sequence
  current_letter_index: 0,
  answers: { player_id => { letter => "answer" } },
  scores: { player_id => points },
  level: "everyday"          # everyday / hard / mix
}
```

### Word Configuration

**Files:**
- `config/letter_wheel/words.{en,es}.yml` — 5 clues per letter, everyday difficulty
- `config/letter_wheel/hard.{en,es}.yml` — 5 clues per letter, general knowledge difficulty

**Matching:** `WordMatch.bare` normalizes answers (accents, case, plurals) and matches against stored answers.

### Streams

- `letter_wheel_room_CODE` (all players + host)
- `letter_wheel_room_CODE_host` (clues, TV only)

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, scoring, word bank
- Tests with shrunk timers

### Phase 2: Screens

- TV shows rotating letter ring with current clue
- Phones show input field for the answer
- Settings picker: level, time, rounds

### Phase 3: Polish

- Smooth animations for letter reveal
- Sound feedback for correct/incorrect
- Speed bonus calculation

### Phase 4: Content & Assets

- **Word banks:** 5 clues per letter × 26 letters (English) / 27 (Spanish) × 2 difficulty levels = 260/270 clues per language
- `db/seeds/games/letter_wheel.yml` — name, slug (`letter-wheel`), Spanish name ("Rueda de Letras"), game page content
- **Accent:** teal
- **Instruction image:** ElevenLabs gpt-image-2, low quality
- **Text-free image:** Yes
- **Game status:** `listed: false` (hidden until tried with real players)

## Decisions by Daniel

- **Level setting:** Added 2026-11-12 after user asked for harder words
- **Hard clues:** Never name another answer (so two letters in one game can't give each other away)
- **Secret words:** Words nobody guesses stay secret in that round, still worth guessing in later games

## Related

- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Languages:** English + Spanish; word lists in both languages
- **Word matching:** Uses `WordMatch` (also used by Crowd Says, Mind Match)
- **Clue structure:** 5 per letter, different "starting with" / "contains" patterns

## Files

- **Service:** `app/services/game_services/letter_wheel.rb`
- **Channel:** `app/channels/games/letter_wheel_channel.rb`
- **Views:** `app/views/rooms/games/letter_wheel/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/letter_wheel_host_controller.js`, `letter_wheel_player_controller.js`
- **Config:** `config/letter_wheel/words.{en,es}.yml`, `hard.{en,es}.yml`
- **Seeds:** `db/seeds/games/letter_wheel.yml`
