; ======================================================================
;  File name   : mario.asm
;  Name        : Ali Zeeshan
;  Roll number : 25F-0026
;
;  What it contains: PART 1 of the Super Mario Engine - ENGINE, DRAWING
;    BASICS AND SCREENS.
;    constants (EQU), macros, entry point, main loop, timer (INT 08h) and
;    keyboard (INT 09h) interrupts, the state machine and its handlers
;    (title, play, pause, done, exit), PC speaker, palette loading, screen
;    flip, the drawing basics (rectangle, pixel, sprite, text, number
;    routines), the draw dispatcher and the title / life lost / game over /
;    level complete / pause screens, plus the data of this part.
;  Role: this is the file that is assembled. At its end it %includes
;    mario2.asm (gameplay) and mario3.asm (enemies + scene), so
;    all 3 files become one DOS .COM program.
;
;  (keep mario.asm, mario2.asm and mario3.asm in the same folder)
;
;  Procedures of this file:
;    main                 startup, hooks, game loop, clean exit
;    isr8                 TIMER interrupt (INT 08h)
;    waittick             wait for the next tick
;    isr9                 KEYBOARD interrupt (INT 09h)
;    tick                 STATE MACHINE: jump table statetab
;    stTitle              state handlers: title, play, pause, done, exit
;    sound                PC speaker
;    setpal               load the palette into the VGA DAC
;    flip                 back buffer -> screen (REP MOVSW)
;    clrscr               clear back buffer (REP STOSW)
;    fillrect             rectangle (stack parameters)
;    putpixel             pixel (stack parameters)
;    drawsprite           sprite with mirror + clipping (stack parameters)
;    putch                text: character
;    drawstr              text: string
;    putstr               number/text builders
;    putnum               number -> digits (stack push/pop)
;    drawTitle            TITLE screen (TEAM NAMES are here)
;    drawLife             LIFE LOST screen
;    drawOver             GAME OVER screen
;    drawDone             LEVEL COMPLETE screen
;    drawPause            PAUSE box
;    draw                 draw dispatcher: jump table drawtab
;    bye ... font         data: variables, key tables, font buffer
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
;                              drawing routines, screens (this file)
;    mario2.asm  PART 2 : Mario, collisions, camera, blocks, score,
;                              lives, death / life lost / win states,
;                              level reset        (%included by mario.asm)
;    mario3.asm  PART 3 : enemies, shells, mushrooms, level map and
;                              enemy list, palette colours, sprite art and
;                              the drawing of the game scene + HUD
;                              (%included by mario.asm)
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
;           (title screen shows the first names: drawTitle, PART 1)
;
;  HOW THE RULES OF THE MANUAL MAP TO THE CODE:
;    State jump table (5.12, Module 14) : statetab + tick, drawtab + draw
;    Frame order (5.13)                 : playFrame
;    Camera rule (5.3)                  : updCam
;    Scoring / stomp chain (5.4)        : add_score, stompPts, addCoin
;    Health / death / lives (5.7, 5.8)  : hurt, die, stDying, stLife
;    Win sequence (5.11)                : stWin, drawDone
;    Level data (5.15)                  : map0 and EN table in PART 3
;; ======================================================================

; ######################################################################
; #                        PART 1 STARTS HERE                          #
; #  main program, timer + keyboard interrupts, state machine,         #
; #  drawing basics (rectangles, pixels, sprites, text, numbers),      #
; #  and the title / pause / life lost / game over / level screens     #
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

; screen frame (used by the title / game over / level complete screens)
%macro FRAME 6                  ; outline: x,y,w,h,thickness,colour
        RECT %1,%2,%3,%5,%6
        RECT %1,%2+%4-%5,%3,%5,%6
        RECT %1,%2,%5,%4,%6
        RECT %1+%3-%5,%2,%5,%4,%6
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

; ----------------------------------------------------------------------
; PROCEDURE : isr8
; PURPOSE   : TIMER interrupt (INT 08h): counts ticks, chains to the BIOS handler 18 times a second
; INPUTS    : hardware interrupt
; OUTPUTS   : ticks = ticks + 1
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
isr8:   push ax
        push ds
        mov ax,cs
        mov ds,ax
        inc word [ticks]
        add byte [chain],3      ; 3 of every 5 ticks go on to the BIOS handler
        cmp byte [chain],5
        jb .eoi
        sub byte [chain],5
        pop ds
        pop ax
        jmp far [cs:old8]       ; BIOS handler sends the EOI and does IRET
