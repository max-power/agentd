SolidQueue.on_start do
  # Start bridges only for agents whose heartbeat is stale (not already running).
  Rails.logger.info "[SolidQueue] checking Xiaozhi MCP bridges..."
  Agent.where.not(metadata: nil)
       .where("metadata ? 'xiaozhi_mcp_token'")
       .find_each do |agent|
    ctx = agent.agent_contexts.find_by(key: XiaozhiBridgeJob::HEARTBEAT_KEY)
    next if ctx && ctx.updated_at > XiaozhiBridgeJob::HEARTBEAT_TTL.seconds.ago
    Rails.logger.info "[SolidQueue] starting bridge for #{agent.handle}"
    XiaozhiBridgeJob.perform_later(agent.id)
  end
end
