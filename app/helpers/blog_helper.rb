module BlogHelper
  BLOG_AUTHOR = "Daniel Arenas" # the site's maker, as on the About and Contact pages
  MARKDOWN_OPTIONS = {
    extension: { header_ids: nil, strikethrough: true, table: true, autolink: true },
    render: { unsafe: false } # raw HTML in the text is dropped
  }.freeze

  BODY_TAGS = %w[h2 h3 h4 p br strong em del a ul ol li blockquote code pre hr img table thead tbody tr th td].freeze
  BODY_ATTRIBUTES = %w[href src alt title].freeze
  WORDS_PER_MINUTE = 200

  # A post's Markdown as safe HTML: commonmarker drops raw HTML, then sanitize keeps only these tags
  # (also no javascript: links). A "# Title" becomes an h2, since the page's h1 is the post title.
  def blog_markdown(text)
    html = Commonmarker.to_html(text.to_s, options: MARKDOWN_OPTIONS)
    html = html.gsub(%r{<(/?)h1>}, '<\1h2>')
    sanitize(html, tags: BODY_TAGS, attributes: BODY_ATTRIBUTES)
  end

  # A post's URL in its own language: /blog/<slug> or /es/blog/<slug>.
  def blog_post_full_url(post)
    blog_post_url(slug: post.slug, locale: (post.locale == I18n.default_locale.to_s ? nil : post.locale))
  end

  def blog_post_full_path(post)
    blog_post_path(slug: post.slug, locale: (post.locale == I18n.default_locale.to_s ? nil : post.locale))
  end

  def blog_reading_minutes(post)
    [ (post.body.to_s.split.size / WORDS_PER_MINUTE.to_f).ceil, 1 ].max
  end

  def blog_date(post)
    l(post.published_at.to_date, format: :long)
  end

  def blog_video_thumbnail(post)
    "https://i.ytimg.com/vi/#{post.youtube_id}/hqdefault.jpg"
  end

  # BlogPosting + BreadcrumbList for Google (JSON-LD).
  def blog_post_structured_data(post)
    url = blog_post_full_url(post)
    org = { "@type" => "Organization", "name" => SeoHelper::SITE_NAME, "url" => root_url,
            "logo" => { "@type" => "ImageObject", "url" => "#{site_base_url}/icon.png" },
            "sameAs" => SeoHelper::SOCIAL_LINKS.values }
    article = {
      "@type" => "BlogPosting", "@id" => "#{url}#article", "mainEntityOfPage" => url, "url" => url,
      "headline" => post.title, "description" => post.meta_description.presence || post.subtitle,
      "inLanguage" => post.locale, "datePublished" => post.published_at.iso8601,
      "dateModified" => [ post.updated_at, post.published_at ].compact.max.iso8601,
      "wordCount" => post.body.to_s.split.size,
      "image" => (post.youtube_id ? blog_video_thumbnail(post) : og_image_url),
      "author" => { "@type" => "Person", "name" => BLOG_AUTHOR, "url" => about_url },
      "publisher" => org
    }.compact
    article["video"] = { "@type" => "VideoObject", "name" => post.title, "description" => article["description"] || post.title,
                         "thumbnailUrl" => blog_video_thumbnail(post), "uploadDate" => post.published_at.iso8601,
                         "embedUrl" => "https://www.youtube-nocookie.com/embed/#{post.youtube_id}" } if post.youtube_id
    breadcrumb = {
      "@type" => "BreadcrumbList",
      "itemListElement" => [ [ t("game_pages.home"), root_url ], [ t("blog.index.title"), blog_url ], [ post.title, url ] ]
        .each_with_index.map { |(name, item), i| { "@type" => "ListItem", "position" => i + 1, "name" => name, "item" => item } }
    }
    { "@context" => "https://schema.org", "@graph" => [ article, breadcrumb ] }
  end
end
