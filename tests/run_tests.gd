extends SceneTree
## 运行 tests/test_*.gd 里所有 test_ 开头的方法。

func _init() -> void:
	var failed := 0
	var total := 0
	for file: String in DirAccess.get_files_at("res://tests"):
		if not (file != "test_suite.gd" and file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FAIL %s 无法加载" % file)
			failed += 1
			continue
		for m: Dictionary in script.get_script_method_list():
			var method: String = m["name"]
			if not method.begins_with("test_"):
				continue
			total += 1
			var suite: TestSuite = script.new()
			suite.call(method)
			if suite.checks == 0:
				suite.errors.append("没有执行任何断言")
			if suite.errors.is_empty():
				print("ok   %s.%s" % [file, method])
			else:
				failed += 1
				for e: String in suite.errors:
					print("FAIL %s.%s: %s" % [file, method, e])
	if failed == 0 and total > 0:
		print("%d tests" % total)
		print("ALL PASS")
		quit(0)
	else:
		print("%d of %d FAILED" % [failed, total])
		quit(1)
