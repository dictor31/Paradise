#define DEPARTMENT_GOAL_SECURITY_TARGET 10
#define DEPARTMENT_GOAL_MINIMUM_INITIAL_BRIG_TIME (10 MINUTES)

/// Manages independent department goals for the current round.
SUBSYSTEM_DEF(department_goals)
	name = "Department Goals"
	ss_flags = SS_NO_FIRE
	var/list/datum/department_goal/active_goals = list()
	var/initialized_this_round = FALSE
	var/initial_fax_delivered = FALSE
	var/initial_fax_delivery_started = FALSE
	var/initial_fax_attempts = 0
	var/const/INITIAL_FAX_MAX_ATTEMPTS = 10

/datum/controller/subsystem/department_goals/Initialize()
	RegisterSignal(SSticker, COMSIG_TICKER_ROUND_STARTING, PROC_REF(on_round_start))
	RegisterSignal(SSticker, COMSIG_TICKER_GAME_STATE_CHANGED, PROC_REF(on_game_state_changed))
	return SS_INIT_SUCCESS

/datum/controller/subsystem/department_goals/proc/on_game_state_changed(datum/source, new_state)
	SIGNAL_HANDLER
	if(new_state == GAME_STATE_PREGAME)
		initialized_this_round = FALSE
		initial_fax_delivered = FALSE
		initial_fax_delivery_started = FALSE
		initial_fax_attempts = 0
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
	send_initial_security_goal_fax()

/// Creates and delivers the physical initial assignment once per round.
/datum/controller/subsystem/department_goals/proc/send_initial_security_goal_fax()
	if(initial_fax_delivered || initial_fax_delivery_started)
		return
	initial_fax_delivery_started = TRUE
	try_deliver_initial_security_goal_fax()

/datum/controller/subsystem/department_goals/proc/try_deliver_initial_security_goal_fax()
	if(initial_fax_delivered)
		return
	initial_fax_attempts++

	var/obj/machinery/photocopier/faxmachine/target_fax
	for(var/obj/machinery/photocopier/faxmachine/fax as anything in GLOB.allfaxes)
		if(fax.department == "Head of Security's Office")
			target_fax = fax
			break

	if(!target_fax)
		if(initial_fax_attempts >= INITIAL_FAX_MAX_ATTEMPTS)
			initial_fax_delivery_started = FALSE
			log_world("Department Goals: Head of Security fax not found after [INITIAL_FAX_MAX_ATTEMPTS] attempts.")
			return
		addtimer(CALLBACK(src, PROC_REF(try_deliver_initial_security_goal_fax)), 2 SECONDS, TIMER_STOPPABLE)
		return

	if(target_fax.stat & (BROKEN|NOPOWER))
		if(initial_fax_attempts >= INITIAL_FAX_MAX_ATTEMPTS)
			initial_fax_delivery_started = FALSE
			log_world("Department Goals: Head of Security fax unavailable after [INITIAL_FAX_MAX_ATTEMPTS] attempts.")
			return
		addtimer(CALLBACK(src, PROC_REF(try_deliver_initial_security_goal_fax)), 2 SECONDS, TIMER_STOPPABLE)
		return

	INVOKE_ASYNC(src, PROC_REF(deliver_initial_security_goal_fax_async), target_fax.UID())

