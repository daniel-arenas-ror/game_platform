# CLAUDE.GAME-BATTLE-CITY.md

Battle City is a tactical game. Full implementation. See `CLAUDE.md` for shared patterns.

## Game Rules

Tactical turn-based game (details in service/channel).

**Players:** 2–12. **Accent:** cyan.

## Files

- **Service:** `app/services/game_services/battle_city.rb`
- **Channel:** `app/channels/games/battle_city_channel.rb`
- **Views:** `app/views/rooms/games/battle_city/_index.html.erb`
- **Controllers:** `app/javascript/controllers/battle_city_host_controller.js`, `battle_city_player_controller.js`
- **Seeds:** `db/seeds/games/battle_city.yml`
