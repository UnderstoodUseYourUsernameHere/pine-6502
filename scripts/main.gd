extends Control

@export var ticks_per_second := 20.0
@onready var run_button: Button = $Margin/RootVbox/TopBar/RunButton
@onready var stop_button: Button = $Margin/RootVbox/TopBar/StopButton
@onready var step_button: Button = $Margin/RootVbox/TopBar/StepButton
@onready var reset_button: Button = $Margin/RootVbox/TopBar/ResetButton
@onready var speed_select: OptionButton = $Margin/RootVbox/TopBar/SpeedSelect

@onready var code_editor: CodeEdit = $Margin/RootVbox/BodySplit/LeftPane/CodeEdit
@onready var error_label: Label = $Margin/RootVbox/BodySplit/LeftPane/ErrorLabel
@onready var farm_view: FarmView = $Margin/RootVbox/BodySplit/RightPane/FarmPanel/FarmView

@onready var reg_label: Label = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Registers/RegLabel
@onready var zp_btn: Button = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Memory/MemBar/ZpBtn
@onready var stack_btn: Button = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Memory/MemBar/StackBtn
@onready var code_btn: Button = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Memory/MemBar/CodeBtn
@onready var io_btn: Button = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Memory/MemBar/IoBtn
@onready var mem_label: Label = $Margin/RootVbox/BodySplit/RightPane/DebugTabs/Memory/MemLabel

@onready var status_label: Label = $%StatusLabel

var _computer: DroneComputer
var _tick_time := 0.0
var _program: Assembler.Result
var _running := false
var _dirty := true
var _check_timer := 0.0
var _mem_base := 0x0600

const ERROR_BG := Color(0.55, 0.16, 0.16, 0.55)
const PC_BG := Color(0.28, 0.38, 0.52, 0.55)
const CLEAR_BG := Color(0.0, 0.0, 0.0, 0.0)

const MAX_TICKS_PER_FRAME := 200
const DEMO_MAP := [
	"****.***",
	"*s**#**P",
	"D*****#*",
	"***P****",
	"*#****s*",
]
const DEMO_PROGRAM := """
MOVE    = $4000
ACT     = $4001
STATUS  = $4002
HERE    = $4003
SAPLING = 2

sow:     LDA #1 ; clear
         STA ACT
         LDA #2 ; plant
		 STA ACT
		 LDA #1 ; east
		 STA MOVE
		 LDA STATUS
		 BPL sow
reap:    LDA HERE
 		 CMP #SAPLING
		BEQ reap ; wait for it to grow
		LDA #3   ; chop
		STA ACT
		LDA #3   ; west
		STA MOVE
		LDA STATUS
		BPL reap
		LDA #5   ; deliver
		STA ACT
		BRK
"""

func _ready() -> void:
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consoles", "Courier New", "Liberation Mono", "monospace"])
	code_editor.add_theme_font_override("font", mono)
	code_editor.add_theme_font_size_override("font_size", 14)
	code_editor.gutters_draw_line_numbers = true
	code_editor.syntax_highlighter = AsmHighlighter.create()
	code_editor.text = DEMO_PROGRAM.strip_edges()
	
	reg_label.add_theme_font_override("font", mono)
	reg_label.add_theme_font_size_override("font_size", 13)
	mem_label.add_theme_font_override("font", mono)
	mem_label.add_theme_font_size_override("font_size", 13)
	
	speed_select.add_item("1x (20 t/s)", 20)
	speed_select.add_item("4x (80 t/s)", 80)
	speed_select.add_item("10x (200 t/s)", 200)
	speed_select.add_item("Max (1000 t/s)", 1000)
	
	run_button.pressed.connect(_on_run_pressed)
	stop_button.pressed.connect(_on_stop_pressed)
	step_button.pressed.connect(_on_step_pressed)
	reset_button.pressed.connect(_on_reset_pressed)
	speed_select.item_selected.connect(_on_speed_selected)
	code_editor.text_changed.connect(_on_code_changed)
	_reset_simulation()


func _process(delta: float) -> void:
	if _check_timer > 0.0:
		_check_timer -= delta
		if _check_timer <= 0.0:
			_assemble_editor()
	
	if _computer == null:
		return
	
	if _running and _computer.is_running():
		_tick_time += delta * ticks_per_second
		for i in mini(int(_tick_time), MAX_TICKS_PER_FRAME):
			_computer.tick()
		_tick_time = fmod(_tick_time, 1.0)
		if not _computer.is_running():
			_running = false
		_update_pc_highlight()
	else:
		_tick_time = 0.0
	farm_view.show_state(_computer, _tick_time)
	_update_status()

func _on_code_changed() -> void:
	_dirty = true
	_check_timer = 0.25

func _clear_line_highlights() -> void:
	for i  in code_editor.get_line_count():
		code_editor.set_line_background_color(i, CLEAR_BG)

func _assemble_editor() -> bool:
	_clear_line_highlights()
	var result := Assembler.new().assemble(code_editor.text)
	if not result.ok():
		for err in result.errors:
			var line_idx: int = clampi(int(err["line"]) - 1, 0, code_editor.get_line_count() - 1)
			code_editor.set_line_background_color(line_idx, ERROR_BG)
		var first := result.errors[0]
		error_label.text = "Line %d: %s" % [first["line"], first["message"]]
		error_label.add_theme_color_override("font_color", Color("ff7b72"))
		return false
	
	_program = result
	error_label.text = "OK (%d bytes)" % result.bytes.size()
	error_label.add_theme_color_override("font_color", Color("7ee767"))
	return true

func _update_pc_highlight() -> void:
	_clear_line_highlights()
	if _program == null or _computer == null:
		return
	if _program.line_at.has(_computer.pc):
		var line_idx: int = clampi(int(_program.line_at[_computer.pc]) - 1, 0, code_editor.get_line_count() - 1)
		code_editor.set_line_background_color(line_idx, PC_BG)
		

func _reset_simulation() -> bool:
	_running = false
	_tick_time = 0.0
	if not _assemble_editor():
		return false
	var farm := Farm.new()
	farm.load_map(DEMO_MAP, Vector2i(0, 2))
	_computer = DroneComputer.new(farm)
	_computer.load_program(_program)
	_dirty = false
	_update_pc_highlight()
	return true

func _on_run_pressed() -> void:
	if _dirty or _computer == null or not _computer.is_running():
		if not _reset_simulation():
			return
	_running = true

func _on_stop_pressed() -> void:
	_running = false
	_update_pc_highlight()

func _on_step_pressed() -> void:
	_running = false
	if _dirty or _computer == null:
		if not _reset_simulation():
			return
		return
	
	if not _computer.is_running():
		return
	if _computer.busy_ticks > 0:
		_computer.tick()
	else:
		_computer.step()
	_update_pc_highlight()

func _on_reset_pressed() -> void:
	_reset_simulation()

func _on_speed_selected(index: int) -> void:
	ticks_per_second = float(speed_select.get_item_id(index))

func _update_status() -> void:
	var state := "PAUSED"
	if _computer.jammed:
		state = "BAD OPCODE"
	elif _computer.halted:
		state = "HALTED"
	elif _running:
		state = "RUNNING"
	status_label.text = "%s   Tick %d   Cargo %d   Delivered %d" % [
		state, _computer.ticks, _computer.farm.cargo, _computer.farm.delivered
	]
