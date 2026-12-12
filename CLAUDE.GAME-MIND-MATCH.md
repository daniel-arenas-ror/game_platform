# CLAUDE.GAME-MIND-MATCH.md

Mind Match is a word-matching telepathy game. See `CLAUDE.md` for shared patterns.

## Game Rules

Match words based on theme or category. Players guess words that others might pick for the same clue.

**Mechanics:**
- Themes per category (categories vary by locale)
- Points for matching another player's guess
- Higher multiplier for more players matching

**Features:**
- Theme categories with multiple options
- Language-specific categories via `MindMatch::CATEGORIES`
- Word normalization via `WordMatch`

**Players:** 2–12. **Accent:** violet.

## Technical Details

### Game State Structure

```ruby
game_state = {
  status: "playing",
  round: 1,
  clue: "Animals: fluffy",
  theme: "Animals",
  guesses: { player_id => "cat" },
  scores: { player_id => points }
}
```

### Categories

Categories stored per locale in `MindMatch::CATEGORIES`. Uses `normalize_word` (shared with Letter Wheel, Crowd Says).

## Related

- **Get Ready Countdown:** shared `app/javascript/controllers/shared/get_ready.js`
- **Winner Celebration:** shared `app/javascript/controllers/shared/celebration.js`
- **Word Matching:** Uses `WordMatch` (also used by Letter Wheel, Crowd Says)
- **Game Pages:** See `CLAUDE.md` section *Game page assets*
- **Languages:** English + Spanish; categories per locale

## Files

- **Service:** `app/services/game_services/mind_match.rb`
- **Channel:** `app/channels/games/mind_match_channel.rb`
- **Views:** `app/views/rooms/games/mind_match/_index.html.erb`, `_edit.html.erb`
- **Controllers:** `app/javascript/controllers/mind_match_host_controller.js`, `mind_match_player_controller.js`
- **Config:** Categories in service or constant
- **Seeds:** `db/seeds/games/mind_match.yml`
