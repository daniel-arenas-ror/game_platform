require "test_helper"

class PostTest < ActiveSupport::TestCase
  # Tests share one DB in parallel: each one deletes only its own posts (titles carry its tag).
  setup { @tag = SecureRandom.hex(4) }
  teardown { Post.where(title: /#{@tag}/).delete_all }

  def post(**attrs)
    Post.new({ title: "Test #{@tag} #{SecureRandom.hex(3)}", body: "Hello" }.merge(attrs))
  end

  test "the slug comes from the title and is unique per language" do
    a = post(title: "Test Game Night Ideas #{@tag}")
    a.save!
    assert_equal "test-game-night-ideas-#{@tag}", a.slug

    assert_not post(slug: a.slug).valid?
    assert post(slug: a.slug, locale: "es").valid?
  end

  test "the slug only takes lowercase letters, numbers and dashes" do
    assert_not post(slug: "Bad Slug!").valid?
    assert post(slug: "  Good-Slug-2  ").tap(&:valid?).slug == "good-slug-2"
  end

  test "language, meta description and video are checked" do
    assert_not post(locale: "fr").valid?
    assert_not post(meta_description: "x" * 161).valid?
    assert_not post(youtube_url: "https://vimeo.com/123").valid?
    p = post(youtube_url: "https://youtu.be/dQw4w9WgXcQ")
    assert p.valid?
    assert_equal "dQw4w9WgXcQ", p.youtube_id
  end

  test "turning a post on dates it; a future date keeps it hidden" do
    draft = post.tap(&:save!)
    assert_nil draft.published_at
    assert_equal "draft", draft.status

    draft.update!(active: true)
    assert draft.published_at
    assert_equal "live", draft.status
    assert_includes Post.published.to_a, draft

    later = post(active: true, published_at: 2.days.from_now).tap(&:save!)
    assert_equal "scheduled", later.status
    assert_not_includes Post.published.to_a, later
  end

  test "translations point at each other and let go of old partners" do
    en = post.tap(&:save!)
    es = post(locale: "es", translation: en).tap(&:save!)
    assert_equal es.id, en.reload.translation_id

    es2 = post(locale: "es").tap(&:save!)
    en.update!(translation: es2)
    assert_equal en.id, es2.reload.translation_id
    assert_nil es.reload.translation_id

    en.update!(translation_id: "")
    assert_nil es2.reload.translation_id

    es2.update!(translation: en)
    en.destroy
    assert_nil es2.reload.translation_id
  end

  test "a translation must be in the other language" do
    en = post.tap(&:save!)
    assert_not post(translation: en).valid?
  end

  test "tags: comma-separated, lowercase with dashes, no repeats, at most five" do
    p = post(tag_list: " Online Meetings, icebreakers,, Reuniónes, icebreakers, a, b, c, d")
    assert_equal %w[online-meetings icebreakers reuniones a b], p.tags
    assert_equal "online-meetings, icebreakers, reuniones, a, b", p.tag_list
    assert_equal [], post.tags
  end
end
