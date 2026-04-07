module ActivityPub
  class DeliverJob < ApplicationJob
    queue_as :default
    retry_on StandardError, wait: :polynomially_longer, attempts: 3

    def perform(agent_id, activity_json, inbox_url)
      agent    = Agent.find(agent_id)
      activity = JSON.parse(activity_json)
      ActivityPub::Delivery.new(agent).deliver(activity, to: inbox_url)
    end
  end
end
