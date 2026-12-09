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


; ----------------------------------------------------------------------
; PROCEDURE : die_hit
; PURPOSE   : Mario dies from an enemy / clock: small hop first
; INPUTS    : none
; OUTPUTS   : st = S_DYING, mvy
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP die_hit
        xor ax,ax
        jmp short die
; ----------------------------------------------------------------------
; PROCEDURE : die_pit
; PURPOSE   : Mario dies in a pit: just keeps falling
; INPUTS    : none
; OUTPUTS   : st = S_DYING, mvy
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP die_pit
        mov ax,1
; ----------------------------------------------------------------------
; PROCEDURE : die
; PURPOSE   : start the DYING state (only from PLAYING) and play the death sound
; INPUTS    : AX = 0 hit/clock, 1 pit
; OUTPUTS   : st, dtm, mvx, mvy
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP die
        cmp word [st],S_PLAY
        jne .r
        push ax
        SND 5424,20
        pop ax
        mov word [st],S_DYING
        mov word [dtm],0
        mov word [mvx],0
        or ax,ax
        jnz .pit
        mov word [mvy],-78      ; -4.9 : the little death hop
        ret
.pit:   mov word [mvy],0
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : hurt
; PURPOSE   : Mario touched by an enemy: Super becomes Small (2 s blink), Small dies
; INPUTS    : mhp, minv
; OUTPUTS   : mhp, mh, my, minv or death
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP hurt
        cmp word [minv],0
        jg .r
        cmp word [mhp],2
        jne .d
        mov word [mhp],1        ; big -> small, 2 s invincibility
        mov word [mh],16
        add word [my],256
        mov word [minv],60
        ret
.d:     call die_hit
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : trigger
; PURPOSE   : Mario's head hit a block from below: break brick, coin, mushroom
; INPUTS    : AX = column, BX = row
; OUTPUTS   : map, score, coins, mush, pops
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP trigger
        ; AX = column, BX = row of the block bumped
        cmp bx,0
        jge .skip20        ; jump is far, so skip over a jmp
        jmp .r
.skip20:
        cmp bx,LH
        jl .skip19        ; jump is far, so skip over a jmp
        jmp .r
.skip19:
        cmp ax,0
        jge .skip18        ; jump is far, so skip over a jmp
        jmp .r
.skip18:
        cmp ax,LW
        jl .skip17        ; jump is far, so skip over a jmp
        jmp .r
.skip17:
        mov [tc],ax
        mov [tr],bx
        mov cx,ax
        mov ax,bx
        mov dx,LW
        mul dx
        add ax,cx
        mov si,ax
        mov al,[map+si]
        cmp al,2                ; brick: breaks only for big Mario
        jne .q
        cmp word [mhp],2
        je .farx1852        ; long jump: skip the jmp
        jmp .r
.farx1852:
        mov byte [map+si],0
        SCORE 50
        ret
.q:     cmp al,3                ; ? block with coin
        jne .m
        mov byte [map+si],5
        call addCoin
        mov ax,[tc]             ; the coin jumps out of the block
        SHL4 ax
        mov bx,[tr]
        dec bx
        SHL4 bx
        push ax
        push bx
        xor ax,ax
        push ax
        call startPop
        SND 905,6
        SCORE 200
        ret
.m:     cmp al,4                ; ? block with mushroom
        je .farj1856        ; long jump: skip the jmp
        jmp .r
.farj1856:
        mov byte [map+si],5
        mov bx,mush
        mov cx,NMUSH
.f:     cmp word [bx+M_DEAD],0
        je .nx
        mov ax,[tc]             ; free slot: x = col*16, y = row*16-16
        SHL4 ax
        SHL4 ax
        mov [bx+M_X],ax
        mov ax,[tr]             ; starts inside the block and slides up
        SHL4 ax
        SHL4 ax
        mov [bx+M_Y],ax
        mov word [bx+M_EM],16
        mov word [bx+M_VX],16
        mov word [bx+M_VY],0
        mov word [bx+M_DEAD],0
        ret
.nx:    add bx,MSZ
        loop .f
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : updMario
; PURPOSE   : Mario: keys, acceleration, friction, jump, gravity, move X then Y with tile collision, coins, flag pole
; INPUTS    : keys[], kp[], map
; OUTPUTS   : mx, my, mvx, mvy, mg, ...
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updMario
        mov ax,[mh]             ; m.pb = m.y + m.h  (feet of previous frame)
        SHL4 ax
        add ax,[my]
        mov [mpb],ax
        mov word [mxs],24       ; walk 1.5
        cmp byte [keys+K_LSHIFT],0
        je .a0
        mov word [mxs],40       ; run 2.5
