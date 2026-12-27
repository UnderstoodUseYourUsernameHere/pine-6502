class_name Assembler
extends RefCounted

const DEFAULT_ORIGIN := 0x0600
const TOKEN_PATTERN := "\\$[0-9A-Fa-f]+|%[01]+|[0-9]+|\\.?[A-Za-z_][A-Za-z0-9_]*|\\S" ## Hex, binary, decimal, named/directives, then any other single character.

class Result:
	var bytes := {}
	var line_at := {}
	var symbols := {}
	var errors: Array[Dictionary] = []
	
	func ok() -> bool:
		return errors.is_empty()
	
	func to_bytes() -> PackedByteArray:
		var addresses := bytes.keys()
		addresses.sort()
		var output := PackedByteArray()
		for address: int in addresses:
			output.append(bytes[address])
		return output

class Statement:
	var line := 0
	var address := 0
	var op := ""
	var mode := ""
	var expr := PackedStringArray()

var _result := Result.new()
var _statements: Array[Statement] = []
var _regex := RegEx.create_from_string(TOKEN_PATTERN)
var _pc := DEFAULT_ORIGIN
var _line := 0
var _problem := ""
var _missing := ""

func tokenize(text: String) -> PackedStringArray:
	var tokens := PackedStringArray()
	for found in _regex.search_all(text.get_slice(";", 0)):
		tokens.append(found.get_string())
	return tokens

func _error(message: String) -> void:
	if _result.errors.is_empty() or _result.errors[-1]["line"] != _line:
		_result.errors.append({"line": _line, "message": message})

## Expressions
func _eval(expr: PackedStringArray) -> int:
	_problem = ""
	_missing = ""
	var total := 0
	var direction := 1
	var need_term := true
	var byte_op := ""
	for i in expr.size():
		var token := expr[i]
		if i == 0 and (token == "<" or token == ">"):
			byte_op = token
		elif need_term and token == "-":
			direction = -direction
		elif need_term:
			total += direction * _term(token)
			need_term = false
		elif token == "+" or token == "-":
			direction = 1 if token == "+" else -1
			need_term = true
		else:
			_problem = "Unexpected '%s'" % token
		if _problem != "":
			return 0
	if need_term:
		_problem = "Expected a value"
	if byte_op == "<":
		return total & 0xFF
	if byte_op == ">":
		return (total >> 8) & 0xFF
	return total

func _term(token: String) -> int:
	if token.length() > 1 and token.begins_with("$"):
		return token.substr(1).hex_to_int()
	if token.length() > 1 and token.begins_with("%"):
		return token.substr(1).bin_to_int()
	if token.is_valid_int():
		return token.to_int()
	if not token.is_valid_ascii_identifier():
		_problem = "Unexpected '%s'" % token
		return 0
	if not _result.symbols.has(token):
		_missing = token
		return 0
	return _result.symbols[token]

func _value(expr: PackedStringArray) -> int: ## Like eval but fails are errors
	var value := _eval(expr)
	if _problem != "":
		_error(_problem)
	elif _missing != "":
		_error("Unknown name '%s'" % _missing)
	return value


## Assembly
const SHAPE_MODES := {
	"none": ["imp", "acc"],
	"acc": ["acc"],
	"imm": ["imm"],
	"mem": ["zp", "abs", "rel"],
	"memx": ["zpx", "absx"],
	"memy": ["zpy", "absy"],
	"ind": ["ind"],
	"indx": ["indx"],
	"indy": ["indy"]
}

func assemble(source: String) -> Result:
	_result = Result.new()
	_statements.clear()
	_pc = DEFAULT_ORIGIN
	_line = 0
	for text in source.split("\n"):
		_line += 1
		_first_pass(tokenize(text))
	if _result.ok():
		for statement in _statements:
			_line = statement.line
			_second_pass(statement)
	return _result

## Pass 1: define names pick modes and assign addresses
func _first_pass(tokens: PackedStringArray) -> void:
	if tokens.size() >= 2 and tokens[1] == "=":
		_define(tokens[0], _value(tokens.slice(2)))
		return
	if tokens.size() >= 2 and tokens[1] == ":":
		_define(tokens[0], _pc)
		tokens = tokens.slice(2)
	if tokens.is_empty():
		return
	
	var statement := Statement.new()
	statement.line = _line
	statement.address = _pc
	statement.op = tokens[0].to_upper()
	var args := tokens.slice(1)
	if statement.op.begins_with("."):
		_layout_directive(statement, args)
	elif Opcodes.TABLE.has(statement.op):
		_layout_instruction(statement, args)
	else:
		_error("Unknown instruction '%s'" % tokens[0])

