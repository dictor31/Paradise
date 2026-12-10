/*
 * Demonic antagonists.
 *
 * Three demon variants share a follower system, but each has a different
 * condition for starting and completing a conversion.
 */

#define DEMON_DARKNESS_THRESHOLD 0.2
#define DEMON_LOVE_RADIUS 7
#define DEMON_DOMINATION_CHANNEL (5 SECONDS)
#define DEMON_DOMINATION_COOLDOWN (15 SECONDS)

#define DEMON_ABILITY_ONE_THRESHOLD 1
#define DEMON_ABILITY_TWO_THRESHOLD 3
#define DEMON_ABILITY_THREE_THRESHOLD 5

/datum/antagonist/demon
	name = "Демон"
	job_rank = ROLE_DEMON
	special_role = SPECIAL_ROLE_DEMON
	antag_menu_name = "Демон"
	roundend_category = "Демоны"
	var/ability_prefix = "Демоническая"
	var/domination_hint = "Найдите жертву и используйте способность «Подчинить»."
	var/dismantling = FALSE
	/// Abilities are permanent unlocks: losing a follower does not remove an earned ability.
	var/list/unlocked_ability_numbers = list()

/datum/antagonist/demon/can_be_owned(datum/mind/new_owner)
	if(!new_owner || !istype(new_owner.current, /mob/living/carbon/human))
		return FALSE
	if(new_owner.som || new_owner.antag_hud)
		return FALSE
	if(new_owner.has_antag_datum(/datum/antagonist/demon) || new_owner.has_antag_datum(/datum/antagonist/mindslave))
		return FALSE
	return ..()

/datum/antagonist/demon/add_owner_to_gamemode()
	if(SSticker?.mode)
		SSticker.mode.demons |= owner

/datum/antagonist/demon/remove_owner_from_gamemode()
	if(SSticker?.mode)
		SSticker.mode.demons -= owner

/datum/antagonist/demon/greet()
	var/list/messages = list()
	messages += span_userdanger("Вы — [special_role].")
	messages += span_notice(domination_hint)
	messages += span_notice("Каждый новый последователь усиливает вас. Способности открываются при 1, 3 и 5 последователях.")
	return messages

/datum/antagonist/demon/give_objectives()
	add_objective(/datum/objective/demon_followers, "Подчините своей воле не менее пяти членов экипажа.")

/datum/antagonist/demon/apply_innate_effects(mob/living/mob_override)
	var/mob/living/user = mob_override
	if(!user)
		user = owner?.current
	user = ..(user)
	if(!user)
		return
	if(!(locate(/datum/action/innate/demon/dominate) in user.actions))
		var/datum/action/innate/demon/dominate/dominate_action = new
		dominate_action.Grant(user)
	update_unlocked_abilities(user)
	return user

/datum/antagonist/demon/remove_innate_effects(mob/living/mob_override)
	var/mob/living/user = mob_override
	if(!user)
		user = owner?.current
	if(user)
		for(var/datum/action/innate/demon/dominate/action as anything in user.actions.Copy())
			action.Remove(user)
			qdel(action)
		for(var/datum/action/innate/demon/placeholder/action as anything in user.actions.Copy())
			action.Remove(user)
			qdel(action)
	return ..(user)

/datum/antagonist/demon/proc/get_follower_count()
	var/datum/mindslaves/follower_group = owner?.som
	if(!follower_group)
		return 0

	var/follower_count = 0
	for(var/datum/mind/follower as anything in follower_group.serv)
		if(QDELETED(follower))
			continue
		var/datum/antagonist/mindslave/demon/slave_datum = follower.has_antag_datum(/datum/antagonist/mindslave/demon)
		if(slave_datum?.master == owner)
			follower_count++
	return follower_count

