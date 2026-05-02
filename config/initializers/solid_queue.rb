SolidQueue.on_start do
  # Start a persistent MCP bridge for every agent with a xiaozhi_mcp_token.
  # The job self-reschedules on disconnect, so we only need to kick it off here.
  Rails.logger.info "[SolidQueue] starting Xiaozhi MCP bridges..."
  XiaozhiBridgeJob.perform_later
end
