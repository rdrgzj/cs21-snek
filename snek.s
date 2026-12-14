# MEMBERS: Jesua Alfaro, Jim Chen, Jana Rodriguez

.data
board:        .zero 64                          # 8x8 grid buffer, one byte per cell
snake_row:    .word 3, 3, 3, 0, 0, 0, 0, 0      # row of each segment; index 0 = head
snake_col:    .word 2, 1, 0, 0, 0, 0, 0, 0      # col of each segment; index 0 = head
snake_len:    .word 3                           # active segment count
score:        .word 0                           # food eaten
turn:         .word 0                           # accepted moves
dir_code:     .word 1                           # 0=Up 1=Right 2=Down 3=Left
food_row:     .word 2                           # food row
food_col:     .word 5                           # food col
game_status:  .word 0                           # 0=ACTIVE 1=WIN 2=GAME_OVER 3=EXITED
in_ptr:       .word 0                           # cursor into in_buf
dir_dr:       .word -1, 0, 1, 0                 # row delta per dir_code
dir_dc:       .word 0, 1, 0, -1                 # col delta per dir_code
in_buf:       .zero 128                         # line input buffer
head_masks:   .word 0x0BD, 0x19E, 0x17A, 0x0F3  # 3x3 LED arrow per dir_code, rows top to bottom, bit 8 = top-left
led_status:   .word -1                          # game_status the LED border was last drawn for
led_prev:     .zero 64                          # glyphs the LED matrix last showed, 0 = never drawn
led_score:    .word 0                           # score the LED matrix last showed; a change plays the eat sparkle
hit_row:      .word 0                           # cell the head tried to enter on game over (shockwave center)
hit_col:      .word 0
fx_delay:     .word 400                         # busy-wait loops per effect frame; raise it on the faster desktop RIPES
body_colors:  .word 0x50FF50, 0x40E840, 0x34D034, 0x2AB82A, 0x20A020, 0x188818, 0x127012  # segment 1..7, fading toward the tail
input_mode:   .word 0                           # 0 = console moves, 1 = D-Pad moves (menu choice 3)
dpad_prev:    .word 0                           # D-Pad buttons down at the last read, one bit per dir
sw_prev:      .word 0                           # switches 0-3 at the last read (must follow dpad_prev)
switches_base: .word 0xf0000aa0                 # SWITCHES_0_BASE (Memory tab map), right after the D-Pad
dpad_base:    .word 0xf0000a90                  # D_PAD_0_BASE (Memory tab map) with a 26x26 LED Matrix, then D-Pad, then Switches
ring_colors:  .word 0xFFFFFF, 0xFFF0A0, 0xFFD040, 0xFFA020, 0xFF6010, 0xE03010, 0xA01808, 0x601008  # effect rings, inner to outer

head_symbols: .string "^>v<"                    # head glyph indexed by dir_code
move_keys:    .string "WDSA"                    # move letter per dir_code, echoed in D-Pad mode
msg_choose:   .string "Choose [1] or [2]:\n[1] New Game\n[2] Start from a State\nChoice: "
msg_len:      .string "Input Length: "
msg_coords:   .string "Input Snake Coordinates: "
msg_dir:      .string "Input Initial Snake Head Direction: "
msg_food:     .string "Input Initial Food Location (row, column): "
msg_invalid:  .string "Invalid move\n"
msg_over:     .string "Game over\n"
msg_win:      .string "Congratulations! Your snake has reached length 8!\n"
lbl_len:      .string "Length: "
lbl_score:    .string ", Score: "
lbl_turn_a:   .string "Turn "
lbl_turn_b:   .string ": <enter a move> "
border_top:   .string "+-----------------+\n"
row_prefix:   .string "| "
row_suffix:   .string "|\n"
space_ch:     .string " "
newline:      .string "\n"

.text
.globl main

# ============================================================
# MAIN LOOP
# render -> print -> check status -> read move -> apply -> repeat
# ============================================================
main:
# ============================================================
# STARTUP MENU
# [1] New Game         -> snake at [(3,3),(3,2),(3,1)], dir=R, spawn_food
# [2] Start from State -> read L, coords, dir, food from console
# ============================================================
init_game:
    la a0, msg_choose
    li a7, 4
    ecall

    jal ra, read_line_buf
    blez a0, exit_program                       # EOF -> exit cleanly
    jal ra, next_char

    li t0, 49                                   # '1'
    beq a0, t0, init_new_game
    li t0, 50                                   # '2'
    beq a0, t0, init_custom_state
    li t0, 51                                   # '3': new game steered with the RIPES D-Pad
    beq a0, t0, init_dpad_game
    j init_game                                 # re-prompt on invalid choice

init_dpad_game:
    la t0, input_mode
    li t1, 1                                    # moves come from the D-Pad, not the console
    sw t1, 0(t0)
    j init_new_game

init_new_game:
    # Set snake_len = 3, facing Right (1), head-to-tail [(3,3), (3,2), (3,1)]
    la t0, snake_len
    li t1, 3
    sw t1, 0(t0)

    la t0, dir_code
    li t1, 1                                    # 1 = Right
    sw t1, 0(t0)

    la t0, snake_row
    li t1, 3
    sw t1, 0(t0)
    sw t1, 4(t0)
    sw t1, 8(t0)

    la t0, snake_col
    li t1, 3
    sw t1, 0(t0)                                # head col = 3
    li t1, 2
    sw t1, 4(t0)                                # body col = 2
    li t1, 1
    sw t1, 8(t0)                                # tail col = 1

    jal ra, spawn_food                          # place initial food deterministically
    j init_done

