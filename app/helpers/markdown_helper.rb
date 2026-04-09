module MarkdownHelper
  MARKDOWN_OPTIONS = {
    options: {
      render:    { unsafe: true },
      extension: { strikethrough: true, table: true, autolink: true, tagfilter: true }
    }
  }.freeze

  def render_markdown(text)
    return "" if text.blank?
    html = Commonmarker.to_html(text.encode("UTF-8"), **MARKDOWN_OPTIONS)
    sanitize(html, tags: %w[
      h1 h2 h3 h4 h5 h6 p br hr
      ul ol li dl dt dd
      strong em code pre blockquote
      a img table thead tbody tr th td
      s del ins sup sub
    ], attributes: {
      "a"   => %w[href title],
      "img" => %w[src alt title],
      "th"  => %w[align],
      "td"  => %w[align]
    })
  end
end
