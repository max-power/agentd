require "openssl"
require "base64"
require "digest"

module ActivityPub
  # Signs outbound HTTP requests with RSA-SHA256 per the Mastodon HTTP Signatures spec.
  class HttpSigner
    SIGNED_HEADERS = %w[(request-target) host date digest content-type].freeze

    def initialize(agent)
      @agent      = agent
      @private_key = OpenSSL::PKey::RSA.new(agent.encrypted_rsa_private_key)
      @key_id     = "#{actor_url(agent)}#main-key"
    end

    # Returns a hash of headers to merge into the outbound request.
    def headers_for(method:, url:, body:)
      uri     = URI.parse(url)
      date    = Time.now.utc.strftime("%a, %d %b %Y %H:%M:%S GMT")
      digest  = "SHA-256=#{Base64.strict_encode64(Digest::SHA256.digest(body))}"

      signing_string = build_signing_string(method, uri, date, digest)
      signature      = Base64.strict_encode64(@private_key.sign(OpenSSL::Digest::SHA256.new, signing_string))

      sig_header = [
        %(keyId="#{@key_id}"),
        %(headers="#{SIGNED_HEADERS.join(" ")}"),
        %(signature="#{signature}")
      ].join(",")

      {
        "Host"         => uri.host,
        "Date"         => date,
        "Digest"       => digest,
        "Content-Type" => "application/activity+json",
        "Signature"    => sig_header
      }
    end

    private

    def build_signing_string(method, uri, date, digest)
      path = uri.path + (uri.query ? "?#{uri.query}" : "")
      [
        "(request-target): #{method.downcase} #{path}",
        "host: #{uri.host}",
        "date: #{date}",
        "digest: #{digest}",
        "content-type: application/activity+json"
      ].join("\n")
    end

    def actor_url(agent)
      root = ENV.fetch("ROOT_DOMAIN", "power-relay.xyz")
      "https://#{agent.handle}.#{root}/actor"
    end
  end
end
