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
	var/list/prisoner_charges = list()
	var/list/prisoner_modifiers = list()
	var/prisoner_time
	var/prisoner_time_min
	var/prisoner_time_max
	var/prisoner_recidivism_count = 1
	var/prisoner_hasrecord = FALSE
	var/prisoner_time_add

/obj/machinery/door_timer/Initialize(mapload)
	. = ..()
	GLOB.celltimers_list += src
	addtimer(CALLBACK(src, PROC_REF(delayed_update)), 2 SECONDS, TIMER_DELETE_ME)

/obj/machinery/door_timer/Destroy()
	targets.Cut()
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
		if(occupant == human.real_name)
			return human
	return null

/obj/machinery/door_timer/proc/find_selectable_prisoner(prisoner_real_name)
	for(var/mob/living/carbon/human/human in range(4, get_turf(src)))
		if(human.handcuffed && human.real_name == prisoner_real_name)
			return human
	return null

/obj/machinery/door_timer/proc/get_space_law_charges()
	return list(
		"100 - Ущерб имуществу станции",
		"101 - Сопротивление аресту",
		"102 - Драка",
		"103 - Эксплуатация ограниченных наркотиков",
		"104 - Владение опасным инструментом",
		"105 - Неподобающее поведение",
		"106 - Злоупотребление экипировкой",
		"107 - Мелкая кража",
		"108 - Проникновение",
		"200 - Мелкий саботаж",
		"201 - Помеха работе службы безопасности",
		"202 - Нападение",
		"203 - Эксплуатация опасных ограниченных веществ",
		"204 - Владение опасным предметом",
		"205 - Мошенничество",
		"206 - Злоупотребление уликами",
		"207 - Ограбление",
		"300 - Саботаж",
		"302 - Нанесение увечий",
		"303 - Эксплуатация запрещённых веществ",
		"304 - Владение боевым снаряжением",
		"305 - Демонстрация",
		"306 - Владение контрабандой",
		"307 - Кража",
		"308 - Вторжение",
		"400 - Грандиозный саботаж",
		"402 - Покушение на убийство",
		"407 - Крупная кража",
		"502 - Убийство",
		"505 - Мятеж"
	)

/obj/machinery/door_timer/proc/get_space_law_modifiers()
	return list(
		"Явка с повинной",
		"Сотрудничество со службой безопасности",
		"Отсутствие умысла",
		"Пособничество",
		"Отказ от сотрудничества",
		"Рецидив",
		"Должностное преступление"
	)

/obj/machinery/door_timer/proc/recalculate_prisoner_time()
	prisoner_time_min = calculate_prisoner_time("minimum")
	prisoner_time_max = calculate_prisoner_time("maximum")
	if(isnull(prisoner_time_min))
		prisoner_time = null
		return

	// Sentences above the timed brig limit must be handled by the Permabrig.
	if(prisoner_time_min > PERMABRIG_TIME)
		prisoner_time = prisoner_time_min
		return

	var/max_timed_sentence = min(prisoner_time_max, PERMABRIG_TIME)
	if(isnull(prisoner_time) || prisoner_time < prisoner_time_min || prisoner_time > max_timed_sentence)
		prisoner_time = prisoner_time_min

