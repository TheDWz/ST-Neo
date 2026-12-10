extends TestCase


func test_version_and_strings() -> void:
	var text := ("FILE_VERSION=\"2\"\nFIELD_ID=\"a\"\nTEXT=\"hello\"\n"
			+ "LAST_MODIFIED=\"8/9/2003\"\nFIELD_ID=\"b\"\nTEXT=\"world\"\n")
	check_eq(EngText.parse(text), {
		"version": "2",
		"strings": {"a": "hello", "b": "world"},
	}, "TEXT belongs to the most recent FIELD_ID")


func test_loc_comment_is_ignored() -> void:
	var text := "LOC_COMMENT=\"a note\"\nFIELD_ID=\"a\"\nTEXT=\"x\"\n"
	check_eq(EngText.parse(text), {
		"version": "",
		"strings": {"a": "x"},
	}, "metadata keys are ignored")


func test_internal_quotes_are_kept() -> void:
	var text := "FIELD_ID=\"q\"\nTEXT=\"say \"hi\" now\"\n"
	check_eq(EngText.parse(text)["strings"], {"q": "say \"hi\" now"},
			"value spans the first =\" to the last \"")


func test_text_without_field_id_is_rejected() -> void:
	expected_errors = 1
	check_eq(EngText.parse("TEXT=\"orphan\"\n"), {}, "TEXT without FIELD_ID is an error")


func test_unknown_key_is_rejected() -> void:
	expected_errors = 1
	check_eq(EngText.parse("BOGUS=\"x\"\n"), {}, "unknown key is an error")
