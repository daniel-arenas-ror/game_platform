# CLAUDE.GAME-SOUP-OF-NUMBERS.md

Soup of Numbers is a digit word-search race game. See `CLAUDE.md` for shared patterns.

## Game Rules

**Core flow:**
1. TV displays a "soup" of words containing numbers/digits
2. Host taps a target number on the TV
3. Players race to find and tap that number in their own soup
4. First player to tap the host's number scores

**Mechanics:**
- Real-time race format
- Points awarded for each correct tap
- Difficulty increases through rounds

**Players:** 1–12. **Accent:** orange.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",
  round: 1,
  soup: ["one", "five", "nine", ...],  # list of words containing digits
  target_number: 5,
  found_by: player_id,
  scores: { player_id => points }
}
```

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Game Pages:** See `CLAUDE.md` section *Game page assets*

## Files

- **Service:** `app/services/game_services/soup_of_numbers.rb`
- **Channel:** `app/channels/games/soup_of_numbers_channel.rb`
- **Views:** `app/views/rooms/games/soup_of_numbers/_index.html.erb`
- **Controllers:** `app/javascript/controllers/soup_of_numbers_host_controller.js`, `soup_of_numbers_player_controller.js`
- **Seeds:** `db/seeds/games/soup_of_numbers.yml`