func _define(symbol: String, value: int) -> void:
	var upper := symbol.to_upper()
	if not symbol.is_valid_ascii_identifier():
		_error("'%s' isnt a valid name" % symbol)
	elif Opcodes.TABLE.has(upper) or upper in ["A", "X", "Y"]:
		_error("'%s' is reserved" % symbol)
	elif _result.symbols.has(symbol):
		_error("'%s' is already defined" % symbol)
	else: 
		_result.symbols[symbol] = value

func _layout_instruction(statement: Statement, args: PackedStringArray) -> void:
	var shape := _parse_operand(statement, args)
	statement.mode = _choose_mode(statement, shape)
	if statement.mode == "":
		_error("%s cant use that kind of operand" % statement.op)
		return
	_reserve(statement, Opcodes.SIZES[statement.mode])

func _reserve(statement: Statement, size: int) -> void:
	if _pc + size > 0x10000:
		_error("Program runs past $FFFF")
		return
	_statements.append(statement)
	_pc += size

## stores operand expressionand returns the shape
func _parse_operand(statement: Statement, args: PackedStringArray) -> String:
	var count := args.size()
	if count == 0:
		return "none"
	if count == 1 and args[0].to_upper() == "A":
		return "acc"
	if args[0] == "#":
		statement.expr = args.slice(1)
		return "imm"
	
	var ending := "".join(args.slice(maxi(count - 3, 0))).to_upper()
	if args[0] == "(":
		if ending == ",X)":
			statement.expr = args.slice(1, count - 3)
			return "indx"
		if ending == "),Y":
			statement.expr = args.slice(1, count - 3)
			return "indy"
		if ending.ends_with(")"):
			statement.expr = args.slice(1, count - 1)
			return "ind"
	if ending.ends_with(",X"):
		statement.expr = args.slice(0, count - 2)
		return "memx"
	if ending.ends_with(",Y"):
		statement.expr = args.slice(0, count - 2)
		return "memy"
	statement.expr = args
	return "mem"

func _choose_mode(statement: Statement, shape: String) -> String:
	var available: Dictionary = Opcodes.TABLE[statement.op]
	var options: Array[String] = []
	for mode: String in SHAPE_MODES[shape]:
		if available.has(mode):
			options.append(mode)
	if options.is_empty():
		return ""
	if options.size() == 1:
		return options[0]
	var value := _eval(statement.expr)
	var fits := _missing == "" and value >= 0 and value <= 0xFF
	return options[0] if fits else options[1]

## Pass 2: write bytes since every frame is known
func _second_pass(statement: Statement) -> void:
	if statement.op.begins_with("."):
		_emit_data(statement)
		return
	var address := statement.address
	_result.line_at[address] = statement.line
	_emit(address, Opcodes.TABLE[statement.op][statement.mode])
	var size: int = Opcodes.SIZES[statement.mode]
	if size == 1:
		return
	var value := _value(statement.expr)
	if statement.mode == "rel":
		var offset := value - (address + 2)
		if offset < -128 or offset > 127:
			_error("Branch target is too far away (%d bytes)" % offset)
		_emit(address + 1, offset)
	else:
		_emit_value(address + 1, value, size -1, statement.mode == "imm")

func _emit_value(address: int, value: int, width: int, allow_negative: bool) -> void:
	var highest := 0xFF if width == 1 else 0xFFFF
	var lowest := -128 if allow_negative else 0
	if value < lowest or value > highest:
		_error("%d doesnt fit in %d byte(s)" % [value, width])
	_emit(address, value)
	if width == 2:
		_emit(address + 1, value >> 8)

func _emit(address: int, value: int) -> void:
	if _result.bytes.has(address):
		_error("Address $%04X is already used" % address)
	_result.bytes[address] = value & 0xFF

## Directives
func _layout_directive(statement: Statement, args: PackedStringArray) -> void:
	statement.expr = args
	if statement.op == ".ORG":
		var origin := _value(args)
		if origin < 0 or origin > 0xFFFF:
			_error(".org needs an address from $0000 to $FFFF")
		else:
			_pc = origin
	elif statement.op == ".BYTE" or statement.op == ".WORD":
		var width := 1 if statement.op == ".BYTE" else 2
		_reserve(statement, _split_commas(args).size() * width)
	else:
		_error("Unknown directive '%s'" % statement.op.to_lower())

func _emit_data(statement: Statement) -> void:
	var width := 1 if statement.op == ".BYTE" else 2
	var address := statement.address
	for item: PackedStringArray in _split_commas(statement.expr):
		_emit_value(address, _value(item), width, width == 1)
		address += width

func _split_commas(args: PackedStringArray) -> Array[PackedStringArray]:
	var items: Array[PackedStringArray] = []
	var item := PackedStringArray()
	for token in args:
		if token == ",":
			items.append(item)
			item = PackedStringArray()
		else:
			item.append(token)
	items.append(item)
	return items
