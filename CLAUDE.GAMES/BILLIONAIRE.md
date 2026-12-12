# CLAUDE.GAME-BILLIONAIRE.md

How Want Be Billionaire (or similar trivia game name) is a timed trivia game. See `CLAUDE.md` for shared patterns.

## Game Rules

Timed trivia where points climb each round. Rounds end once every connected player answered.

**Mechanics:**
- Points climb each round (exponential scaling)
- Speed bonus for fast answers
- Streaks tracked per player
- Two helps available once per game: 50:50 and Spy (see another player's answer)
- Bet before double-points final round
- TV callouts at reveal (nobody / everyone / quick wrong / last one in)
- Awards at game end (fastest, streak, comeback + funny: confidently wrong, slowest, lucky guesser, no help)

**Settings:**
- **Topic pack:** Question packs by topic (import file's name)
- **Difficulty:** Easy / Medium / Hard

**Players:** 2–12. **Accent:** gold.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",
  round: 1,
  question_id: id,
  answers: { player_id => answer },
  scores: { player_id => points },
  streaks: { player_id => count },
  helps_used: { player_id => { fifty_fifty: true, spy: true } },
  final_bets: { player_id => amount }
}
```

### Question Format

Questions stored in `db/questions/how_want_be_billionare/` (English) and `es/` (Spanish).

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Languages:** English + Spanish questions

## Known Issues

- `HowWantBeBillionareChannel` uses BSON::ObjectId casting with rescue blocks for question ID lookups
- `p` debug statements exist in `MillionaireChannel` — not production-safe

## Files

- **Service:** `app/services/game_services/how_want_be_billionaire.rb`
- **Channel:** `app/channels/games/how_want_be_billionaire_channel.rb`
- **Views:** `app/views/rooms/games/how_want_be_billionaire/_index.html.erb`
- **Controllers:** `app/javascript/controllers/billionaire_host_controller.js`, `billionaire_player_controller.js`
- **Questions:** `db/questions/how_want_be_billionare/{en,es}/*.yml`
- **Seeds:** `db/seeds/games/billionaire.yml`
