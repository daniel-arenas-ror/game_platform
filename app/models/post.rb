# A blog article, written on the admin Blog page. One post = one language; the English and Spanish
# versions of the same article point at each other (translation), so each page can link the other.
# Shown on the public blog only when active and published_at has come.
class Post
  include Mongoid::Document
  include Mongoid::Timestamps

  LOCALES = %w[en es].freeze
  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  META_DESCRIPTION_MAX = 160 # what Google shows; longer is cut off in the results
  MAX_TAGS = 5

  field :title,            type: String
  field :subtitle,         type: String
  field :body,             type: String # Markdown
  field :slug,             type: String # public URL: never change it once the post is live
  field :meta_title,       type: String # <title>; blank = the title
  field :meta_description, type: String
  field :youtube_url,      type: String
  field :active,           type: Boolean, default: false
  field :locale,           type: String, default: "en"
  field :published_at,     type: Time # the date on the post; set the first time it's turned on
  # Topics, for Google Analytics (blog_view / blog_topic_view) and the JSON-LD keywords: lowercase,
  # dashes ("online-meetings"). The same English tags in both languages, so topics add up.
  field :tags,             type: Array, default: []

  # The same article in the other language (kept on both sides, see #link_translation).
  belongs_to :translation, class_name: "Post", optional: true, inverse_of: nil
  # Games the article talks about, shown at its end with a Start game link.
  has_and_belongs_to_many :games, inverse_of: nil

  index({ locale: 1, slug: 1 }, { unique: true })
  index({ locale: 1, active: 1, published_at: -1 })

  before_validation :fill_defaults
  validates :title, :body, :slug, presence: true
  validates :title, length: { maximum: 120 }
  validates :subtitle, length: { maximum: 200 }
  validates :meta_title, length: { maximum: 70 }
  validates :meta_description, length: { maximum: META_DESCRIPTION_MAX }
  validates :slug, format: { with: SLUG, message: "only lowercase letters, numbers and dashes" },
                   uniqueness: { scope: :locale }
  validates :locale, inclusion: { in: LOCALES }
  validate { errors.add(:youtube_url, "isn't a YouTube video link") if youtube_url.present? && youtube_id.nil? }
  validate :translation_in_other_language

  after_save :link_translation
  after_destroy { Post.where(translation_id: id).update_all(translation_id: nil) }

  scope :newest_first, -> { order_by(published_at: :desc, created_at: :desc) }
  scope :published, ->(now = Time.current) { where(active: true, :published_at.lte => now) }

  def youtube_id = YoutubeLink.id(youtube_url)

  def published?(now = Time.current) = active && published_at.present? && published_at <= now

  # "live", "scheduled" (on, date still ahead) or "draft" (off).
  def status(now = Time.current)
    return "draft" unless active

    published?(now) ? "live" : "scheduled"
  end

  def page_title = meta_title.presence || title

  # The admin form's "Tags" box: comma-separated, any case or accents ("Online meetings, Team building").
  def tag_list = tags.join(", ")

  def tag_list=(text)
    self.tags = text.to_s.split(",").map(&:parameterize).compact_blank.uniq.first(MAX_TAGS)
  end

  # Every tag used by a post, to keep new posts on the same words.
  def self.all_tags = distinct(:tags).compact.sort

  private

  def fill_defaults
    self.slug = title.to_s.parameterize if slug.blank?
    self.slug = slug.to_s.strip.downcase
    self.published_at ||= Time.current.utc if active
    self.translation_id = nil if translation_id.blank?
  end

  def translation_in_other_language
    return unless translation

    if translation.id == id then errors.add(:translation, "can't be the post itself")
    elsif translation.locale == locale then errors.add(:translation, "must be in the other language")
    end
  end

  # Both sides point at each other: the new partner points back, and old partners let go.
  def link_translation
    return unless saved_change_to_translation_id?

    Post.where(translation_id: id, :id.ne => translation_id).update_all(translation_id: nil)
    return unless translation_id

    Post.where(translation_id:, :id.ne => id).update_all(translation_id: nil)
    Post.where(id: translation_id).update_all(translation_id: id)
  end
end