init_custom_state:
    # Line 1: Starting snake length L (3..7)
    la a0, msg_len
    li a7, 4
    ecall
    jal ra, read_line_buf
    jal ra, next_char
    addi s1, a0, -48                            # s1 = L ('0' -> 0)
    la t0, snake_len
    sw s1, 0(t0)

    # Line 2: L coordinate pairs [(r0,c0),(r1,c1),...]
    la a0, msg_coords
    li a7, 4
    ecall
    jal ra, read_line_buf                       # read entire coordinate line once
    li s0, 0                                    # s0 = segment index i

ics_coord_loop:
    bge s0, s1, ics_dir_read

    jal ra, next_char                           # skips '[', '(', ',', ')', ']', spaces
    addi t0, a0, -48                            # row[i]
    slli t2, s0, 2                              # compute offset AFTER next_char
    la t1, snake_row
    add t1, t1, t2
    sw t0, 0(t1)

    jal ra, next_char
    addi t0, a0, -48                            # col[i]
    slli t2, s0, 2                              # compute offset AFTER next_char
    la t1, snake_col
    add t1, t1, t2
    sw t0, 0(t1)

    addi s0, s0, 1
    j ics_coord_loop


ics_dir_read:
    # Line 3: Initial direction (U, R, D, L)
    la a0, msg_dir
    li a7, 4
    ecall
    jal ra, read_line_buf
    jal ra, next_char
    ori a0, a0, 32                              # normalize to lowercase

    li t1, 0
    li t0, 117                                  # 'u' -> 0
    beq a0, t0, ics_dir_set
    li t1, 1
    li t0, 114                                  # 'r' -> 1
    beq a0, t0, ics_dir_set
    li t1, 2
    li t0, 100                                  # 'd' -> 2
    beq a0, t0, ics_dir_set
    li t1, 3                                    # 'l' -> 3

ics_dir_set:
    la t0, dir_code
    sw t1, 0(t0)

    # Line 4: Initial food location (row, column)
    la a0, msg_food
    li a7, 4
    ecall
    jal ra, read_line_buf                       # read food line once
    jal ra, next_char
    addi t0, a0, -48
    la t1, food_row
    sw t0, 0(t1)

    jal ra, next_char
    addi t0, a0, -48
    la t1, food_col
    sw t0, 0(t1)

init_done:
    # Reset score, turn, and status before entering main_loop
    la t0, score
    sw zero, 0(t0)
    la t0, turn
    sw zero, 0(t0)
    la t0, game_status
    sw zero, 0(t0)

main_loop:
    jal ra, render_board                        # rebuild board from state
    jal ra, led_fx                              # one-shot LED effects: eat, impact, win
    jal ra, render_led                          # draw it on the LED matrix
    jal ra, print_state                         # draw board + status line

    la t0, game_status
    lw t0, 0(t0)
    bnez t0, exit_program                       # any nonzero status -> quit

    jal ra, read_valid_move                     # a0 = dir 0..3, or -1 on exit
    bltz a0, exit_program

    jal ra, apply_move                          # a0 = requested dir
    j main_loop

exit_program:
    li a7, 10                                   # exit ecall
    ecall

# ============================================================
# BOARD RENDERING
# fill '.' -> place '*' (food) -> place 'O' (body 1..len-1)
# -> place head glyph from "^>v<" indexed by dir_code
# ============================================================
render_board:
    la t0, board
    li t1, 64
    li t2, 46                                   # '.' fill

rb_fill:
    sb t2, 0(t0)                                # clear board
    addi t0, t0, 1
    addi t1, t1, -1
    bnez t1, rb_fill

    la t0, snake_len
    lw t0, 0(t0)
    li t1, 8
    bge t0, t1, rb_body                         # skip food if already won

    # bounds-check food coords, then place '*' at (food_row, food_col)
    la t0, food_row
    lw t1, 0(t0)
    la t0, food_col
    lw t2, 0(t0)
    li t3, 8
    bgeu t1, t3, rb_body
    bgeu t2, t3, rb_body

    slli t1, t1, 3                              # r*8 + c
    add t1, t1, t2
    la t0, board
    add t0, t0, t1
    li t3, 42                                   # '*'
    sb t3, 0(t0)

rb_body:
    # write 'O' for body segments 1..len-1
    la t0, snake_len
    lw t1, 0(t0)
    la t3, snake_row
    la t4, snake_col
    la t5, board
    li t6, 79                                   # 'O'
    li t2, 1                                    # start at index 1

rb_body_loop:
    bge t2, t1, rb_head
    slli a0, t2, 2                              # byte offset = i*4
    add a1, t3, a0
    lw a1, 0(a1)                                # row[i]
    add a2, t4, a0
    lw a2, 0(a2)                                # col[i]
    slli a1, a1, 3
    add a1, a1, a2                              # r*8 + c
    add a1, a1, t5
    sb t6, 0(a1)
    addi t2, t2, 1
    j rb_body_loop

rb_head:
    # write directional head glyph at segment 0
    la t0, snake_row
    lw t1, 0(t0)
    la t0, snake_col
    lw t2, 0(t0)
    la t0, dir_code
    lw t3, 0(t0)
    la t0, head_symbols
    add t0, t0, t3                              # index by dir_code
    lbu t4, 0(t0)
    slli t1, t1, 3
    add t1, t1, t2
    la t0, board
    add t0, t0, t1
    sb t4, 0(t0)
    ret

