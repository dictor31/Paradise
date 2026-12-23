/// Base datum for round-wide department goals.
/datum/department_goal
	var/name
	var/description
	var/department_title
	var/target = 0
	var/progress = 0
	var/completed = FALSE
	var/list/completed_subjects = list()

/// Returns whether this goal has reached its target.
/datum/department_goal/proc/check_completion()
	return progress >= target

/// Adds one completion if the subject is valid and has not already been counted.
/datum/department_goal/proc/record_completion(subject_uid)
	if(completed || !subject_uid)
		return FALSE
	if(subject_uid in completed_subjects)
		return FALSE
	completed_subjects += subject_uid
	progress = min(target, progress + 1)
	completed = progress >= target
	return TRUE

/// Handles a correctly completed brig timer for this department goal.
/datum/department_goal/proc/on_timer_finished(datum/mind/prisoner_mind, mind_uid, initial_sentence_deciseconds, actual_time_deciseconds)
	return FALSE

/// Called after a successful progress update.
/datum/department_goal/proc/on_progress()
	return

/// Called once when the target is reached.
/datum/department_goal/proc/on_complete()
	return

/// Defensively checks whether the goal is still complete at round end.
/datum/department_goal/proc/report_round_end()
	completed = check_completion()
	return completed

/datum/department_goal/Destroy()
	completed_subjects.Cut()
	return ..()