/obj/machinery/door_timer/proc/calculate_prisoner_time(time_mode = "minimum")
	if(!length(prisoner_charges))
		return null

	var/list/highest_severity_by_suffix = list()
	for(var/charge as anything in prisoner_charges)
		var/charge_code = text2num(copytext(charge, 1, 4))
		var/severity = round(charge_code / 100)
		if("Отсутствие умысла" in prisoner_modifiers)
			severity = max(severity - 1, 0)
		var/suffix = copytext(charge, 2, 4)
		if(!highest_severity_by_suffix[suffix] || severity > highest_severity_by_suffix[suffix])
			highest_severity_by_suffix[suffix] = severity

	var/total_minutes = 0
	for(var/suffix in highest_severity_by_suffix)
		var/severity = highest_severity_by_suffix[suffix]
		switch(severity)
			if(1)
				total_minutes += time_mode == "maximum" ? 5 : 1
			if(2)
				total_minutes += time_mode == "maximum" ? 10 : 5
			if(3)
				total_minutes += time_mode == "maximum" ? 15 : 10
			if(4)
				total_minutes += time_mode == "maximum" ? 60 : 40
			if(5)
				return -1 // Critical crimes require a special sentence, not a timed brig stay.

	// A mitigating and an aggravating modifier cancel each other.
	var/mitigating_modifiers = 0
	if("Явка с повинной" in prisoner_modifiers)
		mitigating_modifiers++
	if("Сотрудничество со службой безопасности" in prisoner_modifiers)
		mitigating_modifiers++

	var/aggravating_modifiers = 0
	if("Отказ от сотрудничества" in prisoner_modifiers)
		aggravating_modifiers++
	if("Должностное преступление" in prisoner_modifiers)
		aggravating_modifiers++

	var/cancelled_modifiers = min(mitigating_modifiers, aggravating_modifiers)
	mitigating_modifiers -= cancelled_modifiers
	aggravating_modifiers -= cancelled_modifiers

	if(mitigating_modifiers >= 2)
		total_minutes *= 0.25
	else if(mitigating_modifiers == 1)
		total_minutes *= 0.5

	if(aggravating_modifiers >= 2)
		total_minutes *= 2
	else if(aggravating_modifiers == 1)
		total_minutes *= 1.5

	if("Рецидив" in prisoner_modifiers)
		total_minutes += 5 * prisoner_recidivism_count

	// The law requires rounding fractional sentences up, while leaving whole minutes unchanged.
	if(total_minutes != round(total_minutes))
		total_minutes = round(total_minutes + 0.5)
	return total_minutes

/obj/machinery/door_timer/proc/get_prisoner_time_display()
	if(isnull(prisoner_time))
		return "Сначала добавьте статьи космического права."
	if(prisoner_time < 0)
		return "Пермабриг / особая мера"
	if(prisoner_time > PERMABRIG_TIME)
		return "Пермабриг (свыше 60 минут)"
	if(!prisoner_time)
		return "Нет тюремного срока"
	return "[prisoner_time] минут"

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
			timer_end() // open doors, reset timer, clear status screen
			occupant = CELL_NONE
			return PROCESS_KILL
		update_display()
	else
		timer_end()
		return PROCESS_KILL

//Checks to see if there's 1 line or 2, adds text-icons-numbers/letters over display
// Stolen from status_display
/obj/machinery/door_timer/proc/update_display()
	update_icon(UPDATE_OVERLAYS)

	if(stat & (NOPOWER|BROKEN))
		if(maptext)
			maptext = ""
		return

	if(timing)
		var/disp1 = id
		var/timeleft = timeleft()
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
	timing = TRUE
	update_display()

	if(stat & (NOPOWER|BROKEN))
		timing = FALSE
		return FALSE

	if(!printed && !print_report())
		timing = FALSE
		return FALSE

	// Set releasetime
	releasetime = world.timeofday + timetoset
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

	var/mob/living/carbon/human/human = find_prisoner()
	if(human)
		SEND_SIGNAL(human, COMSIG_DOOR_TIMER_START, crimes, prisoner_time)

	return TRUE

