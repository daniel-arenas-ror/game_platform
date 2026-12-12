# Game-Specific Documentation

This folder contains detailed rules, decisions, and technical specifications for each game in the platform.

## Games by Category

### Complex/Featured Games (All 4 Phases Complete)

| Game | Description |
|------|-------------|
| [Doodle Dash](DOODLE-DASH.md) | Pictionary-style drawing game |
| [Haunted House](HAUNTED-HOUSE.md) | Halloween Werewolf-style social deduction |
| [Monster Mash](MONSTER-MASH.md) | Halloween exquisite-corpse drawing relay |
| [Tug of War](TUG-OF-WAR.md) | Team math race with rope mechanics |
| [Color Chain](COLOR-CHAIN.md) | Colour-sequence memory game |
| [Letter Wheel](LETTER-WHEEL.md) | Pasapalabra-style alphabet clue game |
| [Crowd Says](CROWD-SAYS.md) | Top-10 answers guessing game |
| [Count Up](COUNT-UP.md) | Concentration grid race (find 1→N) |
| [Draw Impostor](DRAW-IMPOSTOR.md) | Drawing + deduction game |
| [Draw My Words](DRAW-MY-WORDS.md) | Describe a secret picture, others draw it, vote for the closest |

### Core/Original Games

| Game | Description |
|------|-------------|
| [Fisherman](FISHERMAN.md) | Social deduction with secret roles |
| [Billionaire](BILLIONAIRE.md) | Timed trivia with streaks and helps |
| [Battle City](BATTLE-CITY.md) | Tactical turn-based game |
| [Guess The Color](GUESS-THE-COLOR.md) | Color-matching with sliders |
| [Count Birds](COUNT-BIRDS.md) | Counting game |
| [Sequence Memory](SEQUENCE-MEMORY.md) | Repeat growing grid sequence |
| [Submarine Combat](SUBMARINE-COMBAT.md) | Ship placement + battle |
| [Mind Match](MIND-MATCH.md) | Word-matching telepathy game |
| [Soup of Numbers](SOUP-OF-NUMBERS.md) | Digit word-search race |

## File Structure

Each game file contains:
- **Game Rules** — What players do, scoring, settings
- **Key Decisions** — Design trade-offs for this game
- **Technical Details** — Streams, actions, game_state structure
- **Game Features** — What was built (by phase)
- **Related** — Links to shared systems it uses
- **Files** — Inventory of all code/config files

## Shared Patterns

Games use these shared components (defined in `CLAUDE.md`):
- **Get Ready Countdown** — 5-second intro before first round
- **Winner Celebration** — Confetti + pop-in on game-over title
- **Reactions** — Shared emoji reaction button on player phones
- **Loop management** — `ClaimedLoop` for game loop control
- **Word matching** — `WordMatch` for fuzzy text comparison

## Working on a Game

1. **Find the game file** in this folder
2. **Read the Game Rules** section for the design
3. **Check Technical Details** for implementation patterns
4. **Follow the Files section** for where code lives
5. **See Related** for shared systems to integrate

For shared architecture patterns, see the main `CLAUDE.md`.
