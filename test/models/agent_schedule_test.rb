require "test_helper"

class AgentScheduleTest < ActiveSupport::TestCase
  setup do
    @agent = build_agent(handle: "sched-test-#{SecureRandom.hex(3)}")
  end

  test "valid cron expression passes" do
    sched = @agent.agent_schedules.build(
      name: "daily", cron: "0 8 * * *",
      title: "Morning task", instructions: "Do the thing"
    )
    assert sched.valid?
  end

  test "invalid cron expression fails validation" do
    sched = @agent.agent_schedules.build(
      name: "bad", cron: "not-a-cron",
      title: "T", instructions: "I"
    )
    assert_not sched.valid?
    assert_includes sched.errors[:cron].join, "valid cron"
  end

  test "sets next_run_at on create" do
    sched = @agent.agent_schedules.create!(
      name: "hourly", cron: "0 * * * *",
      title: "Hourly task", instructions: "Run every hour"
    )
    assert_not_nil sched.next_run_at
    assert sched.next_run_at > Time.current
  end

  test "due scope returns overdue schedules" do
    sched = @agent.agent_schedules.create!(
      name: "overdue", cron: "* * * * *",
      title: "T", instructions: "I"
    )
    sched.update_column(:next_run_at, 5.minutes.ago)

    assert_includes AgentSchedule.due, sched
  end

  test "due scope excludes disabled schedules" do
    sched = @agent.agent_schedules.create!(
      name: "disabled-overdue", cron: "* * * * *",
      title: "T", instructions: "I", enabled: false
    )
    sched.update_column(:next_run_at, 5.minutes.ago)

    assert_not_includes AgentSchedule.due, sched
  end

  test "advance! sets last_run_at and next_run_at is in the future" do
    sched = @agent.agent_schedules.create!(
      name: "advance-test", cron: "* * * * *",
      title: "T", instructions: "I"
    )
    sched.update_column(:next_run_at, 2.minutes.ago)

    sched.advance!

    assert_not_nil sched.last_run_at
    assert sched.last_run_at <= Time.current
    assert sched.next_run_at > Time.current
  end

  test "name is unique per agent" do
    @agent.agent_schedules.create!(name: "unique", cron: "0 * * * *", title: "T", instructions: "I")
    dup = @agent.agent_schedules.build(name: "unique", cron: "0 * * * *", title: "T2", instructions: "I2")
    assert_not dup.valid?
  end
end