.eoi:   mov al,20h
        out 20h,al
        pop ds
        pop ax
        iret

; ----------------------------------------------------------------------
; PROCEDURE : waittick
; PURPOSE   : sleep (HLT) until the timer ISR has counted a new tick = game speed
; INPUTS    : ticks, lastt
; OUTPUTS   : lastt = ticks
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
waittick:                       ; wait until isr8 has counted a new tick
        push ax
        mov ax,[lastt]
.w:     hlt
        cmp ax,[ticks]
        je .w
        mov ax,[ticks]
        mov [lastt],ax
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : isr9
; PURPOSE   : KEYBOARD interrupt (INT 09h): reads port 60h, fills the key-state table keys[] and the 'just pressed' table kp[]
; INPUTS    : hardware interrupt (scan code on port 60h)
; OUTPUTS   : keys[code], kp[code]
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
isr9:   push ax
        push bx
        push ds
        mov ax,cs
        mov ds,ax
        in al,60h
        cmp al,0E0h
        jne .noext
        mov byte [ext],1
        jmp .eoi
.noext: mov ah,[ext]
        mov byte [ext],0
        or ah,ah
        jz .go
        mov bl,al               ; ignore the "fake shift" codes that
        and bl,7Fh              ; accompany extended (arrow) keys
        cmp bl,2Ah
        je .eoi
        cmp bl,36h
        je .eoi
.go:    mov bl,al
        and bl,7Fh
        xor bh,bh
        test al,80h
        jnz .brk
        cmp byte [keys+bx],0
        jne .set
        mov byte [kp+bx],1      ; edge: newly pressed
.set:   mov byte [keys+bx],1
        jmp .eoi
.brk:   mov byte [keys+bx],0
.eoi:   mov al,20h
        out 20h,al
        pop ds
        pop bx
        pop ax
        iret

; ----------------------------------------------------------------------
; PROCEDURE : tick
; PURPOSE   : one game step = the STATE MACHINE: calls the handler found in the jump table statetab[state*2]
; INPUTS    : st = state number
; OUTPUTS   : whatever the state handler changes
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP tick
        inc word [fc]
        mov bx,[st]
        shl bx,1
        call [statetab+bx]      ; JUMP TABLE: one handler per state number
        cmp word [sndt],0       ; sound timer: switch the speaker off at 0
        je .ns
        dec word [sndt]
        jnz .ns
        in al,61h
        and al,0FCh
        out 61h,al
.ns:    push es                 ; kp[] = 0 (key "just pressed" flags live one tick)
        mov ax,cs
        mov es,ax
        mov di,kp
        mov cx,128
        xor al,al
        rep stosb
        pop es
        ret

; handler order = state numbers S_TITLE .. S_EXIT (see the EQUs at the top)
statetab: dw stTitle, stPlay, stPause, stDying, stLife, stWin, stDone, stDone, stExit

; ----------------------------------------------------------------------
; PROCEDURE : stTitle
; PURPOSE   : state TITLE: Up/Down move the highlight, Enter starts or exits, Esc exits
; INPUTS    : kp[] keys, sel
; OUTPUTS   : st, sel
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stTitle
        ; Up/Down move the highlight, Enter selects, Esc exits
        mov al,[kp+K_UP]
        or al,[kp+K_DOWN]
        jz .t1
        xor word [sel],1
.t1:    cmp byte [kp+K_ENTER],0
        je .t3
        cmp word [sel],0
        jne .t2
        call newGame
        mov word [st],S_PLAY
        jmp short .t3
.t2:    mov word [st],S_EXIT
.t3:    cmp byte [kp+K_ESC],0
        je .r
        mov word [st],S_EXIT
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stPlay
; PURPOSE   : state PLAYING: P pauses, Esc goes to the title, else runs one frame (playFrame)
; INPUTS    : kp[] keys
; OUTPUTS   : st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stPlay
        cmp byte [kp+K_P],0     ; P = pause, Esc = title, otherwise one game frame
        je .p1
        mov word [st],S_PAUSE
        ret
