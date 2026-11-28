module BlogHelper
  MARKDOWN_OPTIONS = {
    extension: { header_ids: nil, strikethrough: true, table: true, autolink: true },
    render: { unsafe: false } # raw HTML in the text is dropped
  }.freeze

  BODY_TAGS = %w[h2 h3 h4 p br strong em del a ul ol li blockquote code pre hr img table thead tbody tr th td].freeze
  BODY_ATTRIBUTES = %w[href src alt title].freeze

  # A post's Markdown as safe HTML: commonmarker drops raw HTML, then sanitize keeps only these tags
  # (also no javascript: links). A "# Title" becomes an h2, since the page's h1 is the post title.
  def blog_markdown(text)
    html = Commonmarker.to_html(text.to_s, options: MARKDOWN_OPTIONS)
    html = html.gsub(%r{<(/?)h1>}, '<\1h2>')
    sanitize(html, tags: BODY_TAGS, attributes: BODY_ATTRIBUTES)
  end
end
