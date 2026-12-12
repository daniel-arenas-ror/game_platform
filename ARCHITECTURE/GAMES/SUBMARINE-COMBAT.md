# CLAUDE.GAME-SUBMARINE-COMBAT.md

Submarine Combat is a tactical naval battle game. Ship placement + battle loop. See `CLAUDE.md` for shared patterns.

## Game Rules

Place ships on a grid, then battle opponents in turns.

**Phases:**
- Ship placement setup
- Battle loop with hit/miss feedback

**Players:** 2–12. **Accent:** cyan.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "placement",       # placement / battle / game_over
  grids: { player_id => grid },
  ships: { player_id => ship_positions },
  scores: { player_id => points }
}
```

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Files

- **Service:** `app/services/game_services/submarine_combat.rb`
- **Channel:** `app/channels/games/submarine_combat_channel.rb`
- **Views:** `app/views/rooms/games/submarine_combat/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/submarine_combat_host_controller.js`, `submarine_combat_player_controller.js`
- **Seeds:** `db/seeds/games/submarine_combat.yml`
