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
