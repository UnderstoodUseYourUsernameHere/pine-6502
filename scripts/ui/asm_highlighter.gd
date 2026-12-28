class_name AsmHighlighter
extends RefCounted

static func create() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Color("f2b880")
	h.symbol_color = Color("8fa3b8")
	h.function_color = Color("d8dee9")
	h.member_variable_color = Color("d8dee9")
	
	## Highlights every opcode in both uppercase and lowercase
	var op_col := Color("7cc7ff")
	for op: String in Opcodes.TABLE:
		h.add_keyword_color(op, op_col)
		h.add_keyword_color(op.to_lower(), op_col)
	
	## Comments
	h.add_color_region(";", "", Color("6c7a89"), true)
	return h
