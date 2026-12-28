<img width="1156" height="665" alt="UiPart2" src="https://github.com/user-attachments/assets/944c1f2f-12b7-4901-bbbb-7e57e410c846" />
<img width="1153" height="722" alt="UiPart1" src="https://github.com/user-attachments/assets/7830c305-67a2-47dd-8549-1479b969053d" />
Made in Godot 4

## PINE-6502 (6502 Emulator + Assembler)

This is a MOS 6502 CPU emulator and assembler that you use to play a small farming drone sim!! its basically 6502 assembly in the built-in editor, assemble it in memory at $0600, and run it to control a drone on a grid map (Unfinished kinda)
My inspiration from this was my project all the way back in week 2, which was also an emulator! I can say i did have fun relearning how to make emulators, though i wish i had my previous experience.


## How to use

Itch demo link: https://mustardmustard.itch.io/pine-6502

Or, you can do this:

- Open Godot 4
- Open this project folder
- Press Play (▶) at the top

## How to Play

- demo program: The editor starts loaded with a working program that plants, waits for saplings, chops, and delivers 5 items, finishing at Tick 283
- Controls: Press Run to start, Stop to pause, Step to advance one instruction at a time (or one tick if the drone is busy), and Reset to reload from scratch!
- Speed: Use the dropdown to switch between 1x (20 t/s), 4x (80 t/s), 10x (200 t/s), and Max (1000 t/s), though like, who the HELL is ever using 1000 t/s? its like, in less than a second you finish the entire thing?
- editing: This is self explanatory. Though clicking step or run should load your code. 
- drone IO:
  - $4000 (MOVE, write): 0 = north, 1 = east, 2 = south, 3 = west
  - $4001 (ACT, write): 1 = clear (snow to soil), 2 = plant (soil to sapling), 3 = chop (pine to soil, +1 cargo), 4 = decorate (pine to decorated), 5 = deliver (at depot)
  - $4002 (STATUS, read): $80 if the last command failed, $00 if it worked
  - $4003 (HERE, read): tile under the drone
  - $4004 to $4007 (SCAN, read): north ($4004), east ($4005), south ($4006), west ($4007)
  - $4008 (CARGO, read): current cargo count (max 255)
  - $400F (HALT, write): stops the drone (BRK also jumps to a tiny halt routine at $FF00)
  - Tile values: 0 = soil, 1 = snow, 2 = sapling (grows into pine after 120 ticks), 3 = pine, 4 = decorated, 5 = depot, 6 = rock (out of bounds also reads as rock)

## Features:

- 6502 CPU: Emulates the registers (A, X, Y, PC, SP, P/flags), memory, and official opcodes, including NMOS decimal mode quirks.

- Assembler: Assembles your code right into $0600 (supports labels, constants, expressions, .org, .byte, .word) Theres syntax highlighting and stuff too, yes it works in lowercase and uppercase or some other weird stuff

  - Error checking live: 0.25s after you type it reassembles and checks your stuff,  Bad lines turn red with an error message underneath, and valid code shows the byte size. The current PC line highlights in blue while running, paused, or stepping.

- Controls: Run, Stop, Step, Reset, and 4 speed presets. The status bar tracks state (RUNNING, PAUSED, HALTED, BAD OPCODE), ticks, cargo, and delivered count.

- Demo Farm View: Simple tile grid so you can watch the drone actually carry out whatever you wrote.

Coded in GDScript using Godot 4.

## Credits

- 6502 reference / docs: https://www.nesdev.org/obelisk-6502-guide/index.html (This one is old, but it was VERY useful in my learning!)
- Test ROM: Klaus Dormann's 6502 functional test
- Font: IBM Plex Mono