/datum/antagonist/demon/proc/update_unlocked_abilities(mob/living/mob_override)
	if(dismantling || QDELETED(src) || !owner)
		return

	var/mob/living/user = mob_override
	if(!user)
		user = owner.current
	if(!user)
		return

	var/follower_count = get_follower_count()
	var/list/unlock_thresholds = list(DEMON_ABILITY_ONE_THRESHOLD, DEMON_ABILITY_TWO_THRESHOLD, DEMON_ABILITY_THREE_THRESHOLD)

	for(var/ability_number in 1 to 3)
		if(follower_count >= unlock_thresholds[ability_number])
			unlocked_ability_numbers |= ability_number

		if(!(ability_number in unlocked_ability_numbers))
			continue

		var/datum/action/innate/demon/placeholder/current_ability
		for(var/datum/action/innate/demon/placeholder/ability as anything in user.actions)
			if(ability.ability_number == ability_number)
				current_ability = ability
				break

		if(current_ability)
			continue

		var/datum/action/innate/demon/placeholder/new_ability = new
		new_ability.ability_number = ability_number
		new_ability.name = "[ability_prefix] — способность [ability_number]"
		new_ability.Grant(user)
		to_chat(user, span_notice("Вы открыли новую способность: [new_ability.name]."))

/datum/antagonist/demon/proc/is_valid_domination_target(mob/living/carbon/human/target)
	var/mob/living/user = owner?.current
	if(!user || !istype(target) || target == user || target.stat == DEAD || !target.mind)
		return FALSE
	if(!user.Adjacent(target))
		return FALSE
	if(target.mind.som || target.mind.antag_hud)
		return FALSE
	if(target.mind.has_antag_datum(/datum/antagonist/demon) || target.mind.has_antag_datum(/datum/antagonist/mindslave))
		return FALSE

	// Respect antagonist datums which explicitly prevent mindslaving.
	for(var/datum/antagonist/existing_antag as anything in target.mind.antag_datums)
		if(LAZYIN(existing_antag.antag_datum_blacklist, /datum/antagonist/mindslave/demon))
			return FALSE
	return TRUE

/datum/antagonist/demon/proc/check_domination_condition(mob/living/carbon/human/target, after_channel = FALSE)
	return TRUE

/datum/antagonist/demon/proc/can_begin_domination(mob/living/carbon/human/target)
	return is_valid_domination_target(target) && check_domination_condition(target, FALSE)

/datum/antagonist/demon/proc/can_finish_domination(mob/living/carbon/human/target)
	return is_valid_domination_target(target) && check_domination_condition(target, TRUE)

/datum/antagonist/demon/proc/begin_domination(mob/living/carbon/human/target)
	to_chat(owner.current, span_notice("Вы начинаете подчинять [target]. Не двигайтесь, пока ритуал не завершится."))
	to_chat(target, span_warning("Вы чувствуете, как чужая воля пытается проникнуть в ваш разум!"))
	return TRUE

/datum/antagonist/demon/proc/subjugate(mob/living/carbon/human/target)
	if(!can_finish_domination(target))
		return FALSE

	var/datum/antagonist/mindslave/demon/new_slave = new(owner)
	if(!target.mind.add_antag_datum(new_slave))
		to_chat(owner.current, span_warning("Не удалось подчинить эту цель."))
		return FALSE

	to_chat(owner.current, span_notice("[target] стал вашим последователем. Теперь последователей: [get_follower_count()]."))
	log_game("[key_name(owner.current)] subjugated [key_name(target)] as a demon follower.")
	update_unlocked_abilities()
	return TRUE

