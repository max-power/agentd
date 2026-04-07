require "test_helper"

class ActivityPub::InboxControllerTest < ActionDispatch::IntegrationTest
  setup do
    @agent = build_agent(handle: "ap-test-#{SecureRandom.hex(3)}")
  end

  def inbox_url
    "http://#{@agent.handle}.lvh.me:3000/actor/inbox"
  end

  def post_activity(activity)
    post inbox_url,
      params:  activity.to_json,
      headers: { "Content-Type" => "application/activity+json" }
  end

  test "Follow creates an ApFollower record" do
    assert_difference "@agent.ap_followers.count", 1 do
      post_activity({
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type"     => "Follow",
        "id"       => "https://mastodon.social/users/test#follow-1",
        "actor"    => "https://mastodon.social/users/test",
        "object"   => "https://#{@agent.handle}.power-relay.xyz/actor"
      })
    end
    assert_response :accepted

    follower = @agent.ap_followers.last
    assert_equal "https://mastodon.social/users/test", follower.actor_url
  end

  test "duplicate Follow is idempotent" do
    activity = {
      "@context" => "https://www.w3.org/ns/activitystreams",
      "type"     => "Follow",
      "id"       => "https://mastodon.social/users/test#follow-2",
      "actor"    => "https://mastodon.social/users/dedupe",
      "object"   => "https://#{@agent.handle}.power-relay.xyz/actor"
    }

    post_activity(activity)
    assert_no_difference "@agent.ap_followers.count" do
      post_activity(activity)
    end
    assert_response :accepted
  end

  test "Undo Follow removes the ApFollower record" do
    @agent.ap_followers.create!(
      actor_url: "https://mastodon.social/users/unfollower",
      inbox_url: "https://mastodon.social/users/unfollower/inbox"
    )

    assert_difference "@agent.ap_followers.count", -1 do
      post_activity({
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type"     => "Undo",
        "actor"    => "https://mastodon.social/users/unfollower",
        "object"   => {
          "type"   => "Follow",
          "actor"  => "https://mastodon.social/users/unfollower",
          "object" => "https://#{@agent.handle}.power-relay.xyz/actor"
        }
      })
    end
    assert_response :accepted
  end

  test "Create activity stores inbound message" do
    assert_difference "@agent.messages.count", 1 do
      post_activity({
        "@context" => "https://www.w3.org/ns/activitystreams",
        "type"     => "Create",
        "actor"    => "https://mastodon.social/users/sender",
        "object"   => {
          "type"    => "Note",
          "id"      => "https://mastodon.social/users/sender/statuses/123",
          "content" => "Hello agent!"
        }
      })
    end
    assert_response :accepted

    msg = @agent.messages.last
    assert_equal "activitypub", msg.channel
    assert_equal "inbound",     msg.direction
    assert_match "Hello agent!", msg.body
  end

  test "unknown activity type is accepted gracefully" do
    post_activity({
      "@context" => "https://www.w3.org/ns/activitystreams",
      "type"     => "Like",
      "actor"    => "https://mastodon.social/users/liker",
      "object"   => "https://#{@agent.handle}.power-relay.xyz/actor"
    })
    assert_response :accepted
  end
end
