require "test_helper"

# Site checkers (AdSense's review among them) may send an Accept header Rails can't match. Public
# pages must still answer 200 with the HTML, never 406.
class AnyAcceptTest < ActionDispatch::IntegrationTest
  setup do
    Rails.application.load_seed if Game.count.zero?
    @game = Game.visible.where(:slug.ne => nil).first
  end

  [ "text/plain", "application/json", "text/plain, */*;q=0.1", "image/webp", "" ].each do |accept|
    test "public pages answer HTML with Accept #{accept.inspect}" do
      [ "/", "/es", "/games", "/games/#{@game.slug}", "/about", "/privacy", "/contact", "/es/about" ].each do |path|
        get path, headers: { "Accept" => accept }
        assert_response :success, "#{path} with Accept #{accept.inspect}"
        assert_equal "text/html", response.media_type, path
      end
    end
  end

  test "robots and sitemap keep their own formats" do
    get "/robots.txt", headers: { "Accept" => "text/html" }
    assert_equal "text/plain", response.media_type
    get "/sitemap.xml", headers: { "Accept" => "text/plain" }
    assert_equal "application/xml", response.media_type
  end
end
