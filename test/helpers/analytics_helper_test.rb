require "test_helper"

class AnalyticsHelperTest < ActionView::TestCase
  test "queued events become gtag calls in production with a measurement ID" do
    flash[:analytics_events] = [ { "name" => "room_created", "params" => { "game_name" => "mind-match" } } ]

    define_singleton_method(:analytics_enabled?) { true } # production with a measurement ID

    assert_includes queued_analytics_events_tag, %(gtag('event', "room_created", {"game_name":"mind-match"});)
  end

  test "nothing outside production (the test env)" do
    flash[:analytics_events] = [ { "name" => "room_created", "params" => {} } ]
    assert_nil queued_analytics_events_tag
    assert_nil clarity_tag
  end

  test "Clarity loads with the project ID in production" do
    define_singleton_method(:clarity_enabled?) { true } # production
    define_singleton_method(:clarity_project_id) { "abc123" }

    assert_includes clarity_tag, %("clarity", "script", "abc123")
    assert_includes clarity_tag, 'window.clarity("consentv2"' # passes the AdSense consent on (EU visitors)
    assert_includes clarity_tag, "localStorage.getItem(KEY)" # and replays it on pages without the CMP
  end

  test "a blog post sends blog_view and one blog_topic_view per tag" do
    post = Post.new(title: "Icebreakers", slug: "icebreakers", locale: "es", tags: %w[icebreakers online-meetings])
    assert_nil blog_view_analytics_tag(post) # not in the test env

    define_singleton_method(:analytics_enabled?) { true }
    js = blog_view_analytics_tag(post)
    assert_includes js, %(gtag('event', "blog_view", {"post_slug":"icebreakers","post_language":"es","post_title":"Icebreakers","post_tags":"icebreakers,online-meetings","post_topic":"icebreakers"});)
    assert_includes js, %(gtag('event', "blog_topic_view", {"post_slug":"icebreakers","post_language":"es","topic":"online-meetings"});)
    assert_includes js, "data-turbo-preview" # not counted twice on a cached preview
    assert_includes blog_view_analytics_tag(Post.new(title: "x", slug: "x")), %("post_topic":"none")
  end
end
