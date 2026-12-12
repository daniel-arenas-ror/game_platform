# CLAUDE.GAME-COLOR-CHAIN.md

Color Chain is a colour-sequence memory game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. TV shows a growing sequence of colors (blue, green, yellow, red)
2. Each round, the sequence grows by one color
3. Players tap the colors on their phones in the correct order
4. Partial scoring: 10 points per correct color (stops at first mistake)

**Scoring:**
- 10 points per correct color from the start
- First mistake ends the round
- Speed bonus for fast completion
- Streak bonus for consecutive perfect rounds

**Players:** 2–12. **Accent:** pink. **Completion:** All 4 phases done, November 5, 2026.

## Key Decisions

- **Partial scoring:** Players earn points for each correct tap, even if they miss later
- **Host-only stream:** TV sees the sequence; phones cannot read it from messages
- **4 blocks:** Phones show 4 full-screen color blocks
- **Distinct from Sequence Memory:** Uses colors (not grid), TV layout differs, partial scoring

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",         # showing / playing / revealing / game_over
  round: 1,
  sequence: ["blue", "green", "yellow", ...],  # grows each round
  current_index: 0,          # how many colors players have tapped
  scores: { player_id => points },
  revealed: false
}
```

### Streams

- `color_chain_room_CODE` (all players + host)
- `color_chain_room_CODE_host` (sequence, TV only)

### Actions

- `tap(color)` — player taps a color

## Game Features (All 4 Phases Complete)

### Phase 1: Rules Engine

- Rules, scoring, sequence generation
- Tests with shrunk timers

### Phase 2: Screens

- TV shows growing sequence with animation
- Phones show 4 color blocks (full-screen)
- Settings picker for starting length and rounds

### Phase 3: Polish

- Smooth animations
- Sound feedback for correct/incorrect taps
- Speed bonus calculation

### Phase 4: Content & Assets

- `db/seeds/games/color_chain.yml` — name, slug (`color-chain`), game page content
- **Accent:** pink
- **Instruction image:** ElevenLabs gpt-image-2
- **Text-free image:** Yes
- **Game status:** `listed: true`

## Related

- **Solo version:** Color Chain can be played solo (see [[solo-mode]])
- **Sequence Memory:** Sister game using grid instead of colors
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Files

- **Service:** `app/services/game_services/color_chain.rb`
- **Channel:** `app/channels/games/color_chain_channel.rb`
- **Views:** `app/views/rooms/games/color_chain/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/color_chain_host_controller.js`, `color_chain_player_controller.js`
- **Seeds:** `db/seeds/games/color_chain.yml`