# ============================================================
# LED MATRIX DISPLAY (RIPES I/O tab: LED Matrix, set Width 26, Height 26)
# Each board cell is a 3x3 block of LEDs at (1+3r, 1+3c), framed by
# a 1-LED border. LED (x,y) is the word at 0xf0000000 + 4*(y*26 + x),
# colored 0x00RRGGBB, so one LED row is 104 bytes.
#   empty = off, food = red plus, head = yellow arrow (red X once crashed)
#   body = dim green blocks with a bright line through connected
#          segments, brightest next to the head, darker toward the tail
#   border = gray while playing, green on win, red on game over
# Cells whose glyph is unchanged since the last frame are skipped
# (led_prev holds the last frame) and the border is only redrawn when
# game_status changes. Body cells are repainted every frame because
# their shade depends on their place in the snake.
# ============================================================
render_led:
    addi sp, sp, -4
    sw ra, 0(sp)

    # border: redraw only when game_status differs from the last frame
    la t0, game_status
    lw t0, 0(t0)
    la t1, led_status
    lw t2, 0(t1)
    beq t0, t2, rl_cells
    sw t0, 0(t1)
    li a0, 0x404040                             # playing: gray
    li t1, 1
    bne t0, t1, rl_not_win
    li a0, 0x00FF00                             # win: green
rl_not_win:
    li t1, 2
    bne t0, t1, rl_border
    li a0, 0xFF0000                             # game over: red
rl_border:
    jal ra, fx_border

rl_cells:
    la a3, board                                # a3 = current glyph
    la a4, led_prev                             # a4 = glyph drawn last frame
    li a1, 0xf000006c                           # a1 = LED (1,1), top-left of cell row 0
    li t5, 0                                    # t5 = r

rl_row:
    li t6, 8
    bge t5, t6, rl_body
    mv a2, a1                                   # a2 = top-left LED of cell (r, c)
    li t4, 0                                    # t4 = c

rl_col:
    li t6, 8
    bge t4, t6, rl_row_next
    lbu t0, 0(a3)
    lbu t1, 0(a4)
    beq t0, t1, rl_skip                         # unchanged since last frame
    sb t0, 0(a4)
    li t1, 79                                   # 'O': painted by the body pass below
    beq t0, t1, rl_skip
    li a6, 0                                    # a6 = color
    li t1, 46                                   # '.' = all 9 LEDs off
    beq t0, t1, rl_fill
    li a6, 0xFF2020                             # food = red plus
    li a5, 0x0BA                                # a5 = 3x3 mask, bit 8 = top-left
    li t1, 42                                   # '*'
    beq t0, t1, rl_paint
    la t1, game_status                          # otherwise it is the head
    lw t1, 0(t1)
    li t2, 2
    bne t1, t2, rl_head_live
    li a6, 0xFF3030                             # crashed head: red X
    li a5, 0x155
    j rl_paint
rl_head_live:
    li a6, 0xFFD000                             # head = yellow arrow
    la t1, dir_code
    lw t1, 0(t1)
    slli t1, t1, 2
    la t2, head_masks
    add t2, t2, t1
    lw a5, 0(t2)                                # arrow shape for this direction

rl_paint:
    # paint the 3x3 block at a2 LED by LED, following mask bits 8..0
    mv t3, a2
    li t0, 256                                  # mask bit for the block's (0,0)
    li a0, 0                                    # dy
    li t6, 3
rl_py:
    bge a0, t6, rl_skip
    li t1, 0                                    # dx
rl_px:
    bge t1, t6, rl_py_next
    and t2, a5, t0
    li a7, 0                                    # LED off unless its mask bit is set
    beqz t2, rl_put
    mv a7, a6
rl_put:
    slli t2, t1, 2
    add t2, t3, t2
    sw a7, 0(t2)
    srli t0, t0, 1                              # next mask bit
    addi t1, t1, 1
    j rl_px
rl_py_next:
    addi t3, t3, 104                            # next LED row of the block
    addi a0, a0, 1
    j rl_py

rl_fill:
    # solid block: all 9 LEDs of the cell in color a6
    sw a6, 0(a2)
    sw a6, 4(a2)
    sw a6, 8(a2)
    sw a6, 104(a2)
    sw a6, 108(a2)
    sw a6, 112(a2)
    sw a6, 208(a2)
    sw a6, 212(a2)
    sw a6, 216(a2)

rl_skip:
    addi a2, a2, 12                             # next cell: 3 LEDs right
    addi a3, a3, 1
    addi a4, a4, 1
    addi t4, t4, 1
    j rl_col

rl_row_next:
    addi a1, a1, 312                            # next cell row: 3 LED rows down
    addi t5, t5, 1
    j rl_row

rl_body:
    # body segments 1..len-1: each cell is a dim block with a bright line
    # through its center toward the segments before and after it, so a
    # folded snake still shows which cells connect. Shade i comes from
    # body_colors (brightest at the neck).
    la t0, snake_len
    lw a3, 0(t0)                                # a3 = len
    li a4, 1                                    # a4 = segment index i
rl_body_loop:
    bge a4, a3, rl_done
    slli t0, a4, 2
    la t1, snake_row
    add t1, t1, t0
    lw a5, 0(t1)                                # a5 = row of segment i
    la t1, snake_col
    add t1, t1, t0
    lw a6, 0(t1)                                # a6 = col of segment i
    mv a0, a5
    mv a1, a6
    jal ra, fx_cell_addr                        # a0 = top-left LED of the segment's cell
    slli t0, a4, 2
    la t1, body_colors
    add t1, t1, t0
    lw a7, -4(t1)                               # a7 = bright shade, body_colors[i-1]
    srli a1, a7, 2
    li t0, 0x3F3F3F
    and a1, a1, t0                              # a1 = same shade at quarter brightness
    jal ra, fx_fill                             # dim block
    sw a7, 108(a0)                              # bright center LED
    addi a1, a4, -1
    jal ra, rl_link                             # bright edge toward segment i-1
    addi a1, a4, 1
    bge a1, a3, rl_body_next                    # the tail has no segment after it
    jal ra, rl_link                             # bright edge toward segment i+1
