require "test_helper"

class GameTest < ActiveSupport::TestCase
  setup do
    tag = SecureRandom.hex(3)
    @games = []
    @popular = make_game("Popular #{tag}", rooms_count: 9)
    @quiet   = make_game("Quiet #{tag}", rooms_count: 1)
    @pinned  = make_game("Pinned #{tag}", rooms_count: 0, position: 1)
    @second  = make_game("Second #{tag}", rooms_count: 0, position: 2)
  end

  teardown do
    Room.where(:game_id.in => @games.map(&:id)).delete_all
    Game.where(:id.in => @games.map(&:id)).delete_all
  end

  test "catalog puts positioned games first, then the most popular" do
    mine = Game.catalog.select { |g| @games.include?(g) }
    assert_equal [ @pinned, @second, @popular, @quiet ], mine
  end

  test "creating a room counts it for its game" do
    assert_difference -> { @quiet.reload.rooms_count }, 2 do
      2.times { Room.create!(game: @quiet) }
    end
  end

  private

  test "youtube_id reads every kind of YouTube link" do
    {
      "https://www.youtube.com/watch?v=dQw4w9WgXcQ"           => "dQw4w9WgXcQ",
      "https://youtube.com/watch?v=dQw4w9WgXcQ&t=42s"         => "dQw4w9WgXcQ",
      "https://m.youtube.com/watch?feature=share&v=dQw4w9WgXcQ" => "dQw4w9WgXcQ",
      "https://youtu.be/dQw4w9WgXcQ?si=abc"                   => "dQw4w9WgXcQ",
      "https://www.youtube.com/shorts/dQw4w9WgXcQ"            => "dQw4w9WgXcQ",
      "https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ"    => "dQw4w9WgXcQ",
      " https://youtu.be/dQw4w9WgXcQ "                        => "dQw4w9WgXcQ",
      "https://vimeo.com/123456"                              => nil,
      "https://www.youtube.com/watch?v=short"                 => nil,
      "not a link"                                            => nil,
      nil                                                     => nil
    }.each do |url, id|
      if id
        assert_equal id, Game.new(video_url: url).youtube_id, url.inspect
      else
        assert_nil Game.new(video_url: url).youtube_id, url.inspect
      end
    end
  end

  test "video_url must be a YouTube video when set" do
    assert make_game("Video Ok", video_url: "https://youtu.be/dQw4w9WgXcQ").valid?
    game = Game.new(name: "Video Bad", code: "count_birds", description: "x", video_url: "https://vimeo.com/1")
    assert_not game.valid?
    assert game.errors.key?(:video_url)
  end

  def make_game(name, **attrs)
    Game.create!(name: name, code: "count_birds", description: "x", **attrs).tap { |g| @games << g }
  end
end
