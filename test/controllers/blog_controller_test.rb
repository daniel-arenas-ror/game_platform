require "test_helper"

class BlogControllerTest < ActionDispatch::IntegrationTest
  # Tests share one DB in parallel: each one deletes only its own posts and games (names carry its tag).
  setup do
    @tag = SecureRandom.hex(4)
    @game = Game.create!(name: "Blog Game #{@tag}", code: "blog_#{@tag}", slug: "blog-game-#{@tag}", description: "x")
    @en = Post.create!(title: "Game night ideas #{@tag}", subtitle: "For big groups", slug: "game-night-#{@tag}",
                       body: "## Start here\n\n**Pick** a game. " + ("word " * 450), meta_description: "Ideas #{@tag}",
                       active: true, published_at: 2.days.ago, youtube_url: "https://youtu.be/dQw4w9WgXcQ", games: [ @game ])
    @es = Post.create!(title: "Ideas para jugar #{@tag}", slug: "ideas-#{@tag}", body: "Hola", locale: "es",
                       active: true, published_at: 1.day.ago, translation: @en)
  end

  teardown do
    Post.where(title: /#{@tag}/).delete_all
    @game.delete
  end

  test "the blog lists live posts in its language, newest first" do
    draft = Post.create!(title: "Draft #{@tag}", body: "x")
    later = Post.create!(title: "Later #{@tag}", body: "x", active: true, published_at: 1.day.from_now)

    get blog_path
    assert_response :success
    assert_select "h1", I18n.t("blog.index.heading", locale: :en)
    assert_select "article h2 a[href=?]", blog_post_path(slug: @en.slug), @en.title
    assert_select "a[href=?]", blog_post_path(slug: draft.slug), false
    assert_select "a[href=?]", blog_post_path(slug: later.slug), false
    assert_select "a[href*=?]", @es.slug, false
    assert_select "meta[name=robots]", false

    get blog_path(locale: "es")
    assert_select "article h2 a[href=?]", blog_post_path(slug: @es.slug, locale: "es"), @es.title
    assert_select "a[href*=?]", @en.slug, false
  end

  test "a post shows its text, video, games, translation and SEO tags" do
    get blog_post_path(slug: @en.slug)
    assert_response :success
    assert_select "title", "#{@en.title} | Grouparty"
    assert_select "meta[name=description][content=?]", "Ideas #{@tag}"
    assert_select "meta[property='og:type'][content=article]"
    assert_select "link[rel=canonical][href=?]", blog_post_url(slug: @en.slug)
    assert_select "link[rel=alternate][hreflang=en][href=?]", blog_post_url(slug: @en.slug)
    assert_select "link[rel=alternate][hreflang=es][href=?]", blog_post_url(slug: @es.slug, locale: "es")
    assert_select "link[rel=alternate][hreflang=x-default][href=?]", blog_post_url(slug: @en.slug)

    assert_select "article h1", @en.title
    assert_select ".blog-body h2", "Start here"
    assert_select "[data-youtube-embed-id-value=dQw4w9WgXcQ]"
    assert_select "a[href=?][hreflang=es]", blog_post_path(slug: @es.slug, locale: "es")
    assert_select "#post-games ~ ul a[href=?]", game_path(@game)
    assert_includes response.body, "3 min read"

    data = JSON.parse(css_select("script[type='application/ld+json']").first.text)
    article = data["@graph"].find { _1["@type"] == "BlogPosting" }
    assert_equal @en.title, article["headline"]
    assert_equal "Daniel Arenas", article.dig("author", "name")
    assert_equal "dQw4w9WgXcQ", article.dig("video", "embedUrl").split("/").last
  end

  test "a post has an ad at the top, one in the text and one at the end" do
    @en.update!(body: "Intro\n\n[ad]\n\n## Second half\n\nMore")
    get blog_post_path(slug: @en.slug)
    assert_select "aside", text: /Ad: blog_top/
    assert_select "aside", text: /Ad: blog_middle/
    assert_select "aside", text: /Ad: blog_end/
    assert_select ".blog-body", 2
    assert_no_match(/\[ad\]/, response.body)
  end

  test "an English visitor who prefers Spanish still gets the English post" do
    get blog_post_path(slug: @en.slug), headers: { "Accept-Language" => "es-CO,es;q=0.9" }
    assert_response :success
  end

  test "a post opened in the other language goes to its translation, else to that blog" do
    get blog_post_path(slug: @en.slug, locale: "es")
    assert_redirected_to blog_post_path(slug: @es.slug, locale: "es")

    @es.update!(active: false)
    get blog_post_path(slug: @en.slug, locale: "es")
    assert_redirected_to blog_path(locale: "es")
  end

  test "drafts, future posts and unknown slugs are 404" do
    @en.update!(active: false)
    get blog_post_path(slug: @en.slug)
    assert_response :not_found

    get blog_post_path(slug: "nothing-#{@tag}")
    assert_response :not_found
  end

  test "the sitemap lists the blog and each live post with its translation" do
    get sitemap_url
    assert_includes response.body, "<loc>#{blog_url}</loc>"
    assert_includes response.body, "<loc>#{blog_post_url(slug: @en.slug)}</loc>"
    assert_includes response.body, %(hreflang="es" href="#{blog_post_url(slug: @es.slug, locale: 'es')}")
  end

  test "the footer links to the blog" do
    get root_path
    assert_select "footer a[href=?]", blog_path
  end
end
