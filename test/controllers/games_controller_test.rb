require "test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @game = Game.create!(name: "Soup of Numbers", code: "soup_of_numbers", description: "Find numbers",
                         slug: "soup-of-numbers-#{SecureRandom.hex(3)}")
  end

  teardown { @game.delete }

  test "game page lives at /games/:slug and starts a room" do
    get game_path(@game)
    assert_equal "/games/#{@game.slug}", path
    assert_response :success
    assert_select "h1", "Soup of Numbers"
    assert_select "title", /Soup of Numbers/
    assert_select "nav[aria-label=Breadcrumb] a[href=?]", games_path
    assert_select "form[action=?] button", rooms_path(game_id: @game.id), text: "Start game"
    assert_select "aside[aria-label=Advertisement]", 3
  end

  test "game page shows the game's content and related games" do
    @game.update!(tagline: "Race for numbers", min_players: 1, max_players: 12, players_note: "Best with 2 to 8",
                  duration_minutes: 10, age: 7, category: "puzzle", how_to_play: %w[One Two Three Four],
                  tips: [ "Look for rare digits" ], perfect_for: %w[classroom], long_description: "A word search with digits",
                  faq: [ { "q" => "How many points?", "a" => "50 per digit" } ])
    other = Game.create!(name: "Sequence Memory", code: "sequence_memory", description: "Remember",
                         slug: "sequence-memory-#{SecureRandom.hex(3)}", tagline: "One more light", category: "puzzle")

    get game_path(@game)
    assert_select "ul[aria-label='At a glance'] li", text: /1–12 players/
    assert_select "#how-to-play ol li", 4
    assert_select "h2", "How to win at Soup of Numbers"
    assert_select "details summary", text: /How many points\?/
    assert_select "details summary", text: /Do players need to download an app\?/
    assert_select "li", text: /Classrooms\s*Great fit/
    assert_select "li", text: /Video calls\s*Best in the same room/
    assert_select "article", text: /One more light/ do
      assert_select "a[href=?]", game_path(other), text: "Sequence Memory"
    end
    assert_select "button", text: "Start game", count: 2
  ensure
    other&.delete
  end

  test "game page has its share image and structured data" do
    @game.update!(min_players: 1, max_players: 12, duration_minutes: 10, how_to_play: %w[One Two],
                  faq: [ { "q" => "How many points?", "a" => "50 per digit" } ])
    get game_path(@game)

    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/games/soup_of_numbers/og.png"
    assert_select "link[rel=canonical][href=?]", game_url(@game)

    graph = JSON.parse(css_select("script[type='application/ld+json']").first.text).fetch("@graph")
    assert_equal %w[VideoGame HowTo FAQPage BreadcrumbList], graph.map { |node| node["@type"] }

    game, how_to, faq, breadcrumb = graph
    assert_equal game_url(@game), game["url"]
    assert_equal({ "@type" => "QuantitativeValue", "minValue" => 1, "maxValue" => 12 }, game["numberOfPlayers"])
    assert_equal "PT10M", game["timeRequired"]
    assert_equal %w[One Two], how_to["step"].map { |s| s["text"] }
    questions = faq["mainEntity"].to_h { |q| [ q["name"], q.dig("acceptedAnswer", "text") ] }
    assert_includes questions.keys, "How many points?"
    assert_equal "1–12 players.", questions["How many players can play Soup of Numbers?"]
    assert_match find_room_url, questions["How do we start a game of Soup of Numbers?"]
    assert_equal [ "Home", "Games", "Soup of Numbers" ], breadcrumb["itemListElement"].map { |i| i["name"] }
  end

  test "a game with a video gets the video header on big screens; phones keep the classic one" do
    get game_path(@game)
    assert_select "[data-controller='game-video']", 0

    @game.update!(video_url: "https://youtu.be/dQw4w9WgXcQ", how_to_play: [ "Find the number" ])
    get game_path(@game)
    assert_select "section.hidden.md\\:block[data-controller='game-video'][data-game-video-id-value='dQw4w9WgXcQ']"
    assert_select "section.md\\:hidden h1", text: @game.name
    assert_select "#how-to-play [data-controller='youtube-embed'][data-youtube-embed-id-value='dQw4w9WgXcQ'] button"
    assert_select "#how-to-play iframe", 0 # the player loads only when someone presses play
    assert_select "h1", 1
  end

  test "sitemap lists the game pages" do
    get sitemap_path
    assert_includes response.body, "<loc>#{game_url(@game)}</loc>"
  end

  test "every listed game has a 1200x630 share image" do
    Dir[Rails.root.join("db/seeds/games/*.yml")].each do |file|
      next if YAML.load_file(file)["listed"] == false # still being built
      png = Rails.public_path.join("games", File.basename(file, ".yml"), "og.png")
      assert File.exist?(png), "missing #{png.relative_path_from(Rails.root)} — run bin/rails games:og_images"
      assert_equal [ 1200, 630 ], File.binread(png, 24, 16).unpack("NN"), png.to_s
    end
  end

  test "an unlisted game is hidden from the public site" do
    @game.update!(listed: false)

    get game_path(@game)
    assert_response :not_found

    get games_path
    assert_select "a[href=?]", game_path(@game), 0

    get sitemap_path
    assert_not_includes response.body, game_url(@game)
  end

  test "unknown slug is a 404" do
    get game_path("no-such-game")
    assert_response :not_found
  end

  test "catalog cards link to the game page, except in change-game mode" do
    get games_path
    assert_select "a[href=?]", game_path(@game)

    room = Room.create!(game: @game)
    get games_path(room: room.code)
    assert_select "a[href=?]", game_path(@game), 0
  ensure
    room&.delete
  end

  test "catalog filters games by type" do
    @game.update!(category: "puzzle")
    other = Game.create!(name: "Sequence Memory", code: "sequence_memory", description: "Remember", category: "memory")
    get games_url
    # The pills show with JS only; each card carries its category
    assert_select "[data-catalog-filter-target=pills][hidden] button[aria-pressed=true]", "All"
    assert_select "button[data-category=puzzle]", "Puzzle"
    assert_select "button[data-category=memory]", "Memory"
    assert_select "[data-catalog-filter-target=card][data-category=puzzle]", text: /Soup of Numbers/
  ensure
    other&.delete
  end

  test "the catalog opens with the 3-line summary and ends with a short FAQ, in both languages" do
    { games_path => [ "What it is:", "Who it's for:", "How to start:", "no app and no sign-up" ],
      games_path(locale: "es") => [ "Qué es:", "Para quién es:", "Cómo empezar:", "sin app y sin registro" ] }.each do |path, phrases|
      get path
      assert_select "#summary li", 3
      summary = css_select("#summary").text
      phrases.each { |phrase| assert_includes summary, phrase, path }

      shown = css_select("#faq details summary").map { _1.text.strip }
      faq   = css_select("script[type='application/ld+json']").map { JSON.parse(_1.text) }.find { _1["@type"] == "FAQPage" }
      assert_equal 4, shown.size
      assert_equal shown, faq["mainEntity"].map { _1["name"] }, "the data says what the page shows"
    end
  end

  test "the catalog's first screen has the three steps and a button down to the games" do
    { games_path => [ "Pick", "Scan", "Play" ], games_path(locale: "es") => [ "Elige", "Escanea", "Juega" ] }.each do |path, steps|
      get path
      assert_equal steps, css_select("header ol li p:first-child").map { _1.text.split.last }
      assert_select "header a.btn[href='#games']", 1
      assert_select "#games", 1
    end
  end

  test "picking the next game for a room has no summary or FAQ" do
    room = Room.create!(game: @game)
    get games_path(room: room.code)
    assert_select "#summary", 0
    assert_select "#faq", 0
    assert_select "header ol", 0
    assert_not_includes response.body, "FAQPage"
  ensure
    room&.delete
  end

  test "slug defaults to the parameterized name" do
    game = Game.new(name: "Mind Match", code: "mind_match")
    game.validate
    assert_equal "mind-match", game.slug
  end

  test "every seeded game has its YAML file with a unique, valid slug" do
    files = Dir[Rails.root.join("db/seeds/games/*.yml")]
    slugs = files.map { |f| YAML.load_file(f).fetch("slug") }

    assert_equal 20, files.size
    assert_equal slugs.uniq, slugs
    assert(slugs.all? { |s| s.match?(/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/) })
    assert_includes slugs, "how-to-be-a-billionaire"
  end

  test "every seeded game has the full game page content" do
    Dir[Rails.root.join("db/seeds/games/*.yml")].each do |file|
      data = YAML.load_file(file)
      name = File.basename(file)

      %w[name description tagline long_description players_note category].each do |key|
        assert data[key].present?, "#{name}: missing #{key}"
      end
      assert_operator data["min_players"], :<=, data["max_players"], name
      assert data["duration_minutes"].positive? && data["age"].positive?, name
      assert_operator data["how_to_play"].size, :>=, 4, name
      assert_operator data["tips"].size, :>=, 4, name
      assert_empty data["perfect_for"] - Game::PERFECT_FOR, name
      assert(data["faq"].size >= 3 && data["faq"].all? { |f| f["q"].present? && f["a"].present? }, name)
    end
  end

  test "every seeded game has its page content in Spanish" do
    Dir[Rails.root.join("db/seeds/games/*.yml")].each do |file|
      data = YAML.load_file(file)
      es   = data.dig("translations", "es") || {}
      name = File.basename(file)

      # The name may stay the same (Battle City); everything else must be written in Spanish.
      %w[description tagline long_description players_note].each do |key|
        assert es[key].present?, "#{name}: missing es.#{key}"
      end
      %w[how_to_play tips faq].each do |key|
        assert_equal data[key].size, es[key]&.size, "#{name}: es.#{key} should have as many items as the English"
      end
      assert(es["faq"].all? { |f| f["q"].present? && f["a"].present? }, name)
      assert_empty es.keys - Game::TRANSLATED_FIELDS, "#{name}: es has fields that aren't translated"
    end
  end

  # An unquoted list item with ": " in it is read as a hash, and the page prints {"…" => "…"}.
  test "every step, tip and FAQ in the seeds is plain text" do
    Dir[Rails.root.join("db/seeds/games/*.yml")].each do |file|
      data = YAML.load_file(file)
      [ data, data.dig("translations", "es") || {} ].each do |content|
        %w[how_to_play tips].each do |key|
          Array(content[key]).each { |item| assert_kind_of String, item, "#{File.basename(file)} #{key}: quote this item" }
        end
        Array(content["faq"]).each do |item|
          assert(item["q"].is_a?(String) && item["a"].is_a?(String), "#{File.basename(file)} faq: quote #{item.inspect}")
        end
      end
    end
  end

  test "the Spanish game page shows the Spanish content" do
    @game.update!(min_players: 1, max_players: 12, duration_minutes: 10, category: "puzzle", how_to_play: %w[One Two],
                  faq: [ { "q" => "How many points?", "a" => "50 per digit" } ],
                  translations: { "es" => { "name" => "Sopa de Números", "how_to_play" => %w[Uno Dos],
                                            "faq" => [ { "q" => "¿Cuántos puntos?", "a" => "50 por dígito" } ] } })
    get game_path(@game, locale: :es)

    assert_select "html[lang=es]"
    assert_select "h1", "Sopa de Números"
    assert_select "title", /Sopa de Números – Juego de fiesta gratis/
    assert_select "#how-to-play ol li", text: /Uno/
    assert_select "ul[aria-label='De un vistazo'] li", text: /1–12 jugadores/
    assert_select "details summary", text: /¿Cuántos puntos\?/
    assert_select "details summary", text: /¿Es gratis\?/
    assert_select "form[action=?] button", rooms_path(game_id: @game.id, locale: :es), text: "Empezar juego"

    graph = JSON.parse(css_select("script[type='application/ld+json']").first.text).fetch("@graph")
    assert_equal "es", graph.first["inLanguage"]
    assert_equal "Acertijos", graph.first["genre"]
    assert_equal [ "Inicio", "Juegos", "Sopa de Números" ], graph.last["itemListElement"].map { |i| i["name"] }
  end

  test "untranslated fields fall back to English" do
    @game.update!(tagline: "Race for numbers", translations: { "es" => { "name" => "Sopa de Números" } })
    get game_path(@game, locale: :es)
    assert_select "h1", "Sopa de Números"
    assert_select "p", "Race for numbers"
  end
end
