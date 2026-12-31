/datum/unit_test/tgui_say_channel_permissions

/datum/unit_test/tgui_say_channel_permissions/Run()
	TEST_ASSERT_EQUAL(R_ADMIN|R_MOD, get_tgui_say_channel_required_rights(ADMIN_CHANNEL), "Admin channel must require admin or moderator rights")
	TEST_ASSERT_EQUAL(R_ADMIN|R_MOD|R_MENTOR, get_tgui_say_channel_required_rights(MENTOR_CHANNEL), "Mentor channel must require mentor, moderator, or admin rights")
	TEST_ASSERT_EQUAL(R_ADMIN|R_MOD, get_tgui_say_channel_required_rights(DSAY_CHANNEL), "Deadchat channel must require admin or moderator rights")
	TEST_ASSERT_EQUAL(R_VIEWRUNTIMES|R_ADMIN, get_tgui_say_channel_required_rights(DEV_CHANNEL), "Developer channel must require runtime-view or admin rights")
	TEST_ASSERT_EQUAL(0, get_tgui_say_channel_required_rights(SAY_CHANNEL), "Regular speech must remain available without admin rights")
	TEST_ASSERT_NULL(get_tgui_say_channel_required_rights("not-a-channel"), "Unknown channels must be rejected")