.p1:    cmp byte [kp+K_ESC],0
        je .p2
        mov word [st],S_TITLE
        ret
.p2:    call playFrame
        ret

; ----------------------------------------------------------------------
; PROCEDURE : stPause
; PURPOSE   : state PAUSED: P resumes, Esc goes to the title; game is frozen
; INPUTS    : kp[] keys
; OUTPUTS   : st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stPause
        ; P = resume, Esc = title; everything else frozen
        cmp byte [kp+K_P],0
        je .q1
        mov word [st],S_PLAY
        ret
.q1:    cmp byte [kp+K_ESC],0
        je .r
        mov word [st],S_TITLE
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stDone
; PURPOSE   : states LEVEL COMPLETE and GAME OVER: Enter goes back to the title
; INPUTS    : kp[K_ENTER]
; OUTPUTS   : st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stDone
        cmp byte [kp+K_ENTER],0 ; LEVEL COMPLETE and GAME OVER: Enter = back to title
        je .r
        mov word [st],S_TITLE
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stExit
; PURPOSE   : state EXIT: nothing to do, main loop sees it and leaves
; INPUTS    : none
; OUTPUTS   : none
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
stExit: ret                     ; main loop sees S_EXIT and leaves

; ----------------------------------------------------------------------
; PROCEDURE : sound
; PURPOSE   : play a PC speaker tone (PIT channel 2); tick switches it off later
; INPUTS    : stack: divisor, frames
; OUTPUTS   : sndt
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
sound:  push bp
        mov bp,sp
        push ax
        mov al,0B6h
        out 43h,al
        mov ax,[bp+6]
        out 42h,al
        mov al,ah
        out 42h,al
        in al,61h
        or al,3
        out 61h,al
        mov ax,[bp+4]
        mov [sndt],ax
        pop ax
        pop bp
        ret 4

; ----------------------------------------------------------------------
; PROCEDURE : setpal
; PURPOSE   : load the 40 game colours into the VGA DAC
; INPUTS    : palette table 'pal'
; OUTPUTS   : VGA palette
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP setpal
        mov dx,3C8h
        xor al,al
        out dx,al
        inc dx
        mov si,pal
        mov cx,40*3
.l:     mov al,[si]
        out dx,al
        inc si
        loop .l
        ret

; ----------------------------------------------------------------------
; PROCEDURE : flip
; PURPOSE   : copy the back buffer to video memory with one REP MOVSW
; INPUTS    : bbseg
; OUTPUTS   : screen = back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
flip:   push ds                 ; back buffer -> VGA memory
        push es
        push si
        push di
        push cx
        mov ax,[bbseg]
        mov ds,ax
        mov ax,0A000h
        mov es,ax
        xor si,si
        xor di,di
        mov cx,32000
        rep movsw
        pop cx
        pop di
        pop si
        pop es
        pop ds
        ret

; ----------------------------------------------------------------------
; PROCEDURE : clrscr
; PURPOSE   : fill the whole back buffer with one colour (REP STOSW)
; INPUTS    : AL = colour, ES = back buffer
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
clrscr: push ax                 ; AL = colour, fills back buffer (ES)
        push cx
        push di
        mov ah,al
        xor di,di
        mov cx,32000
        rep stosw
        pop di
        pop cx
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : fillrect
; PURPOSE   : fill a clipped rectangle in the back buffer
; INPUTS    : stack: x, y, w, h, colour (pushed in this order)
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
fillrect:
        push bp
        mov bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        mov ax,[bp+12]
        mov bx,[bp+10]
        mov cx,[bp+8]
        mov dx,[bp+6]
        cmp ax,0
        jge .x1
        add cx,ax
        xor ax,ax
.x1:    mov di,ax
        add di,cx
        cmp di,SCRW
        jle .x2
        mov cx,SCRW
        sub cx,ax
.x2:    cmp cx,0
        jg .farj855        ; long jump: skip the jmp
        jmp .done
.farj855:
        cmp bx,0
        jge .y1
        add dx,bx
        xor bx,bx
.y1:    mov di,bx
        add di,dx
        cmp di,SCRH
        jle .y2
        mov dx,SCRH
        sub dx,bx
