# CLAUDE.GAME-COUNT-BIRDS.md

Count Birds is a counting game. Full implementation. See `CLAUDE.md` for shared patterns.

## Game Rules

Count and tap birds on screen. TV shows them, phones tap to guess quantity.

**Players:** 1–12. **Accent:** brown.

## Files

- **Service:** `app/services/game_services/count_birds.rb`
- **Channel:** `app/channels/games/count_birds_channel.rb`
- **Views:** `app/views/rooms/games/count_birds/_index.html.erb`
- **Controllers:** `app/javascript/controllers/count_birds_host_controller.js`, `count_birds_player_controller.js`
- **Seeds:** `db/seeds/games/count_birds.yml`