rl_body_next:
    addi a4, a4, 1
    j rl_body_loop

rl_link:
    # a0 = cell of segment i (row a5, col a6), a1 = neighbor index, a7 = color:
    # light the middle LED of the cell edge that faces the neighbor
    slli t0, a1, 2
    la t1, snake_row
    add t1, t1, t0
    lw t2, 0(t1)
    sub t2, t2, a5                              # dr = -1, 0 or 1
    la t1, snake_col
    add t1, t1, t0
    lw t3, 0(t1)
    sub t3, t3, a6                              # dc = -1, 0 or 1
    slli t4, t2, 6                              # dr*104 = dr*64 + dr*32 + dr*8
    slli t5, t2, 5
    add t4, t4, t5
    slli t5, t2, 3
    add t4, t4, t5
    slli t5, t3, 2                              # + dc*4
    add t4, t4, t5
    add t4, t4, a0
    sw a7, 108(t4)                              # center LED shifted one step toward the neighbor
    ret

rl_done:
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

# ============================================================
# LED EFFECTS (run once per event, before render_led draws the frame)
#   game over: impact frame (snake and border flash white), then a
#              shockwave of diamond rings from the cell the head tried
#              to enter, white -> orange -> red
#   food eaten: small sparkle burst around the head
#   win:       sparkle, then the border flashes gold/white before green
# Each effect ends with fx_invalidate so render_led repaints the
# whole board cleanly afterwards. Frame pacing is fx_wait, a busy loop
# of fx_delay iterations (tuned for the web RIPES at ~9 kHz).
# ============================================================
led_fx:
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)

    la t0, game_status
    lw s0, 0(t0)                                # s0 = game_status now
    la t0, led_status
    lw t1, 0(t0)                                # status the matrix last showed
    li t2, 2
    bne s0, t2, lf_eat
    beq t1, t2, lf_eat                          # impact already played

    # 1. impact frame: border and every segment flash white
    li a0, 0xFFFFFF
    jal ra, fx_border
    li s1, 0                                    # s1 = segment index
lf_flash:
    la t0, snake_len
    lw t0, 0(t0)
    bge s1, t0, lf_flash_done
    slli t0, s1, 2
    la t1, snake_row
    add t1, t1, t0
    lw a0, 0(t1)
    la t1, snake_col
    add t1, t1, t0
    lw a1, 0(t1)
    jal ra, fx_cell_addr
    li a1, 0xFFFFFF
    jal ra, fx_fill
    addi s1, s1, 1
    j lf_flash
lf_flash_done:
    jal ra, fx_wait                             # hold the impact frame
    jal ra, fx_wait

    # 2. shockwave centered on the cell the head tried to enter
    la t0, hit_col
    lw t1, 0(t0)
    slli t2, t1, 1
    add t1, t1, t2
    addi a0, t1, 2                              # cx = 3c + 2 (may sit on or past the border)
    la t0, hit_row
    lw t1, 0(t0)
    slli t2, t1, 1
    add t1, t1, t2
    addi a1, t1, 2                              # cy = 3r + 2
    li a2, 8
    jal ra, fx_burst
    jal ra, fx_invalidate
    j lf_done

lf_eat:
    la t0, score
    lw t1, 0(t0)
    la t2, led_score
    lw t3, 0(t2)
    beq t1, t3, lf_done                         # nothing eaten since last frame
    sw t1, 0(t2)

    # sparkle around the head, which now sits where the food was
    la t0, snake_col
    lw t1, 0(t0)
    slli t2, t1, 1
    add t1, t1, t2
    addi a0, t1, 2
    la t0, snake_row
    lw t1, 0(t0)
    slli t2, t1, 1
    add t1, t1, t2
    addi a1, t1, 2
    li a2, 4
    jal ra, fx_burst
    jal ra, fx_invalidate

    li t2, 1
    bne s0, t2, lf_done                         # not a win: done
    jal ra, render_led                          # win: show the clean final board first
    li s1, 3                                    # then 3 gold/white border flashes
lf_win:
    beqz s1, lf_win_end
    li a0, 0xFFD000
    jal ra, fx_border
    jal ra, fx_wait
    jal ra, fx_wait
    li a0, 0xFFFFFF
    jal ra, fx_border
    jal ra, fx_wait
    jal ra, fx_wait
    addi s1, s1, -1
    j lf_win
lf_win_end:
    la t0, led_status                           # make render_led redraw the border green
    li t1, -1
    sw t1, 0(t0)

lf_done:
    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

fx_burst:
    # a0 = cx, a1 = cy (LED pixels), a2 = rings; ring R uses ring_colors[R-1]
    addi sp, sp, -20
    sw ra, 16(sp)
    sw s0, 12(sp)
    sw s1, 8(sp)
    sw s2, 4(sp)
    sw s3, 0(sp)
    mv s0, a0
    mv s1, a1
    mv s2, a2
    li s3, 1                                    # s3 = radius R
fbu_loop:
    blt s2, s3, fbu_done
    mv a0, s0
    mv a1, s1
    mv a2, s3
    slli t0, s3, 2
    la t1, ring_colors
    add t1, t1, t0
    lw a3, -4(t1)
    jal ra, fx_ring
    jal ra, fx_wait
    addi s3, s3, 1
    j fbu_loop
fbu_done:
    lw s3, 0(sp)
    lw s2, 4(sp)
    lw s1, 8(sp)
    lw s0, 12(sp)
    lw ra, 16(sp)
    addi sp, sp, 20
    ret

