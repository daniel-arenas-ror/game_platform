# CLAUDE.BLOG.md

Blog feature for the Grouparty platform. See `CLAUDE.md` for shared patterns (admin infrastructure, localization, etc.).

## Overview

The blog is a content management system for publishing articles about games, tips, and platform updates. Posts support Markdown, Spanish/English translations, ads, and SEO features.

**Key features:**
- One post per language (English + Spanish, separate slugs)
- Markdown body with sanitization (no raw HTML)
- Language-specific publication (live posts only shown for that language)
- Related games tagging
- Ads between paragraphs
- GA4 analytics per post + tag
- JSON-LD BlogPosting schema
- Automatic sitemap + hreflang

## Data Model

### Post

**Core fields:**
- `locale` — `en` or `es` (one post per language)
- `slug` — unique per language, never change once live (URL path)
- `body` — Markdown, rendered via `BlogHelper#blog_markdown`
- `meta_title` — ≤160 characters (SEO title tag)
- `meta_description` — ≤160 characters (SEO meta description)
- `active` — Boolean (is this post published?)
- `published_at` — Timestamp (set first time `active` is turned on; can be future for scheduled posts)
- `youtube_url` — Optional YouTube link (shared with `Game#youtube_id`)
- `tags` — Comma-separated tags (lowercase-dashed, max 5; same English tags in both languages)
- `translation` — Foreign key linking English ↔ Spanish versions

**Related:**
- `has_many :games` (through `BlogGameAssociation`) — games mentioned in the post

## Admin Interface

### Creating/Editing Posts

**Path:** `/admin/posts`

**Form fields:**
- **Title** (body in Markdown, renders via commonmarker)
- **Meta Title** (SEO, ≤160)
- **Meta Description** (SEO, ≤160)
- **YouTube URL** (optional click-to-play video under title)
- **Tags** (dropdown/input, lowercase-dashed, comma-separated, max 5)
- **Related Games** (checkboxes to link games)
- **Active toggle** (publish/unpublish)
- **Language picker** (en / es)
- **Link Translation** button (keeps English ↔ Spanish versions in sync)

### Preview

**Path:** `/admin/posts/:id` — Shows the post exactly as it appears on the public blog.

**Important:** Preview uses the same styling as the live blog page, so WYSIWYG preview is accurate.

## Markdown Rendering

**Tool:** `BlogHelper#blog_markdown` (uses commonmarker + sanitize)

**Features:**
- `# ` → becomes `<h2>` (h1 is reserved for page title)
- Paragraphs, lists, links, bold, italic all supported
- **Raw HTML is dropped** (security: no `<script>`, `<iframe>`, etc.)
- **Allowed tags:** limited set via `sanitize` gem config
- **[ad] markers** — author writes this to place ads in the body

**Output:** Safe HTML wrapped in `.blog-body` div (styles in `application.css`)

## Ad Placement

**Positions:**
- `blog_top` — Under the article title (above body)
- `blog_middle` — Between paragraphs in the body
- `blog_end` — After the article

**Rules:**
- Up to 2 `blog_middle` ads per post (at `[ad]` lines author writes)
- If author doesn't write `[ad]` lines, one ad appears mid-article (before a heading, only in posts 500+ words)
- Fluid or in-article format (`fluid` / `in-article`)

**Ad slots:** `BlogController` and `AnalyticsHelper` tell the view which slots to render.

## Public Pages

### Blog Index

**Path:** `/blog` (English) / `/es/blog` (Spanish)

