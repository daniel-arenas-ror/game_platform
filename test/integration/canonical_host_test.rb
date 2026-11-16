require "test_helper"

# www.grouparty.com serves the site directly (AdSense's crawler doesn't follow a redirect to another
# host), so every full URL must still name the canonical host, whatever host served the page.
class CanonicalHostTest < ActionDispatch::IntegrationTest
  setup do
    Rails.application.load_seed if Game.count.zero?
    @game = Game.visible.where(:slug.ne => nil).first
    @old = Rails.configuration.x.canonical_host
    Rails.configuration.x.canonical_host = "grouparty.com"
    host! "www.grouparty.com"
  end

  teardown { Rails.configuration.x.canonical_host = @old }

  test "pages on www answer 200 and point to the canonical host" do
    [ "/", "/es", "/games", "/games/#{@game.slug}", "/about" ].each do |path|
      get path
      assert_response :success, path
      assert_select "link[rel=canonical][href=?]", "https://grouparty.com#{path}"
      assert_select "meta[property='og:url'][content=?]", "https://grouparty.com#{path}"
      assert_select "link[rel=alternate][hreflang]" do |links|
        links.each { |l| assert l["href"].start_with?("https://grouparty.com/"), "#{path}: #{l["href"]}" }
      end
      assert_no_match %r{https?://www\.grouparty\.com}, response.body, path
    end
  end

  test "sitemap on www lists only canonical URLs" do
    get "/sitemap.xml"
    assert_response :success
    locs = response.body.scan(%r{<loc>([^<]+)</loc>}).flatten
    assert locs.any?
    assert locs.all? { |u| u.start_with?("https://grouparty.com/") }, locs.reject { |u| u.start_with?("https://grouparty.com/") }.first(3).inspect
  end

  test "without a canonical host, URLs use the request host" do
    Rails.configuration.x.canonical_host = nil
    get "/about"
    assert_select "link[rel=canonical][href=?]", "http://www.grouparty.com/about"
  end
end
