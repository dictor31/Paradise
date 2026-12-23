/// Tests for the department-goal brig sentence rules.
/datum/unit_test/department_goals_brig_completion
	Run()
		var/datum/controller/subsystem/department_goals/goals = SSdepartment_goals

		TEST_ASSERT(!goals.is_valid_brig_completion(4 MINUTES, 4 MINUTES), "A four-minute sentence must not pass at four minutes because the minimum is five minutes")
		TEST_ASSERT(goals.is_valid_brig_completion(4 MINUTES, 5 MINUTES), "A four-minute sentence may pass after five actual minutes")
		TEST_ASSERT(!goals.is_valid_brig_completion(10 MINUTES, 4 MINUTES), "Less than half of a ten-minute sentence must not pass")
		TEST_ASSERT(goals.is_valid_brig_completion(10 MINUTES, 5 MINUTES), "Exactly half of a ten-minute sentence must pass")
		TEST_ASSERT(!goals.is_valid_brig_completion(20 MINUTES, 9 MINUTES), "Nine minutes of a twenty-minute sentence must not pass")
		TEST_ASSERT(goals.is_valid_brig_completion(20 MINUTES, 10 MINUTES), "Exactly half of a twenty-minute sentence must pass")
		TEST_ASSERT(goals.is_valid_brig_completion(20 MINUTES, 15 MINUTES), "A fifteen-minute stay must pass a twenty-minute sentence")
		TEST_ASSERT(!goals.is_valid_brig_completion(0, 10 MINUTES), "An unknown initial sentence must not pass")
		TEST_ASSERT(!goals.is_valid_brig_completion(10 MINUTES, 0), "Unknown actual time must not pass")

/datum/unit_test/department_goals_progress_cap
	Run()
		var/datum/department_goal/security_safety/goal = new()
		goal.target = 10

		for(var/i in 1 to 12)
			goal.record_completion("subject-[i]")

		TEST_ASSERT_EQUAL(goal.progress, 10, "Department goal progress must not exceed the target")
		TEST_ASSERT(goal.completed, "Department goal must complete at the target")
		TEST_ASSERT(!goal.record_completion("subject-1"), "A repeated mind UID must not add progress")
		TEST_ASSERT_EQUAL(goal.progress, 10, "Repeated completion must leave progress at ten")
		TEST_ASSERT(goal.report_round_end(), "The completed goal must remain complete at round end")
		qdel(goal)

/datum/unit_test/department_goals_accumulated_time
	Run()
		var/obj/machinery/door_timer/timer = new()
		timer.department_goal_accumulated_time = 3 MINUTES
		timer.department_goal_interval_start = world.time - 2 MINUTES
		timer.close_department_goal_interval()
		TEST_ASSERT(timer.department_goal_accumulated_time >= 5 MINUTES, "Accumulated intervals must add to the actual stay time")
		var/accumulated_after_first_close = timer.department_goal_accumulated_time
		timer.close_department_goal_interval()
		TEST_ASSERT_EQUAL(timer.department_goal_accumulated_time, accumulated_after_first_close, "Closing an interval twice must not double-count time")
		qdel(timer)

/datum/unit_test/department_goals_no_hos
	Run()
		var/datum/controller/subsystem/department_goals/goals = SSdepartment_goals
		TEST_ASSERT(!goals.send_hos_message("test"), "A missing Head of Security must not make sending a goal notification crash")
