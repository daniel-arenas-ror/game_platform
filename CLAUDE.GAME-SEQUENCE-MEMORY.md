# CLAUDE.GAME-SEQUENCE-MEMORY.md

Sequence Memory is a grid-based memory game. Players repeat a growing sequence. See `CLAUDE.md` for shared patterns.

## Game Rules

Repeat the TV's growing sequence of cells. Each round adds one more.

**Scoring:**
- 10 pts per right step from the start
- Bonus for first perfect sequence: 5 per step
- Bonus for perfect rounds in a row: 10, 20… up to 50 (`round_bonuses`)

**Features:**
- One game loop per room (`ClaimedLoop`)
- TV reload doesn't start a second game

**Players:** 1–12. **Accent:** purple. **Solo:** Yes (via [[solo-mode]]).

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "showing",         # showing / playing / game_over
  round: 1,
  sequence: ["red", "blue", "green", ...],  # grows each round
  scores: { player_id => points },
  streaks: { player_id => perfect_rounds }
}
```

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Solo version:** Sequence Memory plays solo (time-based scoring)
- **Loop management:** Uses `ClaimedLoop` to prevent double-loop on TV reload

## Files

- **Service:** `app/services/game_services/sequence_memory.rb`
- **Channel:** `app/channels/games/sequence_memory_channel.rb`
- **Views:** `app/views/rooms/games/sequence_memory/_index.html.erb`
- **Controllers:** `app/javascript/controllers/sequence_memory_host_controller.js`, `sequence_memory_player_controller.js`
- **Seeds:** `db/seeds/games/sequence_memory.yml`