**Features:**
- Lists all published posts for that language
- Language-specific: English post at `/blog/slug-en`, Spanish at `/es/blog/slug-es`
- If a slug is opened in the wrong language, redirects to its translation (or that language's blog)
- **SEO:** Noindex if no live posts yet; sitemap includes blog index (only after first live post)
- **Hreflang:** Each language's index links to the other's

### Post Page

**Path:** `/blog/:slug` (language from cookie/URL)

**Features:**
- Shows the post body with ads (`blog_top`, `blog_middle`, `blog_end`)
- **Article title** in `<h1>` (page's only h1; Markdown `# ` becomes h2)
- **YouTube video** (optional, click-to-play thumbnail)
- **Meta tags:** title, description from post fields
- **BlogPosting JSON-LD:** schema.org structure for search engines
- **Language handling:** 
  - English `/blog/:slug`, Spanish `/es/blog/:slug`
  - Each language's post has the same slug as its translation (slugs never change)
  - Hreflang links to the other language's version
- **Related games:** Listed at bottom (if any tagged)
- **Social share:** Instagram/Facebook links in footer

## Tags & Analytics

### Tag System

**Rules:**
- Lowercase-dashed format (e.g., `game-tips`, `community`)
- Max 5 tags per post
- **Same English tags in both languages** (not translated)
- Stored in `Post#tag_list=` via acts-as-taggable-on gem

### GA4 Events

**On page view:**
- `blog_view` event (sent once per page view):
  - `post_slug` — the article's slug
  - `post_title` — article title
  - `post_language` — `en` or `es`
  - `post_tags` — comma-separated tags
  - `post_topic` — first tag (primary topic)

- `blog_topic_view` event (one per tag):
  - `topic` — the tag name

**Location:** `AnalyticsHelper#blog_view_analytics_tag` (skipped on Turbo cached preview to prevent double-counting)

## Localization

### Two-Language Model

**English posts:**
- Path: `/blog/:slug`
- Locale: `en`
- Slug unique to English version

**Spanish posts:**
- Path: `/es/blog/:slug`
- Locale: `es`
- Slug unique to Spanish version (can be same as English for consistency, but each language's post is a separate record)

### Language Routing

- `BlogController#show` skips the preferred-language redirect
- `config/routes.rb` has `scope "(:locale)"` for the blog routes
- Slugs opened in wrong language redirect to translation (or that language's blog)

### Translation Linking

**Admin feature:** `#link_translation` button keeps English ↔ Spanish versions in sync.
- Syncs `translation` foreign key
- Clicking in English post's form updates the Spanish version's link (and vice versa)

## SEO & Indexing

### Sitemap

- Blog index included (only after first post is live)
- Each post included (both languages)
- Updated dynamically as posts are published

### JSON-LD

**BlogPosting schema** on each post page:
- `headline` — post title
- `description` — meta description
- `author` — site name
- `datePublished` — published_at
- `keywords` — tags
- Used by Google Rich Results (enhanced search listings)

### Hreflang

**Automatic alternate language links:**
- Each post links to its translation
- Each language's blog index links to the other's
- Generated via `LocaleHelper#page_alternates`
- Prevents duplicate content penalties

### Robots/Noindex

- Empty blog index → `noindex` (no published posts yet)
- Once first post lives → `noindex` removed, sitemap added
- Individual posts → all indexed (no noindex)

## Related Games

**UI:** Checkboxes in admin to tag posts with related games.

**Display:** Related games listed at bottom of post page.

**Purpose:** Cross-link content (readers discover games mentioned in blog).

## Implementation Files

### Models

- **`app/models/post.rb`** — Post model, associations, validations
- **`app/models/post_tag.rb`** — Tags (via acts-as-taggable-on)

### Controllers

- **`app/controllers/admin/posts_controller.rb`** — Admin CRUD
- **`app/controllers/blog_controller.rb`** — Public blog pages (`index`, `show`)

### Views

- **`app/views/admin/posts/`** — Admin forms, preview
- **`app/views/blog/`** — Public blog index + post page
- **`app/views/shared/_blog_ad.html.erb`** — Ad slot partial (included in `blog/_index.html.erb`)

### Helpers

- **`app/helpers/blog_helper.rb`** — `blog_markdown` (Markdown → HTML), `blog_body_parts` (split body for ad placement)
- **`app/helpers/analytics_helper.rb`** — GA4 event tags (`blog_view_analytics_tag`)
- **`app/helpers/seo_helper.rb`** — JSON-LD generation

### Styles

- **`app/assets/tailwind/application.css`** — `.blog-body` article styles

### Seeds

- None required (posts created via admin)

## Workflow

### Publish a Post

1. **Admin → Blog** (or `/admin/posts/new`)
2. **Choose language** (English or Spanish)
3. **Write/paste Markdown** in body field
4. **Add meta title/description** (≤160 chars each)
5. *(Optional)* **Add YouTube URL** (click-to-play video)
6. *(Optional)* **Tag related games** (checkboxes)
7. *(Optional)* **Add tags** (lowercase-dashed, max 5)
8. **Save as draft** (leave `active` off)
9. **Preview** (`/admin/posts/:id` shows how it looks)
10. **Turn on `active`** when ready to publish
11. **For scheduled posts:** Set `published_at` to future date, turn `active` on
12. **Link translation** (if creating English + Spanish together)

### Edit a Post

- Changes live immediately (no need to republish)
- Slug must never change (it's the URL)
- Tags, games, ads all editable

### Schedule a Post

1. Write + save as draft (active = off)
2. Set `published_at` to future date
3. Turn `active` on
4. Post appears at scheduled time (checks `published_at` on each request)

## Rules & Constraints

1. **Slugs are permanent** — Never change once live (breaks links, SEO)
2. **Same tags across languages** — Don't translate tag names
3. **Markdown only** — No raw HTML (sanitized for security)
4. **One post per language** — Linked via `translation` foreign key
5. **Active toggle sets published_at** — Turning on `active` for the first time records the publish date
6. **Ad slots are automatic** — Don't manually add `<div class="ad">` in Markdown; use `[ad]` markers
7. **Blog index updates dynamically** — No cache invalidation needed
8. **GA4 events fire on page view** — Not on admin preview (Turbo skips them)

## Related

- **Admin infrastructure:** See `CLAUDE.md` section *Admin & Stats*
- **Localization:** See `CLAUDE.md` section *Languages (i18n)*
- **Game pages:** Similar SEO structure; see `CLAUDE.md` *Game page assets*
- **Ads:** See `CLAUDE.md` section *Google AdSense* for allowed pages
- **Analytics:** GA4 integration in `CLAUDE.md` *Google Analytics*
