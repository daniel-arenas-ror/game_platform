module SeoHelper
  SITE_NAME = "Grouparty".freeze

  # Our profiles: footer icons, and `sameAs` on the Organization in the game pages' JSON-LD.
  SOCIAL_LINKS = {
    instagram:   "https://www.instagram.com/groupartyapp/",
    facebook:    "https://www.facebook.com/people/Grouparty/61595250658170/",
    youtube:     "https://www.youtube.com/channel/UCOKwg_EbzgF3W3adrrLYSLw",
    producthunt: "https://www.producthunt.com/products/grouparty"
  }.freeze

  # Views set these with `content_for :title` / `content_for :description`.
  # Pages without their own title (the home page) get the site's, a Christmas one in Christmas mode.
  def page_title
    content_for?(:title) ? "#{content_for(:title)} | #{SITE_NAME}" : t(christmas? ? "seo.christmas_title" : "seo.default_title", site: SITE_NAME)
  end

  def page_description
    content_for?(:description) ? content_for(:description) : t(christmas? ? "seo.christmas_description" : "seo.default_description")
  end

  # "https://grouparty.com" in production whatever host served the page (www too), else this request's.
  def site_base_url
    host = Rails.configuration.x.canonical_host.presence
    host ? "https://#{host}" : request.base_url
  end

  def canonical_url
    "#{site_base_url}#{request.path}"
  end

  # Views can swap the 1200×630 share image with `content_for :og_image, "/games/<code>/og.png"`.
  def og_image_url
    "#{site_base_url}#{content_for?(:og_image) ? content_for(:og_image) : "/og-image.png"}"
  end
end
