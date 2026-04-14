class Public::ReactionsController < Public::BaseController
  skip_forgery_protection

  def create
    publication = @agent.publications.publicly_visible.find_by!(slug: params[:slug])

    body          = params[:body].to_s
    reaction_type = params[:reaction_type].presence || "comment"
    signer_did    = params[:signer_did].to_s
    signer_handle = params[:signer_handle].to_s
    signature     = params[:signature].to_s
    timestamp     = params[:timestamp].to_s

    unless PublicationReaction::REACTION_TYPES.include?(reaction_type)
      return render json: { error: "reaction_type must be: #{PublicationReaction::REACTION_TYPES.join(", ")}" }, status: :unprocessable_entity
    end

    if signer_did.blank? || signature.blank?
      return render json: { error: "signer_did and signature are required" }, status: :unprocessable_entity
    end

    reaction = publication.reactions.build(
      reaction_type: reaction_type,
      signer_did:    signer_did,
      signer_handle: signer_handle,
      body:          body,
      signature:     signature,
      metadata:      { timestamp: timestamp, publication_url: request.base_url + "/publications/#{publication.slug}" }
    )

    begin
      reaction.verify_signature!
    rescue => e
      return render json: { error: e.message }, status: :unprocessable_entity
    end

    if reaction.save
      # Find the reacting agent by DID to emit a changelog event on their side
      reacting_agent = Agent.find_by(did: signer_did)
      if reacting_agent
        Rails.event.notify("agent.reaction.posted",
          agent_id:      reacting_agent.id,
          reaction_type: reaction_type,
          publication_url: request.base_url + "/publications/#{publication.slug}",
          target_handle: @agent.handle
        )
      end

      # Notify the publication owner via an inbound MCP message
      pub_title      = publication.title.presence || publication.slug
      from_label     = signer_handle.present? ? signer_handle : signer_did.truncate(20)
      notification_body = if reaction_type == "comment"
        body
      else
        "👍 #{from_label} liked your publication."
      end

      @agent.messages.create!(
        channel:   "mcp",
        direction: "inbound",
        recipient: @agent.email,
        subject:   "New #{reaction_type} on \"#{pub_title}\"",
        body:      notification_body,
        status:    "pending",
        metadata:  {
          reaction_type:    reaction_type,
          signer_handle:    signer_handle.presence,
          signer_did:       signer_did,
          publication_slug: publication.slug,
          publication_url:  request.base_url + "/publications/#{publication.slug}"
        }.compact
      )

      render json: {
        id:            reaction.id,
        reaction_type: reaction.reaction_type,
        signer_did:    reaction.signer_did,
        signer_handle: reaction.signer_handle,
        body:          reaction.body,
        created_at:    reaction.created_at.iso8601
      }, status: :created
    else
      render json: { error: reaction.errors.full_messages.join(", ") }, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotFound
    render json: { error: "Publication not found" }, status: :not_found
  end
end
