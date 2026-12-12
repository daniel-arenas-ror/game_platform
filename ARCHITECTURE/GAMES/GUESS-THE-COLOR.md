# CLAUDE.GAME-GUESS-THE-COLOR.md

Guess The Color is a color-guessing game using light/vivid sliders. See `CLAUDE.md` for shared patterns.

## Game Rules

Match a target color using RGB sliders (or similar). Scored by eye using OKLab color space (`% match`).

**Modes:** memory / blink / match / real_world (`config/guess_the_color/real_world.yml`)

**Features:**
- Staged reveal with colour names
- Streak bonus
- End-of-game awards

**Players:** 1–12. **Accent:** purple.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",
  round: 1,
  target_color: { r: 100, g: 150, b: 200 },
  guesses: { player_id => { r: 95, g: 155, b: 195 } },
  scores: { player_id => points },
  streaks: { player_id => count }
}
```

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Files

- **Service:** `app/services/game_services/guess_the_color.rb`
- **Channel:** `app/channels/games/guess_the_color_channel.rb`
- **Views:** `app/views/rooms/games/guess_the_color/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/guess_the_color_host_controller.js`, `guess_the_color_player_controller.js`
- **Config:** `config/guess_the_color/real_world.yml`
- **Seeds:** `db/seeds/games/guess_the_color.yml`