fx_ring:
    # a0 = cx, a1 = cy, a2 = R, a3 = color: LEDs with |dx| + |dy| = R
    addi sp, sp, -24
    sw ra, 20(sp)
    sw s0, 16(sp)
    sw s1, 12(sp)
    sw s2, 8(sp)
    sw s3, 4(sp)
    sw s4, 0(sp)
    mv s0, a0
    mv s1, a1
    mv s2, a2
    mv s3, a3
    li s4, 0                                    # s4 = k, walks each of the 4 edges
fr_loop:
    bge s4, s2, fr_done
    add a0, s0, s4                              # top -> right edge
    sub a1, s1, s2
    add a1, a1, s4
    mv a2, s3
    jal ra, fx_plot
    add a0, s0, s2                              # right -> bottom edge
    sub a0, a0, s4
    add a1, s1, s4
    mv a2, s3
    jal ra, fx_plot
    sub a0, s0, s4                              # bottom -> left edge
    add a1, s1, s2
    sub a1, a1, s4
    mv a2, s3
    jal ra, fx_plot
    sub a0, s0, s2                              # left -> top edge
    add a0, a0, s4
    sub a1, s1, s4
    mv a2, s3
    jal ra, fx_plot
    addi s4, s4, 1
    j fr_loop
fr_done:
    lw s4, 0(sp)
    lw s3, 4(sp)
    lw s2, 8(sp)
    lw s1, 12(sp)
    lw s0, 16(sp)
    lw ra, 20(sp)
    addi sp, sp, 24
    ret

fx_plot:
    # a0 = x, a1 = y, a2 = color; points off the 26x26 matrix are dropped
    li t0, 26
    bgeu a0, t0, fp_out                         # unsigned compare also drops negatives
    bgeu a1, t0, fp_out
    slli t1, a1, 6                              # y*104 = y*64 + y*32 + y*8
    slli t2, a1, 5
    add t1, t1, t2
    slli t2, a1, 3
    add t1, t1, t2
    slli t2, a0, 2
    add t1, t1, t2
    li t2, 0xf0000000
    add t1, t1, t2
    sw a2, 0(t1)
fp_out:
    ret

fx_cell_addr:
    # a0 = r, a1 = c -> a0 = top-left LED of the cell: base + 108 + r*312 + c*12
    slli t0, a0, 8
    slli t1, a0, 5
    add t0, t0, t1
    slli t1, a0, 4
    add t0, t0, t1
    slli t1, a0, 3
    add t0, t0, t1
    slli t1, a1, 3
    add t0, t0, t1
    slli t1, a1, 2
    add t0, t0, t1
    li t1, 0xf000006c
    add a0, t0, t1
    ret

fx_fill:
    # a0 = top-left LED of a cell, a1 = color: fill its 3x3 block
    sw a1, 0(a0)
    sw a1, 4(a0)
    sw a1, 8(a0)
    sw a1, 104(a0)
    sw a1, 108(a0)
    sw a1, 112(a0)
    sw a1, 208(a0)
    sw a1, 212(a0)
    sw a1, 216(a0)
    ret

fx_border:
    # a0 = color: paint the 1-LED frame around the board
    li t0, 0xf0000000                           # row 0
    li t1, 0xf0000a28                           # row 25 = base + 25*104
    li t2, 0
fxb_h:
    add t3, t0, t2
    sw a0, 0(t3)
    add t3, t1, t2
    sw a0, 0(t3)
    addi t2, t2, 4
    li t3, 104
    blt t2, t3, fxb_h
    addi t2, t0, 104
fxb_v:
    bge t2, t1, fxb_done
    sw a0, 0(t2)                                # x = 0
    sw a0, 100(t2)                              # x = 25
    addi t2, t2, 104
    j fxb_v
fxb_done:
    ret

fx_wait:
    # busy-wait fx_delay iterations so an effect frame stays visible
    la t0, fx_delay
    lw t0, 0(t0)
fw_loop:
    addi t0, t0, -1
    bgtz t0, fw_loop
    ret

fx_invalidate:
    # forget the last frame so render_led repaints every cell and the border
    la t0, led_prev
    li t1, 64
fi_loop:
    sb zero, 0(t0)
    addi t0, t0, 1
    addi t1, t1, -1
    bnez t1, fi_loop
    la t0, led_status
    li t1, -1
    sw t1, 0(t0)
    ret

# ============================================================
# CONSOLE PRINTING
# print_prompt: "Turn <n>: <enter a move> "
# print_state : 8x8 framed board + Length/Score + status line
# ============================================================
print_prompt:
    # prints "Turn <turn>: <enter a move> "
    la a0, lbl_turn_a
    li a7, 4
    ecall
    la t0, turn
    lw a0, 0(t0)
    li a7, 1                                    # print_int
    ecall
    la a0, lbl_turn_b
    li a7, 4
    ecall
    ret

print_state:
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)

    la a0, border_top
    li a7, 4
    ecall

    li s0, 0                                    # s0 = row

ps_row_loop:
    li t0, 8
    bge s0, t0, ps_bottom

    la a0, row_prefix
    li a7, 4
    ecall

    li s1, 0                                    # s1 = col

ps_col_loop:
    li t0, 8
    bge s1, t0, ps_row_end

    slli t1, s0, 3
    add t1, t1, s1
    la t2, board
    add t2, t2, t1
    lbu a0, 0(t2)
    li a7, 11                                   # print char
    ecall

    la a0, space_ch
    li a7, 4
    ecall

    addi s1, s1, 1
    j ps_col_loop

ps_row_end:
    la a0, row_suffix
    li a7, 4
    ecall
    addi s0, s0, 1
    j ps_row_loop

