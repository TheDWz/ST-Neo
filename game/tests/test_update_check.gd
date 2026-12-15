# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase
## Updates (UpdateCheck, ModernUpdateWindow): the release compared with this build, this platform's file picked,
## a download checked against GitHub's size and SHA-256, the executable swapped, and the prompt's choices.
## The network parts (download, the installer) are tried by hand: docs/PLAYING.md.

const _SHA := "0000000000000000000000000000000000000000000000000000000000000000"


func _asset(name: String, sha := _SHA) -> Dictionary:
	return {"name": name, "size": 10, "digest": "sha256:" + sha,
			"browser_download_url": "https://github.com/TheDWz/ST-Neo/releases/download/v9.0/" + name}


func _release(tag: String, assets := []) -> PackedByteArray:
	return JSON.stringify({"tag_name": tag, "html_url": "https://github.com/TheDWz/ST-Neo/releases/tag/" + tag,
			"assets": assets}).to_utf8_buffer()


func _write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func test_verdict_compares_the_latest_release_with_this_build() -> void:
	var ok := HTTPRequest.RESULT_SUCCESS
	var found := UpdateCheck.verdict(ok, 200, _release("v1.10.0", [_asset("ST-Neo.apk")]), "1.9.2", "Android", "x86_64")
	check_eq([found.text, found.newer, found.version, found.tag], ["ST-Neo 1.10.0 is out.", true, "1.10.0", "v1.10.0"],
			"a newer release")
	check_eq(found.url, "https://github.com/TheDWz/ST-Neo/releases/tag/v1.10.0", "with its page")
	check_eq(found.asset.get("name"), "ST-Neo.apk", "and this platform's file")
	var same := UpdateCheck.verdict(ok, 200, _release("v1.2.1"), "1.2.1")
	check_eq([same.text, same.newer], ["ST-Neo 1.2.1 is the latest version.", false], "up to date")
	var elsewhere := JSON.stringify({"tag_name": "v2.0", "html_url": "https://example.com/x"}).to_utf8_buffer()
	check_eq(UpdateCheck.verdict(ok, 200, elsewhere, "1.2.1").url, UpdateCheck.PAGE, "only GitHub pages open")
	check_eq(UpdateCheck.verdict(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), "1.2.1").text,
			"Couldn't reach GitHub. Check your connection.", "no connection")
	check_eq(UpdateCheck.verdict(ok, 404, PackedByteArray(), "1.2.1").newer, false, "an error status is no update")
	check_eq(UpdateCheck.verdict(ok, 200, "nope".to_utf8_buffer(), "1.2.1").text, "Couldn't read GitHub's answer.",
			"a bad answer says so")


func test_each_platform_gets_its_own_file() -> void:
	var assets := [_asset("ST-Neo.apk"), _asset("ST-Neo-arm64.apk"), _asset("ST-Neo.exe"), _asset("ST-Neo.x86_64"),
			_asset("ST-Neo.zip")]
	check_eq(UpdateCheck.pick_asset(assets, "Android", "arm64").get("name"), "ST-Neo-arm64.apk", "a phone: the small APK")
	check_eq(UpdateCheck.pick_asset([_asset("ST-Neo.apk")], "Android", "arm64").get("name"), "ST-Neo.apk",
			"or the full one when the release has no arm64 APK")
	check_eq(UpdateCheck.pick_asset(assets, "Android", "x86_64").get("name"), "ST-Neo.apk",
			"an x86_64 device: the full APK")
	check_eq(UpdateCheck.pick_asset(assets, "Windows", "x86_64").get("name"), "ST-Neo.exe", "Windows")
	check_eq(UpdateCheck.pick_asset(assets, "Linux", "x86_64").get("name"), "ST-Neo.x86_64", "Linux")
	check_eq(UpdateCheck.pick_asset(assets, "macOS", "arm64"), {}, "macOS opens the page instead")
	var picked := UpdateCheck.pick_asset(assets, "Windows", "x86_64")
	check_eq([picked.size, picked.sha256], [10, _SHA], "with its size and SHA-256")
	var unsafe := _asset("ST-Neo.exe")
	unsafe["browser_download_url"] = "https://example.com/ST-Neo.exe"
	check_eq(UpdateCheck.pick_asset([unsafe], "Windows", "x86_64"), {}, "never from outside GitHub")
	var unchecked := _asset("ST-Neo.exe")
	unchecked.erase("digest")
	check_eq(UpdateCheck.pick_asset([unchecked], "Windows", "x86_64"), {}, "never without a digest to check")


