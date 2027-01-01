# MEMBERS: Jesua Alfaro, Jim Chen, Jana Rodriguez

.data
board:        .zero 64
snake_row:    .word 3, 3, 3, 0, 0, 0, 0, 0
snake_col:    .word 2, 1, 0, 0, 0, 0, 0, 0
snake_len:    .word 3
score:        .word 0
turn:         .word 0
dir_code:     .word 1
food_row:     .word 2
food_col:     .word 5
game_status:  .word 0
in_ptr:       .word 0
dir_dr:       .word -1, 0, 1, 0
dir_dc:       .word 0, 1, 0, -1
in_buf:       .zero 128

head_symbols: .string "^>v<"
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
newline:      .string "\n"

.text
.globl main

main:

init_game:
    la a0, msg_choose
    li a7, 4
    ecall

    jal ra, read_line_buf
    blez a0, exit_program
    jal ra, next_char

    li t0, 49
    beq a0, t0, init_new_game
    li t0, 50
    beq a0, t0, init_custom_state
    j init_game

init_new_game:

    la t0, snake_len
    li t1, 3
    sw t1, 0(t0)

    la t0, dir_code
    li t1, 1
    sw t1, 0(t0)

    la t0, snake_row
    li t1, 3
    sw t1, 0(t0)
    sw t1, 4(t0)
    sw t1, 8(t0)

    la t0, snake_col
    li t1, 3
    sw t1, 0(t0)
    li t1, 2
    sw t1, 4(t0)
    li t1, 1
    sw t1, 8(t0)

    jal ra, spawn_food
    j init_done

init_custom_state:

    la a0, msg_len
    li a7, 4
    ecall
    jal ra, read_line_buf
    jal ra, next_char
    addi s1, a0, -48
    la t0, snake_len
    sw s1, 0(t0)

    la a0, msg_coords
    li a7, 4
    ecall
    jal ra, read_line_buf
    li s0, 0

ics_coord_loop:
    bge s0, s1, ics_dir_read

    jal ra, next_char
    addi t0, a0, -48
    slli t2, s0, 2
    la t1, snake_row
    add t1, t1, t2
    sw t0, 0(t1)

    jal ra, next_char
    addi t0, a0, -48
    slli t2, s0, 2
    la t1, snake_col
    add t1, t1, t2
    sw t0, 0(t1)

    addi s0, s0, 1
    j ics_coord_loop

ics_dir_read:

    la a0, msg_dir
    li a7, 4
    ecall
    jal ra, read_line_buf
    jal ra, next_char
    ori a0, a0, 32

    li t1, 0
    li t0, 117
    beq a0, t0, ics_dir_set
    li t1, 1
    li t0, 114
    beq a0, t0, ics_dir_set
    li t1, 2
    li t0, 100
    beq a0, t0, ics_dir_set
    li t1, 3

ics_dir_set:
    la t0, dir_code
    sw t1, 0(t0)

    la a0, msg_food
    li a7, 4
    ecall
    jal ra, read_line_buf
    jal ra, next_char
    addi t0, a0, -48
    la t1, food_row
    sw t0, 0(t1)

    jal ra, next_char
    addi t0, a0, -48
    la t1, food_col
    sw t0, 0(t1)

init_done:

    la t0, score
    sw zero, 0(t0)
    la t0, turn
    sw zero, 0(t0)
    la t0, game_status
    sw zero, 0(t0)

main_loop:
    jal ra, render_board
    jal ra, render_led
    jal ra, print_state

    la t0, game_status
    lw t0, 0(t0)
    bnez t0, exit_program

    jal ra, read_valid_move
    bltz a0, exit_program

    jal ra, apply_move
    j main_loop

exit_program:
    li a7, 10
    ecall

render_board:
    la t0, board
    li t1, 64
    li t2, 46

rb_fill:
    sb t2, 0(t0)
    addi t0, t0, 1
    addi t1, t1, -1
    bnez t1, rb_fill

    la t0, snake_len
    lw t0, 0(t0)
    li t1, 8
    bge t0, t1, rb_body

    la t0, food_row
    lw t1, 0(t0)
    la t0, food_col
    lw t2, 0(t0)
    li t3, 8
    bgeu t1, t3, rb_body
    bgeu t2, t3, rb_body

    slli t1, t1, 3
    add t1, t1, t2
    la t0, board
    add t0, t0, t1
    li t3, 42
    sb t3, 0(t0)

