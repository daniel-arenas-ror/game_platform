# The public game pages (/games/:slug). Each game page is lit with its game's set accent.
module GamePagesHelper
  # Full class names, so Tailwind finds them when it scans this file. hex (the 300 step) is for
  # the share images made by `bin/rails games:og_images`. solid is the game's solid fill (art
  # placeholder, step numbers) and ink the text that reads on it; var is the accent as a CSS
  # colour variable, for arbitrary values like `hover:border-(--accent)` (style="--accent: var(…)").
  ACCENTS = {
    "fisherman"              => { text: "text-purple-400",  soft: "text-purple-300",  tint: "bg-purple-500/10",  border: "border-purple-500/40",  dot: "bg-purple-400", solid: "bg-purple-600", ink: "text-white", var: "--color-purple-400", hex: "#d8b4fe" },
    "how_want_be_billionare" => { text: "text-blue-400",    soft: "text-blue-300",    tint: "bg-blue-500/10",    border: "border-blue-500/40",    dot: "bg-blue-400", solid: "bg-blue-600", ink: "text-white", var: "--color-blue-400", hex: "#93c5fd" },
    "battle_city"            => { text: "text-amber-400",   soft: "text-amber-300",   tint: "bg-amber-500/10",   border: "border-amber-500/40",   dot: "bg-amber-400", solid: "bg-amber-500", ink: "text-slate-950", var: "--color-amber-400", hex: "#fcd34d" },
    "guess_the_color"        => { text: "text-orange-400",  soft: "text-orange-300",  tint: "bg-orange-500/10",  border: "border-orange-500/40",  dot: "bg-orange-400", solid: "bg-orange-500", ink: "text-slate-950", var: "--color-orange-400", hex: "#fdba74" },
    "count_birds"            => { text: "text-sky-400",     soft: "text-sky-300",     tint: "bg-sky-500/10",     border: "border-sky-500/40",     dot: "bg-sky-400", solid: "bg-sky-500", ink: "text-slate-950", var: "--color-sky-400", hex: "#7dd3fc" },
    "sequence_memory"        => { text: "text-indigo-400",  soft: "text-indigo-300",  tint: "bg-indigo-500/10",  border: "border-indigo-500/40",  dot: "bg-indigo-400", solid: "bg-indigo-500", ink: "text-white", var: "--color-indigo-400", hex: "#a5b4fc" },
    "submarine_combat"       => { text: "text-cyan-400",    soft: "text-cyan-300",    tint: "bg-cyan-500/10",    border: "border-cyan-500/40",    dot: "bg-cyan-400", solid: "bg-cyan-500", ink: "text-slate-950", var: "--color-cyan-400", hex: "#67e8f9" },
    "mind_match"             => { text: "text-violet-400",  soft: "text-violet-300",  tint: "bg-violet-500/10",  border: "border-violet-500/40",  dot: "bg-violet-400", solid: "bg-violet-600", ink: "text-white", var: "--color-violet-400", hex: "#c4b5fd" },
    "soup_of_numbers"        => { text: "text-emerald-400", soft: "text-emerald-300", tint: "bg-emerald-500/10", border: "border-emerald-500/40", dot: "bg-emerald-400", solid: "bg-emerald-500", ink: "text-slate-950", var: "--color-emerald-400", hex: "#6ee7b7" },
    "matching_pairs"         => { text: "text-rose-400",    soft: "text-rose-300",    tint: "bg-rose-500/10",    border: "border-rose-500/40",    dot: "bg-rose-400", solid: "bg-rose-500", ink: "text-white", var: "--color-rose-400", hex: "#fda4af" },
    "draw_impostor"          => { text: "text-rose-400",    soft: "text-rose-300",    tint: "bg-rose-500/10",    border: "border-rose-500/40",    dot: "bg-rose-400", solid: "bg-rose-500", ink: "text-white", var: "--color-rose-400", hex: "#fda4af" },
    "draw_my_words"          => { text: "text-sky-400",     soft: "text-sky-300",     tint: "bg-sky-500/10",     border: "border-sky-500/40",     dot: "bg-sky-400", solid: "bg-sky-500", ink: "text-slate-950", var: "--color-sky-400", hex: "#7dd3fc" },
    "doodle_dash"            => { text: "text-lime-400",    soft: "text-lime-300",    tint: "bg-lime-500/10",    border: "border-lime-500/40",    dot: "bg-lime-400", solid: "bg-lime-500", ink: "text-slate-950", var: "--color-lime-400", hex: "#bef264" },
    "haunted_house"          => { text: "text-orange-500",  soft: "text-orange-300",  tint: "bg-orange-600/10",  border: "border-orange-600/40",  dot: "bg-orange-500", solid: "bg-orange-600", ink: "text-white", var: "--color-orange-500", hex: "#fb923c" },
    "monster_mash"           => { text: "text-green-400",   soft: "text-green-300",   tint: "bg-green-500/10",   border: "border-green-500/40",   dot: "bg-green-400", solid: "bg-green-500", ink: "text-slate-950", var: "--color-green-400", hex: "#86efac" },
    "character_hunt"         => { text: "text-yellow-400",  soft: "text-yellow-300",  tint: "bg-yellow-400/10",  border: "border-yellow-400/40",  dot: "bg-yellow-400", solid: "bg-yellow-400", ink: "text-slate-950", var: "--color-yellow-400", hex: "#fde047" },
    "tug_of_war"             => { text: "text-red-400",     soft: "text-red-300",     tint: "bg-red-500/10",     border: "border-red-500/40",     dot: "bg-red-400", solid: "bg-red-500", ink: "text-white", var: "--color-red-400", hex: "#fca5a5" },
    "color_chain"            => { text: "text-pink-400",    soft: "text-pink-300",    tint: "bg-pink-500/10",    border: "border-pink-500/40",    dot: "bg-pink-400", solid: "bg-pink-500", ink: "text-white", var: "--color-pink-400", hex: "#f9a8d4" },
    "letter_wheel"           => { text: "text-teal-400",    soft: "text-teal-300",    tint: "bg-teal-500/10",    border: "border-teal-500/40",    dot: "bg-teal-400", solid: "bg-teal-500", ink: "text-slate-950", var: "--color-teal-400", hex: "#5eead4" },
    "count_up"               => { text: "text-fuchsia-400", soft: "text-fuchsia-300", tint: "bg-fuchsia-500/10", border: "border-fuchsia-500/40", dot: "bg-fuchsia-400", solid: "bg-fuchsia-600", ink: "text-white", var: "--color-fuchsia-400", hex: "#f0abfc" },
    "crowd_says"             => { text: "text-amber-400",   soft: "text-amber-300",   tint: "bg-amber-500/10",   border: "border-amber-500/40",   dot: "bg-amber-400", solid: "bg-amber-500", ink: "text-slate-950", var: "--color-amber-400", hex: "#fcd34d" }
  }.freeze

  CATEGORIES = %w[social trivia action perception memory puzzle strategy drawing].freeze

  # Game::PERFECT_FOR key => icon. Labels are in the locale files (game_pages.settings).
  SETTINGS = {
    "party"      => :party,
    "family"     => :home,
    "classroom"  => :school,
    "work"       => :briefcase,
    "video_call" => :video
  }.freeze

  # Lucide-style 24×24 stroke paths.
  ICON_PATHS = {
    users:     '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
    clock:     '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>',
    cake:      '<path d="M20 21v-8a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8M4 16s.5-1 2-1 2.5 2 4 2 2.5-2 4-2 2.5 2 4 2 2-1 2-1M2 21h20M7 8v3M12 8v3M17 8v3M7 4h.01M12 4h.01M17 4h.01"/>',
    phone:     '<rect width="14" height="20" x="5" y="2" rx="2"/><path d="M12 18h.01"/>',
    bulb:      '<path d="M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5M9 18h6M10 22h4"/>',
    party:     '<path d="M5.8 11.3 2 22l10.7-3.79M4 3h.01M22 8h.01M15 2h.01M22 20h.01"/><path d="m22 2-2.24.75a2.9 2.9 0 0 0-1.96 3.12c.1.86-.57 1.63-1.45 1.63h-.38c-.86 0-1.6.6-1.76 1.44L14 10M22 13l-.82-.33c-.86-.34-1.82.2-1.98 1.11-.11.7-.72 1.22-1.43 1.22H17M11 2l.33.82c.34.86-.2 1.82-1.11 1.98-.7.1-1.22.72-1.22 1.43V7"/><path d="M11 13c1.93 1.93 2.83 4.17 2 5-.83.83-3.07-.07-5-2-1.93-1.93-2.83-4.17-2-5 .83-.83 3.07.07 5 2Z"/>',
    home:      '<path d="m3 9 9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/><path d="M9 22V12h6v10"/>',
    school:    '<path d="M22 10 12 5 2 10l10 5 10-5Z"/><path d="M6 12v5c3 3 9 3 12 0v-5"/>',
    briefcase: '<rect width="20" height="14" x="2" y="7" rx="2"/><path d="M16 21V5a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16"/>',
    video:     '<path d="m22 8-6 4 6 4V8Z"/><rect width="14" height="12" x="2" y="6" rx="2"/>',
    check:     '<path d="M20 6 9 17l-5-5"/>',
    chevron:   '<path d="m6 9 6 6 6-6"/>',
    # Social profiles (footer), drawn in the same outline style
    instagram:   '<rect width="20" height="20" x="2" y="2" rx="5"/><circle cx="12" cy="12" r="4"/><path d="M17.5 6.5h.01"/>',
    facebook:    '<path d="M18 2h-3a5 5 0 0 0-5 5v3H7v4h3v8h4v-8h3l1-4h-4V7a1 1 0 0 1 1-1h3z"/>',
    youtube:     '<path d="M2.5 17a24.1 24.1 0 0 1 0-10 2 2 0 0 1 1.4-1.4 49.6 49.6 0 0 1 16.2 0A2 2 0 0 1 21.5 7a24.1 24.1 0 0 1 0 10 2 2 0 0 1-1.4 1.4 49.6 49.6 0 0 1-16.2 0A2 2 0 0 1 2.5 17"/><path d="m10 15 5-3-5-3z"/>',
    producthunt: '<circle cx="12" cy="12" r="10"/><path d="M10 17V7h3.5a2.5 2.5 0 0 1 0 5H10"/>'
  }.freeze

  def game_accent(game)
    ACCENTS.fetch(game.code, ACCENTS["fisherman"])
  end

  def game_category_label(game)
    t("game_pages.categories.#{CATEGORIES.include?(game.category.to_s) ? game.category : "default"}")
  end

  def game_genre(game)
    t("game_pages.genres.#{CATEGORIES.include?(game.category.to_s) ? game.category : "default"}")
  end

  def game_page_icon(name, css: "size-5")
    tag.svg(ICON_PATHS.fetch(name).html_safe, class: css, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
            "stroke-width": 2, "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": true)
  end

  def game_players_label(game)
    return t("game_pages.any_group") if game.min_players.blank? || game.max_players.blank?
    return t("game_pages.players", count: game.min_players) if game.min_players == game.max_players

    t("game_pages.players_range", min: game.min_players, max: game.max_players)
  end

  # The game's own questions, then how many can play and the ones every game page answers, in plain
  # words that people and AI assistants can quote.
  def game_faq(game)
    vars    = { site: SeoHelper::SITE_NAME, game: game.name, games: games_url, join: find_room_url }
    general = t("game_pages.general_faq").map { |f| { "q" => format(f[:q], vars), "a" => format(f[:a], vars) } }
    players = if game.min_players && game.max_players
      [ { "q" => t("game_pages.players_faq.q", game: game.name),
          "a" => [ t("game_pages.players_faq.a", players: game_players_label(game)), game.players_note ].compact_blank.join(" ") } ]
    end
    game.faq + players.to_a + general
  end

  # schema.org JSON-LD for a game page: the game, its rules, its FAQ and the breadcrumb.
  def game_structured_data(game)
    url    = game_url(game)
    images = [ "/games/#{game.code}/og.png", "/games/#{game.code}/instructions.png" ]
             .select { |path| File.exist?(Rails.public_path.join(path.delete_prefix("/"))) }
             .map { |path| "#{site_base_url}#{path}" }

    video_game = {
      "@type" => "VideoGame", "@id" => "#{url}#game", "name" => game.name, "url" => url,
      "description" => game.long_description.presence || game.description,
      "image" => images.presence,
      "genre" => game_genre(game),
      "gamePlatform" => t("game_pages.platform"), "operatingSystem" => t("game_pages.operating_system"),
      "applicationCategory" => "GameApplication", "inLanguage" => I18n.locale.to_s,
      "playMode" => game.max_players.to_i > 1 ? "MultiPlayer" : "SinglePlayer",
      "numberOfPlayers" => ({ "@type" => "QuantitativeValue", "minValue" => game.min_players,
                              "maxValue" => game.max_players } if game.min_players && game.max_players),
      "typicalAgeRange" => ("#{game.age}-" if game.age),
      "timeRequired" => ("PT#{game.duration_minutes}M" if game.duration_minutes),
      "offers" => { "@type" => "Offer", "price" => "0", "priceCurrency" => "USD" },
      "publisher" => { "@type" => "Organization", "name" => SeoHelper::SITE_NAME, "url" => root_url,
                       "sameAs" => SeoHelper::SOCIAL_LINKS.values }
    }.compact

    how_to = if game.how_to_play.any?
      { "@type" => "HowTo", "@id" => "#{url}#how-to-play", "name" => t("game_pages.how_to_play", game: game.name),
        "totalTime" => video_game["timeRequired"],
        "step" => game.how_to_play.each_with_index.map { |text, i|
          { "@type" => "HowToStep", "position" => i + 1, "text" => text, "url" => "#{url}#how-to-play" }
        } }.compact
    end

    faq = {
      "@type" => "FAQPage", "@id" => "#{url}#faq",
      "mainEntity" => game_faq(game).map { |f|
        { "@type" => "Question", "name" => f["q"], "acceptedAnswer" => { "@type" => "Answer", "text" => f["a"] } }
      }
    }

    breadcrumb = {
      "@type" => "BreadcrumbList",
      "itemListElement" => [ [ t("game_pages.home"), root_url ], [ t("game_pages.games"), games_url ], [ game.name, url ] ].each_with_index.map { |(name, item), i|
        { "@type" => "ListItem", "position" => i + 1, "name" => name, "item" => item }
      }
    }

    { "@context" => "https://schema.org", "@graph" => [ video_game, how_to, faq, breadcrumb ].compact }
  end

  # WebP copies of instructions.png, made by `bin/rails games:webp`.
  IMAGE_WIDTHS = [ 400, 640 ].freeze
  # The card copies keep the top of the image, height = width × this. Cards must be at least this
  # wide for their height (all are about 2:1), so object-cover never needs more of the image.
  CARD_RATIO = 0.6
  IMAGE_VERSIONS = Concurrent::Map.new # public path => short content digest

  # The game's instruction image, as small as the layout allows: the browser picks the 400 or
  # 640 px WebP from `sizes`. `card: true` sends only the top part, for cards that show only that.
  # `priority` is for images seen without scrolling: they load first, the rest when scrolled near.
  def game_image_tag(game, sizes:, card: false, priority: false, **options)
    base   = "/games/#{game.code}/instructions#{'-card' if card}"
    webps  = IMAGE_WIDTHS.map { |w| [ "#{base}-#{w}.webp", w ] }.select { |path, _| public_file?(path) }
    src    = webps.any? ? versioned_public_path(webps.last.first) : versioned_public_path("/games/#{game.code}/instructions.png")
    srcset = webps.map { |path, w| "#{versioned_public_path(path)} #{w}w" }.join(", ").presence
    height = card && webps.any? ? (640 * CARD_RATIO).round : 960

    image_tag src, srcset: srcset, sizes: (sizes if srcset), width: 640, height: height, decoding: "async",
                   loading: (priority ? "eager" : "lazy"), fetchpriority: ("high" if priority), **options
  end

  # Public files are cached for a year, so the URL carries a digest of the file: a new image
  # gets a new URL instead of the old one staying in browsers and the proxy.
  # Digests are kept per process in production only, where public files don't change while it runs.
  def versioned_public_path(path)
    file = public_root.join(path.delete_prefix("/"))
    return path unless File.exist?(file)

    digest  = -> { Digest::MD5.file(file).hexdigest[0, 10] }
    version = Rails.env.production? ? IMAGE_VERSIONS.compute_if_absent(path, &digest) : digest.call
    "#{path}?v=#{version}"
  end

  # Games whose image is a picture only, with no rules written on it. The lobby shows their steps
  # under the image. New images are made without text, so add each new game here.
  TEXT_FREE_IMAGES = %w[
    battle_city character_hunt count_birds doodle_dash fisherman guess_the_color haunted_house
    how_want_be_billionare matching_pairs mind_match monster_mash sequence_memory soup_of_numbers
    submarine_combat tug_of_war color_chain letter_wheel crowd_says count_up draw_impostor
    draw_my_words
  ].freeze

  def game_image_text_free?(game)
    TEXT_FREE_IMAGES.include?(game.code)
  end

  # The game's picture where the site shows game art. A game with no text-free image yet (not in
  # TEXT_FREE_IMAGES, or no instructions.png) shows a placeholder in its set colour
  # (shared/_game_art_placeholder). `class:` sizes either one.
  def game_art_tag(game, sizes:, card: false, priority: false, **options)
    if game_image_text_free?(game) && game_instruction_image?(game)
      game_image_tag(game, sizes: sizes, card: card, priority: priority, **options)
    else
      render "shared/game_art_placeholder", game: game, css: options[:class]
    end
  end

  def game_instruction_image?(game)
    File.exist?(Rails.public_path.join("games", game.code, "instructions.png"))
  end

  private

  def public_file?(path)
    File.exist?(public_root.join(path.delete_prefix("/")))
  end

  def public_root
    Rails.public_path
  end
end
