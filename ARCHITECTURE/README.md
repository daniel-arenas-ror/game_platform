# Architecture & Documentation

Comprehensive documentation for the Grouparty game platform architecture, features, and guidelines.

## Quick Links

| Topic | File | Purpose |
|-------|------|---------|
| **Platform Overview** | [OVERVIEW.md](OVERVIEW.md) | Main architecture guide, models, patterns, infrastructure |
| **Blog Feature** | [BLOG.md](BLOG.md) | CMS for articles, SEO, analytics, localization |
| **Game Details** | [GAMES/](GAMES/) | 18 games with rules, decisions, technical specs |

## Structure

```
ARCHITECTURE/
├── README.md           (you are here)
├── OVERVIEW.md         (shared architecture, models, patterns, infrastructure)
├── BLOG.md             (blog CMS feature)
└── GAMES/
    ├── README.md       (game index & navigation)
    ├── FISHERMAN.md
    ├── BILLIONAIRE.md
    ├── ... (16 more games)
    └── (future: PAYMENTS, ADMIN, etc.)
```

## Working on Something?

**Pick your starting point:**

### "I'm building a new game"
1. Read [OVERVIEW.md](OVERVIEW.md) → *Adding a New Game* section (file checklist, patterns)
2. Read [GAMES/README.md](GAMES/README.md) for game structure overview
3. Pick a similar game's file (e.g., [GAMES/DOODLE-DASH.md](GAMES/DOODLE-DASH.md)) as a template
4. Create your game file and implement each phase

### "I'm editing an existing game"
1. Find the game in [GAMES/](GAMES/) (e.g., [GAMES/LETTER-WHEEL.md](GAMES/LETTER-WHEEL.md))
2. Read **Game Rules** for what the feature should do
3. Read **Technical Details** for implementation patterns
4. Use **Files** section to find where code lives

### "I'm working on the blog"
1. Read [BLOG.md](BLOG.md)
2. Find your task in **Admin Interface**, **Public Pages**, or **Implementation Files**

### "I need architecture patterns"
1. Read [OVERVIEW.md](OVERVIEW.md)
2. Jump to the section: ActionCable, Stimulus, Get Ready Countdown, Winner Celebration, etc.

## Shared Patterns

Every game uses these:
- **Get Ready Countdown** — 5-second intro (see OVERVIEW.md)
- **Winner Celebration** — Confetti + pop (see OVERVIEW.md)
- **Shared Reactions** — Emoji button on phones (see OVERVIEW.md)
- **Loop Management** — `ClaimedLoop` for game loops (see OVERVIEW.md)
- **Player Removal** — `PlayerRemover` hooks (see OVERVIEW.md)

**Key files** referenced across games:
- `app/services/game_services/base.rb` — Shared game service helpers
- `app/channels/applications_cable/channel.rb` — Shared channel helpers
- `app/javascript/controllers/shared/` — Shared JS libraries (get_ready, celebration, etc.)
- `config/locales/` — i18n strings (English + Spanish)

## Adding New Documentation

**Naming convention:**
- Feature files: `FEATURE-NAME.md` (e.g., `PAYMENTS.md`, `ADMIN.md`)
- Game files: Keep in `GAMES/` with kebab-case names (e.g., `GAMES/TACO-BATTLE.md`)

**Structure template:**
```markdown
# FEATURE-NAME

Brief description. See OVERVIEW.md for shared patterns.

## Overview / Rules / Model

## Key Decisions

## Technical Details

## Implementation Files

## Related

## Working on X
```

## Document Guide

Each file contains:
- **What it's for** — Purpose & scope
- **Rules/Mechanics** — How it works
- **Decisions** — Design trade-offs made
- **Technical Details** — Code patterns, models, streams
- **Implementation** — File inventory
- **Related** — Links to other docs
- **How to apply** — Working on this feature

## Future Sections

Ideas for adding here (as you build them):
- `PAYMENTS.md` — Subscription/payment handling
- `ADMIN.md` — Admin dashboard details
- `DEVOPS.md` — Deployment, scaling, monitoring
- `TESTING.md` — Test strategies, fixtures
- `PERFORMANCE.md` — Caching, optimization
- `SECURITY.md` — Authentication, authorization, secrets

## Questions?

**Can't find what you're looking for?**
1. Check OVERVIEW.md's table of contents (Cmd+F / Ctrl+F)
2. Check the specific game's file in GAMES/
3. Search for the feature name in BLOG.md
4. If still missing, it's a gap in the docs — add it!

---

**Last updated:** December 12, 2026