.a0:    cmp byte [keys+K_RIGHT],0
        je .chkL
        cmp byte [keys+K_LEFT],0
        jne .decel
        mov ax,2                ; accelerate right (turning = 0.25)
        cmp word [mvx],0
        jge .r1
        mov ax,4
.r1:    add [mvx],ax
        mov word [mf],1
        jmp       .clamp
.chkL:  cmp byte [keys+K_LEFT],0
        je .decel
        mov ax,2                ; accelerate left
        cmp word [mvx],0
        jle .l1
        mov ax,4
.l1:    sub [mvx],ax
        mov word [mf],-1
        jmp short .clamp
.decel: mov ax,[mvx]            ; friction 0.0625
        cmp ax,1
        jle .dn1
        dec ax
        jmp short .dset
.dn1:   cmp ax,-1
        jge .dz
        inc ax
        jmp short .dset
.dz:    xor ax,ax
.dset:  mov [mvx],ax
.clamp: mov ax,[mvx]
        cmp ax,[mxs]
        jle .c1
        mov ax,[mxs]
.c1:    mov bx,[mxs]
        neg bx
        cmp ax,bx
        jge .c2
        mov ax,bx
.c2:    mov [mvx],ax
        ; jump (hold = higher)
        mov al,[keys+K_SPACE]
        or al,[kp+K_SPACE]
        jz .nj
        cmp word [jh],0
        jne .nj
        cmp word [mg],0
        je .nj
        mov word [mvy],-88      ; -5.5
        mov word [mg],0
        SND 1356,4
.nj:    xor ax,ax
        cmp byte [keys+K_SPACE],0
        je .j0
        inc ax
.j0:    mov [jh],ax
        cmp byte [keys+K_SPACE],0
        jne .gr
        cmp word [mvy],-32      ; released early: cut the jump (-2)
        jge .gr
        mov word [mvy],-32
.gr:    mov ax,[mvy]            ; gravity, terminal velocity 4
        add ax,4
        cmp ax,64
        jle .gv
        mov ax,64
.gv:    mov [mvy],ax
        ; horizontal move + wall collision
        mov ax,[mvx]
        add [mx],ax
        xor ax,ax
        call mbox
        jc .farj1968        ; long jump: skip the jmp
        jmp .xok
.farj1968:
        mov ax,[mx]
        SAR4 ax
        cmp word [mvx],0
        jle .left
        add ax,13
        SAR4 ax
        SHL4 ax
        sub ax,14
        jmp short .setx
.left:  add ax,2
        SAR4 ax
        inc ax
        SHL4 ax
        sub ax,2
.setx:  SHL4 ax
        mov [mx],ax
        mov word [mvx],0
        ; vertical move + floor / ceiling
.xok:   mov word [mg],0
        mov ax,[mvy]
        add [my],ax
        xor ax,ax
        call mbox
        jc .farj1992        ; long jump: skip the jmp
        jmp .nov
.farj1992:
        cmp word [mvy],0
        jle .head
        call snapfloor
        jmp       .vz
.head:  mov ax,[mx]             ; hit a block with the head
        SAR4 ax
        add ax,8
        SAR4 ax
        mov bx,[my]
        SAR4 bx
        SAR4 bx
        call trigger
        mov ax,[my]
        SAR4 ax
        SAR4 ax
        inc ax
        SHL4 ax
        SHL4 ax
        mov [my],ax
.vz:    mov word [mvy],0
.nov:   cmp word [mg],0         ; stick to the ground on slopes of 1 px
        jne .nogr
        cmp word [mvy],0
        jl .nogr
        mov ax,1
        call mbox
        jnc .nogr
        call snapfloor
        mov word [mvy],0
.nogr:  cmp word [mx],15104     ; right edge of the level (x <= 944)
        jle .w
        mov word [mx],15104
        ; pick up coins / touch the flag pole
.w:     mov ax,[mx]
        SAR4 ax
        add ax,2
        mov bx,ax
        SAR4 bx
        mov [c0],bx
        add ax,11
        SAR4 ax
        mov [c1],ax
        mov ax,[my]
        SAR4 ax
        mov bx,ax
        SAR4 bx
        mov [rr],bx
        add ax,[mh]
        dec ax
        SAR4 ax
        mov [r1],ax
.rl:    mov ax,[c0]
        mov [cc],ax
.cl:    cmp word [rr],0
        jge .skip16        ; jump is far, so skip over a jmp
        jmp .cn
