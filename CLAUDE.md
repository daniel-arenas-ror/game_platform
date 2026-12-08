# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

### Development

```bash
# Start MongoDB (required before running the app)
docker compose up -d

# Start the dev server (Rails + Tailwind watcher via Foreman)
bin/dev

# Seed the database with games and questions
bin/rails db:seed

# Import game questions (both languages; safe to re-run, never deletes)
bin/rails questions:billionaire:import
bin/rails questions:fisherman:import
```

### Testing

```bash
# Run all unit and integration tests
bin/rails test

# Run a single test file
bin/rails test test/models/room_test.rb

# Run system tests (requires browser/Selenium)
bin/rails test:system
```

### Linting & Security

```bash
rubocop
rubocop -f github          # GitHub-style output (used in CI)
brakeman
bundler-audit check --update
```

## Architecture

### What This App Does

A real-time multiplayer game platform. A host creates a **Room**, shares a QR code, and players join via their phones. Games run over WebSockets (ActionCable). The host screen stays on a TV/laptop; players interact on their phones.

### Implemented Games

| Code | Name | Notes |
|------|------|-------|
| `fisherman` | The Fisherman | Social deduction with roles (fisherman/impostor/knower) |
| `how_want_be_billionare` | How Want Be Billionaire | Timed trivia: points climb each round, speed bonus, streaks, 50:50, a bet before the double-points final, awards. Rounds end once every connected player answered. Topic picker = question `pack` (the import file's name) |
| `battle_city` | Battle City | Full |
| `guess_the_color` | Guess The Color | Colour, light and vivid sliders; scored by eye (OKLab, `% match`). Modes: memory / blink / match / real_world (`config/guess_the_color/real_world.yml`). Staged reveal with colour names, streak bonus, end-of-game awards |
| `count_birds` | Count Birds | Full |
| `sequence_memory` | Sequence Memory | Repeat the TV's growing sequence of cells: 10 pts per right step from the start, plus a bonus for the first perfect sequence (5 per step) and for perfect rounds in a row (10, 20… up to 50; `round_bonuses`); one game loop per room (`ClaimedLoop`), so a TV reload doesn't start a second game |
| `submarine_combat` | Submarine Combat | Ship placement + battle loop |
| `mind_match` | Mind Match | Word-matching telepathy game |
| `soup_of_numbers` | Soup of Numbers | Digit word-search race; first to tap the host's number scores |
| `doodle_dash` | Doodle Dash | Drawing + guessing: artist draws on their phone, the drawing shows on the TV only. Words: mix (default), classic lists or a pack (`config/doodle_dash/packs.yml`), plus the host's own words on top (one of the 3 choices while unused). Reactions, game-over gallery vote (TV-side snapshots), fill bucket (a one-point stroke with `fill: true`, replayed in order). `subject` setting: words / players / mix (default); a player turn (`kind: "player"`) uses a connected player's nickname as the word |
| `haunted_house` | Haunted House | Halloween Werewolf-style: secret roles (ghosts, Medium, trick-or-treaters), night moves + day vote; loop id + heartbeat in `game_state`, TV sounds made with Web Audio |
| `monster_mash` | Monster Mash | Halloween drawing relay: head → body → legs passed around, guide strip from the part above, reveal + vote; drawings in `MonsterMash::Drawing` |
| `tug_of_war` | Tug of War | Team math race: right answers pull the rope, wrong ones freeze the phone |
| `color_chain` | Color Chain | Repeat the TV's colour sequence, one colour longer each round; 10 pts per right colour from the start, plus a speed bonus (30/20/10, `SPEED_BONUS`) for the first three to send the whole sequence right (`answer_order`); the colours go to the TV alone (`_host` stream) until the reveal |
| `letter_wheel` | Letter Wheel | Alphabet clue game: a 5-second "Are you ready?" countdown (phase `intro`, `INTRO_DURATION`), then one clue per letter ("starts with" / "contains"), every phone answers at once, one try each; base + speed points, most words wins (points break ties). Clues in `config/letter_wheel/words.{en,es}.yml` (everyday) and `hard.{en,es}.yml` (general knowledge); the `level` setting picks easy / hard / mix (Spanish adds Ñ). Hard clues never name another answer, so two letters in one game can't give each other away. TV ring of letters coloured by how many got each one; a word nobody got stays secret (no answer at its reveal or in the game-over list), so it's still worth guessing in a later game; phone types the answer and hears right/wrong at once (`answer_result`). `listed: false` until tried with real players |
| `crowd_says` | Crowd Says | Top-10 answers game (La gente dice): each question has 10 answers, most popular first (`config/crowd_says/<pack>.{en,es}.yml`, our own ranking, never called a survey); every phone types one guess, #1 = 10 pts … #10 = 1. Forms after the first are other ways to type it (`WordMatch.bare` + one typo from 5 letters; an exact match wins). Teams mode: members guess alone, each answer counts once per team, every member gets the team's points. Get-ready countdown, `ClaimedLoop`. TV: 2×5 board gone down from #10 to #1, opening only the answers someone found (the server never sends the others: the next game with that question stays worth guessing) (`crowd_says/common.js` `FLIP_MS`; `REVEAL_DURATION` covers it), avatars of who found each answer, misses listed after; the scores leave out the round's points until the board is fully turned. The phone only hears `guess_sent`; its verdict shows when the TV reaches its answer. Settings: mode, rounds, time, pack (general 61 / food 20 / christmas 20 questions per language; Christmas mode preselects `christmas`). Typo matches pick the closest form, then the more popular answer. Accent amber. `listed: false` until tried with real players |
| `count_up` | Count Up | Concentration race (Spanish: Conteo Veloz): every phone gets the same shuffled grid (3×3 / 4×4 / 5×5, host setting) and taps 1…N in order. The server checks every tap (`tap!`: right / wrong → 1 s freeze / already found / frozen); phones send taps one at a time (ActionCable may run two messages from one phone at once). TV: a race, one lane per player, avatars moving with their %; a round ends when everyone finished or the time runs out (`ROUND_SECONDS` 30/45/60). Points by finishing place (`PLACE_POINTS` 10, 8, 6…, then 1). Rounds 1/3/5, a new grid each; Hard = found numbers aren't faded. Get ready, `ClaimedLoop`, sounds in `count_up/sounds.js`. Accent fuchsia. `listed: false` until tried with real players |
| `draw_impostor` | Draw Impostor | Drawing + deduction (Spanish: Dibujante Impostor): everyone draws the same secret sentence (`config/draw_impostor/sentences.{en,es}.yml`, 100 each, same order) on their own phone; one impostor, the same all game, sees only some letters (10% → 60% at 80% of the time, sent to that phone alone as `letters`) and may peek at one drawing once per round (`peeks`, 4 s; a blank page doesn't spend it). Then gallery (the TV replays each drawing), discussion, vote. Sole top-voted = accused; a wrong vote or a tie uses a chance (setting 1/2/3), caught = players win, none left = impostor wins. New sentence each round; nobody is eliminated; the impostor leaving = players win; under 3 players = game ends. Drawings in `DrawImpostor::Drawing`. `public_state` lists its keys one by one so no secret slips in. Phones keep the secret hidden (hold to see the sentence, no phone sounds); only the impostor's phone shows the Peek button. Verdict staged with the same timing on TV and phones (`draw_impostor/verdict.js`, covered by `VERDICT_DURATION`). Everyone done ends the drawing, never before half the time; the impostor's first Done is fake (`fake_done`: ticked on every screen, still drawing, only real Dones end it early). Get ready, `ClaimedLoop`. Accent rose. `listed: false` until tried with real players |
| `impostor` | Impostor | TODO stub in GameFactory |

FIFA World Cup has data models only (no game logic).

### Key Models (Mongoid — no ActiveRecord migrations)

- **Game** — Static game definitions (name, `code`, description) plus the public game page content. Seeded from `db/seeds/games/*.yml`; the seeds upsert by `code`, so game IDs stay stable. `code` drives GameFactory; `slug` is the public URL (`to_param`). `listed` (shown on the public site) and `position` (catalog order) are set on the admin **Games** page; the seeds only set them when they create a game, so `listed: false` in a new game's YAML keeps it hidden while it's being built (`Game.visible`; a hidden game's page is a 404 in production; development shows everything). `video_url` (optional, in the game's YAML; any YouTube link, `Game#youtube_id` reads it; removing it from the YAML removes it): a click-to-play video under the game page's How to play title on every screen and in the phone lobby, in place of the written steps (`games/_how_to_play_video`, `youtube_embed_controller.js`: thumbnail first, the player loads on press), the same video on the TV lobby, and the video header on the game page (`games/_video_hero`, 768px+ only; phones keep the classic hero, which holds the page's only `<h1>`). The video loops muted from youtube-nocookie.com, loaded by `game_video_controller.js` after the page loads (not on phones or with reduced motion); the YouTube thumbnail shows until then. Its top-to-bottom gradient is the one allowed exception to the No-Gradient Rule. The privacy pages (section 7, "Game videos") describe it; keep them in step if it changes. Lists use `Game.catalog`: games with a `position` first, then the rest by `rooms_count` (+1 per room created; recount with `bin/rails games:count_rooms`).
- **Room** — A live session. Unique 4-char `code` (unique sparse index: every channel and game loop looks rooms up by code many times a second; without it production scanned every room ever made). Indexes are declared in the models and created with `bin/rails db:mongoid:create_indexes`: run it in production after deploying a new one. `status`: `lobby` → `playing` → `finished`. `game_state` Hash stores all transient runtime state — shape varies by game.
- **The host** — the browser that created the room: `rooms#create` sets `hosted: true` on the room and keeps its id in `session[:hosted_rooms]` (last 10), read by `ApplicationController#host_of?`. Lobby and game screens (`player_or_host`) need a player or the host mark, otherwise they go to the join page; settings, start, change game and the players list (`host_only`) need the host mark. So a phone that lost its session, or anyone with just the code, never gets the TV's screen. Rooms without `hosted` (from before 2026-11-20) keep the old rule: no player = host. Views still pick host vs player by `session[:player_id].blank?`, which is safe because only a host reaches them without a player. A host opening the room on a different device lands on Join.
- **Player** — Belongs to a Room. `nickname`, `role`, `connected` (Boolean). Identity tracked via `session[:player_id]`. The session cookie expires after a week without a visit (`config/initializers/session_store.rb`): a cookie with no expiry lives only in memory, and iPhones lost it when iOS closed Safari in the background, so a returning phone got the host's screen (room N77A, 2026-11-20). `script/aws_room_trace.sh CODE ["MM-DD HH:MM"]` lists every request from the devices in a room.

### Service Layer

**`GameFactory.build(room)`** — Entry point from `rooms#start`. Returns the correct service based on `room.game.code`.

**`GameServices::Base`** — Shared helpers: `start_points!`, `broadcast_start`.

Each game service implements at minimum:
- `setup_game!` — Initializes `game_state`, sets `room.status = "playing"`, calls `broadcast_start`.
- Game logic methods (scoring, round progression, answer handling, etc.)

### Adding a New Game — Required Files

1. **`app/services/game_services/{code}.rb`** — Inherits `Base`. Implements `setup_game!` + game logic.
2. **`app/channels/games/{code}_channel.rb`** — Handles WebSocket actions. Streams from `{code}_room_{room_code}`.
3. **`app/services/game_factory.rb`** — Add `when '{code}' then GameServices::{Name}.new(room)`.
4. **`app/controllers/rooms_controller.rb`** — Add `"{code}" => "{code}_room_"` to `GAME_STREAM_PREFIXES`.
5. **`app/views/rooms/games/{code}/_index.html.erb`** — In-game view. Rendered dynamically by `rooms#playing`. Root element needs `data-controller`, `data-{ctrl}-room-code-value`, `data-{ctrl}-player-id-value`.
6. **`app/javascript/controllers/{code}_host_controller.js`** + **`{code}_player_controller.js`**
7. *(Optional)* **`app/views/rooms/games/{code}/_edit.html.erb`** — Pre-game config pickers.
8. **`db/seeds/games/{code}.yml`** + add `{code}` to `GAME_CODES` in `db/seeds.rb` — name, `slug` (public URL `/games/{slug}`, never change it once live), description and the game page content (tagline, long_description, min/max_players, players_note, duration_minutes, age, category, how_to_play, tips, perfect_for, faq). Write it from the real rules in the service/channel, then the Spanish version of the text fields under `translations: es:` (see *Languages*). `games_controller_test.rb` checks every file is complete in both languages.
9. **Get ready countdown (required)** — the 5-second countdown before the first round. See *Get Ready Countdown* below.
10. **Winner celebration (required)** — the player controller's game-over handler must call the shared celebration for the winner(s). See *Winner Celebration* below.
11. **Game page assets** — add the game's accent to `GamePagesHelper::ACCENTS`, then run `bin/rails games:webp ONLY={code}` (the WebP copies pages actually show: 400/640 px, full and top-cropped "card"; needs libvips) and `bin/rails games:og_images ONLY={code}` (`og.png`, the 1200×630 share image; needs ImageMagick + pngquant). Both are made from `instructions.png`. Show game images with `game_image_tag` (srcset + `?v=` digest, since public files are cached for a year), never `image_tag` on the PNG. New images have no text on them (rules are never drawn in, so one image works in every language): add the game to `GamePagesHelper::TEXT_FREE_IMAGES`, and the lobby shows the steps under it.

### ActionCable — Two-Layer Model

**TV lobby** (`rooms/show`, host): one screen, no footer. Game name; ⚙ Settings (`edit_room_path`) and ⇄ Change game (`games_path(room:)`, same code and players; `change_game` also tells the phones waiting in the lobby); the code + QR card; the game's video when it has one (click to play, with sound), otherwise nothing; players as avatar tiles (`rooms/_lobby_players_tv`, ✕ to remove) and Start. Reactions float over the cards but under the code and QR.

**Layer 1 — Lobby:** `GameChannel` (`game_{room_code}`) — present before game starts. Broadcasts `player_joined`, `game_started`, `game_changed`, and `reaction`: a phone's emoji (`GameChannel::LOBBY_REACTIONS`, 0.3 s cooldown, lobby only) floats up on the TV lobby with the player's name, under the code and QR (z-30) so it never blocks a scan.

**Player presence:** every channel loads the player with `find_player` (rejects removed players) and calls `track_player_subscribed` / `track_player_unsubscribed` (helpers in `ApplicationCable::Channel`). When a player's last subscription closes, `PlayerRemover` deletes them after a 2-minute grace period (`PlayerRemover::GRACE_PERIOD`), drops their keys from `game_state`, broadcasts `player_left`, and calls the game service's `player_removed!` hook.

**Players panel (every room screen):** `shared/_room_players` is rendered by `rooms/show` (lobby) and `rooms/playing`, so every game gets it with no per-game code. The host sees a "Players" button (bottom-left) that lists everyone (`GET /rooms/:id/players`) and removes a player (the lobby list also has a Remove button per row; both use `controllers/shared/remove_player.js` → `DELETE /rooms/:id/players/:player_id` → `PlayerRemover`, the same cleanup as a disconnect, so games waiting for every answer go on). Both actions are host-only (`host_only`, see *The host* below). `RoomChannel` (`room_{code}`, no presence counting) tells the removed phone to go to the join page. Keep the game's own fixed elements away from the bottom-left corner.

**Reactions during a game (every game, nothing to add):** `rooms/playing` gives players' phones a 😀 button in the bottom-right corner (`shared/_room_reactions`, `room_reactions_controller`) that opens a column of emojis (`RoomChannel::REACTIONS`); each tap goes through `room_players_controller`'s RoomChannel subscription (`RoomChannel#react`: playing or finished rooms, the player's own room, 0.5 s cooldown) to `room_{code}_host`, a stream only the TV hears, and floats up the left and right edges of the TV (`#room-reactions-layer`, at most 20 at once; `shared/reactions.js` `floatReaction`, also used by the lobby). The host turns them off and on with the "Player reactions" switch in the ⋯ menu (`PATCH /rooms/:id/reactions`, host only, `Room#reactions_off`, lobby reactions too); phones hide or show the button at once. Doodle Dash keeps its own reactions and doesn't get the button. Keep the game's own phone controls away from the bottom-right corner.

**Layer 2 — Game-specific:** `Games::{Name}Channel` (`{code}_room_{room_code}`) — subscribed by Stimulus when the playing view loads. Drives all in-game events.

### Stimulus Controller Conventions

```javascript
static values  = { roomCode: String, playerId: String }
static targets = [ "phaseWaiting", "phaseRound", "phaseReveal", "phaseGameOver", ... ]

connect() {
  this.channel = consumer.subscriptions.create(
    { channel: "Games::XChannel", room_code: this.roomCodeValue, player_id: this.playerIdValue },
    { connected: () => this.onConnected(), received: (data) => this.handleMessage(data) }
  )
}

handleMessage(data) {
  switch (data.action) { /* route to handlers */ }
}

showPhase(name) {
  ["phaseWaiting", ...].forEach(p => {
    this[`${p}Target`].classList.toggle("hidden", p !== name)
  })
}
```

- **Host** = `player_id` is blank. Host calls `channel.perform("start_game_loop", {})` in `onConnected()`.
- **Player** = `player_id` from `session[:player_id]`.
- Always `unsubscribe()` and `clearInterval()` in `disconnect()`.
- Inject CSS animations once via `<style id="...">` — check for existing tag before inserting.

### Get Ready Countdown (every game)

Every game opens with a 5-second "Get ready!" countdown on the TV and every phone before its first round, so all the players are looking at their screen when it starts. It lives in `app/javascript/controllers/shared/get_ready.js` (full-screen overlay, a tick each second); don't write a game-specific version.

- **Server:** the game loop starts with it, before round 1: set `status: "get_ready"` and `ready_ends_at` (`Time.now.to_f + GameServices::Base::GET_READY_SECONDS`) in `game_state`, broadcast `{ action: "get_ready", seconds: }`, sleep it. Also on Play Again (the loop starts again).
- **Host and player controllers:** `case "get_ready": showGetReady(data.seconds)`; call `hideGetReady()` in `disconnect()` and when the first round arrives. A phone that joins or reloads during it shows what's left from the state snapshot: `showGetReady(secondsUntil(state.ready_ends_at))`.
- Tests shrink `GameServices::Base::GET_READY_SECONDS`.
- Done in: Sequence Memory, Crowd Says, Count Up, Draw Impostor. Letter Wheel has its own older intro (phase `intro`). The other games don't have it yet.

### Host Game Menu (every game, nothing to add)

`rooms/playing` renders `shared/_host_game_menu` for the host: a ⋯ button in the top-right corner with Change settings and Change game. Both ask first, end the game for everyone and keep the room, code and players (`rooms#change_game` with the same game; `next: "games"` then opens the games for the room). The button fades out after 3 s without mouse, touch or keys (`host_game_menu_controller`), since many games show the room code in that corner. A game loop must stop when the room leaves the game: ClaimedLoop does it (it requires `status: "playing"`); loops without it check `stopped?` (`ApplicationCable::Channel`) between steps and in their waits.

### Game Over Screen (every game)

Render `rooms/games/_change_game` on the host's game-over overlay (plus `game_over_ad`). It adds the join QR (bottom-right corner, big screens), "Change settings" (`change_game` with the same game, so phones go back to the lobby) and "Change Game". A game must set `room.status = "finished"` at game over and call `broadcast_start` in `setup_game!`: that's how a player who joined from the QR reaches the next game.

### Winner Celebration (every game)

Every game plays the same celebration on the winning player's phone at game over: confetti plus a
pop-in on the game-over title. It lives in `app/javascript/controllers/shared/celebration.js`. Don't
write a game-specific version.

```javascript
import { celebrateWin, isTopScore } from "controllers/shared/celebration"

onGameOver(data) {
  // … fill in the game-over screen, show the phase …
  if (isTopScore(data.scores, this.playerIdValue)) celebrateWin(this.gameOverTitleTarget)
}
```

- Call it **after** the game-over phase is visible, so the pop on the title shows.
- `isTopScore` counts tied players as winners. Games with an explicit winner (e.g. `data.winner_id`) use that instead.
- `celebrateWin()` without an element still plays the confetti.
- `confetti(count)` and `pop(el)` are also exported for other moments (board cleared, host game over).

### Mongoid `game_state` Patterns

```ruby
# Atomic nested-field update — preferred for mid-game partial updates
@room.atomic_set("game_state.scores" => scores, "game_state.status" => "collecting")

# ⚠️ Don't use Mongoid's @room.set("game_state.x" => …): on a Hash field it writes the WHOLE
# game_state from the in-memory copy, wiping writes made by other connections (player answers).
# For "write only if …" (e.g. one answer per player) use Room.collection.update_one with a filter.

# Full document update — used in setup_game! and status transitions
@room.update!(status: "playing", game_state: @room.game_state.merge({ ... }))

# Always reload before reading state inside background threads
@room.reload
```

### Routing

```
GET   /                        → home#index
GET   /games                   → games#index (catalog; ?room=CODE = change-game mode)
GET   /games/:slug             → games#show (public SEO game page + Start game)
POST  /rooms                   → rooms#create
GET   /rooms/:id               → rooms#show (lobby + QR)
PATCH /rooms/:id               → rooms#update (config)
POST  /rooms/:id/start         → rooms#start → GameFactory → setup_game!
GET   /rooms/:id/playing       → rooms#playing (renders game partial)
POST  /rooms/:id/change_game   → rooms#change_game
GET   /join/:code              → rooms#join
POST  /join/:code              → rooms#player_join
GET   /<admin_path>            → admin/dashboard#show (hidden super admin, Devise login at /<admin_path>/login)
```

### Admin & Stats

- **`Event`** — append-only log for the admin stats: `room_created` (Room `after_create`), `player_joined` (Player `after_create`), `game_rated` (`rating` like / dislike from the game-over card, `POST /rooms/:id/rating`, one per player per room and game), `game_started` (wrapped around every service's `setup_game!` by `GameServices::Base::TrackStart`; `again: true` for play again). Never store nicknames. Days are counted in **UTC**. `bin/rails events:backfill_rooms` rebuilds `room_created` for old rooms (players and games played can't be rebuilt: players are deleted when they leave).
- **Admin** — Devise `AdminUser` (lockable, timeoutable, trackable; no sign-up or password reset). The address is the secret `admin_path` in the encrypted credentials (dev/test fall back to `/admin` without it; production has no admin without it). Never link to it, put it in the sitemap or robots.txt. Admin pages use `layouts/admin` (no ads, noindex) and inherit `Admin::BaseController`.
- **Dashboard** — `AdminStats` (app/services/admin_stats.rb) counts everything with Mongo aggregations on `Event`: rolling periods (today / 7 / 30 days / all) compared with the window before, 30 UTC days per day for the server-drawn SVG charts (`AdminHelper#admin_daily_chart`), and the game ranking by games played. Stats tests use a random far-past `now:` each, since tests share one DB in parallel.
- **Menu** (`AdminHelper#admin_menu`, in `layouts/admin`): Dashboard (the admin root), Rooms, Games, Challenges (see *Solo Games*) and Blog. Add new admin pages there.
- **Blog** (`Post`, `Admin::PostsController`): one post per language (`locale` en/es), Markdown `body` rendered by `BlogHelper#blog_markdown` (commonmarker drops raw HTML, then `sanitize` with a tag list; `# ` becomes h2), `slug` unique per language (never change it once live), `meta_title` / `meta_description` (≤160), `youtube_url` (`YoutubeLink.id`, shared with `Game#youtube_id`), related `games`. `active` + `published_at` (set the first time it's turned on; a future date = scheduled) decide `Post.published`. `translation` links the English and Spanish versions; `#link_translation` keeps both sides in step. Article styles: `.blog-body` in `application.css`. The admin preview (`admin/posts#show`) shows it as the blog will. Public pages: `/blog` and `/blog/:slug` (`BlogController`, `blog/`), live posts of the page's language only; `show` skips the preferred-language redirect, and a slug opened in the other language goes to its translation (or that language's blog). Hreflang comes from `@alternate_urls` (`LocaleHelper#page_alternates`), since slugs differ per language. BlogPosting JSON-LD, sitemap (blog index only once a post is live), footer link; an empty blog index is noindex. Ads on a post: `blog_top` (under the title), `blog_middle` (in-article, `fluid` / `in-article`) between the pieces of `BlogHelper#blog_body_parts` (at each `[ad]` line the author writes, up to 2, else once near the middle before a heading, only in posts of 500+ words) and `blog_end`. `tags` (admin "Tags" box, `Post#tag_list=`: lowercase-dashed, ≤5, the same English tags in both languages) go to GA4 and the JSON-LD `keywords`: each post page sends `blog_view` (post_slug, post_title, post_language, post_tags, post_topic = first tag) and one `blog_topic_view` per tag (`topic`), via `AnalyticsHelper#blog_view_analytics_tag` (skipped on Turbo's cached preview).
- **Games** (`Admin::GamesController`, one form for every game): the catalog position (blank = by popularity), the Shown switch (`listed`) and the players' 👍/👎 votes (`Event.ratings_by_game`).
- **Christmas mode** (`SiteSetting#christmas`, the switch at the top of the Games page, `Admin::SettingsController`): Santa hat on the logo (`shared/_santa_hat`, also `public/icon-christmas.svg` as the tab icon), lights under the header (`shared/_christmas_lights`), snow (`snow_controller.js`) and a snowdrift along the bottom of the footer (`shared/_snow_drift`), plus a header link to the Christmas page with a tree character (`shared/_christmas_link`), and a little snow on the top edge of about a third of the game cards (`games/_card_snow`, picked by the game's code). Player avatars wear the Santa hat everywhere, game screens included (`controllers/shared/avatar` reads `data-christmas` on `<html>`); its tip pokes above the avatar, so don't clip avatar containers (`overflow-hidden`) right at their edge on the public pages only, never on room or game screens. `SiteSetting` is read once per 30 s per process; check it with the `christmas?` helper. Tests stub `SiteSetting.christmas?` rather than saving it (one shared DB). Christmas mode also swaps the home page's default title/description (`seo.christmas_*`) and shows a banner to the Christmas page. New rooms (and Change game) start with the game's Christmas option picked (`RoomsController::CHRISTMAS_SETTINGS`): Billionaire `pack`, Doodle Dash `word_source`, Mind Match `theme` (`CHRISTMAS_CATEGORIES`), Letter Wheel `level` (`christmas.{en,es}.yml`, 3 clues per letter, not in the mix), Crowd Says `pack` Guess the Color `mode` (`config/guess_the_color/christmas.yml`, works like real_world) and Character Hunt `theme` (christmas: scenes christmas_market / ice_rink / snowy_village drawn in `character_hunt/scene.js`; Santa hats, elf hats, antlers, Santa beards, jumpers, presents, candy canes in `config/character_hunt/characters.yml`). The TV's game screen also plays a short Jingle Bells opening with sleigh bells when it opens (`christmas_jingle_controller.js`, Web Audio through `shared/sound`; with the sound still off it waits up to 10 s for the tap).
- **Christmas games page** (`/christmas-games`, `PagesController#christmas`, `pages/christmas{,.es}.html.erb`): live all year (sitemap, footer link), so it keeps ranking. Games per get-together in `PagesController::CHRISTMAS_OCCASIONS` (hidden games are left out); the Billionaire question count comes from the DB. Its first section has the Santa-and-family picture (`public/christmas/`, WebP 400/640 from the PNG) and an ad right after it. Its share images (`public/christmas/og.png`, `og-es.png`) come from that picture: `bin/rails games:christmas_og` (same card as the games' `games:og_images`, both via `OgImage` in `lib/tasks/games.rake`).
- **Header width:** it must fit 320px phones. Under 640px the wordmark drops its name, and under 400px the Home link and the language picker's globe hide; check new header items at 320–600px.
- **Rooms** (`Admin::RoomsController`): every room newest first, 50 a page, filtered by status, game or code; a room's page shows its players now (online/offline, score), its `Event` history and the raw `game_state`. Admin pages are English only and times are UTC.
- `bin/rails admin:create EMAIL=…` creates an admin or resets the password (asks in a terminal; prints a generated one when there's no terminal, e.g. `script/aws_run.sh`). Also `admin:list`, `admin:delete EMAIL=…`.

### Solo Games and the Weekly Challenge

Some games can also be played alone on one screen (`SoloGames::GAMES`: Sequence Memory and Color Chain). Same `Game` record, no Room, Player or ActionCable: the page runs the game itself.

- **Rules** (`app/services/solo_games.rb`, the only place with the numbers): play until the first wrong tap or until a round's time runs out (`BASE_MS + MS_PER_STEP` per step). A finished round scores `round × POINTS_PER_ROUND` plus a speed bonus of up to the same again. The sequence comes from a seed (mulberry32); `controllers/solo/rules.js` is the JS half and gets the numbers from the page (`SoloGames.rules`). Both must give the values in `test/fixtures/files/solo_sequences.json` (made with Node; the Ruby test checks it — re-check the JS with Node after changing it).
- **Pages:** `/solo-games` (`SoloGamesController#index`, site header, indexed, in the sitemap): each game's challenge (time left via `time_left_controller`, top 10), how it works, past challenges, FAQ. `/solo-games/challenges/:code` (`#challenge`, noindex): the whole leaderboard (top 100). `/solo-games/:slug` (`SoloController#show`, noindex, no header/footer): the game (`solo_game_controller.js`): Get ready (3 s), the board shows the sequence, then takes the taps; the 10 best runs stay in localStorage (`solo_best_<code>`). Links: footer, the two games' pages ("Play it solo"). Share image: `bin/rails games:solo_og` → `public/solo-games/og{,-es}.png`.
- **Weekly challenge** (`Challenge` + `ChallengeEntry`): made by hand on the admin **Challenges** page (list, leaderboards, remove an entry, new challenge; times in UTC; a game can't have two at once). While one is live, every solo run of that game plays its seed and asks for a nickname. `POST /solo-games/challenges/:code/entries` gets only each round's time: the server rejects impossible times (`SoloGames.implausible`) and works out the score itself. One row per device (a random `device_token` in localStorage, unique index), keeping its best run and counting every run. The checks stop casual cheating only: the seed is on the phone.
- **Stats:** `Event` `solo_played` (`Event.record_solo`, with `challenge_id` for challenge runs; practice runs via `POST /solo-games/:slug/played`), shown on the admin Challenges page. GA: `solo_started` / `solo_finished` (`mode: "solo"`, `challenge: yes/no`, `rounds`, `score`; never the nickname). The privacy pages (sections 1, 2, 4, 6) describe the public leaderboard and the local storage; keep them in step.
- Adding a game: an entry in `SoloGames::GAMES`, its board in `solo/show` and its flash/sound in `solo_game_controller`, plus the strings and the fixture.

### Languages (i18n)

English and Spanish (`config/initializers/locale.rb`). Strings live in `config/locales/en.yml` / `es.yml` with the same keys.

- **URLs:** English has no prefix (`/games`), Spanish uses `/es` (`/es/games`); routes sit in `scope "(:locale)"`. `default_url_options` adds the prefix, so always build links with route helpers, never hard-coded paths on public pages. Slugs are the same in both languages.
- **Header picker** (`shared/_locale_picker`) → `GET /language?lang=es&return_to=…` (`LocalesController`) sets the `locale` cookie and returns to the same page in that language. Unprefixed public pages redirect to `/es` when the cookie (or, on a first visit, `Accept-Language`) prefers Spanish.
- **Rooms keep their language:** `Room#locale` is set from the page that created the room. `RoomsController#room_locale` (and `GamesController` in change-game mode) force that language whatever the URL or cookie, so a phone scanning the QR code sees the host's language. Room screens have no picker.
- **In-game strings** live in `config/locales/games/<code>.en.yml` / `.es.yml`: the view's lazy keys (`rooms.games.<code>.index.*`) and the JS keys (`js.<code>.*`). Words every game uses (Room:, GAME OVER, Play Again, place titles…) are in `games/shared.*.yml`. A page only embeds its own game's `js.<code>` strings.
- **JS strings:** `import { t, num, placeTitle } from "controllers/shared/i18n"` → `t("game.key", { name })` (`%{name}` interpolation, `one`/`other` plurals with `count`), `num(1000)` formats in the room's language, `placeTitle(rank)` gives "🥇 You Win!" / "2nd Place". Tests fail when a `t("…")` key in the JS is missing in either language, and the test env raises on missing view keys.
- **Escape player text in HTML:** nicknames, guesses and words are typed by players. Use `textContent`, or `escapeHtml()` from `controllers/shared/html` (or the controller's `esc`) before putting them in an `innerHTML` template — also when they go through `t()`.
- **Game content per language:** every room gets content in its own language.
  - Billionaire: `db/questions/how_want_be_billionare/*.yml` (English) and `es/*.yml` (Spanish, same order and points). Fisherman: `db/questions/fisherman/{en,es}.yml`. Both models include `LocalizedQuestion` (`locale` field; no locale = English; a language with no questions falls back to English). Re-run the import tasks after editing.
  - Doodle Dash: `config/doodle_dash/words.yml` / `words.es.yml`; `blocked_words.yml` covers both languages (keep drawable words out of it — a test checks).
  - Mind Match: `MindMatch::CATEGORIES` per locale; `normalize_word` (shared `WordMatch`, also used by Letter Wheel and Crowd Says; `WordMatch.bare` also drops a leading article) ignores accents and folds English or Spanish plurals by room language.
  - Matching Pairs: `Catalog::LABELS["es"]` names every card (image alt text).
- **SEO:** each public page has hreflang alternates + `og:locale`; the sitemap lists every page in both languages.
- **Game content:** `Game::TRANSLATED_FIELDS` (name, description, tagline, how_to_play, faq…) read `translations[locale]` and fall back to English; the Spanish lives in each `db/seeds/games/<code>.yml` under `translations: es:`. Re-run `bin/rails db:seed` after editing.
- **Prose pages** (about, privacy, contact, christmas) are one template per language (`about.es.html.erb`); keep both in sync. Everything else uses lazy keys (`t(".title")`). A test fails when en.yml and es.yml don't have the same keys.

### Frontend

- **Tailwind CSS** via `tailwindcss-rails`. Dark theme: `bg-slate-950` base, `bg-slate-800` cards, `border-slate-700` borders. Per-game accent colors (violet for Mind Match, cyan for Submarine Combat, etc.).
- **Stimulus** auto-loaded via `eagerLoadControllersFrom("controllers", application)` — no manual registration.
- **Importmap** — no Node/bundler. Use ES6 `import` only.
- Turbo is available but game views use direct DOM manipulation via Stimulus, not Turbo Frames.
- **No gradients** anywhere new: solid colours only (DESIGN.md "The No-Gradient Rule").
- **Site styles** (`app/assets/tailwind/application.css`): buzzer buttons `btn` (+ `btn-secondary` / `btn-pink` / `btn-go`, `btn-sm` / `btn-lg`), `chip`, `eyebrow`, `text-display`; display face Bricolage Grotesque (`font-display`, self-hosted in `app/assets/fonts`; public-page h1–h3 get it automatically). A new folder under `app/assets` needs a server restart before Propshaft serves it.
- **Site motion:** `reveal` (`data-reveal`, `data-reveal="scale"`, `data-reveal-stagger`), `marquee`, `tilt`, `site-header` controllers. Motion (motion.dev) is pinned as `motion` (single vendored file, not preloaded); import it inside the controller that needs it.
- **Player avatars:** every player has a blobatar made from their nickname (vendored `blobatar`, pinned in importmap). In JS use `avatar(nickname, "size-10")` (element) or `avatarHtml(nickname, "size-10")` (HTML string, safe in templates) from `controllers/shared/avatar`; in ERB use `player_avatar(nickname, classes)` (`RoomsHelper`, filled in by `avatar_controller.js`). Show it next to the name on the join preview, the lobby and every leaderboard/scoreboard, including new games.
- **Sound:** every game sound goes through `controllers/shared/sound`: mp3s with `soundFile(url)` (in place of `new Audio`: `play()`, `pause()`, `loop`), Web Audio on the page's one `audioContext()`, checked with `canPlay()`. Any tap on the page turns sound on (iPhones need a tap on the page itself, and only on the finger lifting); a sound asked for before that is skipped and shows the "Tap for sound" chip (`shared/_sound_chip`, on `rooms/playing`). Never `new Audio` or `new AudioContext` in a game.
- **Game art:** show game pictures with `game_art_tag` (not `game_image_tag` directly) on public pages. Every game's image is text-free (ElevenLabs `gpt-image-2`, low quality, 640×960, ~36 credits); a game not yet in `TEXT_FREE_IMAGES` shows a solid set-colour placeholder.

### Infrastructure

- **MongoDB** via Docker Compose. `config/mongoid.yml` for connection.
- **ActionCable** uses `async` adapter in dev, **Redis** (`REDIS_URL`) in production (`config/cable.yml`).
- **Funnel:** visitor → `select_game` → `room_created` → `game_started` → `game_finished` → `play_again`. Read every step against this order. `players_joined` runs alongside it, once per player from `room_created` on.
- **Google Analytics** (`AnalyticsHelper#google_analytics_tag`, first in `<head>` of `layouts/application`): production only, ID from the `GA_MEASUREMENT_ID` env var (unset = no tag). Mentioned in the privacy pages (section 4). Funnel events: `select_game` (Start game buttons, `select_game_analytics(game)` + `analytics_controller.js`; no room yet, so only `game` and `game_language`), `room_created` and `players_joined` (server-queued with `track_analytics`, sent on the next page; `players_joined` from the player's phone), `game_started` / `play_again` / `game_finished` (`Room#broadcast_analytics` on status change → RoomChannel → only the host's screen sends them, via `room_players_controller`, and with the room open in two host tabs only the tab holding the browser lock sends). Inside a room every event has `Room#analytics_params`: `game`, `game_name` (old name of `game`), `room_code`, `player_count`, `game_language`. Starts of a game are `game_started` + `play_again`, so `game_finished` can be higher than `game_started`. New games get the last three for free as long as they set `room.status` to `playing` / `finished`. `suggested_game`: a tap on one of the 3 games suggested on the host's game-over screen (`suggested_game_analytics`): `game` is the suggested one, `from_game` the one just played, plus `room_code`, `player_count`, `game_language`. `game_rating` (`rating`: like / dislike) and `social_follow` (`network`: instagram / facebook, `placement: "game_over"`): sent from players' phones by the "Did you like it?" card (`shared/_game_rating`, `game_rating_controller`, every game, nothing to add per game). It slides up 4 s after the room turns `finished` (`room_players_controller` dispatches `room-players:finished` on the `game_finished` message), or at once when a phone opens on the game-over screen; once per room and game per phone (localStorage); the vote is also saved as a `game_rated` Event for the admin Games page; then shows the Instagram and Facebook links (`SeoHelper::SOCIAL_LINKS`). Same params as the room's other events. Never send nicknames or other player text.
- **Microsoft Clarity** (`AnalyticsHelper#clarity_tag`, after GA in `<head>`): session recordings + heatmaps, production only, project ID from the `CLARITY_PROJECT_ID` env var, else `clarity_project_id` in the encrypted credentials (unset = no tag). Nothing is masked by the site (the owner's choice, 2026-11-19): recordings show the game screens with nicknames and answers, and the privacy pages say so; only Clarity's own masking setting applies. EU/UK/Swiss visitors: Clarity keeps its cookie (one session across pages) only with consent, so `CLARITY_CONSENT_JS` passes the AdSense consent message's answer (IAB TCF purpose 1, via `__tcfapi`) to `clarity("consentv2")`, and keeps it in localStorage (`clarity_consent`) to pass on again on pages without AdSense (join, lobby, game screens), where each full page load would otherwise start a new session. In the privacy pages (section 4).
- **Google AdSense** (`AdsHelper`): ads only on `ADS_ALLOWED` pages with real content (Home, Games catalog, game pages, About, Christmas games) plus the host's Game Over screen. Never on the lobby, join, settings, contact, privacy or players' phones (AdSense policy: no ads on waiting/navigation screens or thin pages). Keep game `age` at 8+ so the site doesn't read as child-directed (COPPA). Never return 406 to old browsers: `RoomsController#allow_browser` only sets `@outdated_browser`, which shows an update banner. This did not end the "site not available" rejections, and the reviewer's browser is unknown (our logs have no User-Agent).
- **Caddy** (`terraform/files/Caddyfile`): access log at `/data/logs/access.log` inside the container (IP, browser, status; cookies redacted; `/assets` skipped; up to 30 days). Rails' docker logs last only about 2 days. `bin/deploy` doesn't copy the Caddyfile: write it to `/opt/game_platform/Caddyfile` in place (a `mv` breaks the bind mount) and run `caddy reload`. Never use `terraform apply` for it: the file is in `user_data`, which replaces the instance. `script/aws_latency.sh` summarises request times, memory and CPU credits from it.
- **CI** (GitHub Actions): RuboCop → Brakeman/bundler-audit → unit tests → system tests.

### Known Issues

- `Fisherman::Question` has a typo: field is `answerds` (not `answers`). The service and game_state reference this typo — do not "fix" it without updating all references.
- `p` debug statements exist in `FishermanChannel` and `MillionaireChannel` — not production-safe.
- `HowWantBeBillionareChannel` uses BSON::ObjectId casting with rescue blocks for question ID lookups.
