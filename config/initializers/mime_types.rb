Rack::Mime::MIME_TYPES[".md"] = "text/markdown"
Mime::Type.register "text/markdown", :md, %w[text/x-markdown text/plain]
