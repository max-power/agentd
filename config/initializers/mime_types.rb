Rack::Mime::MIME_TYPES[".md"] = "text/plain; charset=utf-8"
Mime::Type.register "text/markdown", :md, %w[text/x-markdown text/plain]