func test_a_download_is_checked_against_the_release() -> void:
	var path := tmp_dir().path_join("updates_test/file.bin")
	var bytes := "ten bytes!".to_utf8_buffer()
	_write(path, bytes)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	var sha := ctx.finish().hex_encode()
	check_eq(UpdateCheck.verify_file(path, 10, sha), "", "the right size and hash pass")
	check_eq(UpdateCheck.verify_file(path, 11, sha), "The download was incomplete. Try again.", "a short file fails")
	check_eq(UpdateCheck.verify_file(path, 10, _SHA), "The download didn't match the release. Try again.",
			"a different file fails")
	check_eq(UpdateCheck.verify_file(path + ".missing", 10, sha), "The download was incomplete. Try again.",
			"no file fails")


func test_the_new_executable_replaces_the_old_one() -> void:
	var dir := tmp_dir().path_join("updates_swap")
	var exe := dir.path_join("ST-Neo.x86_64")
	_write(exe, "old".to_utf8_buffer())
	_write(exe + ".new", "new".to_utf8_buffer())
	check_eq(UpdateCheck.swap(exe + ".new", exe), OK, "the swap works")
	check_eq(FileAccess.get_file_as_string(exe), "new", "the new program is in place")
	check(not FileAccess.file_exists(exe + ".new"), "the download is used up")
	check(not FileAccess.file_exists(exe + ".old"), "the old one is gone (Windows keeps it until the next start)")
	check_eq(FileAccess.get_unix_permissions(exe) & 493, 493, "and it can run (0755)")
	check(UpdateCheck.swap(exe + ".new", exe) != OK, "with nothing downloaded it fails")
	check_eq(FileAccess.get_file_as_string(exe), "new", "and leaves the program as it was")


func test_the_prompt_offers_skips_and_falls_back_to_the_page() -> void:
	var saved := UserSettings.path
	DirAccess.make_dir_recursive_absolute(tmp_dir())
	UserSettings.path = tmp_dir().path_join("updates.cfg")
	DirAccess.remove_absolute(UserSettings.path)
	var found := UpdateCheck.verdict(HTTPRequest.RESULT_SUCCESS, 200, _release("v9.0", [_asset("ST-Neo.apk")]), "1.2.1",
			"Android", "x86_64")
	found.asset.size = 30 * 1048576
	var win := ModernUpdateWindow.new(found, true)
	check_eq(win.message(), "ST-Neo 9.0 is out. The download is 30 MB.", "it says what's out and its size")
	check_eq(win.action_button("update").text, "Update", "and offers Update")
	var closed := [0]
	win.closed.connect(func() -> void: closed[0] += 1)
	win.action_button("skip").pressed.emit()
	check_eq(UserSettings.update_skipped(), "v9.0", "Skip this version remembers the tag")
	check_eq(closed[0], 1, "and closes")
	win.free()
	var browser := ModernUpdateWindow.new(found, false)
	check_eq(browser.action_button("update").text, "Download page", "a build that can't update itself offers the page")
	check_eq(browser.message(), "ST-Neo 9.0 is out.", "without a download size")
	browser.free()
	UserSettings.set_update_last_check(20000)
	check_eq(UserSettings.update_last_check(), 20000, "the day of the last check is kept")
	UserSettings.path = saved
