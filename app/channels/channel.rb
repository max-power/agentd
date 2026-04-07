module Channel
  REGISTRY = {
    "email"    => -> { Channel::Email },
    "telegram" => -> { Channel::Telegram },
    "signal"   => -> { Channel::Signal },
    "whatsapp" => -> { Channel::Whatsapp },
    "webhook"  => -> { Channel::Webhook },
    "mcp"      => -> { Channel::Mcp },
    "nostr"    => -> { Channel::NostrChannel }
  }.freeze

  def self.adapter_for(channel)
    loader = REGISTRY.fetch(channel) { raise ArgumentError, "Unknown channel: #{channel}" }
    loader.call
  end

  # def self.for(channel)
  #   const_get(channel.capitalize)
  # end
end
