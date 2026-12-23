#define DEPARTMENT_GOAL_SECURITY_TARGET 10
#define DEPARTMENT_GOAL_MINIMUM_BRIG_TIME (5 MINUTES)

/// Manages independent department goals for the current round.
SUBSYSTEM_DEF(department_goals)
	name = "Department Goals"
	ss_flags = SS_NO_FIRE
	var/list/datum/department_goal/active_goals = list()
	var/initialized_this_round = FALSE

/datum/controller/subsystem/department_goals/Initialize()
	RegisterSignal(SSticker, COMSIG_TICKER_ROUND_STARTING, PROC_REF(on_round_start))
	RegisterSignal(SSticker, COMSIG_TICKER_GAME_STATE_CHANGED, PROC_REF(on_game_state_changed))
	return SS_INIT_SUCCESS

/datum/controller/subsystem/department_goals/proc/on_game_state_changed(datum/source, new_state)
	SIGNAL_HANDLER
	if(new_state == GAME_STATE_PREGAME)
		initialized_this_round = FALSE
		for(var/datum/department_goal/goal in active_goals)
			qdel(goal)
		active_goals.Cut()

/datum/controller/subsystem/department_goals/proc/on_round_start(datum/source, round_start_time)
	SIGNAL_HANDLER
	if(initialized_this_round)
		return
	initialized_this_round = TRUE
	var/datum/department_goal/security_safety/security_goal = new()
	active_goals += security_goal
	security_goal.on_round_start_assigned()

/// Finds the living Head of Security and sends a Central Command-style priority message to their headset.
/datum/controller/subsystem/department_goals/proc/send_hos_message(message)
	for(var/mob/living/carbon/human/head as anything in GLOB.human_list)
		if(!head.mind || head.mind.assigned_role != JOB_TITLE_HOS)
			continue
		if(head.stat == DEAD || !head.client)
			continue
		if(!istype(head.l_ear, /obj/item/radio/headset) && !istype(head.r_ear, /obj/item/radio/headset))
			continue
		to_chat(head, span_specialnotice("Incoming priority transmission from Central Command. Message as follows: [message]"), confidential = TRUE)
		SEND_SOUND(head, sound('sound/effects/headset_message.ogg'))
		return TRUE
	return FALSE

/// Pure brig-sentence rule shared by the live handler and unit tests.
/datum/controller/subsystem/department_goals/proc/is_valid_brig_completion(initial_sentence_deciseconds, actual_time_deciseconds)
	if(!initial_sentence_deciseconds || initial_sentence_deciseconds <= 0)
		return FALSE
	if(!actual_time_deciseconds || actual_time_deciseconds <= 0)
		return FALSE
	var/required_time = max(initial_sentence_deciseconds / 2, DEPARTMENT_GOAL_MINIMUM_BRIG_TIME)
	return actual_time_deciseconds >= required_time

/datum/controller/subsystem/department_goals/proc/get_security_goal()
	for(var/datum/department_goal/security_safety/goal in active_goals)
		return goal

/datum/department_goal/security_safety
	name = "Обеспечить безопасность станции"
	description = "За текущую смену добиться того, чтобы не менее 10 заключённых полностью отбыли назначенное им наказание"
	department_title = JOB_TITLE_HOS
	target = DEPARTMENT_GOAL_SECURITY_TARGET
	var/list/registered_prisoners = list()

/datum/department_goal/security_safety/proc/on_round_start_assigned()
	SSdepartment_goals.send_hos_message("Ведомственная цель Службы безопасности — 0/[target]. [name]. [description].")

/datum/department_goal/security_safety/proc/on_timer_finish(mob/living/carbon/human/prisoner, crimes, duration_min, initial_sentence_deciseconds, actual_time_deciseconds)
	if(!istype(prisoner) || !prisoner.mind)
		return FALSE
	if(!prisoner.ckey)
		return FALSE
	if(!initial_sentence_deciseconds || !actual_time_deciseconds)
		return FALSE
	if(!SSdepartment_goals.is_valid_brig_completion(initial_sentence_deciseconds, actual_time_deciseconds))
		return FALSE
	var/subject_uid = prisoner.UID()
	if(!record_completion(subject_uid))
		return FALSE
	on_progress()
	if(completed)
		on_complete()
	return TRUE

/datum/department_goal/security_safety/on_progress()
	SSdepartment_goals.send_hos_message("Ведомственная цель Службы безопасности — [progress]/[target]. Один заключённый полностью отбыл наказание.")

/datum/department_goal/security_safety/on_complete()
	SSdepartment_goals.send_hos_message("Ведомственная цель Службы безопасности — [progress]/[target]. Цель выполнена.")

#undef DEPARTMENT_GOAL_SECURITY_TARGET
#undef DEPARTMENT_GOAL_MINIMUM_BRIG_TIME
