# SPDX-License-Identifier: GPL-3.0-or-later
extends TestCase


func test_verdict_compares_the_latest_release_with_this_build() -> void:
	var ok := HTTPRequest.RESULT_SUCCESS
	var newer := JSON.stringify({"tag_name": "v1.10.0", "html_url": "https://github.com/TheDWz/ST-Neo/releases/tag/v1.10.0"})
	check_eq(UpdateCheck.verdict(ok, 200, newer.to_utf8_buffer(), "1.9.2"),
			["ST-Neo 1.10.0 is out. Its download page is open in your browser.",
			"https://github.com/TheDWz/ST-Neo/releases/tag/v1.10.0"], "a newer release opens its page")
	var same := JSON.stringify({"tag_name": "v1.2.1"}).to_utf8_buffer()
	check_eq(UpdateCheck.verdict(ok, 200, same, "1.2.1"), ["ST-Neo 1.2.1 is the latest version.", ""], "up to date")
	var elsewhere := JSON.stringify({"tag_name": "v2.0", "html_url": "https://example.com/x"}).to_utf8_buffer()
	check_eq(UpdateCheck.verdict(ok, 200, elsewhere, "1.2.1")[1], UpdateCheck.PAGE, "only GitHub pages open")
	check_eq(UpdateCheck.verdict(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray(), "1.2.1")[1], "",
			"no connection opens nothing")
	check_eq(UpdateCheck.verdict(ok, 404, PackedByteArray(), "1.2.1")[0],
			"Couldn't reach GitHub. Check your connection.", "an error status says so")
	check_eq(UpdateCheck.verdict(ok, 200, "nope".to_utf8_buffer(), "1.2.1")[0], "Couldn't read GitHub's answer.",
			"a bad answer says so")
