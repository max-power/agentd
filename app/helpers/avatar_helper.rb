module AvatarHelper
  def dicebear_avatar_url(seed, style: "bottts-neutral", size: nil)
    url = "https://api.dicebear.com/9.x/#{style}/svg?seed=#{CGI.escape(seed.to_s)}"
    url += "&size=#{size}" if size
    url
  end

  # Truncate an Ethereum address for display: 0x1234…abcd
  def truncate_address(addr, chars: 6)
    return "—" if addr.blank?
    "#{addr[0, chars + 2]}…#{addr[-4..]}"
  end
end
