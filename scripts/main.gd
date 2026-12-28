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
	
	var progream := Assembler.new().assemble(DEMO_PROGRAM)
	if not progream.ok():
		var error := progream.errors[0]
		error_label.text = "Line %d: %s" % [error["line"], error["message"]]
		set_process(false)
		return
	
	var farm := Farm.new()
	farm.load_map(DEMO_MAP, Vector2i(0, 2))
	_computer = DroneComputer.new(farm)
	_computer.load_program(progream)

func _process(delta: float) -> void:
	_tick_time += delta * ticks_per_second
	for i in mini(int(_tick_time), MAX_TICKS_PER_FRAME):
		_computer.tick()
	_tick_time = fmod(_tick_time, 1.0)
	farm_view.show_state(_computer, _tick_time)
	
	var state := "RUNNING"
	if _computer.jammed:
		state = "BAD OPCODE"
	elif _computer.halted:
		state = "HALTED"
	status_label.text = "%s   Tick %d   Cargo %d   Delivered %d" % [state, _computer.ticks, _computer.farm.cargo, _computer.farm.delivered]
