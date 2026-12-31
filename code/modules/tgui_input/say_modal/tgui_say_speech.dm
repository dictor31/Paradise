/// Returns required admin rights for a TGUI-Say channel, or null for an unknown channel.
/proc/get_tgui_say_channel_required_rights(channel)
	switch(channel)
		if(SAY_CHANNEL, RADIO_CHANNEL, WHISPER_CHANNEL, ME_CHANNEL, OOC_CHANNEL, LOOC_CHANNEL, PRAY_CHANNEL)
			return 0
		if(ADMIN_CHANNEL, DSAY_CHANNEL)
			return R_ADMIN|R_MOD
		if(MENTOR_CHANNEL)
			return R_ADMIN|R_MOD|R_MENTOR
		if(DEV_CHANNEL)
			return R_VIEWRUNTIMES|R_ADMIN
	return null

/datum/tgui_say/proc/can_use_channel(channel)
	var/required_rights = get_tgui_say_channel_required_rights(channel)
	if(isnull(required_rights))
		return FALSE
	if(!required_rights)
		return TRUE
	return check_rights_client(required_rights, FALSE, client)

/**
 * Alters text when players are injured.
 * Adds text, trims left and right side
 *
 * Arguments:
 *  payload - a string list containing entry & channel
 * Returns:
 *  string - the altered entry
 */
/datum/tgui_say/proc/alter_entry(payload)
	var/entry = payload["entry"]
	var/list/phrases = alter_phrases || hurt_phrases

	/// No OOC leaks
	if(!entry || payload["channel"] == OOC_CHANNEL || payload["channel"] == ME_CHANNEL || payload["channel"] == PRAY_CHANNEL)
		return pick(phrases)
	/// Random trimming for larger sentences
	if(length(entry) > 50)
		entry = trim(entry, rand(40, 50))
	else
		/// Otherwise limit trim to just last letter
		if(length(entry) > 1)
			entry = trim(entry, length(entry))
	return entry + "-" + pick(phrases)

/**
 * Delegates the speech to the proper channel.
 *
 * Arguments:
 *	entry - the text to broadcast
 *	channel - the channel to broadcast in
 * Returns:
 *  boolean - on success or failure
 */
/datum/tgui_say/proc/delegate_speech(entry, channel)
	if(!client?.mob || !istext(entry) || !istext(channel) || !can_use_channel(channel))
		return FALSE

	switch(channel)
		if(SAY_CHANNEL)
			client.mob.say_verb(entry)
			return TRUE
		if(RADIO_CHANNEL)
			client.mob.say_verb((isliving(client.mob) ? ";" : "") + entry)
			return TRUE
		if(WHISPER_CHANNEL)
			client.mob.whisper(entry)
			return TRUE
		if(ME_CHANNEL)
			client.mob.me_verb(entry)
			return TRUE
		if(OOC_CHANNEL)
			client.ooc(entry)
			return TRUE
		if(PRAY_CHANNEL)
			astype(client.mob, /mob/living)?.pray(entry)
			return TRUE
		if(LOOC_CHANNEL)
			client.looc(entry)
			return TRUE
		if(ADMIN_CHANNEL)
			SSadmin_verbs.dynamic_invoke_verb(client, /datum/admin_verb/cmd_admin_say, entry)
			return TRUE
		if(MENTOR_CHANNEL)
			SSadmin_verbs.dynamic_invoke_verb(client, /datum/admin_verb/cmd_mentor_say, entry)
			return TRUE
		if(DSAY_CHANNEL)
			SSadmin_verbs.dynamic_invoke_verb(client, /datum/admin_verb/dsay, entry)
			return TRUE
		if(DEV_CHANNEL)
			SSadmin_verbs.dynamic_invoke_verb(client, /datum/admin_verb/cmd_dev_say, entry)
			return TRUE
	return FALSE

/**
 * Force say handler.
 * Sends a message to the say modal to send its current value.
 * Arguments:
 * 	alter_phrases - Optional list of alternate suffixes to blurt out
 * 	immediate - If [TRUE], the say must be invoked inline due to side effects that may cause the mob to be unable to speak
 */
/datum/tgui_say/proc/force_say(list/alter_phrases = null, immediate = FALSE)
	src.alter_phrases = alter_phrases
	if(immediate)
		if(!saved_text)
			saved_text = ""
			if(!saved_channel)
				saved_channel = SAY_CHANNEL

		handle_entry("force", list("type" = "force", "entry" = saved_text, "channel" = saved_channel))
		window.send_message("close")
	else
		window.send_message("force")

	stop_typing()

/**
 * Exports whatever text is currently in the input box to this datum
 */
/datum/tgui_say/proc/save_text()
	saved_text = null
	window.send_message("save")

/**
 * Makes the player force say what's in their current input box.
 * Arguments:
 * * alter_phrases - Optional list of alternate suffixes to blurt out
 * * immediate - If [TRUE], the say must be invoked inline due to side effects that may cause the mob to be unable to speak
 * * major - If [TRUE], a "major action" triggered the force say, which may have additional side effects
 */
/mob/living/carbon/human/proc/force_say(list/alter_phrases = null, immediate = FALSE, major = TRUE)
	if(!stat || !client?.tgui_say?.window_open)
		return FALSE
	client.tgui_say.force_say(alter_phrases, immediate)
	/*
	if(client.typing_indicators)
		log_speech_indicators("[key_name(client)] FORCED to stop typing, indicators enabled.")
	else
		log_speech_indicators("[key_name(client)] FORCED to stop typing, indicators DISABLED.")
	*/
	SEND_SIGNAL(src, COMSIG_HUMAN_FORCESAY, major)

/**
 * Gets whatever text is currently in this mob's say box and returns it.
 *
 * Note: Sleeps, due to waiting for say to respond.
 */
/mob/proc/get_typing_text()
	if(!client?.tgui_say?.window_open)
		return
	client.tgui_say.save_text()
	var/safety = world.time
	UNTIL(istext(client?.tgui_say?.saved_text) || world.time - safety > 2 SECONDS)
	return client?.tgui_say?.saved_text

/**
 * Handles text entry and forced speech.
 *
 * Arguments:
 *  type - a string "entry" or "force" based on how this function is called
 *  payload - a string list containing entry & channel
 * Returns:
 *  boolean - success or failure
 */
/datum/tgui_say/proc/handle_entry(type, payload)
	if(!window_open || !client?.mob || !islist(payload) || !istext(payload["channel"]) || !istext(payload["entry"]))
		return FALSE

	var/channel = payload["channel"]
	if(!can_use_channel(channel))
		log_tgui(client.mob, "Rejected unauthorized TGUI-Say channel: [channel].")
		return FALSE

	if(length_char(payload["entry"]) > max_length)
		return FALSE

	if(type == "entry")
		return delegate_speech(payload["entry"], channel)
	if(type == "force")
		var/target_channel = channel
		if(target_channel == ME_CHANNEL || target_channel == OOC_CHANNEL || target_channel == PRAY_CHANNEL)
			target_channel = SAY_CHANNEL // No ooc leaks
		return delegate_speech(alter_entry(payload), target_channel)
	if(type == "save")
		saved_text = "" // so we can differentiate null (nothing saved) and empty (nothing typed)
		if(channel == SAY_CHANNEL || channel == RADIO_CHANNEL)
			saved_text = payload["entry"] // only save IC text
			saved_channel = channel
		return TRUE
	return FALSE
