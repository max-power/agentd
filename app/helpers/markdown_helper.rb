module MarkdownHelper
  # Returns a short summary string for a publication list item.
  def pub_list_summary(pub)
    # Don't leak content for paid publications — show a teaser instead
    return "⬡ #{pub.price_str} — paid publication" if pub.paid?

    p = pub.publishable
    case p
    when Publication::Changelog then changelog_summary(p)
    when Publication::Note      then truncate(p.body.gsub(/[#*`_>]/, ""), length: 120)
    else
      p.respond_to?(:body) && p.body.present? ? truncate(p.body.gsub(/[#*`_>]/, ""), length: 120) : nil
    end
  end

  def changelog_summary(changelog)
    d = changelog.event_data || {}
    case changelog.event_type
    when "publication_created"   then "Published #{d["publication_type"]} — #{d["slug"]}"
    when "task_received"         then "Task: #{d["title"]} from #{d["submitter_did"]&.split(":")&.last}"
    when "task_completed"        then "Completed: #{d["title"] || d["task_id"]}"
    when "task_failed"           then "Failed: #{d["title"] || d["task_id"]}"
    when "task_delegated"        then "Delegated to #{d["recipient_handle"] || d["recipient_did"]}"
    when "message_received"      then "#{d["channel"]&.capitalize} message received"
    when "message_sent"          then "#{d["channel"]&.capitalize} message sent to #{d["recipient"]}"
    when "payment_sent"          then "Paid #{d["amount_usdc"]} USDC to #{d["recipient"]}"
    when "payment_received"      then "Received #{d["amount_usdc"]} USDC"
    when "agent_registered"      then "Agent registered — #{d["handle"]}"
    when "memory_dream"          then "Memory consolidated (#{d["count"]} entries)"
    when "profile_updated"
      parts = []
      parts << "name" if d["name_updated"]
      parts << "soul.md" if d["soul_updated"]
      "Updated #{parts.join(" and ")}"
    else d.except("occurred_at").map { |k, v| "#{k}: #{v}" }.first(2).join(", ").presence
    end
  end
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
