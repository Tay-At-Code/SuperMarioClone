; ======================================================================
;  File name   : mario2.asm
;  Name        : Tayyab Atta
;  Roll number : 25F-0003
;
;  What it contains: PART 2 of the Super Mario Engine - MARIO, COLLISION,
;    SCORE AND GAME FLOW.
;    score / lives / coins, pop-ups, stomp chain, NewGame / ResetLevel,
;    GetTile, collision boxes, Mario physics, camera, block hits, death and
;    hurt rules, the DYING / LIFE LOST / WIN states, the 32-bit score to
;    digits routine, and playFrame (one game frame), plus the variables.
;  Role: the game logic. It is NOT assembled on its own: mario.asm
;    %includes it. It uses the constants, macros, drawing and sound
;    routines of mario.asm and calls the enemy and mushroom code of
;    mario3.asm from playFrame.
;
;  Procedures of this file:
;    PART 2 STARTS HERE   level constants, variables
;    add_score            AddScore (32-bit ADD/ADC)
;    startPop             floating pop-ups
;    addlife              lives
;    addCoin              coins (100 coins = 1 life)
;    stompPts             stomp chain points
;    newGame              NewGame
;    resetLevel           ResetLevel (REP MOVSW)
;    GetTile              GetTile(px,py)
;    solid                is this pixel solid? (calls GetTile)
;    boxHit               box against solid tiles
;    ovl                  rectangle overlap
;    setHB, mbox          Mario hit box, Mario box against tiles
;    die_hit, die_pit     death from enemy / clock, death in a pit
;    die, hurt            start DYING, Super -> Small / Small dies
;    trigger              block hits: brick, ? coin, ? mushroom
;    updMario             Mario physics and tile collision
;    snapfloor            feet exactly on top of the tile
;    updCam               camera
;    updPop               pop-up timers
;    playFrame            one PLAYING frame (Section 5.13 order)
;    putscore             32-bit score -> 6 digits
;    stDying              state: death fall, then life lost / game over
;    stLife               state: LIFE LOST card, then restart level
;    stWin                state: flag pole, castle walk, time bonus
;    PTS ... map          data: stomp table, variables, working map
;
; ======================================================================

; ######################################################################
; #                        PART 2 STARTS HERE                          #
; #  gameplay: score, collisions, Mario, blocks, camera, game flow     #
; ######################################################################
;  (gameplay)
; Score, lives, collisions, Mario movement, camera,
; block hits, death and win states, one frame of play.
;
; Fixed point: all positions and speeds are in 1/16 pixel
; (so 1 pixel = 16, 0.5 = 8, 0.25 = 4).
; Gravity = 4, jump = -88, max fall speed = 64

; ----------------------------------------------------------------------
; PROCEDURE : add_score
; PURPOSE   : AddScore: add points to the 32-bit score (ADD/ADC, clamp 999999) and start a pop-up
; INPUTS    : stack: points
; OUTPUTS   : score, score+2, pops
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
add_score:
        push bp
        mov bp,sp
        push ax
        push bx
        push cx
        mov ax,[bp+4]
        add [score],ax
        adc word [score+2],0
        cmp word [score+2],0Fh  ; 999999 = 000F423Fh
        jb .ok
        ja .cl
        cmp word [score],423Fh
        jbe .ok
.cl:    mov word [score+2],0Fh
        mov word [score],423Fh
.ok:    mov ax,[mx]             ; floating number above Mario's head
        SAR4 ax
        push ax
        mov ax,[my]
        SAR4 ax
        sub ax,10
        push ax
        push word [bp+4]
        call startPop
        pop cx
        pop bx
        pop ax
        pop bp
        ret 2

; ----------------------------------------------------------------------
; PROCEDURE : startPop
; PURPOSE   : start a floating pop-up (value 0 = coin sprite, else a number)
; INPUTS    : stack: world x, world y, value
; OUTPUTS   : pops table
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
startPop:
        push bp
        mov bp,sp
        push ax
        push bx
        push cx
        mov bx,pops
        mov cx,NPOP
.f:     cmp word [bx+P_T],0
        jle .use
        add bx,PSZ
        loop .f
        jmp short .done
.use:   mov ax,[bp+8]
        mov [bx+P_X],ax
        mov ax,[bp+6]
        mov [bx+P_Y],ax
        mov word [bx+P_T],40
        mov ax,[bp+4]
        mov [bx+P_V],ax
