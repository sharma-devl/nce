@tool
extends EditorScript
## Verification script for NCE Phase 1.
## Open this file in the Godot Script Editor and run via File -> Run (Ctrl+Shift+X).


func _run() -> void:
	print("========================================")
	print("NCE Phase 1 Verification Runner")
	print("========================================")

	var registry := NCERegistry.new()
	var compiler := NCECompiler.new(registry)

	print("Registered block definitions: %d across %d categories" % [
		registry.get_all_defs().size(),
		registry.get_all_categories().size(),
	])

	# Verify socket compatibility rules.
	assert(NCETypes.is_compatible(NCETypes.SocketType.NUMBER, NCETypes.SocketType.INT))
	assert(NCETypes.is_compatible(NCETypes.SocketType.NUMBER, NCETypes.SocketType.FLOAT))
	assert(NCETypes.is_compatible(NCETypes.SocketType.ANY, NCETypes.SocketType.VECTOR3))
	assert(not NCETypes.is_compatible(NCETypes.SocketType.BOOL, NCETypes.SocketType.VECTOR3))

	# Verify Vector3 display label requirement.
	var vec3_def: NCEBlockDef = registry.get_def(&"Vector3")
	assert(vec3_def != null and vec3_def.title == "Coordinate (x, y, z)")

	# Verify search helper.
	var search_hits: Array[NCEBlockDef] = registry.search("coordinate")
	assert(not search_hits.is_empty() and search_hits[0].id == &"Vector3")

	# Build sample graph:
	#   extends Node3D
	#   always (_process) -> if (true) -> moving(self, Coordinate(1, 2, 3))
	var coord_block := NCEBlockInstance.create(&"Vector3", {
		"x": 1.0,
		"y": 2.0,
		"z": 3.0,
	})

	var moving_block := NCEBlockInstance.create(&"moving", {
		"target": "self",
		"offset": coord_block,
	})

	var if_block := NCEBlockInstance.create(
		&"if",
		{"condition": true},
		[moving_block]
	)

	var always_hat := NCEBlockInstance.create(
		&"always",
		{},
		[if_block]
	)

	var top_blocks: Array[NCEBlockInstance] = [always_hat]

	# 1. Compile original graph.
	var compiled_original: String = compiler.compile("Node3D", top_blocks)
	print("\n--- Compiled GDScript (Original) ---")
	print(compiled_original)

	# 2. JSON round-trip (to_dict -> JSON.stringify -> JSON.parse_string -> from_dict).
	var graph_dict: Dictionary = NCECompiler.build_graph_dict("Node3D", top_blocks)
	var json_text: String = JSON.stringify(graph_dict, "\t")
	print("--- Serialized .nce JSON ---")
	print(json_text)

	var parsed_variant: Variant = JSON.parse_string(json_text)
	assert(parsed_variant is Dictionary, "JSON round-trip failed to parse as Dictionary.")
	var parsed_dict: Dictionary = parsed_variant

	# Also verify single-block to_dict() / from_dict() round-trip directly.
	var single_dict: Dictionary = always_hat.to_dict()
	var single_restored: NCEBlockInstance = NCEBlockInstance.from_dict(single_dict)
	assert(single_restored.def_id == &"always", "Single block def_id mismatch after round-trip.")

	# 3. Recompile from round-tripped JSON graph dictionary.
	var compiled_roundtrip: String = compiler.compile_graph_dict(parsed_dict)
	print("--- Compiled GDScript (After JSON Round-Trip) ---")
	print(compiled_roundtrip)

	var exact_match: bool = (compiled_original == compiled_roundtrip)
	print("Round-trip exact match: %s" % ("PASS" if exact_match else "FAIL"))
	assert(exact_match, "Compiled output changed after JSON round-trip!")

	# Verify empty body emits `pass` and idiomatic top-level ordering works.
	var empty_ready := NCEBlockInstance.create(&"on_ready")
	var tool_annot := NCEBlockInstance.create(&"@tool")
	var export_var := NCEBlockInstance.create(&"@export", {
		"name": "speed",
		"type": "float",
		"value": 5.0,
	})
	var ordered_code: String = compiler.compile("Node3D", [empty_ready, export_var, tool_annot], "DemoNode")
	print("--- Ordering & Empty Body Check ---")
	print(ordered_code)
	assert(ordered_code.find("@tool") < ordered_code.find("extends Node3D"))
	assert(ordered_code.find("extends Node3D") < ordered_code.find("class_name DemoNode"))
	assert(ordered_code.find("class_name DemoNode") < ordered_code.find("@export var speed"))
	assert(ordered_code.find("@export var speed") < ordered_code.find("func _ready() -> void:"))
	assert(ordered_code.contains("\tpass"))

	# Verify if / elif / else and match compilation.
	var elif_body: Array[NCEBlockInstance] = [NCEBlockInstance.create(&"pass")]
	var else_body: Array[NCEBlockInstance] = [NCEBlockInstance.create(&"return", {"value": null})]
	var branch_if := NCEBlockInstance.create(
		&"if",
		{"condition": NCEBlockInstance.create(&"gt", {"a": NCEBlockInstance.create(&"randf"), "b": 0.5})},
		[NCEBlockInstance.create(&"print", {"value": "big"})],
		else_body,
		[{"condition": false, "body": elif_body}]
	)
	var branch_code: String = compiler.compile("Node", [NCEBlockInstance.create(&"on_ready", {}, [branch_if])])
	assert(branch_code.contains("elif false:"))
	assert(branch_code.contains("else:"))
	assert(branch_code.contains("return"))

	print("All NCE Phase 1 checks PASSED!")
	print("========================================")