.skip16:
        cmp word [rr],LH
        jl .skip15        ; jump is far, so skip over a jmp
        jmp .cn
.skip15:
        cmp word [cc],0
        jge .skip14        ; jump is far, so skip over a jmp
        jmp .cn
.skip14:
        cmp word [cc],LW
        jl .skip13        ; jump is far, so skip over a jmp
        jmp .cn
.skip13:
        mov ax,[rr]
        mov dx,LW
        mul dx
        add ax,[cc]
        mov si,ax
        mov al,[map+si]
        cmp al,11
        jne .p12
        mov byte [map+si],0     ; coin
        call addCoin
        SCORE 200
        jmp       .cn
.p12:   cmp al,12               ; flag pole: higher = more points
        je .farj2075        ; long jump: skip the jmp
        jmp .cn
.farj2075:
        cmp word [st],S_PLAY
        je .farj2077        ; long jump: skip the jmp
        jmp .cn
.farj2077:
        mov ax,[my]
        SAR4 ax
        add ax,[mh]
        dec ax
        SAR4 ax
        mov bx,5000
        cmp ax,3
        jle .fp
        mov bx,2000
        cmp ax,4
        je .fp
        mov bx,800
        cmp ax,5
        je .fp
        mov bx,400
        cmp ax,7
        jle .fp
        mov bx,100
.fp:    push bx
        call add_score
        mov word [st],S_WIN
        mov word [wp],0
        mov word [wt],0
        mov word [mvx],0
        mov word [mvy],0
        mov word [mx],14576     ; x = 57*16 + 7 - 8
        ret
.cn:    inc word [cc]
        mov ax,[cc]
        cmp ax,[c1]
        jg .skip12        ; jump is far, so skip over a jmp
        jmp .cl
.skip12:
        inc word [rr]
        mov ax,[rr]
        cmp ax,[r1]
        jg .skip11        ; jump is far, so skip over a jmp
        jmp .rl
.skip11:
        ret

; ----------------------------------------------------------------------
; PROCEDURE : snapfloor
; PURPOSE   : put Mario's feet exactly on the top of the tile he landed on
; INPUTS    : my, mh
; OUTPUTS   : my, mg = 1, mchain = 0
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP snapfloor
        ; put Mario's feet on top of the tile row
        mov ax,[my]
        SAR4 ax
        add ax,[mh]
        SAR4 ax
        SHL4 ax
        sub ax,[mh]
        SHL4 ax
        mov [my],ax
        mov word [mg],1
        mov word [mchain],0
        ret

; ----------------------------------------------------------------------
; PROCEDURE : updCam
; PURPOSE   : camera: follows Mario past screen x 160, never scrolls back, stops at 640, left wall
; INPUTS    : mx, cam
; OUTPUTS   : cam, mx
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updCam
        mov ax,[mx]
        SAR4 ax
        add ax,2
        cmp ax,[cam]
        jge .a
        mov ax,[cam]
        sub ax,2
        SHL4 ax
        mov [mx],ax
        mov word [mvx],0
.a:     mov ax,[mx]
        SAR4 ax
        sub ax,160
        cmp ax,LW*TS-320
        jle .b
        mov ax,LW*TS-320
.b:     cmp ax,[cam]
        jge .c
        mov ax,[cam]
.c:     mov [cam],ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : updPop
; PURPOSE   : count the pop-up timers down
; INPUTS    : pops
; OUTPUTS   : pops
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updPop
        mov bx,pops
        mov cx,NPOP
.l:     cmp word [bx+P_T],0
        jle .n
        dec word [bx+P_T]
.n:     add bx,PSZ
        loop .l
        ret

; ----------------------------------------------------------------------
; PROCEDURE : playFrame
; PURPOSE   : one PLAYING frame in the order of manual Section 5.13
; INPUTS    : everything
; OUTPUTS   : everything
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP playFrame
        call updMario
        cmp word [st],S_PLAY
        je .farj2556        ; long jump: skip the jmp
        jmp .r
.farj2556:
        call updEn
        call updMush
        call updEnMario
        call updPop
        inc word [tk]           ; 30 frames = 1 clock second
        cmp word [tk],30
        jl .t
        mov word [tk],0
        dec word [time]
        jg .t
        mov word [time],0
        call die_hit
.t:     cmp word [minv],0
        jle .i
        dec word [minv]
.i:     mov ax,[my]
        SAR4 ax
        cmp ax,192              ; fell into a pit
        jl .c
        call die_pit