rb_body:

    la t0, snake_len
    lw t1, 0(t0)
    la t3, snake_row
    la t4, snake_col
    la t5, board
    li t6, 79
    li t2, 1

rb_body_loop:
    bge t2, t1, rb_head
    slli a0, t2, 2
    add a1, t3, a0
    lw a1, 0(a1)
    add a2, t4, a0
    lw a2, 0(a2)
    slli a1, a1, 3
    add a1, a1, a2
    add a1, a1, t5
    sb t6, 0(a1)
    addi t2, t2, 1
    j rb_body_loop

rb_head:

    la t0, snake_row
    lw t1, 0(t0)
    la t0, snake_col
    lw t2, 0(t0)
    la t0, dir_code
    lw t3, 0(t0)
    la t0, head_symbols
    add t0, t0, t3
    lbu t4, 0(t0)
    slli t1, t1, 3
    add t1, t1, t2
    la t0, board
    add t0, t0, t1
    sb t4, 0(t0)
    ret

render_led:
    la t0, board
    li t1, 0xf0000000
    li t2, 64

rl_loop:
    lbu t3, 0(t0)
    li t4, 0
    li t5, 46
    beq t3, t5, rl_put
    li t4, 0xFF0000
    li t5, 42
    beq t3, t5, rl_put
    li t4, 0x00FF00
    li t5, 79
    beq t3, t5, rl_put
    li t4, 0xFFFF00

rl_put:
    sw t4, 0(t1)
    addi t0, t0, 1
    addi t1, t1, 4
    addi t2, t2, -1
    bnez t2, rl_loop
    ret

print_prompt:

    la a0, lbl_turn_a
    li a7, 4
    ecall
    la t0, turn
    lw a0, 0(t0)
    li a7, 1
    ecall
    la a0, lbl_turn_b
    li a7, 4
    ecall
    ret

print_state:
    addi sp, sp, -4
    sw ra, 0(sp)

    la a0, lbl_len
    li a7, 4
    ecall
    la t0, snake_len
    lw a0, 0(t0)
    li a7, 1
    ecall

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
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

read_line_buf:

    li a0, 0
    la a1, in_buf
    li a2, 127
    li a7, 63
    ecall

    la t2, in_ptr
    sw zero, 0(t2)
    la t0, in_buf
    bgtz a0, rlb_ok
    sb zero, 0(t0)
    ret

rlb_ok:
    add t1, t0, a0
    sb zero, 0(t1)
    ret

next_char:

    la t0, in_buf
    la t2, in_ptr
    lw t1, 0(t2)

nch_loop:
    add t3, t0, t1
    lbu a0, 0(t3)
    beqz a0, nch_end
    addi t1, t1, 1
    li t4, 32
    ble a0, t4, nch_loop
    li t4, 44
    beq a0, t4, nch_loop
    li t4, 91
    beq a0, t4, nch_loop
    li t4, 93
    beq a0, t4, nch_loop
    li t4, 40
    beq a0, t4, nch_loop
    li t4, 41
    beq a0, t4, nch_loop
    sw t1, 0(t2)
    ret

nch_end:
    sw t1, 0(t2)
    ret

read_valid_move:
    addi sp, sp, -4
    sw ra, 0(sp)
rvm_loop:
    jal ra, read_line_buf
    blez a0, rvm_exit

    la t0, in_buf
    lbu a0, 0(t0)
    lbu t1, 1(t0)
    li t2, 32
    bgeu t1, t2, rvm_bad
    ori a0, a0, 32

    li t1, 0
    li t0, 119
    beq a0, t0, rvm_dir
    li t1, 1
    li t0, 100
    beq a0, t0, rvm_dir
    li t1, 2
    li t0, 115
    beq a0, t0, rvm_dir
    li t1, 3
    li t0, 97
    beq a0, t0, rvm_dir
    li t0, 120
    beq a0, t0, rvm_exit

rvm_bad:
    la a0, msg_invalid
    li a7, 4
    ecall
    jal ra, print_prompt
    j rvm_loop

rvm_dir:
    mv a0, t1
    j rvm_done

rvm_exit:
    la t0, game_status
    li t1, 3
    sw t1, 0(t0)
    li a0, -1