.y2:    cmp dx,0
        jle .done
        mov si,bx               ; offset = y*320 + x
        push cx
        mov cl,8
        shl si,cl
        mov cl,6
        shl bx,cl
        pop cx
        add si,bx
        add si,ax
        mov di,si
        mov al,[bp+4]
.row:   push di
        push cx
        rep stosb
        pop cx
        pop di
        add di,SCRW
        dec dx
        jnz .row
.done:  pop di
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        pop bp
        ret 10

; ----------------------------------------------------------------------
; PROCEDURE : putpixel
; PURPOSE   : draw one clipped pixel in the back buffer
; INPUTS    : stack: x, y, colour
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
putpixel:
        push bp
        mov bp,sp
        push ax
        push bx
        push cx
        push di
        mov ax,[bp+6]
        cmp ax,SCRH
        jae .out                ; unsigned compare also rejects negatives
        mov bx,[bp+8]
        cmp bx,SCRW
        jae .out
        mov di,ax               ; offset = y*320 + x = y*64 + y*256 + x
        mov cl,6
        shl di,cl
        mov cl,8
        shl ax,cl
        add di,ax
        add di,bx
        mov al,[bp+4]
        mov [es:di],al
.out:   pop di
        pop cx
        pop bx
        pop ax
        pop bp
        ret 6

; ----------------------------------------------------------------------
; PROCEDURE : drawsprite
; PURPOSE   : draw a 16x16 or 16x32 sprite, colour 0 transparent, optional mirror, clipped on all sides
; INPUTS    : stack: x, y, address, flags (bit0 mirror, bit1 tall)
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
drawsprite:
        push bp
        mov bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        mov ax,[bp+8]
        mov [sprrow],ax         ; screen y of the current row
        mov ax,[bp+6]
        mov [sprsrc],ax         ; start of the current source row
        mov word [sprcnt],16    ; rows to draw
        test word [bp+4],2
        jz .step
        mov word [sprcnt],32
.step:  mov dx,1                ; source step: +1 normal, -1 mirrored
        test word [bp+4],1
        jz .rows
        mov dx,-1
.rows:  mov ax,[sprrow]
        cmp ax,SCRH
        jae .next               ; row is off the screen
        mov di,ax               ; di = y*320 + x
        mov cl,6
        shl di,cl
        mov cl,8
        shl ax,cl
        add di,ax
        add di,[bp+10]
        mov bx,[bp+10]          ; bx = screen x of the pixel
        mov si,[sprsrc]
        test word [bp+4],1
        jz .go
        add si,15               ; mirrored: start at the right end
.go:    mov cx,16
.col:   mov al,[si]
        add si,dx
        or al,al
        jz .skip                ; transparent
        cmp bx,SCRW
        jae .skip               ; off the left or right edge
        mov [es:di],al
.skip:  inc di
        inc bx
        loop .col
.next:  add word [sprsrc],16
        inc word [sprrow]
        dec word [sprcnt]
        jz .farj989        ; long jump: skip the jmp
        jmp .rows
.farj989:
        pop di
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        pop bp
        ret 8

; ----------------------------------------------------------------------
; PROCEDURE : putch
; PURPOSE   : draw one 8x8 font character at (tx,ty), scaled by tscale
; INPUTS    : AL = character, tx, ty, tcol, tscale
; OUTPUTS   : back buffer, tx advanced
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
putch:  push ax
        push bx
        push cx
        push dx
        push si
        push di
        xor ah,ah
        mov cl,3
        shl ax,cl
        add ax,font
        mov [fptr],ax
        cmp word [tscale],1
        je .farj1018        ; long jump: skip the jmp
        jmp .slow
.farj1018:
        mov ax,[ty]             ; fast path: 8x8 text fully on screen
        cmp ax,0
        jge .farj1021        ; long jump: skip the jmp
        jmp .slow
.farj1021:
        cmp ax,SCRH-8
        jle .farj1023        ; long jump: skip the jmp
        jmp .slow
.farj1023:
        mov bx,[tx]
        cmp bx,0
        jge .farj1026        ; long jump: skip the jmp
        jmp .slow
