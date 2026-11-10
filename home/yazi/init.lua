require("gvfs"):setup({
	password_vault = "keyring",
	-- Ask before storing a password in GNOME Keyring.
	save_password_autoconfirm = false,
	-- Keep local system partitions out of the network/device picker.
	blacklist_devices = { { scheme = "file" } },
	input_position = { "center", w = 70 },
})
