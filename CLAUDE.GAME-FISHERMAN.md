# CLAUDE.GAME-FISHERMAN.md

The Fisherman is a social deduction game with secret roles. See `CLAUDE.md` for shared patterns.

## Game Rules

Social deduction game with roles: Fisherman, Impostor, Knower. Players vote to eliminate suspects.

**Roles:**
- **Fisherman** — Knows the secret
- **Impostor** — Hidden role
- **Knower** — Has clue information

**Players:** 3–12. **Accent:** cyan.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",
  roles: { player_id => "fisherman" },
  eliminated: [player_id],
  scores: { player_id => points }
}
```

### Streams

- `fisherman_room_CODE` (all players + host)

### Actions

- `vote(player_id)` — vote to eliminate

## Related

- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Known issues:** `Fisherman::Question` has typo field `answerds` (not `answers`) — do not fix without updating all references

## Files

- **Service:** `app/services/game_services/fisherman.rb`
- **Channel:** `app/channels/games/fisherman_channel.rb`
- **Views:** `app/views/rooms/games/fisherman/_index.html.erb`
- **Controllers:** `app/javascript/controllers/fisherman_host_controller.js`, `fisherman_player_controller.js`
- **Seeds:** `db/seeds/games/fisherman.yml`