ps_bottom:
    la a0, border_top
    li a7, 4
    ecall

    # "Length: N"
    la a0, lbl_len
    li a7, 4
    ecall
    la t0, snake_len
    lw a0, 0(t0)
    li a7, 1
    ecall

    # ", Score: M"
    la a0, lbl_score
    li a7, 4
    ecall
    la t0, score
    lw a0, 0(t0)
    li a7, 1
    ecall

    la a0, newline
    li a7, 4
    ecall

    # dispatch on game_status
    la t0, game_status
    lw t0, 0(t0)
    beqz t0, ps_active
    li t1, 1
    beq t0, t1, ps_win
    li t1, 2
    beq t0, t1, ps_over
    j ps_done

ps_active:
    jal ra, print_prompt
    j ps_done

ps_win:
    la a0, msg_win
    li a7, 4
    ecall
    j ps_done

ps_over:
    la a0, msg_over
    li a7, 4
    ecall

ps_done:
    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

# ============================================================
# LINE-BUFFERED INPUT
# read_line_buf: ecall 63 (read up to 127 B) + null-terminate
# next_char    : skip delimiters (<=32, ',', '[', ']', '(', ')')
# read_valid_move: WASD -> 0..3, X -> EXITED, else invalid loop
# ============================================================
read_line_buf:
    # ecall 63: read up to 127 bytes into in_buf
    li a0, 0
    la a1, in_buf
    li a2, 127
    li a7, 63
    ecall

    la t2, in_ptr
    sw zero, 0(t2)                              # reset cursor
    la t0, in_buf
    bgtz a0, rlb_ok
    sb zero, 0(t0)                              # no input: null-terminate at 0
    ret

rlb_ok:
    add t1, t0, a0
    sb zero, 0(t1)                              # null-terminate after last byte
    ret

next_char:
    # skip whitespace/separators; return next char in a0
    la t0, in_buf
    la t2, in_ptr
    lw t1, 0(t2)

nch_loop:
    add t3, t0, t1
    lbu a0, 0(t3)
    beqz a0, nch_end                            # end of buffer
    addi t1, t1, 1
    li t4, 32
    ble a0, t4, nch_loop                        # skip <= space
    li t4, 44
    beq a0, t4, nch_loop                        # skip ','
    li t4, 91
    beq a0, t4, nch_loop                        # skip '['
    li t4, 93
    beq a0, t4, nch_loop                        # skip ']'
    li t4, 40
    beq a0, t4, nch_loop                        # skip '('
    li t4, 41
    beq a0, t4, nch_loop                        # skip ')'
    sw t1, 0(t2)                                # commit cursor past this char
    ret

nch_end:
    sw t1, 0(t2)
    ret

read_valid_move:
    addi sp, sp, -4
    sw ra, 0(sp)
    la t0, input_mode
    lw t0, 0(t0)
    beqz t0, rvm_loop                           # console mode
    jal ra, read_dpad                           # D-Pad mode: a0 = dir 0..3
    j rvm_done

rvm_loop:
    jal ra, read_line_buf
    blez a0, rvm_exit                           # EOF / empty read -> exit
    # accept exactly one character followed by Enter
    la t0, in_buf
    lbu a0, 0(t0)                               # the move
    lbu t1, 1(t0)                               # must be newline or null
    li t2, 32
    bgeu t1, t2, rvm_bad                        # anything after the move = invalid
    ori a0, a0, 32                              # lowercase the char

    li t1, 0
    li t0, 119                                  # 'w'
    beq a0, t0, rvm_dir
    li t1, 1
    li t0, 100                                  # 'd'
    beq a0, t0, rvm_dir
    li t1, 2
    li t0, 115                                  # 's'
    beq a0, t0, rvm_dir
    li t1, 3
    li t0, 97                                   # 'a'
    beq a0, t0, rvm_dir
    li t0, 120                                  # 'x'
    beq a0, t0, rvm_exit

rvm_bad:
    la a0, msg_invalid
    li a7, 4
    ecall
    jal ra, print_prompt
    j rvm_loop                                  # re-prompt

rvm_dir:
    mv a0, t1                                   # return dir code
    j rvm_done

rvm_exit:
    la t0, game_status
    li t1, 3
    sw t1, 0(t0)                                # mark EXITED
    li a0, -1                                   # signal exit to caller

rvm_done:
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

read_dpad:
    # D-Pad mode (menu choice 3): wait for one move from the I/O devices and
    # return its dir in a0 (0=Up 1=Right 2=Down 3=Left). A move is a D-Pad
    # button press, or flipping switch 0-3 of the Switches device either way
    # (switch n = dir n). The move letter is echoed so the console reads the
    # same as typed play.
    # A D-Pad read is 1 while the button is held (newer RIPES also latch a
    # quick tap; the web RIPES does not, so hold a button for a moment there).
    # A move fires when a button reads 1 after reading 0, so holding a button
    # does not repeat moves.
    la t0, dpad_base
    lw t0, 0(t0)                                # UP +0, DOWN +4, LEFT +8, RIGHT +12
    la t6, dpad_prev
