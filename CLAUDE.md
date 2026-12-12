# CLAUDE.md

Guidance for Claude Code working with this repository.

## 📚 Documentation Structure

All detailed architecture and feature documentation is in the **`ARCHITECTURE/`** folder for easy discovery and future expansion:

| Folder/File | Purpose |
|-------------|---------|
| **[ARCHITECTURE/README.md](ARCHITECTURE/README.md)** | 📌 **START HERE** — Navigation guide & quick links |
| **[ARCHITECTURE/OVERVIEW.md](ARCHITECTURE/OVERVIEW.md)** | Main architecture, models, patterns, infrastructure |
| **[ARCHITECTURE/BLOG.md](ARCHITECTURE/BLOG.md)** | Blog CMS feature details |
| **[ARCHITECTURE/GAMES/](ARCHITECTURE/GAMES/)** | 18 games with rules, decisions, technical specs |

## Quick Navigation

**Working on a game?**
→ See [ARCHITECTURE/GAMES/README.md](ARCHITECTURE/GAMES/README.md)

**Working on the blog?**
→ See [ARCHITECTURE/BLOG.md](ARCHITECTURE/BLOG.md)

**Need architecture patterns?**
→ See [ARCHITECTURE/OVERVIEW.md](ARCHITECTURE/OVERVIEW.md)

**Lost?**
→ Start at [ARCHITECTURE/README.md](ARCHITECTURE/README.md)

## 🎮 Creating a New Game

**Workflow:** Concept → Clarify → Plan → Review → Build → Docs

When you pitch a new game idea, I automatically follow a structured 6-phase workflow:

1. **CONCEPT** — You pitch the game
2. **CLARIFY & SUGGEST** — I ask clarifying questions, suggest improvements, confirm lock-in
3. **PLAN** — 5-phase implementation plan (Backend → Frontend → Tasks → Polish → Documentation) + Critical Decisions
4. **REVIEW** — You review the plan
5. **BUILD** — Execute the plan
6. **DOCUMENTATION** — Create ARCHITECTURE/GAMES/{slug}.md + /games/{slug} SEO page

**How to use:** Just pitch a game idea and I'll guide you through. The workflow is enforced by the `new-game-setup` skill (tested with TDD, holds up under pressure).

**Example:** "New game idea: Dice Race—players roll dice, highest sum wins a point, first to 5 wins."

See [game_development_workflow.md](/.claude/projects/-Users-pibox-Documents-projects-RoR-game-platform/memory/game_development_workflow.md) for details.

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

## Project At A Glance

**What:** Real-time multiplayer game platform. Host creates a Room, shares QR code, players join via phones. Games run over WebSockets (ActionCable).

**Tech Stack:**
- Rails 7+ (Ruby)
- MongoDB (Mongoid)
- ActionCable (WebSockets)
- Stimulus (JS framework)
- Tailwind CSS
- English + Spanish (i18n)

**Games:** 18 games (Doodle Dash, Haunted House, Billionaire, etc.) — see [ARCHITECTURE/GAMES/README.md](ARCHITECTURE/GAMES/README.md)

**Key features:**
- Real-time multiplayer via ActionCable
- Get-ready countdown (every game)
- Winner celebration (every game)
- Player reactions (emoji floats)
- Blog CMS with analytics
- Admin dashboard (stats, rooms, games)
- Solo modes (Sequence Memory, Color Chain)
- Christmas seasonal mode
- Google AdSense integration
- Google Analytics + Clarity session recording

## For Quick Reference

**Don't remember where something is?** Use Cmd+F / Ctrl+F in [ARCHITECTURE/OVERVIEW.md](ARCHITECTURE/OVERVIEW.md) to search:
- Model names (Game, Room, Player)
- Feature names (Get Ready, Winner Celebration)
- File paths (app/services, app/channels)
- Technical terms (ActionCable, Stimulus, Mongoid)

## Git & PRs

Before committing, ensure:
- RuboCop passes (`rubocop`)
- Brakeman passes (`brakeman`)
- Tests pass (`bin/rails test`)

Commit messages should be clear and reference the feature/bug being fixed.

---

**All architecture details are in [ARCHITECTURE/](ARCHITECTURE/) for easy navigation and future expansion.**
