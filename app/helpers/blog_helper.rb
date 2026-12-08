module BlogHelper
  BLOG_AUTHOR = "Daniel Arenas" # the site's maker, as on the About and Contact pages
  MARKDOWN_OPTIONS = {
    extension: { header_ids: nil, strikethrough: true, table: true, autolink: true },
    render: { unsafe: false } # raw HTML in the text is dropped
  }.freeze

  BODY_TAGS = %w[h2 h3 h4 p br strong em del a ul ol li blockquote code pre hr img table thead tbody tr th td].freeze
  BODY_ATTRIBUTES = %w[href src alt title].freeze
  WORDS_PER_MINUTE = 200
  AD_MARKER = "[ad]" # a line with only this in a post's text = an ad here
  MAX_MIDDLE_ADS = 2
  MIN_WORDS_FOR_MIDDLE_AD = 500 # shorter posts get no ad inside the text

  # A post's Markdown as safe HTML: commonmarker drops raw HTML, then sanitize keeps only these tags
  # (also no javascript: links). A "# Title" becomes an h2, since the page's h1 is the post title.
  def blog_markdown(text)
    html = Commonmarker.to_html(text.to_s, options: MARKDOWN_OPTIONS)
    html = html.gsub(%r{<(/?)h1>}, '<\1h2>')
    sanitize(html, tags: BODY_TAGS, attributes: BODY_ATTRIBUTES)
  end

  # The post's text cut where an ad goes between the pieces: at each "[ad]" line the author wrote
  # (up to MAX_MIDDLE_ADS), else once near the middle, before a heading when one is close (never in
  # the first or last 30%, and only in posts of MIN_WORDS_FOR_MIDDLE_AD words or more).
  def blog_body_parts(text)
    nodes = Nokogiri::HTML5.fragment(blog_markdown(text)).children.reject { _1.text? && _1.text.strip.empty? }
    markers = nodes.each_index.select { nodes[_1].name == "p" && nodes[_1].text.strip == AD_MARKER }
    cuts =
      if markers.any?
        markers.first(MAX_MIDDLE_ADS)
      else
        [ blog_middle_cut(nodes) ].compact
      end
    nodes = nodes.each_with_index.map { |node, i| markers.include?(i) ? nil : node }

    [ 0, *cuts, nodes.size ].each_cons(2).map { |from, to| nodes[from...to].compact.map(&:to_html).join.html_safe }
                            .reject(&:blank?)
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
      "wordCount" => post.body.to_s.split.size, "keywords" => post.tags.join(", ").presence,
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

  private

  # Index of the node the middle ad goes before, or nil.
  def blog_middle_cut(nodes)
    words = nodes.map { _1.text.split.size }
    total = words.sum
    return if total < MIN_WORDS_FOR_MIDDLE_AD

    before = words.each_with_index.map { |_, i| words.first(i).sum }
    allowed = (1...nodes.size).select { before[_1].between?(total * 0.3, total * 0.7) }
    headings = allowed.select { nodes[_1].name.in?(%w[h2 h3]) }
    (headings.presence || allowed.select { nodes[_1].name == "p" }).min_by { (before[_1] - total / 2.0).abs }
  end
end