/datum/antagonist/demon/detach_from_owner()
	dismantling = TRUE
	var/datum/mindslaves/follower_group = owner?.som
	if(follower_group)
		var/list/followers = follower_group.serv.Copy()
		for(var/datum/mind/follower as anything in followers)
			if(QDELETED(follower))
				continue
			var/datum/antagonist/mindslave/demon/slave_datum = follower.has_antag_datum(/datum/antagonist/mindslave/demon)
			if(slave_datum && slave_datum.master == owner)
				follower.remove_antag_datum(slave_datum)

		if(owner?.som == follower_group)
			if(owner.current)
				follower_group.leave_serv_hud(owner)
				var/datum/atom_hud/antag/global_slave_hud = GLOB.huds[ANTAG_HUD_TRAITOR]
				global_slave_hud?.leave_hud(owner.current)
				set_antag_hud(owner.current, null)
			owner.som = null
			follower_group.masters -= owner
			QDEL_NULL(follower_group.thrallhud)
			qdel(follower_group)

	return ..()

/datum/antagonist/demon/darkness
	name = "Демон тьмы"
	special_role = "Демон тьмы"
	antag_menu_name = "Демон тьмы"
	ability_prefix = "Теневая"
	domination_hint = "Подчиняйте людей только во тьме: и вы, и жертва должны находиться в плохо освещённых местах."

/datum/antagonist/demon/darkness/check_domination_condition(mob/living/carbon/human/target, after_channel = FALSE)
	var/turf/user_turf = get_turf(owner?.current)
	var/turf/target_turf = get_turf(target)
	if(!user_turf || !target_turf)
		return FALSE
	return user_turf.get_lumcount() <= DEMON_DARKNESS_THRESHOLD && target_turf.get_lumcount() <= DEMON_DARKNESS_THRESHOLD

/datum/antagonist/demon/fire
	name = "Демон огня"
	special_role = "Демон огня"
	antag_menu_name = "Демон огня"
	ability_prefix = "Огненная"
	domination_hint = "Поджигайте жертву способностью «Подчинить». Она должна оставаться охваченной огнём до завершения обращения."

/datum/antagonist/demon/fire/begin_domination(mob/living/carbon/human/target)
	if(!..())
		return FALSE
	if(!target.on_fire)
		target.adjust_fire_stacks(5)
		target.IgniteMob()
	if(!target.on_fire)
		to_chat(owner.current, span_warning("Не удалось поджечь жертву."))
		return FALSE
	return TRUE

/datum/antagonist/demon/fire/check_domination_condition(mob/living/carbon/human/target, after_channel = FALSE)
	if(after_channel)
		return target.on_fire
	return TRUE

/datum/antagonist/demon/love
	name = "Демон любви"
	special_role = "Демон любви"
	antag_menu_name = "Демон любви"
	ability_prefix = "Любовная"
	domination_hint = "Подчиняйте жертву, только когда поблизости нет никого, кроме вас двоих."

/datum/antagonist/demon/love/check_domination_condition(mob/living/carbon/human/target, after_channel = FALSE)
	for(var/mob/living/other in view(DEMON_LOVE_RADIUS, target))
		if(other == target || other == owner.current || other.stat == DEAD)
			continue
		return FALSE
	return TRUE

/datum/antagonist/mindslave/demon
	name = "Последователь демона"
	job_rank = null
	special_role = "Раб демона"
	antag_menu_name = "Последователь демона"
	roundend_category = "Демонические последователи"
	antag_hud_type = ANTAG_HUD_TRAITOR
	antag_hud_name = "mindslave"
	master_hud_icon = "devil"
	replace_banned = FALSE
	show_in_roundend = FALSE

/datum/antagonist/mindslave/demon/can_be_owned(datum/mind/new_owner)
	if(!new_owner || new_owner.som || new_owner.antag_hud)
		return FALSE
	if(jobban_isbanned(new_owner.current, ROLE_SYNDICATE))
		return FALSE
	if(new_owner.has_antag_datum(/datum/antagonist/demon) || new_owner.has_antag_datum(/datum/antagonist/mindslave))
		return FALSE
	return ..()

/datum/antagonist/mindslave/demon/on_gain()
	. = ..()
	if(.)
		var/datum/antagonist/demon/demon_master = master?.has_antag_datum(/datum/antagonist/demon)
		demon_master?.update_unlocked_abilities()

