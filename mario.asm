; ======================================================================
;  File name   : mario.asm
;  Name        : Ali Zeeshan
;  Roll number : 25F-0026
;
;  What it contains: PART 1 of the Super Mario Engine - the MAIN file.
;    constants (EQU), macros, entry point, main loop, timer (INT 08h) and
;    keyboard (INT 09h) interrupts, the state machine, PC speaker, palette,
;    screen flip, and the drawing basics (rectangle, pixel, sprite, text,
;    number routines) plus the data of this part.
;  Role: this is the file that is assembled. At its end it %includes
;    mario_part2.asm (gameplay) and mario_part3.asm (drawing), so all 3
;    files become one DOS .COM program.
;
;  (keep mario.asm, mario_part2.asm and mario_part3.asm in the same folder)
;
;  Procedures of this file:
;    main                 startup, hooks, game loop, clean exit
;    isr8                 TIMER interrupt (INT 08h)
;    waittick             wait for the next tick
;    isr9                 KEYBOARD interrupt (INT 09h)
;    tick                 STATE MACHINE: jump table statetab
;    stTitle              state handlers: title, play, pause, dying, life lost, win, done
;    sound                PC speaker
;    setpal               palette
;    flip                 back buffer -> screen (REP MOVSW)
;    clrscr               clear back buffer (REP STOSW)
;    fillrect             rectangle (stack parameters)
;    putpixel             pixel (stack parameters)
;    drawsprite           sprite with mirror + clipping (stack parameters)
;    putch                text: character
;    drawstr              text: string
;    putstr               number/text builders
;    putnum               number -> digits (stack push/pop)
;    putscore             32-bit score -> 6 digits
;    pal                  data: palette, variables, font buffer
;
; ======================================================================

; ======================================================================
;  SUPER MARIO ENGINE  -  EL2003 COAL semester project
;  16-bit x86 real mode, NASM, DOS .COM file, VGA mode 13h (320 x 200)
;  Only 8086 instructions are used ("cpu 8086" makes NASM check this).
;
;  BUILD :  nasm -f bin mario.asm -o mario.com
;  RUN   :  mario          (inside DOSBox 0.74-3 or later)
;  SPEED :  the game needs about 10000+ emulated cycles per ms.
;           In dosbox.conf, [cpu] set  cycles=max  (or cycles=fixed 20000)
;
;  CONTROLS : Left/Right = walk, Left Shift = run, Space = jump (hold =
;             higher), P = pause, Esc = title / exit, Up/Down/Enter = menu
;
;  THE PROGRAM IS SPLIT INTO 3 FILES (one for each team member):
;    mario.asm        PART 1 : startup, timer + keyboard interrupts, state
;                              machine, rectangle / pixel / sprite / text
;                              drawing routines   (this file, assembled)
;    mario_part2.asm  PART 2 : gameplay (map, physics, collisions, enemies,
;                              score)             (%included by mario.asm)
;    mario_part3.asm  PART 3 : all drawing of tiles, sprites, scenery, HUD
;                              and screens        (%included by mario.asm)
;
;  MEMORY : code + data are in the one .COM segment. The 64000-byte frame
;           buffer is the free 64K segment right after it (CS + 1000h).
;  TIMER  : INT 08h is hooked and the PIT is set to 30 ticks per second,
;           one game step per tick. The BIOS handler is chained 18 times
;           per second so the DOS clock stays right. Vector and rate are
;           restored on exit. The keyboard vector (INT 09h) too.
;  UNITS  :  positions and speeds are in 1/16 pixel (1 pixel = 16). A 16-bit
;           word in true 8.8 format only covers 256 pixels, but the level is
;           960 pixels wide, so 12.4 is used for positions and speeds.
;  RULES  :  every procedure keeps the registers it does not return (small
;           ones push/pop them, the others use the WRAP macro). fillrect,
;           putpixel, drawsprite, GetTile, add_score, startPop and sound
;           take their inputs through the stack. "solid" calls GetTile.
;  BONUS  :  walking animation, score pop-ups, coin pop, mushroom coming
;           out of the block, hurry blink (time < 100), PC speaker sounds.
;
;  TEAM   :  Ali Zeeshan, Tayyab Atta, Wahaaj Humayun
;           (title screen shows the first names: drawTitle, PART 3)
;
;  HOW THE RULES OF THE MANUAL MAP TO THE CODE:
;    State jump table (5.12, Module 14) : statetab + tick, drawtab + draw
;    Frame order (5.13)                 : playFrame
;    Camera rule (5.3)                  : updCam
;    Scoring / stomp chain (5.4)        : add_score, stompPts, addCoin
;    Health / death / lives (5.7, 5.8)  : hurt, die, stDying, stLife
;    Win sequence (5.11)                : stWin, drawDone
;    Level data (5.15)                  : map0 and EN table in PART 2
;; ======================================================================