// Opens and unlocks doors, power check
/obj/machinery/door_timer/proc/timer_end()
	timing = FALSE
	update_display()

	if(stat & (NOPOWER|BROKEN))
		return FALSE

	//send signal
	var/mob/living/carbon/human/human = find_prisoner()
	if(human)
		SEND_SIGNAL(human, COMSIG_DOOR_TIMER_FINISH, crimes, prisoner_time)

	// Reset vars
	occupant = CELL_NONE
	crimes = CELL_NONE
	time = 0
	timetoset = 0
	officer = CELL_NONE
	releasetime = 0
	printed = FALSE
	prisoner_time = null
	prisoner_time_min = null
	prisoner_time_max = null
	prisoner_charges.Cut()
	prisoner_modifiers.Cut()
	prisoner_recidivism_count = 1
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
		if(closet.broken)
			continue
		if(closet.opened)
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
			data["spns"] += H.real_name
	data["charges"] = get_space_law_charges()
	data["modifiers"] = get_space_law_modifiers()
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
	data["isAllowed"] = allowed(user)
	data["prisoner_name"] = prisoner_name
	data["selected_charges"] = prisoner_charges.Copy()
	data["selected_modifiers"] = prisoner_modifiers.Copy()
	data["prisoner_time"] = prisoner_time
	data["prisoner_time_min"] = prisoner_time_min
	data["prisoner_time_max"] = prisoner_time_max
	data["prisoner_time_display"] = get_prisoner_time_display()
	data["prisoner_recidivism_count"] = prisoner_recidivism_count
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
			if(timing || !params["prisoner_name"])
				return FALSE
			var/mob/living/carbon/human/selected_prisoner = find_selectable_prisoner(params["prisoner_name"])
			if(!selected_prisoner)
				return FALSE
			prisoner_name = selected_prisoner.real_name
			var/datum/data/record/R = find_security_record("name", prisoner_name)
			prisoner_hasrecord = istype(R)
		if("add_charge")
			var/new_charge = params["charge"]
			if(timing || !(new_charge in get_space_law_charges()) || (new_charge in prisoner_charges))
				return FALSE
			// Crimes sharing the same final two digits are alternatives; keep only the more severe one.
			var/new_suffix = copytext(new_charge, 2, 4)
			var/new_severity = text2num(copytext(new_charge, 1, 2))
			for(var/existing_charge as anything in prisoner_charges.Copy())
				if(copytext(existing_charge, 2, 4) == new_suffix)
					var/existing_severity = text2num(copytext(existing_charge, 1, 2))
					if(existing_severity >= new_severity)
						return FALSE
					prisoner_charges -= existing_charge
			prisoner_charges += new_charge
			recalculate_prisoner_time()
		if("remove_charge")
			var/remove_charge = params["charge"]
			if(timing || !(remove_charge in prisoner_charges))
				return FALSE
			prisoner_charges -= remove_charge
			recalculate_prisoner_time()
		if("add_modifier")
			var/new_modifier = params["modifier"]
			if(timing || !(new_modifier in get_space_law_modifiers()) || (new_modifier in prisoner_modifiers))
				return FALSE
			prisoner_modifiers += new_modifier
			if(new_modifier == "Рецидив")
				prisoner_recidivism_count = max(prisoner_recidivism_count, 1)
			recalculate_prisoner_time()
		if("remove_modifier")
			var/remove_modifier = params["modifier"]
			if(timing || !(remove_modifier in prisoner_modifiers))
				return FALSE
			prisoner_modifiers -= remove_modifier
			if(remove_modifier == "Рецидив")
				prisoner_recidivism_count = 1
			recalculate_prisoner_time()
		if("set_sentence_time")
			if(timing || isnull(prisoner_time_min) || isnull(prisoner_time_max) || prisoner_time_min < 0 || prisoner_time_max < 0)
				return FALSE

			if(prisoner_time_min > PERMABRIG_TIME)
				to_chat(usr, span_warning("Назначенный срок превышает 60 минут. Переведите заключённого в пермабриг."))
				return FALSE

			var/max_timed_sentence = min(prisoner_time_max, PERMABRIG_TIME)
			var/new_sentence_time = tgui_input_number(usr, "Choose a sentence in the range [prisoner_time_min]–[max_timed_sentence] minutes:", name, prisoner_time)
			if(isnull(new_sentence_time))
				return
			new_sentence_time = round(new_sentence_time)
			if(new_sentence_time < prisoner_time_min || new_sentence_time > max_timed_sentence)
				to_chat(usr, span_warning("Sentence must be between [prisoner_time_min] and [max_timed_sentence] minutes."))
				return FALSE
			prisoner_time = new_sentence_time
		if("adjust_sentence_time")
			if(timing || isnull(prisoner_time) || isnull(prisoner_time_min) || isnull(prisoner_time_max) || prisoner_time_min > PERMABRIG_TIME)
				return FALSE
			var/time_delta = params["delta"]
			if(!(time_delta in list(-5, -1, 1, 5)))
				return FALSE
			prisoner_time = min(max(prisoner_time + time_delta, prisoner_time_min), min(prisoner_time_max, PERMABRIG_TIME))
		if("recidivism_count")
			if(timing || !("Рецидив" in prisoner_modifiers))
				return FALSE
			var/new_count = tgui_input_number(usr, "Number of separate recidivism cases:", name, prisoner_recidivism_count, 20)
			if(isnull(new_count))
				return
			prisoner_recidivism_count = min(max(round(new_count), 1), 20)
			recalculate_prisoner_time()
		if("start")
			if(timing || !prisoner_name || !length(prisoner_charges) || !prisoner_time || prisoner_time < 1 || prisoner_time > PERMABRIG_TIME || !find_selectable_prisoner(prisoner_name))
				return FALSE
			timeset(prisoner_time * 60)
			occupant = prisoner_name
			crimes = jointext(prisoner_charges, ", ")
			if(length(prisoner_modifiers))
				crimes += " (Модификаторы: [jointext(prisoner_modifiers, ", ")])"
			prisoner_name = null
			prisoner_charges.Cut()
			prisoner_modifiers.Cut()
			prisoner_recidivism_count = 1
			timer_start()
		if("add_timer")
			if(timing)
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
				if(timetoset + prisoner_time_add >= PERMABRIG_TIME MINUTES)
					notify_prisoner("Timer is exceeding 60 minutes. Please, transfer the prisoner to the Permabrig!")
					return FALSE
				timetoset = timetoset + prisoner_time_add
				releasetime = releasetime + prisoner_time_add
				var/addtext = isobserver(usr) ? "for: [add_reason]." : "by [usr.name] for: [add_reason]"
				radio_announce("Prisoner [occupant] had their timer increased by [prisoner_time_add / 600] minutes [addtext]", name, SEC_FREQ, src)
				notify_prisoner("Your brig timer has been increased by [prisoner_time_add / 600] minutes for: '[add_reason]'.")
				var/datum/data/record/R = find_security_record("name", occupant)
				if(istype(R))
					R.fields["comments"] += "Autogenerated by [name] on [GLOB.current_date_string] [station_time_timestamp()]Timer increased by [prisoner_time_add / 600] minutes [addtext]"
			else
				. = FALSE

		if("restart_timer")
			if(timing)
				var/reset_reason = tgui_input_text(usr, "Reason for resetting timer:", name)
				if(!reset_reason)
					to_chat(usr, span_warning("Cancelled reset: reason field is required."))
					return FALSE
				releasetime = world.timeofday + timetoset
				var/resettext = isobserver(usr) ? "for: [reset_reason]." : "by [usr.name] for: [reset_reason]."
				radio_announce("Prisoner [occupant] had their timer reset [resettext]", name, SEC_FREQ, src)
				notify_prisoner("Your brig timer has been reset for: '[reset_reason]'.")
				var/datum/data/record/R = find_security_record("name", occupant)
				if(istype(R))
					R.fields["comments"] += "Autogenerated by [name] on [GLOB.current_date_string] [station_time_timestamp()]Timer reset [resettext]"
			else
				. = FALSE
		if("stop")
			if(timing)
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