.done:  pop cx
        pop bx
        pop ax
        pop bp
        ret 6

; ----------------------------------------------------------------------
; PROCEDURE : addlife
; PURPOSE   : lives = min(99, lives + 1)
; INPUTS    : lives
; OUTPUTS   : lives
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP addlife
        ; lives = min(99, lives+1)
        cmp word [lives],99
        jge .r
        inc word [lives]
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : addCoin
; PURPOSE   : coins + 1; at 100 coins the counter returns to 0 and Mario gets a life
; INPUTS    : coins
; OUTPUTS   : coins, lives
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP addCoin
        ; 100 coins = extra life
        SND 905,6
        inc word [coins]
        cmp word [coins],100
        jl .r
        mov word [coins],0
        call addlife
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stompPts
; PURPOSE   : stomp chain: next score of the table 100..8000, from the 11th stomp a 1-UP
; INPUTS    : mchain
; OUTPUTS   : mchain, score, lives
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stompPts
        ; 100,200,400,500,800,1000,2000,4000,5000,8000, then 1UP
        SND 1989,5
        inc word [mchain]
        mov ax,[mchain]
        cmp ax,11
        jl .p
        call addlife
        ret
.p:     dec ax
        shl ax,1
        mov bx,ax
        push word [PTS+bx]
        call add_score
        ret

; ----------------------------------------------------------------------
; PROCEDURE : newGame
; PURPOSE   : start a new game: score 0, coins 0, lives 3, then ResetLevel
; INPUTS    : none
; OUTPUTS   : score, coins, lives + everything of resetLevel
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP newGame
        mov word [score],0
        mov word [score+2],0
        mov word [coins],0
        mov word [lives],3
        ; fall into resetLevel
; ----------------------------------------------------------------------
; PROCEDURE : resetLevel
; PURPOSE   : ResetLevel: copy the original map back (REP MOVSW), reset enemies, mushrooms, pop-ups, clock, camera and Mario
; INPUTS    : map0, EN table
; OUTPUTS   : map, ens, mush, pops, cam, time, Mario variables
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP resetLevel
        mov si,map0             ; map = copy of map0
        mov di,map
        mov cx,LW*LH/2
        rep movsw
        mov bx,mush             ; no mushrooms
        mov cx,NMUSH
.m:     mov word [bx+M_DEAD],1
        add bx,MSZ
        loop .m
        mov bx,pops             ; no score pop-ups
        mov cx,NPOP
.p:     mov word [bx+P_T],0
        add bx,PSZ
        loop .p
        mov word [cam],0
        mov word [time],300
        mov word [tk],0
        mov si,EN               ; enemies
        mov bx,ens
        mov cx,NEN
.e:     mov ax,[si]
        mov [bx+E_T],ax
        mov ax,[si+2]           ; column -> x = col*16 px = col*256 /16
        mov ah,al
        xor al,al
        mov [bx+E_X],ax
        mov word [bx+E_Y],2304  ; y = 144 px
        mov word [bx+E_VY],0
        mov word [bx+E_D],-1
        mov word [bx+E_S],0
        mov word [bx+E_TM],0
        mov word [bx+E_G],0
        mov word [bx+E_ACT],0
        mov word [bx+E_DEAD],0
        add si,4
        add bx,ESZ
        loop .e
        mov word [mx],512       ; Mario: x=32 y=144
        mov word [my],2304
        mov word [mvx],0
        mov word [mvy],0
        mov word [mh],16
        mov word [mhp],1
        mov word [mf],1
        mov word [mg],1
        mov word [mpb],2560
        mov word [minv],0
        mov word [mchain],0
        ret

; ----------------------------------------------------------------------
; PROCEDURE : GetTile
; PURPOSE   : GetTile(px, py): pixel position to tile code of the working map (outside left/right = wall 1, above/below = sky 0)
; INPUTS    : stack: pixel x, pixel y
; OUTPUTS   : AX = tile code
; CHANGES   : AX only
; ----------------------------------------------------------------------
GetTile:
        push bp
        mov bp,sp
        push bx
        push cx
        push dx
        push si
        mov ax,[bp+6]           ; pixel x -> tile column
        SAR4 ax
        mov bx,[bp+4]           ; pixel y -> tile row
        SAR4 bx
        cmp ax,0
        jl .wall
        cmp ax,LW
        jge .wall
        cmp bx,0
        jl .sky
        cmp bx,LH
        jge .sky
        mov si,ax               ; index = row * LW + column
        mov ax,bx
        mov dx,LW
        mul dx
        add ax,si
        mov si,ax
        mov al,[map+si]
        xor ah,ah
        jmp short .out