; ######################################################################
; #                        PART 1 STARTS HERE                          #
; #  main program, timer + keyboard interrupts, state machine,         #
; #  drawing basics (rectangles, pixels, sprites, text, numbers)       #
; ######################################################################
        cpu     8086
        bits    16
        org     100h

; constants
SCRW    equ 320
SCRH    equ 200
TS      equ 16                  ; tile size
LW      equ 60                  ; level width  (tiles)
LH      equ 12                  ; level height (tiles)

; game states
S_TITLE equ 0
S_PLAY  equ 1
S_PAUSE equ 2
S_DYING equ 3
S_LIFE  equ 4
S_WIN   equ 5
S_DONE  equ 6
S_OVER  equ 7
S_EXIT  equ 8

; keyboard scan codes (set 1)
K_ESC   equ 01h
K_ENTER equ 1Ch
K_SPACE equ 39h
K_LSHIFT equ 2Ah
K_P     equ 19h
K_UP    equ 48h
K_DOWN  equ 50h
K_LEFT  equ 4Bh
K_RIGHT equ 4Dh

; enemy record (all words; positions/velocities in 1/16 pixel)
E_T     equ 0                   ; 0 = goomba, 1 = koopa
E_X     equ 2
E_Y     equ 4
E_VY    equ 6
E_D     equ 8                   ; direction -1 / +1
E_S     equ 10                  ; 0 walk, 1 squashed/shell, 2 sliding shell
E_TM    equ 12
E_G     equ 14                  ; on ground
E_ACT   equ 16
E_DEAD  equ 18
ESZ     equ 20
NEN     equ 6
; mushroom record
M_X     equ 0
M_Y     equ 2
M_VX    equ 4
M_VY    equ 6
M_DEAD  equ 8
M_EM    equ 10                 ; frames left of the "coming out of the block" move
MSZ     equ 12
NMUSH   equ 4

; palette indices
C_BLACK equ 0
C_SKY   equ 1
C_WHITE equ 2
C_DIRT  equ 3
C_GRASS equ 4
C_BRICK equ 5
C_QBLK  equ 6
C_USED  equ 7
C_USED2 equ 8
C_PIPE  equ 9
C_PIPEH equ 10
C_PIPED equ 11
C_STAIR equ 12
C_STAIRB equ 13
C_YELLOW equ 14
C_POLE  equ 15
C_RED   equ 16
C_SKIN  equ 17
C_BLUE  equ 18
C_SHOE  equ 19
C_GBODY equ 20
C_GFACE equ 21
C_KGREEN equ 22
C_KSHELL equ 23
C_KFEET equ 24
C_MRED  equ 25
C_MSTEM equ 26
C_GOLD  equ 27
C_HEART equ 28
C_GRAY  equ 29
C_NAVY  equ 30
C_GOVER equ 31
C_OUT   equ 32                  ; dark outline colour for sprites
C_CLOUD2 equ 33
C_BUSH  equ 34
C_BUSHD equ 35
C_DIRT2 equ 36
C_GRASS2 equ 37
C_TSHAD equ 38
C_COIN2 equ 39

; score pop-up record (4 words)
P_X     equ 0                   ; world x
P_Y     equ 2                   ; world y
P_T     equ 4                   ; frames left (0 = free)
P_V     equ 6                   ; points shown
PSZ     equ 8
NPOP    equ 6

TIMERDIV equ 39773              ; 1193182 Hz / 39773 = 30 ticks per second

; macros
%macro SAR4 1                   ; reg = reg >> 4 (arithmetic = floor(/16))
        push cx
        mov cl,4
        sar %1,cl
        pop cx
%endmacro
%macro SHL4 1                   ; reg = reg << 4
        push cx
        mov cl,4
        shl %1,cl
        pop cx
%endmacro

%macro RECT 5                   ; fill rect  x,y,w,h,colour  (absolute, via the stack)
        mov ax,%1
        push ax
        mov ax,%2
        push ax
        mov ax,%3
        push ax
        mov ax,%4
        push ax
        mov ax,%5
        push ax
        call fillrect
%endmacro
%macro RECTO 5                  ; same, but x,y are relative to the origin [ox],[oy]
        mov ax,[ox]
        add ax,%1
        push ax
        mov ax,[oy]
        add ax,%2
        push ax
        mov ax,%3
        push ax
        mov ax,%4
        push ax
        mov ax,%5
        push ax
        call fillrect