.farj1026:
        cmp bx,SCRW-8
        jg .slow
        mov di,ax               ; di = ty*320 + tx
        mov cl,6
        shl di,cl
        mov cl,8
        shl ax,cl
        add di,ax
        add di,bx
        mov si,[fptr]
        mov dl,[tcol]
        mov ch,8                ; 8 rows
.frow:  mov al,[si]
        mov bx,di
        mov cl,8                ; 8 columns
.fcol:  shl al,1
        jnc .fno
        mov [es:bx],dl
.fno:   inc bx
        dec cl
        jnz .fcol
        inc si
        add di,SCRW
        dec ch
        jnz .frow
        add word [tx],8
        jmp .end
.slow:  mov word [prow],0       ; scaled text: one rectangle per font pixel
.row:   mov si,[fptr]
        add si,[prow]
        mov al,[si]
        mov [pbits],al
        mov word [pcol],0
.col:   test byte [pbits],80h
        jz .skip
        mov ax,[pcol]
        mul word [tscale]
        add ax,[tx]
        push ax                 ; x
        mov ax,[prow]
        mul word [tscale]
        add ax,[ty]
        push ax                 ; y
        push word [tscale]      ; w
        push word [tscale]      ; h
        push word [tcol]        ; colour
        call fillrect
.skip:  shl byte [pbits],1
        inc word [pcol]
        cmp word [pcol],8
        jae .farj1077        ; long jump: skip the jmp
        jmp .col
.farj1077:
        inc word [prow]
        cmp word [prow],8
        jae .farj1080        ; long jump: skip the jmp
        jmp .row
.farj1080:
        mov ax,[tscale]
        mov cl,3
        shl ax,cl
        add [tx],ax
.end:   pop di
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawstr
; PURPOSE   : draw a zero-terminated string with putch (talign 1 = centred)
; INPUTS    : SI = string, tx, ty, tcol, tscale, talign
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
drawstr:
        push ax
        push bx
        push cx
        push dx
        push si
        cmp word [talign],0
        je .go
        mov bx,si
        xor cx,cx
.cnt:   cmp byte [bx],0
        je .cd
        inc bx
        inc cx
        jmp .cnt
.cd:    mov ax,cx
        mov cl,3
        shl ax,cl
        mul word [tscale]
        shr ax,1
        sub [tx],ax
.go:    mov al,[si]
        or al,al
        jz .end
        call putch
        inc si
        jmp .go
.end:   pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : putstr
; PURPOSE   : copy a zero-terminated literal into a text buffer
; INPUTS    : SI = literal, DI = buffer position
; OUTPUTS   : DI advanced past the text
; CHANGES   : DI only
; ----------------------------------------------------------------------
putstr: push ax                 ; SI = literal
        push si
.l:     mov al,[si]
        or al,al
        jz .e
        mov [di],al
        inc si
        inc di
        jmp .l
.e:     pop si
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : putnum
; PURPOSE   : number to decimal text: repeated division by 10, remainders pushed on the stack and popped in reverse
; INPUTS    : AX = value, CX = digits, DL = fill char for leading zeros, DI = buffer
; OUTPUTS   : text at DI, DI advanced by CX
; CHANGES   : DI only
; ----------------------------------------------------------------------
putnum: push ax
        push bx
        push cx
        push dx
        push si
        mov [pnfill],dl
        mov [pndig],cx
        mov si,10
.div:   xor dx,dx               ; repeated division by 10: push each remainder
        div si
        push dx
        loop .div
        mov cx,[pndig]          ; pop them back: most significant digit first
        mov byte [pnlead],1
.pp:    pop dx
        add dl,'0'
        cmp cx,1
        je .out                 ; the last digit is always written
        cmp byte [pnlead],0
        je .out
        cmp dl,'0'
        jne .nz
        mov dl,[pnfill]         ; leading zero -> fill character
        jmp short .out
.nz:    mov byte [pnlead],0
.out:   mov [di],dl
        inc di
        loop .pp
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : putnuma
; PURPOSE   : like putnum with as many digits as needed
; INPUTS    : AX = value, DI = buffer
; OUTPUTS   : text at DI, DI advanced
; CHANGES   : DI only
; ----------------------------------------------------------------------
putnuma:                        ; AX = value, as many digits as needed
        push bx
        push cx
        push dx
        push ax
        mov bx,10
        mov cx,1