/datum/antagonist/mindslave/demon/give_objectives()
	var/master_name = "демона"
	if(master?.current)
		master_name = master.current.real_name
	var/explanation_text = "Подчиняйтесь приказам [master_name] и защищайте его любой ценой."
	add_objective(/datum/objective/protect/mindslave, explanation_text, master)

/datum/antagonist/mindslave/demon/greet()
	var/master_name = "демона"
	if(master?.current)
		master_name = master.current.real_name
	return span_biggerdanger("<b>Вы стали последователем [master_name]!</b> Вы обязаны выполнять приказы своего мастера и защищать его. Если мастер приказывает вам что-либо, вы должны подчиниться.")

/datum/antagonist/mindslave/demon/farewell()
	if(owner?.current)
		to_chat(owner.current, span_userdanger("Вы больше не подчиняетесь демону."))

/datum/antagonist/mindslave/demon/Destroy(force)
	var/datum/mind/old_master = master
	. = ..()
	if(!QDELETED(old_master))
		var/datum/antagonist/demon/demon_master = old_master?.has_antag_datum(/datum/antagonist/demon)
		demon_master?.update_unlocked_abilities()

/datum/objective/demon_followers
	antag_menu_name = "Подчинить последователей"
	needs_target = FALSE

/datum/objective/demon_followers/check_completion()
	var/datum/antagonist/demon/demon_master = owner?.has_antag_datum(/datum/antagonist/demon)
	return demon_master && demon_master.get_follower_count() >= DEMON_ABILITY_THREE_THRESHOLD

/datum/action/innate/demon/dominate
	name = "Подчинить"
	desc = "Попытаться подчинить находящегося рядом человека."
	button_icon_state = "cult_comms"
	background_icon_state = "bg_demon"
	COOLDOWN_DECLARE(domination_cooldown)

/datum/action/innate/demon/dominate/Activate()
	var/mob/living/user = owner
	if(!user?.mind)
		return

	var/datum/antagonist/demon/demon_master = user.mind.has_antag_datum(/datum/antagonist/demon)
	if(!demon_master)
		return

	if(!COOLDOWN_FINISHED(src, domination_cooldown))
		to_chat(user, span_warning("Способность ещё перезаряжается."))
		return

	var/list/valid_targets = list()
	for(var/mob/living/carbon/human/target in oview(1, user))
		if(demon_master.can_begin_domination(target))
			valid_targets += target

	if(!length(valid_targets))
		to_chat(user, span_warning("Нет подходящих жертв поблизости или условия обращения не соблюдены."))
		return

	var/mob/living/carbon/human/target = tgui_input_list(user, "Выберите человека, которого хотите подчинить.", "Подчинение", valid_targets)
	if(!target || !demon_master.can_begin_domination(target))
		return

	if(!demon_master.begin_domination(target))
		return

	COOLDOWN_START(src, domination_cooldown, DEMON_DOMINATION_COOLDOWN)
	var/datum/callback/domination_checks = CALLBACK(demon_master, TYPE_PROC_REF(/datum/antagonist/demon, can_finish_domination), target)
	if(!do_after(user, DEMON_DOMINATION_CHANNEL, target, DEFAULT_DOAFTER_IGNORE, TRUE, domination_checks))
		to_chat(user, span_warning("Подчинение прервано."))
		return

	if(!demon_master.can_finish_domination(target))
		to_chat(user, span_warning("Подчинение сорвалось: необходимые условия больше не соблюдаются."))
		return

	demon_master.subjugate(target)

/datum/action/innate/demon/placeholder
	name = "Демоническая способность"
	desc = "Эта способность пока не получила своего эффекта."
	button_icon_state = "cult_comms"
	background_icon_state = "bg_demon"
	var/ability_number = 0

/datum/action/innate/demon/placeholder/Activate()
	if(owner)
		to_chat(owner, span_notice("Эта способность пока не реализована."))
