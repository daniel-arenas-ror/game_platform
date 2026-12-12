# CLAUDE.GAME-TUG-OF-WAR.md

Tug of War (Tira y Afloja in Spanish) is a team math race game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. Players split into 2 balanced teams (Red / Blue) at random
2. Each phone gets a unique math problem (difficulty: easy / medium / hard)
3. Correct answer → pull (rope moves, +1 Nickname pop)
4. Wrong answer → 2 second freeze + new problem
5. Win at ±100 (or furthest ahead when time runs out)
6. MVP = player with most pulls

**Scoring:**
- **Pull distance:** Scaled by team size (fair matchups)
- **Team win:** Whole team celebrates
- **Team placement:** MVP (most pulls) earns highlight

**Settings:**
- **Difficulty:** Easy / Medium / Hard (default: Easy)
- **Answer mode:** Type on keypad / Pick from 4 choices
- **Rope length:** Short (5) / Normal (8, default) / Long (12) pulls per player
- **Time limit:** 0 (∞) / 60 / 120 / 180 seconds (default: 120)
- **Rounds:** 1 / 3 (best of)

**Players:** 2–30 (balanced). **Accent:** red. **Completion:** All 4 phases done, October 26, 2026. **Status:** `listed: true`.

## Key Decisions

- **Team assignment:** Random split on join; late joiners → smaller team
- **Answer mode:** Type or multiple-choice (host setting)
- **Wrong freeze only:** No rope slip, just 2s freeze
- **Teams phase:** Before game starts, host can shuffle or move players between teams
- **Atomic winning:** Only one team can win (find_one_and_update with filter)
- **MVP celebration:** Whole team celebrates, MVP shown

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "teams",           # teams / countdown / pulling / round_over / game_over
  round: 1,
  teams: {
    red: { players: [id, id], pulls: 0, position: -50 },
    blue: { players: [id, id], pulls: 0, position: 50 }
  },
  problems: { player_id => { id: uuid, text: "5+3", answer: 8 } },
  frozen: { player_id => until_time },
  winner: nil,               # set once a team reaches ±100
  pulls_by_player: { player_id => count },  # for MVP
  scores: { player_id => points }
}
```

### Math Problems

**Easy:** Addition/subtraction ≤ 20
**Medium:** Multiply/divide/mixed ≤ 100
**Hard:** Two-step problems

**Choice mode:** Answer + 3 near-misses (includes operator mix-ups). Never repeats previous problem text.

### Streams

- `tug_of_war_room_CODE` (all players + host)
- `tug_of_war_room_CODE_player_PID` (private: current problem)

### Actions (Host)

- `start_game_loop` — from TV
- `move_player(player_id, team)` — move player between teams (teams phase)
- `shuffle_teams` — randomize teams (teams phase)
- `start_pulling` — begin pulling phase (teams phase complete)
- `skip` — skip round results screen
- `restart_game` — play again

### Actions (Player)

- `answer(problem_id, value)` — submit answer

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, problem generator, team balancing
- `TugOfWar::Problems` — easy/medium/hard + choice/type modes
- Tests with shrunk timers

### Phase 2: Channel Loop

- `Games::TugOfWarChannel` — WebSocket management
- Phases: teams → countdown (3s) → pulling → round_over → break/game_over
- Atomic pull updates (find_one_and_update with phase/winner filters)
- 10 channel tests

### Phase 3: Screens

- **TV:** Rope field (Red % / Center / Blue %), avatars on rope (alternating above/below), rope slides with spring physics, +1 floats, frozen ❄️ indicators
- **Phones:** Team tinted background (red-950/blue-950), keypad or choice buttons, mini rope bar
- **Settings picker:** Answer mode, difficulty, rope length, time limit, rounds
- **Game over:** Team celebration with MVP highlight

### Phase 4: Content & Assets

- `db/seeds/games/tug_of_war.yml` — name, slug (`tug-of-war`), Spanish name ("Tira y Afloja"), game page content
- **Accent:** red
- **Instruction image:** ElevenLabs gpt-image-2, low quality (kids pulling rope with math symbols)
- **Text-free image:** Yes
- **Game status:** `listed: false` (host requested; go live by removing this flag)

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js` (whole winning team)
- **Loop management:** Uses `ClaimedLoop` for game loop
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Sounds:** Web Audio for pull thud, beeps, freeze, win tune

## Notes

- 🪢 emoji shows as broken glyph in headless Chrome (not visible to real players)
- Atomic pull uses `find_one_and_update` so only one team can win
- Team rebalancing on player removal: empty team refilled from other team

## Files

- **Service:** `app/services/game_services/tug_of_war.rb`
- **Channel:** `app/channels/games/tug_of_war_channel.rb`
- **Views:** `app/views/rooms/games/tug_of_war/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/tug_of_war_host_controller.js`, `tug_of_war_player_controller.js`
- **Sounds:** `app/javascript/controllers/tug_of_war/common.js`
- **Config:** `app/services/tug_of_war/problems.rb`
- **Seeds:** `db/seeds/games/tug_of_war.yml`