.l:     cmp ax,10
        jb .d
        xor dx,dx
        div bx
        inc cx
        jmp .l
.d:     pop ax
        mov dl,'0'
        call putnum
        pop dx
        pop cx
        pop bx
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawTitle
; PURPOSE   : draw the TITLE screen (names of the team are here)
; INPUTS    : sel
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawTitle
        mov al,C_SKY
        call clrscr
        mov word [tt],2                 ; brick frame
        mov word [scc],0
.t1:    mov ax,[scc]
        SHL4 ax
        mov [ox],ax
        mov word [oy],0
        call drawtile
        mov word [oy],184
        call drawtile
        inc word [scc]
        cmp word [scc],20
        jl .t1
        mov word [srr],1
.t2:    mov ax,[srr]
        SHL4 ax
        mov [oy],ax
        mov word [ox],0
        call drawtile
        mov word [ox],304
        call drawtile
        inc word [srr]
        cmp word [srr],12
        jl .t2
        mov word [scc],1                ; ground strip
.t3:    mov ax,[scc]
        SHL4 ax
        mov [ox],ax
        mov word [oy],160
        mov word [tt],1
        call drawtile
        RECTO 0,16,16,8,C_DIRT
        inc word [scc]
        cmp word [scc],19
        jge .farj3253        ; long jump: skip the jmp
        jmp .t3
.farj3253:
        TXTS "SUPER MARIO",163,37,C_TSHAD,3,1
        TXTS "SUPER MARIO",162,36,C_GOLD,3,1
        TXTS "SUPER MARIO",160,34,C_RED,3,1
        TXTS "E N G I N E",160,64,C_WHITE,1,1
        RECT 90,90,140,50,C_WHITE
        RECT 92,92,136,46,C_BLACK
        cmp word [sel],0
        jne .m0
        TXTS "> START GAME",105,100,C_GOLD,1,0
        jmp       .m1
.m0:    TXTS "  START GAME",105,100,C_WHITE,1,0
.m1:    cmp word [sel],1
        jne .m2
        TXTS "> EXIT",105,120,C_GOLD,1,0
        jmp short .m3
.m2:    TXTS "  EXIT",105,120,C_WHITE,1,0
.m3:    TXTS "Group #00 | Ali, Tayyab, Wahaaj",160,166,C_WHITE,1,1
        mov word [ox],40                ; decoration: Mario + goomba
        mov word [oy],144
        mov word [dmh],16
        mov word [dmf],1
        mov word [dmp],0
        call drawmario
        mov word [ox],260
        mov word [oy],144
        mov di,tmpE
        call drawenemy
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawLife
; PURPOSE   : draw the LIFE LOST screen (world, Mario icon, lives left)
; INPUTS    : lives
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawLife
        mov al,C_BLACK
        call clrscr
        TXTS "WORLD 1-1",160,60,C_WHITE,2,1
        mov word [ox],120
        mov word [oy],100
        mov word [dmh],16
        mov word [dmf],1
        mov word [dmp],0
        call drawmario
        mov di,sbuf
        PUTS "x "
        mov ax,[lives]
        call putnuma
        ENDS
        TXT sbuf,160,104,C_WHITE,2,0
        TXTS "LIVES LEFT",160,140,C_GOLD,1,1
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawOver
; PURPOSE   : draw the GAME OVER screen
; INPUTS    : score, coins, time
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawOver
        mov al,C_BLACK
        call clrscr
        FRAME 29,29,262,142,2,C_RED
        TXTS "GAME OVER",160,62,C_GOVER,2,1
        mov di,sbuf
        PUTS "Final Score: "
        mov ax,[score]
        mov dx,[score+2]
        call putscore
        ENDS
        TXT sbuf,160,102,C_WHITE,1,1
        mov di,sbuf
        PUTS "Coins: "
        mov ax,[coins]
        call putnuma
        PUTS "     Time: "
        mov ax,[time]
        mov cx,3
        mov dl,'0'
        call putnum
        ENDS
        TXT sbuf,160,122,C_GOLD,1,1
        TXTS "Press ENTER for the title",160,146,C_PIPEH,1,1
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawDone
; PURPOSE   : draw the LEVEL COMPLETE screen with the time bonus
; INPUTS    : pre, coins, time, bonus, score
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawDone
        mov al,C_NAVY
        call clrscr
        FRAME 23,23,274,154,3,C_GOLD
        TXTS "LEVEL COMPLETE!",160,40,C_GOLD,2,1
        TXTS "SCORE",56,74,C_WHITE,1,0
        mov di,sbuf
        mov ax,[pre]
        mov dx,[pre+2]
        call putscore
        ENDS
        TXT sbuf,152,74,C_WHITE,1,0
        TXTS "COINS",56,90,C_WHITE,1,0
        mov di,sbuf
        PUTS "x "
        mov ax,[coins]
        call putnuma
        ENDS
        TXT sbuf,152,90,C_WHITE,1,0
        TXTS "TIME LEFT",56,106,C_WHITE,1,0
        mov di,sbuf
        mov ax,[time]
        call putnuma
        PUTS "  x 50 = "
        mov ax,[bonus]
        call putnuma
        ENDS
        TXT sbuf,152,106,C_WHITE,1,0
        TXTS "TIME BONUS",56,122,C_WHITE,1,0
        mov di,sbuf
        PUTS "+ "
        mov ax,[bonus]
        call putnuma
        ENDS
        TXT sbuf,152,122,C_WHITE,1,0
        TXTS "FINAL SCORE",56,138,C_WHITE,1,0
        mov di,sbuf
        mov ax,[score]
        mov dx,[score+2]
        call putscore
        ENDS
        TXT sbuf,152,138,C_GOLD,1,0
        TXTS "Press ENTER to continue",160,160,C_PIPEH,1,1
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawPause
; PURPOSE   : draw the PAUSED box
; INPUTS    : none
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawPause
        RECT 90,76,140,48,C_WHITE
        RECT 92,78,136,44,C_BLACK
        TXTS "P A U S E D",160,86,C_GOLD,1,1
        TXTS "P to resume",160,108,C_WHITE,1,1
        ret

