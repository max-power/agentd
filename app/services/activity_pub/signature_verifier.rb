require "openssl"
require "base64"

module ActivityPub
  # Verifies inbound HTTP Signatures on ActivityPub inbox requests.
  class SignatureVerifier
    def initialize(request)
      @request = request
    end

    def verify!
      sig_header = @request.headers["Signature"] || @request.headers["HTTP_SIGNATURE"]
      raise "Missing Signature header" unless sig_header

      parts     = parse_signature_header(sig_header)
      key_id    = parts["keyId"]   or raise "Missing keyId in Signature"
      headers   = parts["headers"]&.split(" ") || ["date"]
      signature = Base64.decode64(parts["signature"] || "")

      actor     = fetch_actor(key_id)
      public_key = OpenSSL::PKey::RSA.new(actor.dig("publicKey", "publicKeyPem"))

      signing_string = build_signing_string(headers)
      public_key.verify(OpenSSL::Digest::SHA256.new, signature, signing_string)
    end

    private

    def parse_signature_header(header)
      header.scan(/(\w+)="([^"]*)"/).to_h
    end

    def fetch_actor(key_id)
      actor_url = key_id.split("#").first
      response  = Faraday.get(actor_url, {}, "Accept" => "application/activity+json")
      raise "Could not fetch actor #{actor_url}" unless response.success?
      JSON.parse(response.body)
    end

    def build_signing_string(headers)
      headers.map do |header|
        case header
        when "(request-target)"
          method = @request.method.downcase
          path   = @request.fullpath
          "(request-target): #{method} #{path}"
        else
          "#{header}: #{@request.headers[header] || @request.headers["HTTP_#{header.upcase.tr("-", "_")}"]}"
        end
      end.join("\n")
    end
  end
end