/datum/controller/subsystem/department_goals/proc/deliver_initial_security_goal_fax_async(fax_uid)
	var/obj/machinery/photocopier/faxmachine/target_fax = locateUID(fax_uid)
	if(!target_fax || QDELETED(target_fax))
		if(initial_fax_attempts >= INITIAL_FAX_MAX_ATTEMPTS)
			initial_fax_delivery_started = FALSE
			log_world("Department Goals: Head of Security fax disappeared during delivery.")
			return
		addtimer(CALLBACK(src, PROC_REF(try_deliver_initial_security_goal_fax)), 2 SECONDS, TIMER_STOPPABLE)
		return

	var/obj/item/paper/assignment = new()
	assignment.name = "Обеспечить безопасность станции"
	assignment.info = "<center><b>Отправитель: Central Command</b></center><br><hr><br>За текущую смену Служба безопасности должна добиться того, чтобы не менее 10 заключённых полностью отбыли назначенное им наказание. Для зачёта первоначальный срок каждого заключённого должен составлять не менее 10 минут.<br><br>Прогресс выполнения учитывается автоматически системой ведомственных целей.<br><br><b>Текущий прогресс: 0/10</b>"

	var/receive_result = target_fax.receivefax(assignment)

	if(!receive_result)
		qdel(assignment)
		if(initial_fax_attempts < INITIAL_FAX_MAX_ATTEMPTS)
			addtimer(CALLBACK(src, PROC_REF(try_deliver_initial_security_goal_fax)), 2 SECONDS, TIMER_STOPPABLE)
		else
			initial_fax_delivery_started = FALSE
			log_world("Department Goals: failed to deliver initial security goal fax.")
		return

	initial_fax_delivered = TRUE
	initial_fax_delivery_started = FALSE
	qdel(assignment)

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

/// Handles a naturally completed brig sentence reported by the timer subsystem.
/datum/controller/subsystem/department_goals/proc/on_brig_timer_finished(mob/living/carbon/human/prisoner, initial_sentence_deciseconds, current_sentence_deciseconds, actual_time_deciseconds, sentence_round_start)
	if(!istype(prisoner) || !prisoner.mind)
		return FALSE
	if(!SSticker || SSticker.current_state != GAME_STATE_PLAYING)
		return FALSE
	if(!SSticker.time_game_started || !sentence_round_start)
		return FALSE
	if(sentence_round_start != SSticker.time_game_started)
		return FALSE
	var/datum/mind/prisoner_mind = prisoner.mind
	var/mind_uid = prisoner_mind.UID()
	if(!mind_uid)
		return FALSE
	for(var/datum/department_goal/goal in active_goals)
		if(goal.on_timer_finished(prisoner_mind, mind_uid, initial_sentence_deciseconds, current_sentence_deciseconds, actual_time_deciseconds))
			return TRUE
	return FALSE

/// Pure brig-sentence rule shared by the live handler and unit tests.
/datum/controller/subsystem/department_goals/proc/is_valid_brig_completion(initial_sentence_deciseconds, current_sentence_deciseconds, actual_time_deciseconds)
	if(!initial_sentence_deciseconds || initial_sentence_deciseconds < DEPARTMENT_GOAL_MINIMUM_INITIAL_BRIG_TIME)
		return FALSE
	if(!current_sentence_deciseconds || current_sentence_deciseconds < initial_sentence_deciseconds)
		return FALSE
	if(!actual_time_deciseconds || actual_time_deciseconds < current_sentence_deciseconds)
		return FALSE
	return TRUE

/datum/controller/subsystem/department_goals/proc/get_security_goal()
	for(var/datum/department_goal/security_safety/goal in active_goals)
		return goal

/datum/department_goal/security_safety
	name = "Обеспечить безопасность станции"
	description = "За текущую смену добиться того, чтобы не менее 10 заключённых полностью отбыли назначенное им наказание (первоначальный срок — не менее 10 минут)"
	department_title = JOB_TITLE_HOS
	target = DEPARTMENT_GOAL_SECURITY_TARGET
	var/list/registered_prisoners = list()

/datum/department_goal/security_safety/proc/on_round_start_assigned()
	return

/datum/department_goal/security_safety/on_timer_finished(datum/mind/prisoner_mind, mind_uid, initial_sentence_deciseconds, current_sentence_deciseconds, actual_time_deciseconds)
	if(!prisoner_mind || !mind_uid)
		return FALSE
	if(!initial_sentence_deciseconds || !actual_time_deciseconds)
		return FALSE
	if(!SSdepartment_goals.is_valid_brig_completion(initial_sentence_deciseconds, current_sentence_deciseconds, actual_time_deciseconds))
		return FALSE
	if(!record_completion(mind_uid))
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
#undef DEPARTMENT_GOAL_MINIMUM_INITIAL_BRIG_TIME
