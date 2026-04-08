module ApplicationHelper
  def fmt_time(t)
    return "—" unless t
    t.strftime("%d %b %Y %H:%M")
  end

  def fmt_datetime(t)
    return "—" unless t
    t.strftime("%d %b %Y %H:%M:%S UTC")
  end
  def pub_title(publication)
    if publication.publishable.respond_to?(:title) && publication.publishable.title.present?
      publication.publishable.title
    else
      "#{publication.publishable_type.demodulize} · #{publication.slug}"
    end
  end
end