rvm_done:
    lw ra, 0(sp)
    addi sp, sp, 4
    ret

is_cell_occupied:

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

    li t0, 8
    bgeu a0, t0, cf_no
    bgeu a1, t0, cf_no
    addi sp, sp, -4
    sw ra, 0(sp)
    jal ra, is_cell_occupied
    lw ra, 0(sp)
    addi sp, sp, 4
    xori a0, a0, 1
    ret

cf_no:
    li a0, 0
    ret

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
    beqz a0, sf_place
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

grow_from_tail:

    la t0, snake_len
    lw t1, 0(t0)
    li t2, 8
    bge t1, t2, gft_ret

    addi sp, sp, -28
    sw ra, 24(sp)
    sw s0, 20(sp)
    sw s1, 16(sp)
    sw s2, 12(sp)
    sw s3, 8(sp)
    sw s4, 4(sp)
    sw s5, 0(sp)
    mv s0, a0
    mv s1, a1

    slli t2, t1, 2
    la t3, snake_row
    add t3, t3, t2
    lw s4, -4(t3)
    lw t4, -8(t3)
    la t3, snake_col
    add t3, t3, t2
    lw s5, -4(t3)
    lw t5, -8(t3)

    sub t4, s4, t4
    sub t5, s5, t5
    add s2, s4, t4
    add s3, s5, t5
    mv a0, s2
    mv a1, s3
    jal ra, cell_free
    bnez a0, gft_commit

    bne s2, s4, gft_vert

gft_horiz:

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
    mv s2, s0
    mv s3, s1

gft_commit:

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

apply_move:
    addi sp, sp, -20
    sw ra, 16(sp)
    sw s0, 12(sp)
    sw s1, 8(sp)
    sw s2, 4(sp)
    sw s3, 0(sp)
    mv s0, a0

    la t0, dir_code
    lw t1, 0(t0)
    sub t2, s0, t1
    bgez t2, am_abs
    neg t2, t2

am_abs:
    li t3, 2
    bne t2, t3, am_forward

    la t0, snake_len
    lw t1, 0(t0)
    addi t1, t1, -1
    slli t1, t1, 2
    li t0, 0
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
    li s3, 0
    j am_turn

am_forward:

    slli t0, s0, 2
    la t1, dir_dr
    add t1, t1, t0
    lw t1, 0(t1)
    la t2, snake_row
    lw s1, 0(t2)
    add s1, s1, t1
    la t1, dir_dc
    add t1, t1, t0
    lw t1, 0(t1)
    la t2, snake_col
    lw s2, 0(t2)
    add s2, s2, t1

    li t0, 8
    bgeu s1, t0, am_over
    bgeu s2, t0, am_over

    li s3, 0
    la t0, food_row
    lw t1, 0(t0)
    la t0, food_col
    lw t2, 0(t0)
    bne s1, t1, am_self
    bne s2, t2, am_self
    li s3, 1

am_self:

    la t0, snake_len
    lw t1, 0(t0)
    bnez s3, am_self_init
    addi t1, t1, -1

am_self_init:
    la t3, snake_row
    la t4, snake_col

am_self_loop:
    blez t1, am_commit
    lw t5, 0(t3)
    lw t6, 0(t4)
    bne t5, s1, am_self_next
    beq t6, s2, am_over

am_self_next:
    addi t3, t3, 4
    addi t4, t4, 4
    addi t1, t1, -1
    j am_self_loop

am_commit:

    la t0, snake_len
    lw t1, 0(t0)
    addi t1, t1, -1
    slli t2, t1, 2
    la t3, snake_row
    la t4, snake_col
    add t5, t3, t2
    add t6, t4, t2
    lw a0, 0(t5)
    lw a1, 0(t6)

am_shift:
    blez t1, am_head
    lw a2, -4(t5)
    sw a2, 0(t5)
    lw a2, -4(t6)
    sw a2, 0(t6)
    addi t5, t5, -4
    addi t6, t6, -4
    addi t1, t1, -1
    j am_shift

am_head:
    sw s1, 0(t3)
    sw s2, 0(t4)

am_turn:

    la t0, dir_code
    sw s0, 0(t0)
    la t0, turn
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    beqz s3, am_done

    la t0, score
    lw t1, 0(t0)
    addi t1, t1, 1
    sw t1, 0(t0)

    jal ra, grow_from_tail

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
