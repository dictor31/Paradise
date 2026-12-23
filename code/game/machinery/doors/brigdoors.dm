#define CELL_NONE "None"
#define PERMABRIG_TIME 60 //MINUTES

///////////////////////////////////////////////////////////////////////////////////////////////
// Brig Door control displays.
//  Description: This is a controls the timer for the brig doors, displays the timer on itself and
//               has a popup window when used, allowing to set the timer.
//  Code Notes: Combination of old brigdoor.dm code from rev4407 and the status_display.dm code
//  Date: 01/September/2010
//  Programmer: Veryinky
/////////////////////////////////////////////////////////////////////////////////////////////////
/obj/machinery/door_timer
	name = "door timer"
	icon = 'icons/obj/status_display.dmi'
	icon_state = "frame"
	desc = "A remote control for a door."
	req_access = list(ACCESS_BRIG)
	anchored = TRUE   		// can't pick it up
	layer = 4				// above all glasses and other things
	var/id = null    		// id of door it controls.
	var/releasetime = 0		// when world.timeofday reaches it - release the prisoner
	var/timing = 0   		// boolean, true/1 timer is on, false/0 means it's not timing
	var/picture_state		// icon_state of alert picture, if not displaying text/numbers
	var/list/obj/machinery/targets = list()
	var/timetoset = 0		// Used to set releasetime upon starting the timer
	var/printed = 0
	var/datum/data/record/prisoner
	maptext_height = 26
	maptext_y = -1
	var/occupant = CELL_NONE
	var/crimes = CELL_NONE
	var/time = 0
	var/officer = CELL_NONE
	var/prisoner_name
	var/prisoner_charge
	var/prisoner_time
	var/prisoner_hasrecord = FALSE
	var/prisoner_time_add
	/// Initial sentence in deciseconds. It never changes with sentence shortening or extension.
	var/department_goal_initial_sentence
	/// Accumulated time the selected prisoner actually spent in the controlled cell.
	var/department_goal_accumulated_time = 0
	/// world.time at which the current active interval began.
	var/department_goal_interval_start = null
	/// The prisoner selected for this timer. This is a direct weak lifecycle link, not an identifier.
	var/mob/living/carbon/human/department_goal_prisoner
	/// Dedicated area assigned to this timer's cell.
	var/area/department_goal_prisoner_area
	/// Stable mind UID belonging to the active or paused sentence.
	var/department_goal_prisoner_mind_uid
	/// Remaining sentence time in deciseconds.
	var/department_goal_remaining_time = 0
	/// Current complete sentence after all extensions, in deciseconds.
	var/department_goal_current_sentence = 0
	/// Prevent repeated exit notifications for one active interval.
	var/department_goal_exit_notified = FALSE
	/// Round start time captured when this sentence is first started.
	var/department_goal_sentence_round_start

/obj/machinery/door_timer/Initialize(mapload)
	. = ..()
	GLOB.celltimers_list += src
	addtimer(CALLBACK(src, PROC_REF(delayed_update)), 2 SECONDS, TIMER_DELETE_ME)

