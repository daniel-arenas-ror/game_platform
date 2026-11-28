# Reads the 11-character video id from any YouTube link (watch?v=, youtu.be/, shorts/, embed/, live/).
# Used by the game pages (Game#video_url) and the blog (Post#youtube_url).
module YoutubeLink
  ID = /\A[\w-]{11}\z/
  HOSTS = %w[youtube.com www.youtube.com m.youtube.com youtube-nocookie.com www.youtube-nocookie.com].freeze

  # The video id, or nil when the link isn't a YouTube video.
  def self.id(url)
    uri = URI.parse(url.to_s.strip)
    id =
      if uri.host == "youtu.be"
        uri.path.delete_prefix("/")
      elsif HOSTS.include?(uri.host)
        Rack::Utils.parse_query(uri.query.to_s)["v"] || uri.path[%r{\A/(?:shorts|embed|live)/([^/]+)}, 1]
      end
    id if id.to_s.match?(ID)
  rescue URI::InvalidURIError
    nil
  end
end
