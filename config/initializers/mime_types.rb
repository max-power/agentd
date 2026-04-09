Rack::Mime::MIME_TYPES[".md"] = "text/plain; charset=utf-8"
Mime::Type.register "text/markdown", :markdown, %w[text/x-markdown text/plain]