rd_wait:
    lw t1, 0(t0)                                # bit 0 = Up
    andi t1, t1, 1
    lw t2, 12(t0)                               # bit 1 = Right
    andi t2, t2, 1
    slli t2, t2, 1
    or t1, t1, t2
    lw t2, 4(t0)                                # bit 2 = Down
    andi t2, t2, 1
    slli t2, t2, 2
    or t1, t1, t2
    lw t2, 8(t0)                                # bit 3 = Left
    andi t2, t2, 1
    slli t2, t2, 3
    or t1, t1, t2
    lw t2, 0(t6)                                # buttons that were down last read
    sw t1, 0(t6)
    not t2, t2
    and t1, t1, t2                              # buttons newly pressed
    la t3, switches_base
    lw t3, 0(t3)
    lw t3, 0(t3)
    andi t3, t3, 15                             # switches 0-3
    lw t4, 4(t6)                                # switch positions at the last read
    sw t3, 4(t6)
    xor t3, t3, t4                              # switches flipped since then
    or t1, t1, t3
    beqz t1, rd_wait
    li a1, 0                                    # lowest newly pressed bit = dir
rd_bit:
    andi t2, t1, 1
    bnez t2, rd_got
    srli t1, t1, 1
    addi a1, a1, 1
    j rd_bit
rd_got:
    la t1, move_keys
    add t1, t1, a1
    lbu a0, 0(t1)                               # 'W', 'D', 'S' or 'A'
    li a7, 11
    ecall
    la a0, newline
    li a7, 4
    ecall
    mv a0, a1
    ret

# ============================================================
# CELL OCCUPANCY HELPERS
# is_cell_occupied: linear scan of segments 0..len-1 for match
# cell_free       : bounds check [0,7] AND not occupied
# ============================================================
is_cell_occupied:
    # a0=row, a1=col; returns 1 if any segment occupies it, else 0
    la t0, snake_len
    lw t0, 0(t0)
    la t1, snake_row
    la t2, snake_col

ico_loop:
    blez t0, ico_free
    lw t3, 0(t1)
    lw t4, 0(t2)
    bne t3, a0, ico_next
    bne t4, a1, ico_next
    li a0, 1
    ret

ico_next:
    addi t1, t1, 4
    addi t2, t2, 4
    addi t0, t0, -1
    j ico_loop

ico_free:
    li a0, 0
    ret

cell_free:
    # a0=row, a1=col; returns 1 if in bounds AND unoccupied
    li t0, 8
    bgeu a0, t0, cf_no
    bgeu a1, t0, cf_no
    addi sp, sp, -4
    sw ra, 0(sp)
    jal ra, is_cell_occupied
    lw ra, 0(sp)
    addi sp, sp, 4
    xori a0, a0, 1                              # invert occupancy
    ret

cf_no:
    li a0, 0
    ret

# ============================================================
# SPAWN FOOD (deterministic scan r=0..7, c=0..7)
# first unoccupied cell becomes the new food
# ============================================================
spawn_food:
    addi sp, sp, -12
    sw ra, 8(sp)
    sw s0, 4(sp)
    sw s1, 0(sp)
    li s0, 0

sf_row:
    li t0, 8
    bge s0, t0, sf_done
    li s1, 0

sf_col:
    li t0, 8
    bge s1, t0, sf_next_row
    mv a0, s0
    mv a1, s1
    jal ra, is_cell_occupied
    beqz a0, sf_place                           # free cell found
    addi s1, s1, 1
    j sf_col

sf_next_row:
    addi s0, s0, 1
    j sf_row

sf_place:
    la t0, food_row
    sw s0, 0(t0)
    la t0, food_col
    sw s1, 0(t0)

sf_done:
    lw s1, 0(sp)
    lw s0, 4(sp)
    lw ra, 8(sp)
    addi sp, sp, 12
    ret

# ============================================================
# GROW FROM TAIL (spec 3.3)
# The new segment goes one cell past the current tail, continuing
# the line from the second-to-last segment through the tail.
# If that cell is off the board or taken:
#   tail runs horizontally -> try above the tail, then below
#   tail runs vertically   -> try right of the tail, then left
# Last resort: the cell the tail just left (always free and adjacent).
# Each candidate is checked with cell_free; length is capped at 8.
# ============================================================
grow_from_tail:
    # a0,a1 = pre-move tail coords (last-resort cell)
    la t0, snake_len
    lw t1, 0(t0)
    li t2, 8
    bge t1, t2, gft_ret                         # cap at 8

    addi sp, sp, -28
    sw ra, 24(sp)
    sw s0, 20(sp)
    sw s1, 16(sp)
    sw s2, 12(sp)
    sw s3, 8(sp)
    sw s4, 4(sp)
    sw s5, 0(sp)
    mv s0, a0                                   # s0 = pre-move tail row
    mv s1, a1                                   # s1 = pre-move tail col

    # s4,s5 = current tail T = segment len-1; P = segment len-2
    slli t2, t1, 2                              # len * 4
    la t3, snake_row
    add t3, t3, t2
    lw s4, -4(t3)                               # T row
    lw t4, -8(t3)                               # P row
    la t3, snake_col
    add t3, t3, t2
    lw s5, -4(t3)                               # T col
    lw t5, -8(t3)                               # P col

    # 1. Extend straight past the tail: T + (T - P)
    sub t4, s4, t4                              # dr
    sub t5, s5, t5                              # dc
    add s2, s4, t4
    add s3, s5, t5
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit

    # 2. Blocked: the extension row equals T's row only when the tail runs horizontally
    bne s2, s4, gft_vert

gft_horiz:
    # try above, then below the tail
    addi s2, s4, -1
    mv s3, s5
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit
    addi s2, s4, 1
    mv s3, s5
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit
    j gft_old

gft_vert:
    # try right, then left of the tail
    mv s2, s4
    addi s3, s5, 1
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit
    mv s2, s4
    addi s3, s5, -1
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit

gft_old:
    mv s2, s0                                   # 3. last resort: cell the tail just left
    mv s3, s1