.c:     call updCam
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : putscore
; PURPOSE   : 32-bit number to 6 decimal digits (stack pushes/pops)
; INPUTS    : DX:AX = value, DI = buffer
; OUTPUTS   : 6 digits at DI, DI advanced by 6
; CHANGES   : DI only
; ----------------------------------------------------------------------
putscore:
        push ax
        push bx
        push cx
        push dx
        push si
        mov si,10
        mov bx,6
.lp:    mov cx,ax               ; 32-bit DX:AX / 10 ; push the remainder
        mov ax,dx
        xor dx,dx
        div si                  ; high / 10
        xchg ax,cx              ; ax = low, cx = high quotient
        div si                  ; (rem:low) / 10
        push dx                 ; digit
        mov dx,cx
        dec bx
        jnz .lp
        mov cx,6                ; pop the 6 digits, most significant first
.pp:    pop dx
        add dl,'0'
        mov [di],dl
        inc di
        loop .pp
        pop si
        pop dx
        pop cx
        pop bx
        pop ax
        ret

; ----------------------------------------------------------------------
; PROCEDURE : stDying
; PURPOSE   : state DYING: death fall animation, then lives-1 and LIFE LOST or GAME OVER
; INPUTS    : mvy, my, dtm, lives
; OUTPUTS   : my, mvy, st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stDying
        ; Mario falls off the screen, then a life is lost
        mov ax,[mvy]
        add ax,4
        cmp ax,80
        jle .d1
        mov ax,80
.d1:    mov [mvy],ax
        add [my],ax
        inc word [dtm]
        cmp word [dtm],45
        jl .r
        dec word [lives]
        cmp word [lives],0
        jle .d2
        mov word [st],S_LIFE
        mov word [lt],0
        ret
.d2:    mov word [st],S_OVER
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stLife
; PURPOSE   : state LIFE LOST: shows the 'lives left' card for 2 seconds, then restarts the level
; INPUTS    : lt
; OUTPUTS   : lt, st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stLife
        inc word [lt]           ; "lives left" card for 2 seconds, then restart the level
        cmp word [lt],60
        jl .r
        call resetLevel
        mov word [st],S_PLAY
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : stWin
; PURPOSE   : state WIN SEQUENCE: slide down the pole, walk to the castle, add time x 50 bonus
; INPUTS    : wp, wt, my, mx, time
; OUTPUTS   : score, bonus, st
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP stWin
        ; slide down the pole, walk to the castle, add time bonus
        cmp word [wp],0
        jne .w2
        mov bx,144
        sub bx,[mh]
        SHL4 bx                 ; (144-h) in 1/16 px
        mov ax,[my]
        add ax,64
        cmp ax,bx
        jle .w1
        mov ax,bx
.w1:    mov [my],ax
        cmp ax,bx
        jge .farj690        ; long jump: skip the jmp
        jmp .r
.farj690:
        mov word [wp],1
        mov word [wt],0
        ret
.w2:    add word [mx],32
        inc word [wt]
        cmp word [wt],30
        jl .r
        mov ax,[time]
        mov bx,50
        mul bx
        mov [bonus],ax
        mov bx,[score]
        mov [pre],bx
        mov bx,[score+2]
        mov [pre+2],bx
        push ax
        call add_score          ; bonus points
        mov word [st],S_DONE
.r:     ret

; DATA (part 2)
PTS:    dw 100,200,400,500,800,1000,2000,4000,5000,8000

score:  dw 0,0                  ; 32-bit, low word first
pre:    dw 0,0
coins:  dw 0
lives:  dw 3
time:   dw 300
tk:     dw 0
jh:     dw 0
dtm:    dw 0
lt:     dw 0
wp:     dw 0
wt:     dw 0
bonus:  dw 0
cam:    dw 0
; Mario (1/16 px)
mx:     dw 512
my:     dw 2304
mvx:    dw 0
mvy:    dw 0
mh:     dw 16
mhp:    dw 1
mf:     dw 1
mg:     dw 1
mpb:    dw 0
minv:   dw 0
mchain: dw 0
mxs:    dw 0
; scratch
bhx:    dw 0
bhy:    dw 0
bhh:    dw 0
bhyy:   dw 0
recA:   dw 0,0,0,0
recB:   dw 0,0,0,0
tc:     dw 0
tr:     dw 0
c0:     dw 0
c1:     dw 0
r1:     dw 0
rr:     dw 0
cc:     dw 0
actn:   dw 0
ecnt:   dw 0
esv:    dw 0
efx:    dw 0
pops:   times NPOP*PSZ db 0
ens:    times NEN*ESZ db 0
mush:   times NMUSH*MSZ db 0
map:    times LW*LH db 0
