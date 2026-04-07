module ActivityPub
  # Fans out an activity to all of an agent's AP followers.
  class FanoutJob < ApplicationJob
    queue_as :default

    def perform(agent_id, activity_json)
      agent = Agent.find(agent_id)
      agent.ap_followers.find_each do |follower|
        DeliverJob.perform_later(agent.id, activity_json, follower.inbox_url)
      end
    end
  end
end