gft_commit:
    # append (s2, s3) at index snake_len, then increment
    la t0, snake_len
    lw t1, 0(t0)
    slli t2, t1, 2
    la t3, snake_row
    add t3, t3, t2
    sw s2, 0(t3)
    la t3, snake_col
    add t3, t3, t2
    sw s3, 0(t3)
    addi t1, t1, 1
    sw t1, 0(t0)

    lw s5, 0(sp)
    lw s4, 4(sp)
    lw s3, 8(sp)
    lw s2, 12(sp)
    lw s1, 16(sp)
    lw s0, 20(sp)
    lw ra, 24(sp)
    addi sp, sp, 28

gft_ret:
    ret

# ============================================================
# APPLY MOVE (dispatch on requested direction)
# |new-old|==2 -> opposite: swap head<->tail, no growth
# else         -> compute head via dir_dr/dir_dc, then:
#                 bounds -> food? -> self-collision -> shift -> place
#                 food eaten -> score++, grow, then win or spawn
# ============================================================
apply_move:
    addi sp, sp, -20
    sw ra, 16(sp)
    sw s0, 12(sp)
    sw s1, 8(sp)
    sw s2, 4(sp)
    sw s3, 0(sp)
    mv s0, a0                                   # s0 = requested dir

    # check for opposite direction (|new - old| == 2)
    la t0, dir_code
    lw t1, 0(t0)
    sub t2, s0, t1
    bgez t2, am_abs
    neg t2, t2

am_abs:
    li t3, 2
    bne t2, t3, am_forward

    # opposite: reverse all segments, so the body cells stay put
    la t0, snake_len
    lw t1, 0(t0)
    addi t1, t1, -1
    slli t1, t1, 2              # right offset (tail)
    li t0, 0                    # left offset (head)
    la a1, snake_row
    la a2, snake_col
am_rev:
    bge t0, t1, am_rev_done
    add t2, a1, t0
    add t3, a1, t1
    lw t4, 0(t2)
    lw t5, 0(t3)
    sw t5, 0(t2)
    sw t4, 0(t3)
    add t2, a2, t0
    add t3, a2, t1
    lw t4, 0(t2)
    lw t5, 0(t3)
    sw t5, 0(t2)
    sw t4, 0(t3)
    addi t0, t0, 4
    addi t1, t1, -4
    j am_rev
am_rev_done:
    li s3, 0                    # no food eaten
    j am_turn
   
am_forward:
    # compute candidate head via dir_dr / dir_dc
    slli t0, s0, 2
    la t1, dir_dr
    add t1, t1, t0
    lw t1, 0(t1)
    la t2, snake_row
    lw s1, 0(t2)                                # s1 = head row
    add s1, s1, t1                              # s1 = r'
    la t1, dir_dc
    add t1, t1, t0
    lw t1, 0(t1)
    la t2, snake_col
    lw s2, 0(t2)                                # s2 = head col
    add s2, s2, t1                              # s2 = c'

    # bounds check
    li t0, 8
    bgeu s1, t0, am_over
    bgeu s2, t0, am_over

    # food check: s3 = 1 if candidate == food
    li s3, 0
    la t0, food_row
    lw t1, 0(t0)
    la t0, food_col
    lw t2, 0(t0)
    bne s1, t1, am_self
    bne s2, t2, am_self
    li s3, 1

am_self:
    # self-collision check: scan segments 1..len-1 (or 1..len if growing)
    la t0, snake_len
    lw t1, 0(t0)
    bnez s3, am_self_init
    addi t1, t1, -1                             # tail moves away if not growing

am_self_init:
    la t3, snake_row
    la t4, snake_col

am_self_loop:
    blez t1, am_commit
    lw t5, 0(t3)
    lw t6, 0(t4)
    bne t5, s1, am_self_next
    beq t6, s2, am_over                         # hit a segment -> game over

am_self_next:
    addi t3, t3, 4
    addi t4, t4, 4
    addi t1, t1, -1
    j am_self_loop

am_commit:
    # save old tail (for possible growth), then shift segments down
    la t0, snake_len
    lw t1, 0(t0)
    addi t1, t1, -1
    slli t2, t1, 2
    la t3, snake_row
    la t4, snake_col
    add t5, t3, t2
    add t6, t4, t2
    lw a0, 0(t5)                                # old tail row
    lw a1, 0(t6)                                # old tail col

am_shift:
    blez t1, am_head
    lw a2, -4(t5)
    sw a2, 0(t5)                                # row[i] = row[i-1]
    lw a2, -4(t6)
    sw a2, 0(t6)                                # col[i] = col[i-1]
    addi t5, t5, -4
    addi t6, t6, -4
    addi t1, t1, -1
    j am_shift

am_head:
    sw s1, 0(t3)                                # write new head
    sw s2, 0(t4)

am_turn:
    # update direction and turn count
    la t0, dir_code
    sw s0, 0(t0)
    la t0, turn
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    beqz s3, am_done                            # no food -> done

    # score++
    la t0, score
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    jal ra, grow_from_tail                      # a0,a1 = saved old tail

    # win if length reached 8
    la t0, snake_len
    lw t1, 0(t0)
    li t2, 8
    blt t1, t2, am_spawn

    la t0, game_status
    li t1, 1
    sw t1, 0(t0)
    j am_done

am_spawn:
    jal ra, spawn_food
    j am_done

am_over:
    la t0, hit_row                              # remember where the head crashed for the LED shockwave
    sw s1, 0(t0)
    la t0, hit_col
    sw s2, 0(t0)
    la t0, game_status
    li t1, 2
    sw t1, 0(t0)

am_done:
    lw s3, 0(sp)
    lw s2, 4(sp)
    lw s1, 8(sp)
    lw s0, 12(sp)
    lw ra, 16(sp)
    addi sp, sp, 20
    ret