%endmacro
%macro PIXO 3                   ; one pixel  x,y (relative to [ox],[oy]), colour
        mov ax,[ox]
        add ax,%1
        push ax
        mov ax,[oy]
        add ax,%2
        push ax
        mov ax,%3
        push ax
        call putpixel
%endmacro
%macro SPR 4                    ; sprite  x, y, address, flags (1 = mirror, 2 = 16x32)
        mov ax,%1
        push ax
        mov ax,%2
        push ax
        mov ax,%3
        push ax
        mov ax,%4
        push ax
        call drawsprite
%endmacro
%macro SCORE 1                  ; add_score(points)
        mov ax,%1
        push ax
        call add_score
%endmacro
%macro WRAP 1                   ; procedure wrapper: saves AX BX CX DX SI DI, runs the
%1:     push ax                 ; body, restores them (flags / CF come back unchanged)
        push bx
        push cx
        push dx
        push si
        push di
        call %1_body
        pop di
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret
%1_body:
%endmacro
%macro SND 2                    ; sound(divisor, frames)
        mov ax,%1
        push ax
        mov ax,%2
        push ax
        call sound
%endmacro
%macro TXT 6                    ; string label,x,y,colour,scale,align(0 L / 1 C)
        mov word [tx],%2
        mov word [ty],%3
        mov word [tcol],%4
        mov word [tscale],%5
        mov word [talign],%6
        mov si,%1
        call drawstr
%endmacro
%macro TXTS 6                   ; same, but with an inline "literal"
        jmp short %%o
%%s:    db %1,0
%%o:    TXT %%s,%2,%3,%4,%5,%6
%endmacro
%macro PUTC 1                   ; append one char to the string buffer at DI
        mov byte [di],%1
        inc di
%endmacro
%macro PUTS 1                   ; append a literal string at DI
        jmp short %%o
%%s:    db %1,0
%%o:    mov si,%%s
        call putstr
%endmacro
%macro ENDS 0                   ; terminate string buffer
        mov byte [di],0
%endmacro

start:  jmp main

; ----------------------------------------------------------------------
; PROCEDURE : main
; PURPOSE   : start the game: font copy, video mode, hook INT 09h and INT 08h, run the loop, clean exit
; INPUTS    : none (entered from 'start')
; OUTPUTS   : returns to DOS
; CHANGES   : all (program end)
; ----------------------------------------------------------------------
main:
        cld
        ; copy the BIOS 8x8 font (text mode, before switching) into 'font'
        mov ax,1130h
        mov bh,3
        int 10h                 ; ES:BP -> ROM 8x8 font
        push ds
        mov ax,es
        mov ds,ax
        mov si,bp
        mov ax,cs
        mov es,ax
        mov di,font
        mov cx,512
        rep movsw
        pop ds
        ; back buffer lives in the 64K segment right after our own one
        mov ax,cs
        add ax,1000h
        mov [bbseg],ax
        ; video mode 13h + palette
        mov ax,13h
        int 10h
        call setpal
        ; hook keyboard interrupt (INT 09h)
        mov ax,3509h
        int 21h
        mov [old9],bx
        mov [old9+2],es
        mov ax,cs
        mov es,ax
        mov dx,isr9
        mov ax,2509h
        int 21h
        ; hook timer interrupt (INT 08h) and speed it up to 30 ticks / second
        mov ax,3508h
        int 21h
        mov [old8],bx
        mov [old8+2],es
        mov ax,cs
        mov es,ax
        mov dx,isr8
        mov ax,2508h
        int 21h
        cli
        mov al,36h              ; PIT channel 0, mode 3
        out 43h,al
        mov ax,TIMERDIV
        out 40h,al
        mov al,ah
        out 40h,al
        sti
        ; game init
        call resetLevel
        mov ax,[ticks]
        mov [lastt],ax
.loop:  call waittick           ; sleep until the next timer tick
        call tick               ; one logic step
        cmp word [st],S_EXIT
        je .quit
        call draw               ; render into the back buffer
        call flip               ; copy it to video memory
        jmp .loop
.quit:  in al,61h                ; speaker off
        and al,0FCh
        out 61h,al
        cli                     ; give the timer back its normal rate
        mov al,36h
        out 43h,al
        xor al,al
        out 40h,al
        out 40h,al
        sti
        push ds                 ; restore the timer vector
        mov dx,[old8]
        mov ds,[old8+2]
        mov ax,2508h
        int 21h
        pop ds
        push ds                 ; restore the keyboard vector
        mov dx,[old9]
        mov ds,[old9+2]
        mov ax,2509h
        int 21h
        pop ds
        mov ax,3
        int 10h                 ; back to text mode
        mov dx,bye
        mov ah,9
        int 21h
        mov ax,4C00h
        int 21h
