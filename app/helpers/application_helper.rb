module ApplicationHelper
  def pub_title(publication)
    if publication.publishable.respond_to?(:title) && publication.publishable.title.present?
      publication.publishable.title
    else
      "#{publication.publishable_type.demodulize} · #{publication.slug}"
    end
  end
end