/obj/machinery/door_timer/Destroy()
	targets.Cut()
	if(department_goal_prisoner)
		UnregisterSignal(department_goal_prisoner, list(COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	close_department_goal_interval()
	department_goal_prisoner = null
	department_goal_prisoner_area = null

	department_goal_prisoner_mind_uid = null
	department_goal_remaining_time = 0
	department_goal_initial_sentence = null
	department_goal_current_sentence = 0
	department_goal_accumulated_time = 0
	department_goal_interval_start = null
	department_goal_sentence_round_start = null
	prisoner = null
	GLOB.celltimers_list -= src
	return ..()

/obj/machinery/door_timer/proc/delayed_update()
	for(var/obj/machinery/door/window/brigdoor/brigdoor in GLOB.airlocks)
		if(brigdoor.id == id)
			targets += brigdoor
			INVOKE_ASYNC(brigdoor, TYPE_PROC_REF(/obj/machinery/door, open))

	for(var/obj/machinery/flasher/flasher as anything in SSmachines.get_by_type(/obj/machinery/flasher))
		if(flasher.id == id)
			targets += flasher

	for(var/obj/machinery/treadmill_monitor/monitor as anything in SSmachines.get_by_type(/obj/machinery/treadmill_monitor))
		if(monitor.id == id)
			targets += monitor

	for(var/obj/structure/closet/secure_closet/brig/brig_closet in GLOB.closets)
		if(brig_closet.id == id)
			targets += brig_closet

	if(!length(targets))
		stat |= BROKEN
		update_icon(UPDATE_OVERLAYS)

/obj/machinery/door_timer/proc/print_report()
	if(occupant == CELL_NONE || crimes == CELL_NONE)
		return 0

	time = timetoset
	officer = usr.name

	for(var/obj/machinery/computer/prisoner/C in GLOB.prisoncomputer_list)
		var/obj/item/paper/P = new /obj/item/paper(C.loc)
		P.name = "[id] log - [occupant] [station_time_timestamp()]"
		P.info =  "<center><b>[id] - Brig record</b></center><br><hr><br>"
		P.info += {"<center>[station_name()] - Security Department</center><br>
						<center><small><b>Admission data:</b></small></center><br>
						<small><b>Log generated at:</b>		[station_time_timestamp()]<br>
						<b>Detainee:</b>		[occupant]<br>
						<b>Duration:</b>		[seconds_to_time(timetoset / 10)]<br>
						<b>Charge(s):</b>	[crimes]<br>
						<b>Arresting Officer:</b>		[usr.name]<br><hr><br>
						<small>This log file was generated automatically upon activation of a cell timer.</small>"}

		playsound(C.loc, 'sound/goonstation/machines/printer_dotmatrix.ogg', 50, TRUE)
		GLOB.cell_logs += P

	var/datum/data/record/G = find_record("name", occupant, GLOB.data_core.general)
	var/prisoner_drank = UNKNOWN_STATUS_RUS
	var/prisoner_trank = UNKNOWN_STATUS_RUS
	if(G)
		if(G.fields["rank"])
			prisoner_drank = G.fields["rank"]
		if(G.fields["real_rank"]) // Ignore alt job titles - necessary for lookups
			prisoner_trank = G.fields["real_rank"]

	var/datum/data/record/R = find_security_record("name", occupant)

	var/timetext = seconds_to_time(timetoset / 10)
	var/announcetext = "Detainee [occupant] ([prisoner_drank]) has been incarcerated for [timetext] for the crime of: '[crimes]'. \
	Arresting Officer: [usr.name].[R ? "" : " Detainee record not found, manual record update required."]"
	radio_announce(announcetext, name, SEC_FREQ, src)

	// Notify the actual criminal being brigged. This is a QOL thing to ensure they always know the charges against them.
	// Announcing it on radio isn't enough, as they're unlikely to have sec radio.
	notify_prisoner("You have been incarcerated for [timetext] for the crime of: '[crimes]'.")

	if(prisoner_trank != UNKNOWN_STATUS_RUS && prisoner_trank != "Civilian")
		SSjobs.notify_dept_head(prisoner_trank, announcetext)

	if(R)
		prisoner = R
		R.fields["criminal"] = SEC_RECORD_STATUS_INCARCERATED
		R.fields["last_modifier_level"] = LAW_LEVEL_CENTCOMM
		var/mob/living/carbon/human/M = usr
		var/rank = "ДОЛЖНОСТЬ НЕИЗВЕСТНА"
		if(istype(M))
			var/obj/item/card/id/I = M.get_id_card()
			R.fields["last_modifier_level"] = I.law_level
			if(I)
				rank = I.assignment
		if(!R.fields["comments"] || !islist(R.fields["comments"])) //copied from security computer code because apparently these need to be initialized
			R.fields["comments"] = list()
		R.fields["comments"] += "Autogenerated by [name] on [GLOB.current_date_string] [station_time_timestamp()]<br>Sentenced to [timetoset/10] seconds for the charges of \"[crimes]\" by [rank] [usr.name]."
		update_all_mob_security_hud()
	return 1

/obj/machinery/door_timer/proc/notify_prisoner(notifytext)
	var/mob/living/carbon/human/human = find_prisoner()
	if(human)
		to_chat(human, "[src] beeps, \"[notifytext]\"")
		return
	atom_say("[src] beeps, \"[occupant]: [notifytext]\"")

/obj/machinery/door_timer/proc/find_prisoner()
	for(var/mob/living/carbon/human/human in range(4, get_turf(src)))
		if(occupant == human.name)
			return human
	return null

/// Starts a fresh active interval for department-goal accounting.
/obj/machinery/door_timer/proc/start_department_goal_interval()
	if(!department_goal_prisoner)
		return FALSE
	if(!SSticker || SSticker.current_state != GAME_STATE_PLAYING)
		return FALSE
	department_goal_interval_start = world.time
	department_goal_exit_notified = FALSE
	return TRUE

/// Adds elapsed time from the current interval and closes it.
/obj/machinery/door_timer/proc/close_department_goal_interval()
	if(department_goal_interval_start)
		var/elapsed = world.time - department_goal_interval_start
		if(elapsed > 0)
			department_goal_accumulated_time += elapsed
	department_goal_interval_start = null

/// Returns the dedicated map area assigned to this timer.
/obj/machinery/door_timer/proc/get_department_goal_cell_area()
	switch(id)
		if("Cell 1")
			return locate(/area/station/security/brig/department_goal_cell_1)
		if("Cell 2")
			return locate(/area/station/security/brig/department_goal_cell_2)
		if("Cell 3")
			return locate(/area/station/security/brig/department_goal_cell_3)
		if("Cell 4")
			return locate(/area/station/security/brig/department_goal_cell_4)
		if("Cell 5")
			return locate(/area/station/security/brig/department_goal_cell_5)
	return null

/// Returns whether the selected prisoner remains inside this timer's dedicated area.
/obj/machinery/door_timer/proc/is_department_goal_prisoner_in_cell()
	if(!department_goal_prisoner || QDELETED(department_goal_prisoner) || !department_goal_prisoner_area)
		return FALSE
	return get_area(department_goal_prisoner) == department_goal_prisoner_area

/// Pauses the sentence timer after the prisoner leaves the controlled cell.
/obj/machinery/door_timer/proc/stop_department_goal_timer_for_escape()
	if(!timing || timeleft() <= 0)
		return FALSE
	close_department_goal_interval()
	if(department_goal_initial_sentence)
		department_goal_remaining_time = max(0, department_goal_current_sentence - department_goal_accumulated_time)
		timetoset = department_goal_remaining_time
		releasetime = world.timeofday + timetoset
	timing = FALSE
	update_display()
	if(!department_goal_exit_notified)
		department_goal_exit_notified = TRUE
		var/prisoner_name = department_goal_prisoner?.real_name
		if(prisoner_name)
			radio_announce("Заключённый [prisoner_name] покинул камеру. Таймер отсидки приостановлен.", name, SEC_FREQ, src)
		else
			radio_announce("Заключённый покинул камеру. Таймер отсидки приостановлен.", name, SEC_FREQ, src)
	return TRUE

/// Clears a deleted prisoner link without affecting the timer process itself.
/obj/machinery/door_timer/proc/on_department_goal_prisoner_deleted(datum/source)
	SIGNAL_HANDLER
	if(department_goal_prisoner == source)
		close_department_goal_interval()
		if(timing)
			stop_department_goal_timer_for_escape()
		department_goal_prisoner = null
		department_goal_prisoner_area = null
		department_goal_prisoner_mind_uid = null
		department_goal_initial_sentence = null
		department_goal_current_sentence = 0
		department_goal_accumulated_time = 0
		department_goal_remaining_time = 0
		department_goal_sentence_round_start = null

/// Pauses the timer outside the assigned cell and resumes it when the same prisoner returns.
/obj/machinery/door_timer/proc/on_department_goal_prisoner_moved(datum/source, atom/old_loc, movement_dir, forced, old_locs, momentum_change)
	SIGNAL_HANDLER
	if(source != department_goal_prisoner || !department_goal_initial_sentence)
		return

	if(timing)
		if(is_department_goal_prisoner_in_cell())
			return
		stop_department_goal_timer_for_escape()
		return

	// A paused sentence resumes only when its original prisoner returns to this exact cell.
	if(!department_goal_remaining_time || !is_department_goal_prisoner_in_cell())
		return
	if(!SSticker || SSticker.current_state != GAME_STATE_PLAYING)
		return

	timetoset = department_goal_remaining_time
	releasetime = world.timeofday + timetoset
	timing = TRUE
	if(!start_department_goal_interval())
		timing = FALSE
		return
	update_display()
	START_PROCESSING(SSmachines, src)

//Main door timer loop, if it's timing and time is >0 reduce time by 1.
// if it's less than 0, open door, reset timer
// update the door_timer window and the icon
/obj/machinery/door_timer/process()
	if((stat & (NOPOWER|BROKEN)))
		update_display()
		return PROCESS_KILL
	if(timing)
		if(obj_flags & EMAGGED)
			timer_end()
			return PROCESS_KILL
		if(timeleft() <= 0)
			radio_announce("Timer has expired. Releasing prisoner.", name, SEC_FREQ, src)
			timer_end(TRUE) // natural expiry: open doors, reset timer, and evaluate completion
			occupant = CELL_NONE
			return PROCESS_KILL
		update_display()
	else
		// A paused sentence is intentionally retained until the prisoner returns
		// or an officer manually stops the timer.
		return PROCESS_KILL

//Checks to see if there's 1 line or 2, adds text-icons-numbers/letters over display
// Stolen from status_display
/obj/machinery/door_timer/proc/update_display()
	update_icon(UPDATE_OVERLAYS)

	if(stat & (NOPOWER|BROKEN))
		if(maptext)
			maptext = ""
		return

	if(timing || department_goal_initial_sentence)
		var/disp1 = id
		// Keep the cell display illuminated while a department-goal sentence is paused.
		var/timeleft = timing ? timeleft() : department_goal_remaining_time / 10
		var/disp2 = "[add_zero(num2text((timeleft / 60) % 60),2)]:[add_zero(num2text(timeleft % 60), 2)]"
		if(length(disp2) > DISPLAY_CHARS_PER_LINE)
			disp2 = "Error"
		var/new_text = {"<div style="font-size:[DISPLAY_FONT_SIZE];color:[DISPLAY_FONT_COLOR];font:'[DISPLAY_FONT_STYLE]';text-align:center;" valign="top">[uppertext(disp1)]<br>[uppertext(disp2)]</div>"}
		if(maptext != new_text)
			maptext = new_text
	else if(maptext)
		maptext = ""

// has the door power situation changed, if so update icon.
/obj/machinery/door_timer/power_change(forced = FALSE)
	if(!..())
		return
	update_display()

// open/closedoor checks if door_timer has power, if so it checks if the
// linked door is open/closed (by density) then opens it/closes it.

// Closes and locks doors, power check
/obj/machinery/door_timer/proc/timer_start()
	// A running or paused sentence must be manually cleared before assigning another prisoner.
	if(timing || department_goal_initial_sentence)
		return FALSE

	// Validate the selected prisoner and sentence before touching any machinery.
	if(stat & (NOPOWER|BROKEN))
		return FALSE

	var/mob/living/carbon/human/human = find_prisoner()
	var/is_round_live = SSticker && SSticker.current_state == GAME_STATE_PLAYING
	var/candidate_mind_uid = human?.mind?.UID()
	var/area/cell_area
	if(is_round_live)
		if(!human || !candidate_mind_uid)
			radio_announce("Не удалось определить заключённого для этого таймера.", name, SEC_FREQ, src)
			return FALSE
		if(department_goal_prisoner_mind_uid && department_goal_prisoner_mind_uid != candidate_mind_uid)
			radio_announce("Нельзя перенести накопленное время отсидки на другого заключённого.", name, SEC_FREQ, src)
			return FALSE
		cell_area = get_department_goal_cell_area()
		if(!cell_area)
			log_world("Department Goals: no dedicated cell area mapped for [id].")
			radio_announce("Для [id] не настроена отдельная зона камеры. Сообщите администрации.", name, SEC_FREQ, src)
			return FALSE
		if(get_area(human) != cell_area)
			radio_announce("Заключённый должен находиться в своей камере, чтобы запустить таймер.", name, SEC_FREQ, src)
			return FALSE

	if(!printed)
		if(!print_report())
			return FALSE
		printed = TRUE

	if(is_round_live)
		if(department_goal_prisoner && department_goal_prisoner != human)
			UnregisterSignal(department_goal_prisoner, list(COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
		department_goal_prisoner = human
		department_goal_prisoner_area = cell_area
		if(!department_goal_initial_sentence)
			department_goal_initial_sentence = timetoset
			department_goal_current_sentence = timetoset
			department_goal_accumulated_time = 0
			department_goal_remaining_time = timetoset
			department_goal_prisoner_mind_uid = candidate_mind_uid
			department_goal_sentence_round_start = SSticker.time_game_started
		else
			timetoset = department_goal_remaining_time
		if(!department_goal_sentence_round_start)
			department_goal_sentence_round_start = SSticker.time_game_started
		RegisterSignal(human, COMSIG_MOVABLE_MOVED, PROC_REF(on_department_goal_prisoner_moved), override = TRUE)
		RegisterSignal(human, COMSIG_QDELETING, PROC_REF(on_department_goal_prisoner_deleted), override = TRUE)
		start_department_goal_interval()
		SEND_SIGNAL(human, COMSIG_DOOR_TIMER_START, crimes, prisoner_time)
	else
		department_goal_prisoner = null
		department_goal_prisoner_area = null

	// All validation is complete; only now apply machinery side effects.
	timing = TRUE
	releasetime = world.timeofday + timetoset
	update_display()
	START_PROCESSING(SSmachines, src)

	for(var/obj/machinery/door/window/brigdoor/door in targets)
		if(door.density)
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/machinery/door, close))

	for(var/obj/structure/closet/secure_closet/brig/closet in targets)
		if(closet.broken)
			continue
		if(closet.opened && !closet.close())
			continue
		closet.locked = TRUE
		closet.update_icon()

	for(var/obj/machinery/treadmill_monitor/monitor in targets)
		monitor.total_joules = 0
		monitor.on = TRUE

	return TRUE

// Opens and unlocks doors, power check
/obj/machinery/door_timer/proc/timer_end(natural_completion = FALSE)
	if(!timing && !department_goal_initial_sentence)
		return FALSE
	timing = FALSE
	update_display()

	if(stat & (NOPOWER|BROKEN))
		return FALSE

	var/mob/living/carbon/human/human = department_goal_prisoner
	if(!human)
		human = find_prisoner()
	if(human)
		close_department_goal_interval()
		var/actual_sentence_time = department_goal_accumulated_time
		SEND_SIGNAL(human, COMSIG_DOOR_TIMER_FINISH, crimes, prisoner_time, department_goal_initial_sentence, actual_sentence_time)
		if(natural_completion)
			SSdepartment_goals?.on_brig_timer_finished(human, department_goal_initial_sentence, department_goal_current_sentence, actual_sentence_time, department_goal_sentence_round_start)

	// Reset vars after every manual or natural stop; only natural completion awards progress.
	occupant = CELL_NONE
	crimes = CELL_NONE
	time = 0
	timetoset = 0
	officer = CELL_NONE
	releasetime = 0
	printed = FALSE
	prisoner_time = null
	department_goal_initial_sentence = null
	department_goal_current_sentence = 0
	department_goal_accumulated_time = 0
	department_goal_interval_start = null
	department_goal_exit_notified = FALSE
	department_goal_sentence_round_start = null
	if(department_goal_prisoner)
		UnregisterSignal(department_goal_prisoner, list(COMSIG_MOVABLE_MOVED, COMSIG_QDELETING))
	department_goal_prisoner = null
	department_goal_prisoner_area = null
	department_goal_prisoner_mind_uid = null
	department_goal_remaining_time = 0
	if(prisoner)
		prisoner.fields["criminal"] = SEC_RECORD_STATUS_RELEASED
		prisoner.fields["last_modifier_level"] = LAW_LEVEL_BASE
		update_all_mob_security_hud()
		prisoner = null

	for(var/obj/machinery/door/window/brigdoor/door in targets)
		if(!door.density)
			continue
		INVOKE_ASYNC(door, TYPE_PROC_REF(/obj/machinery/door/window/brigdoor, open))

	for(var/obj/structure/closet/secure_closet/brig/closet in targets)
		if(closet.broken || closet.opened)
			continue
		closet.locked = FALSE
		closet.update_icon()

	for(var/obj/machinery/treadmill_monitor/monitor in targets)
		if(!monitor.stat)
			monitor.redeem()
		monitor.on = FALSE

	return TRUE

// Check for releasetime timeleft
/obj/machinery/door_timer/proc/timeleft()
	var/time = releasetime - world.timeofday
	if(time > MIDNIGHT_ROLLOVER / 2)
		time -= MIDNIGHT_ROLLOVER
	if(time < 0)
		return 0
	return time / 10

// Set timetoset
/obj/machinery/door_timer/proc/timeset(seconds)
	timetoset = seconds * 10

	if(timetoset <= 0)
		timetoset = 0

	return

/obj/machinery/door_timer/attack_ai(mob/user)
	ui_interact(user)

/obj/machinery/door_timer/attack_ghost(mob/user)
	ui_interact(user)

/obj/machinery/door_timer/emp_act(severity)
	if((stat & (BROKEN|NOPOWER)) || (obj_flags & EMAGGED))
		..(severity)
		return
	if(timing && prob(100 / severity))
		obj_flags |= EMAGGED
	..(severity)

/obj/machinery/door_timer/emag_act(mob/user, obj/item/card/emag/emag_card)
	. = ..()
	if((stat & (BROKEN|NOPOWER)) || (obj_flags & EMAGGED) || !timing)
		return FALSE
	obj_flags |= EMAGGED
	return TRUE

//Allows humans to use door_timer
//Opens dialog window when someone clicks on door timer
// Allows altering timer and the timing boolean.
// Flasher activation limited to 150 seconds
/obj/machinery/door_timer/attack_hand(mob/user)
	if(..())
		return
	ui_interact(user)

/obj/machinery/door_timer/ui_interact(mob/user, datum/tgui/ui = null)
	ui = SStgui.try_update_ui(user, src, ui)
	if(!ui)
		ui = new(user, src, "BrigTimer", name)
		ui.open()

/obj/machinery/door_timer/ui_static_data(mob/user)
	var/list/data = list()
	data["spns"] = list()
	for(var/mob/living/carbon/human/H in range(4, get_turf(src)))
		if(H.handcuffed)
			data["spns"] += H.name
	return data

/obj/machinery/door_timer/ui_data(mob/user)
	var/list/data = list()
	data["cell_id"] = name
	data["occupant"] = occupant
	data["crimes"] = crimes
	data["brigged_by"] = officer
	data["time_set"] = seconds_to_clock(timetoset / 10)
	data["time_left"] = seconds_to_clock(timeleft())
	data["timing"] = timing
	data["sentence_active"] = timing || department_goal_initial_sentence
	data["isAllowed"] = allowed(user)
	data["prisoner_name"] = prisoner_name
	data["prisoner_charge"] = prisoner_charge
	data["prisoner_time"] = prisoner_time
	data["prisoner_hasrec"] = prisoner_hasrecord
	data["add_timer"] = prisoner_time_add
	return data

/obj/machinery/door_timer/allowed(mob/user)
	if(user.can_admin_interact())
		return TRUE
	return ..()

/obj/machinery/door_timer/ui_act(action, params)
	if(..())
		return
	if(!allowed(usr))
		to_chat(usr, span_warning("Access denied."))
		return
	. = TRUE
	switch(action)
		if("prisoner_name")
			if(timing || department_goal_initial_sentence)
				return FALSE
			if(params["prisoner_name"])
				prisoner_name = params["prisoner_name"]
			else
				var/new_name = tgui_input_text(usr, "Prisoner Name:", name, prisoner_name, MAX_NAME_LEN)
				if(isnull(new_name))
					return
				prisoner_name = new_name
			if(prisoner_name)
				var/datum/data/record/R = find_security_record("name", prisoner_name)
				if(istype(R))
					prisoner_hasrecord = TRUE
				else
					prisoner_hasrecord = FALSE
		if("prisoner_charge")
			if(timing || department_goal_initial_sentence)
				return FALSE
			var/new_charge = tgui_input_text(usr, "Prisoner Charge:", name, prisoner_charge)
			if(isnull(new_charge))
				return
			prisoner_charge = new_charge
		if("prisoner_time")
			if(timing || department_goal_initial_sentence)
				return FALSE
			var/new_time = tgui_input_number(usr, "Prisoner Time (in minutes):", name, prisoner_time, PERMABRIG_TIME)
			if(isnull(new_time))
				return
			prisoner_time = new_time
		if("start")
			if(timing || department_goal_initial_sentence)
				return FALSE
			if(!prisoner_name || !prisoner_charge || !prisoner_time)
				return FALSE
			timeset(prisoner_time * 60)
			occupant = prisoner_name
			crimes = prisoner_charge
			prisoner_name = null
			prisoner_charge = null
			timer_start()
		if("add_timer")
			if(timing || department_goal_initial_sentence)
				var/add_reason = tgui_input_text(usr, "Reason:", name, "", max_length = MAX_MESSAGE_LEN)
				if(!add_reason)
					to_chat(usr, span_warning("Must specify the reason!"))
					return FALSE
				prisoner_time_add = tgui_input_number(usr, "Minutes to add:", name, prisoner_time_add)
				prisoner_time_add = min(max(round(prisoner_time_add), 0), PERMABRIG_TIME)
				if(!prisoner_time_add)
					to_chat(usr, span_warning("Must specify the number!"))
					return FALSE
				prisoner_time_add = prisoner_time_add MINUTES
				if(department_goal_current_sentence + prisoner_time_add >= PERMABRIG_TIME MINUTES)
					notify_prisoner("Timer is exceeding 60 minutes. Please, transfer the prisoner to the Permabrig!")
					return FALSE
				if(!department_goal_initial_sentence)
					department_goal_initial_sentence = timetoset
				var/old_initial_sentence = department_goal_initial_sentence
				timetoset = timetoset + prisoner_time_add
				releasetime = releasetime + prisoner_time_add
				department_goal_initial_sentence = old_initial_sentence
				department_goal_current_sentence += prisoner_time_add
				department_goal_remaining_time += prisoner_time_add
				if(!timing)
					timetoset = department_goal_remaining_time
					releasetime = world.timeofday + timetoset
				var/addtext = isobserver(usr) ? "for: [add_reason]." : "by [usr.name] for: [add_reason]"
				radio_announce("Prisoner [occupant] had their timer increased by [prisoner_time_add / 600] minutes [addtext]", name, SEC_FREQ, src)
				notify_prisoner("Your brig timer has been increased by [prisoner_time_add / 600] minutes for: '[add_reason]'.")
				var/datum/data/record/R = find_security_record("name", occupant)
				if(istype(R))
					R.fields["comments"] += "Autogenerated by [name] on [GLOB.current_date_string] [station_time_timestamp()]Timer increased by [prisoner_time_add / 600] minutes [addtext]"
			else
				. = FALSE

		if("restart_timer")
			if(timing || department_goal_initial_sentence)
				var/reset_reason = tgui_input_text(usr, "Reason for resetting timer:", name)
				if(!reset_reason)
					to_chat(usr, span_warning("Cancelled reset: reason field is required."))
					return FALSE
				releasetime = world.timeofday + timetoset
				if(!timing)
					department_goal_remaining_time = timetoset
				var/resettext = isobserver(usr) ? "for: [reset_reason]." : "by [usr.name] for: [reset_reason]."
				radio_announce("Prisoner [occupant] had their timer reset [resettext]", name, SEC_FREQ, src)
				notify_prisoner("Your brig timer has been reset for: '[reset_reason]'.")
				var/datum/data/record/R = find_security_record("name", occupant)
				if(istype(R))
					R.fields["comments"] += "Autogenerated by [name] on [GLOB.current_date_string] [station_time_timestamp()]Timer reset [resettext]"
			else
				. = FALSE
		if("stop")
			if(timing || department_goal_initial_sentence)
				timer_end()
				var/stoptext = isobserver(usr) ? "from cell control." : "by [usr.name]."
				radio_announce("Timer stopped manually [stoptext]", name, SEC_FREQ, src)
			else
				. = FALSE
		if("flash")
			for(var/obj/machinery/flasher/flasher in targets)
				if(!COOLDOWN_FINISHED(flasher, flash_cooldown))
					to_chat(usr, span_warning("Flash is still recharging."))
				else
					flasher.flash()
		else
			. = FALSE

/obj/machinery/door_timer/update_overlays()
	. = ..()
	if(!(stat & NOPOWER) && ((stat & BROKEN) || (obj_flags & EMAGGED)))
		. += "ai_bsod"

/obj/machinery/door_timer/cell_1
	name = "Cell 1"
	id = "Cell 1"

/obj/machinery/door_timer/cell_2
	name = "Cell 2"
	id = "Cell 2"

/obj/machinery/door_timer/cell_3
	name = "Cell 3"
	id = "Cell 3"

/obj/machinery/door_timer/cell_4
	name = "Cell 4"
	id = "Cell 4"

/obj/machinery/door_timer/cell_5
	name = "Cell 5"
	id = "Cell 5"

/obj/machinery/door_timer/cell_6
	name = "Cell 6"
	id = "Cell 6"

#undef CELL_NONE
#undef PERMABRIG_TIME