.wall:  mov ax,1                ; left / right of the level = solid wall
        jmp short .out
.sky:   xor ax,ax               ; above / below the map = empty
.out:   pop si
        pop dx
        pop cx
        pop bx
        pop bp
        ret 4

; ----------------------------------------------------------------------
; PROCEDURE : solid
; PURPOSE   : is the tile at this pixel solid (codes 1..10)? uses GetTile
; INPUTS    : AX = pixel x, BX = pixel y
; OUTPUTS   : CF = 1 solid, CF = 0 empty
; CHANGES   : flags only
; ----------------------------------------------------------------------
WRAP solid
        push ax                 ; GetTile(x, y) then the "is it solid?" test
        push bx
        call GetTile
        cmp al,1
        jb .no
        cmp al,10
        ja .no
        stc
        ret
.no:    clc
        ret

; ----------------------------------------------------------------------
; PROCEDURE : boxHit
; PURPOSE   : does a box 12 px wide and bhh px high at (bhx,bhy) touch a solid tile?
; INPUTS    : bhx, bhy, bhh
; OUTPUTS   : CF = 1 touches
; CHANGES   : flags only
; ----------------------------------------------------------------------
WRAP boxHit
        mov ax,[bhy]
        mov [bhyy],ax
.l:     mov dx,[bhy]
        add dx,[bhh]
        cmp [bhyy],dx
        jge .last
        mov ax,[bhx]
        mov bx,[bhyy]
        call solid
        jc .yes
        mov ax,[bhx]
        add ax,11
        mov bx,[bhyy]
        call solid
        jc .yes
        add word [bhyy],16
        jmp .l
.last:  mov bx,[bhy]
        add bx,[bhh]
        dec bx
        mov ax,[bhx]
        call solid
        jc .yes
        mov ax,[bhx]
        add ax,11
        call solid
        jc .yes
        clc
        ret
.yes:   stc
        ret

; ----------------------------------------------------------------------
; PROCEDURE : ovl
; PURPOSE   : rectangle overlap test of recA and recB (x, y, w, h words)
; INPUTS    : recA, recB
; OUTPUTS   : CF = 1 overlap
; CHANGES   : flags only
; ----------------------------------------------------------------------
WRAP ovl
        push bx
        mov ax,[recA]
        mov bx,[recB]
        add bx,[recB+4]
        cmp ax,bx
        jge .n
        mov ax,[recB]
        mov bx,[recA]
        add bx,[recA+4]
        cmp ax,bx
        jge .n
        mov ax,[recA+2]
        mov bx,[recB+2]
        add bx,[recB+6]
        cmp ax,bx
        jge .n
        mov ax,[recB+2]
        mov bx,[recA+2]
        add bx,[recA+6]
        cmp ax,bx
        jge .n
        pop bx
        stc
        ret
.n:     pop bx
        clc
        ret

; ----------------------------------------------------------------------
; PROCEDURE : setHB
; PURPOSE   : put Mario's hit box (12 px wide, centred) into recA
; INPUTS    : mx, my, mh
; OUTPUTS   : recA
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP setHB
        ; recA = Mario hit box [x+2, y, 12, h]
        mov ax,[mx]
        add ax,32
        mov [recA],ax
        mov ax,[my]
        mov [recA+2],ax
        mov word [recA+4],192
        mov ax,[mh]
        SHL4 ax
        mov [recA+6],ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : mbox
; PURPOSE   : test Mario's box, moved down by AX pixels, against solid tiles
; INPUTS    : AX = dy (0 or 1)
; OUTPUTS   : CF = 1 touches solid
; CHANGES   : flags only
; ----------------------------------------------------------------------
WRAP mbox
        ; AX = dy (0/1) -> CF = Mario box touches solid
        mov bx,[my]
        SAR4 bx
        add bx,ax
        mov [bhy],bx
        mov ax,[mx]
        SAR4 ax
        add ax,2
        mov [bhx],ax
        mov ax,[mh]
        mov [bhh],ax
        jmp boxHit
