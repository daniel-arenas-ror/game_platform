# CLAUDE.GAME-CROWD-SAYS.md

Crowd Says (La gente dice) is a top-10 answers guessing game. Original design, never claims "100 people said". See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. TV shows a question with 10 hidden ranked answers
2. Every player types **ONE guess** per round
3. Answers revealed on TV: #1 = 10 pts … #10 = 1 pt, miss = 0
4. Scoring accounts for typos/accents/plurals (via `WordMatch.bare`)
5. Can play individual or team mode

**Scoring:**
- **Individual:** Each correct answer earns its point value
- **Teams:** Each answer counts once per team; all team members get the team's points
- Typos/accents/plurals forgiven (normalized matching + aliases)

**Settings:**
- **Mode:** Individual / Teams
- **Rounds:** 5 / 8 / 10
- **Time:** 20 / 30 / 45 seconds
- **Pack:** General / Food / Christmas
- **Questions per language:** ~60 total (general 61 / food 20 / christmas 20)

**Players:** 1–12. **Accent:** amber. **Completion:** All 4 phases done, November 17, 2026. **Status:** `listed: false` (hidden until tried).

## Key Decisions

- **1 guess per player:** One answer per round, committed
- **Team scoring:** An answer counts once per team; every member gets the team's points
- **Never claim survey:** Say "Top 10 answers", lists are ours
- **Typo forgiveness:** `WordMatch.bare` + 1 typo allowed
- **Future enhancement:** Store players' guesses, re-rank from real Grouparty data later

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "guessing",        # guessing / revealing / round_over / game_over
  round: 1,
  question_id: id,
  answers: [ "answer1", "answer2", ... ],  # 10 answers, never sent to phones
  guesses: { player_id => "guess" },
  scores: { player_id => points },
  teams: { player_id => team_id },  # for team mode
  reveal_progress: 0         # 0–10, answers revealed
}
```

### Question Configuration

**Files:**
- `config/crowd_says/<pack>.{en,es}.yml` — 10 answers per question, ranked

**Packs:**
- `general` — ~60 questions per language
- `food` — ~20 questions per language
- `christmas` — ~20 questions per language (seasonal)

### Streams

- `crowd_says_room_CODE` (all players + host)
- `crowd_says_room_CODE_host` (answers, TV only)

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, scoring, word matching via `WordMatch.bare`
- Tests, 5 starter questions per language

### Phase 2: Screens

- **TV:** 2×5 board (top 10 answers), reveals #10→#1 on correct guesses
- **Phones:** Input field + timer
- **Team assignment:** Late joiners → smallest team
- Settings picker: mode, rounds, time, pack
- Tested with 4 headless players (individual & team modes)

### Phase 3: Question Banks

- 60+ questions per language per pack
- Questions seeded to prevent player guessing of question order
- Christmas pack auto-selected in Christmas mode

### Phase 4: Content & Assets

- `db/seeds/games/crowd_says.yml` — name, slug (`crowd-says`), Spanish name ("La gente dice"), game page content
- **Accent:** amber
- **Instruction image:** ElevenLabs gpt-image-2, low quality
- **Text-free image:** Yes
- **Game status:** `listed: false` (hidden until tried)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Word Matching:** Uses `WordMatch.bare` (also used by Letter Wheel, Mind Match)
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Teams:** Auto-balanced on join; supports individual or team modes

## Files

- **Service:** `app/services/game_services/crowd_says.rb`
- **Channel:** `app/channels/games/crowd_says_channel.rb`
- **Views:** `app/views/rooms/games/crowd_says/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/crowd_says_host_controller.js`, `crowd_says_player_controller.js`
- **Config:** `config/crowd_says/<pack>.{en,es}.yml` (general, food, christmas)
- **Seeds:** `db/seeds/games/crowd_says.yml`
