require "nostr"
require "async"
require "async/websocket/client"
require "async/http/endpoint"

class Channel::NostrChannel < Channel::Base
  DEFAULT_RELAYS = %w[
    wss://relay.damus.io
    wss://relay.nostr.band
    wss://nos.lol
    wss://relay.primal.net
    wss://nostr.wine
    wss://relay.snort.social
  ].freeze

  def deliver!
    keypair = build_keypair
    user    = ::Nostr::User.new(keypair:)
    event   = build_event(user)

    publish_to_relays(event)
    mark_sent!(external_id: event.id)
  rescue => e
    mark_failed!(e)
    raise
  end

  # Publish a kind-0 metadata event so Nostr clients show the correct
  # name, bio, picture and NIP-05 identifier for this agent.
  def self.publish_profile!(agent)
    relay_urls = Rails.application.credentials.nostr_relays || DEFAULT_RELAYS
    root       = ENV.fetch("ROOT_DOMAIN", "agentd.link")

    private_key = ::Nostr::PrivateKey.new(agent.encrypted_private_key)
    keypair     = ::Nostr::Keygen.new.get_key_pair_from_private_key(private_key)
    user        = ::Nostr::User.new(keypair:)

    metadata = {
      name:    agent.handle,
      about:   agent.metadata&.dig("description").to_s,
      picture: agent.avatar_url,
      nip05:   "#{agent.handle}@#{root}"
    }

    event = user.create_event(
      kind:    ::Nostr::EventKind::SET_METADATA,
      content: metadata.to_json,
      tags:    []
    )

    payload = ["EVENT", event.to_h].to_json

    Async do |task|
      relay_urls.map do |url|
        task.async do
          endpoint = Async::HTTP::Endpoint.parse(url, alpn_protocols: ["http/1.1"])
          Async::WebSocket::Client.connect(endpoint) do |ws|
            ws.write(Protocol::WebSocket::TextMessage.generate(JSON.parse(payload)))
            ws.flush
            ws.read
          end
        rescue => e
          Rails.logger.warn "[Nostr] profile #{url} — #{e.class}: #{e.message}"
        end
      end.each(&:wait)
    end

    event.id
  end

  # Inbound is polled via NostrInboundJob, not webhooks.
  def self.parse_inbound(_params, agent:)
    raise ArgumentError, "Nostr inbound is polled via NostrInboundJob, not webhooks"
  end

  private

  def build_keypair
    private_key = ::Nostr::PrivateKey.new(message.agent.encrypted_private_key)
    ::Nostr::Keygen.new.get_key_pair_from_private_key(private_key)
  end

  def build_event(user)
    if dm?
      recipient_pubkey = resolve_pubkey(message.recipient)
      encrypted_content = ::Nostr::Crypto.new.encrypt_text(
        user.keypair.private_key,
        ::Nostr::PublicKey.new(recipient_pubkey),
        message.body
      )
      user.create_event(
        kind:    ::Nostr::EventKind::ENCRYPTED_DIRECT_MESSAGE,
        content: encrypted_content,
        tags:    [["p", recipient_pubkey]]
      )
    else
      user.create_event(
        kind:    ::Nostr::EventKind::TEXT_NOTE,
        content: message.body,
        tags:    mention_tags
      )
    end
  end

  def dm?
    message.recipient.present? && message.recipient != "public"
  end

  def mention_tags
    Array(message.metadata&.dig("mentions")).map do |pubkey|
      ["p", resolve_pubkey(pubkey)]
    end
  end

  def resolve_pubkey(recipient)
    return recipient unless recipient.start_with?("npub")
    _hrp, data = Bech32.decode(recipient)
    Bech32.convert_bits(data, 5, 8, false).pack("C*").unpack1("H*")
  end

  def publish_to_relays(event)
    relay_urls = Rails.application.credentials.nostr_relays || DEFAULT_RELAYS
    payload    = ["EVENT", event.to_h].to_json

    Async do |task|
      relay_urls.map do |url|
        task.async do
          endpoint = Async::HTTP::Endpoint.parse(url, alpn_protocols: ["http/1.1"])
          Async::WebSocket::Client.connect(endpoint) do |ws|
            ws.write(Protocol::WebSocket::TextMessage.generate(JSON.parse(payload)))
            ws.flush
            # Read one response (OK or NOTICE), then close
            ws.read
          end
        rescue => e
          Rails.logger.warn "[Nostr] #{url} — #{e.class}: #{e.message}"
        end
      end.each(&:wait)
    end
  end
end
