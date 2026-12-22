class_name TestSuite
extends RefCounted

var errors: Array[String] = []
var checks := 0


func eq(actual: Variant, expected: Variant, label: String = "") -> void:
	checks += 1
	if actual != expected:
		errors.append("%s 期望 %s，实际 %s" % [label, expected, actual])


func ok(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		errors.append(label)


func near(actual: float, expected: float, tol: float, label: String = "") -> void:
	ok(absf(actual - expected) <= tol, "%s 期望约 %s，实际 %s" % [label, expected, actual])