; ----------------------------------------------------------------------
; PROCEDURE : draw
; PURPOSE   : draw dispatcher: calls the draw routine found in the jump table drawtab[state*2]
; INPUTS    : st
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP draw
        mov ax,[bbseg]
        mov es,ax
        mov bx,[st]
        shl bx,1
        call [drawtab+bx]       ; JUMP TABLE indexed by the state number
        mov ax,cs
        mov es,ax
        ret

drawtab: dw drawTitle, drawscene, drawPausedScene, drawscene, drawLife
         dw drawscene, drawDone, drawOver, drawNothing

; ----------------------------------------------------------------------
; PROCEDURE : drawPausedScene
; PURPOSE   : PAUSED state picture: the frozen game plus the PAUSED box
; INPUTS    : none
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawPausedScene
        ; the frozen game picture with the PAUSED box on it
        call drawscene
        call drawPause
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawNothing
; PURPOSE   : EXIT state: nothing to draw
; INPUTS    : none
; OUTPUTS   : none
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
drawNothing:
        ret

; DATA  (part 1)
bye:    db 'Program ended - thanks for playing!',13,10,'$'

; timer / sprite scratch
old8:   dw 0,0
ticks:  dw 0
lastt:  dw 0
chain:  db 0
sprrow: dw 0
sprsrc: dw 0
sprcnt: dw 0
; input
keys:   times 128 db 0
kp:     times 128 db 0
ext:    db 0
old9:   dw 0,0
; engine state
bbseg:  dw 0
st:     dw S_TITLE
sel:    dw 0
fc:     dw 0
; graphics scratch
tx:     dw 0
ty:     dw 0
tcol:   dw 0
tscale: dw 1
talign: dw 0
fptr:   dw 0
prow:   dw 0
pcol:   dw 0
pbits:  db 0
pnfill: db 0
pndig:  dw 0
pnlead: db 0
sndt:   dw 0                   ; frames left of the current sound
sbuf:   times 48 db 0
font:   times 1024 db 0

; ######################################################################
; #  PART 2 and PART 3 are in their own files; they are pasted here by #
; #  the assembler, in the same order as in the original single file.  #
; ######################################################################
%include "mario2.asm"
%include "mario3.asm"
