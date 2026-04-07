require "test_helper"

class ScheduledTaskDispatchJobTest < ActiveSupport::TestCase
  setup do
    @agent = build_agent(handle: "dispatch-test-#{SecureRandom.hex(3)}")
  end

  test "creates tasks for due schedules" do
    sched = @agent.agent_schedules.create!(
      name: "due-sched", cron: "* * * * *",
      title: "Auto task", instructions: "Run automatically"
    )
    sched.update_column(:next_run_at, 2.minutes.ago)

    assert_difference "@agent.tasks.count", 1 do
      ScheduledTaskDispatchJob.new.perform
    end

    task = @agent.tasks.last
    assert_equal "Auto task", task.title
    assert_equal "pending",   task.status
  end

  test "does not create tasks for non-due schedules" do
    @agent.agent_schedules.create!(
      name: "future-sched", cron: "0 0 1 1 *",
      title: "Far future", instructions: "Not yet"
    )
    # next_run_at will be in the future — don't backdate

    assert_no_difference "@agent.tasks.count" do
      ScheduledTaskDispatchJob.new.perform
    end
  end

  test "does not create tasks for disabled schedules" do
    sched = @agent.agent_schedules.create!(
      name: "disabled-sched", cron: "* * * * *",
      title: "Disabled", instructions: "Skip me", enabled: false
    )
    sched.update_column(:next_run_at, 2.minutes.ago)

    assert_no_difference "@agent.tasks.count" do
      ScheduledTaskDispatchJob.new.perform
    end
  end

  test "advances next_run_at after dispatch" do
    sched = @agent.agent_schedules.create!(
      name: "advance-sched", cron: "* * * * *",
      title: "T", instructions: "I"
    )
    sched.update_column(:next_run_at, 2.minutes.ago)
    original_next = sched.next_run_at

    ScheduledTaskDispatchJob.new.perform

    sched.reload
    assert sched.next_run_at > original_next
    assert_not_nil sched.last_run_at
  end

  test "handles per-schedule errors without aborting others" do
    good = @agent.agent_schedules.create!(
      name: "good-sched", cron: "* * * * *", title: "Good", instructions: "I"
    )
    good.update_column(:next_run_at, 2.minutes.ago)

    # A schedule whose instructions are blank will fail model validation on task.create!
    bad_agent = build_agent(handle: "bad-dispatch-#{SecureRandom.hex(3)}")
    bad_sched = bad_agent.agent_schedules.create!(
      name: "bad-sched", cron: "* * * * *", title: "Bad", instructions: "I"
    )
    bad_sched.update_column(:next_run_at, 2.minutes.ago)
    bad_sched.update_column(:instructions, "")   # will cause task creation to fail

    # Even if one schedule's task fails, the job should not raise
    assert_nothing_raised { ScheduledTaskDispatchJob.new.perform }

    # Good schedule still produced a task
    assert_equal 1, @agent.tasks.count
  end
end
