Rack::Mime::MIME_TYPES[".md"] = "text/plain; charset=utf-8"
Mime::Type.register "text/markdown", :md, %w[text/x-markdown text/plain]

ActionController::Renderers.add :markdown do |obj, _options|
  self.content_type = Mime[:md]
  obj.to_markdown
end
