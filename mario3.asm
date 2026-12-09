; ======================================================================
;  File name   : mario3.asm
;  Name        : Wahaaj Humayun
;  Roll number : 25F-0100
;
;  What it contains: PART 3 of the Super Mario Engine - ENEMIES, ITEMS,
;    GAME SCENE AND ART.
;    enemy and shell AI, Mario against enemies, mushrooms, the drawing of
;    tiles, Mario / enemy sprites, scenery (clouds, bushes, castle),
;    pop-ups, the game scene and HUD, and the data: palette colours, enemy
;    list, original level map, scenery positions and sprite pixel art.
;  Role: the enemies, the level and everything seen during play. It is NOT
;    assembled on its own: mario.asm %includes it. It uses the drawing
;    basics (fillrect, putpixel, drawsprite, putch, drawstr, ...) of
;    mario.asm and reads the game variables of mario2.asm.
;    updEn / updEnMario / updMush are called from playFrame (part 2) and
;    drawscene is called through the draw dispatcher (part 1).
;
;  Procedures of this file:
;    PART 3 STARTS HERE   enemies, items and scene drawing
;    updEn                enemies and shells
;    updEnMario           Mario against enemies
;    updMush              mushrooms
;    drawtile             map tiles
;    drawmario            Mario sprite
;    drawenemy            enemy sprites
;    drawcloud, drawbush  one cloud, one bush
;    drawdeco             clouds, bushes
;    drawcastle           castle
;    drawpops             pop-ups
;    drawscene            game picture + HUD
;    pal                  data: palette colours
;    EN, map0             data: enemy list, original level map
;    sprSmall ... sprCoin data: sprite pixel art
;
; ======================================================================

; ######################################################################
; #                        PART 3 STARTS HERE                          #
; #  enemies, mushrooms, level data, then the game picture: tiles,    #
; #  sprites, scenery (clouds, bushes, castle) and the HUD.            #
; #  Everything is drawn into the back buffer first (ES = bbseg).      #
; ######################################################################

; ----------------------------------------------------------------------
; PROCEDURE : updEn
; PURPOSE   : update every enemy of the table: wake up, walk, turn, fall, shells, shell kills
; INPUTS    : ens table, cam
; OUTPUTS   : ens table, score
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updEn
        xor cx,cx               ; count active enemies
        mov bx,ens
        mov dx,NEN
.c:     cmp word [bx+E_ACT],0
        je .c2
        cmp word [bx+E_DEAD],0
        jne .c2
        inc cx
.c2:    add bx,ESZ
        dec dx
        jnz .c
        mov [actn],cx
        mov di,ens
        mov word [ecnt],NEN
.loop:  cmp word [di+E_DEAD],0
        je .alive
        jmp .next
.alive: cmp word [di+E_ACT],0
        jne .active
        mov ax,[di+E_X]         ; wake up when within 336 px of the camera (max 8)
        SAR4 ax
        mov cx,[cam]
        add cx,336
        cmp ax,cx
        jl .skip10        ; jump is far, so skip over a jmp
        jmp .next
.skip10:
        cmp word [actn],8
        jl .skip9        ; jump is far, so skip over a jmp
        jmp .next
.skip9:
        mov word [di+E_ACT],1
        inc word [actn]
.active:
        mov ax,[di+E_X]
        SAR4 ax
        mov cx,[cam]
        sub cx,32
        cmp ax,cx
        jl .kill
        cmp word [di+E_Y],3200
        jle .go
.kill:  mov word [di+E_DEAD],1
        jmp .next
.go:    cmp word [di+E_TM],0
        jle .a
        dec word [di+E_TM]
.a:     cmp word [di+E_T],0     ; squashed goomba disappears after its timer
        jne .b
        cmp word [di+E_S],1
        jne .b
        cmp word [di+E_TM],0
        jle .skip8        ; jump is far, so skip over a jmp
        jmp .next
.skip8:
        mov word [di+E_DEAD],1
        jmp .next
.b:     mov ax,48               ; speed: sliding shell 3, goomba .5, koopa .75
        cmp word [di+E_S],2
        je .sp
        mov ax,8
        cmp word [di+E_T],0
        je .sp
        xor ax,ax
        cmp word [di+E_S],1
        je .sp
        mov ax,12
.sp:    cmp word [di+E_D],0
        jge .sp2
        neg ax
.sp2:   mov [esv],ax            ; signed speed = d * sp
        add [di+E_X],ax
        mov ax,[di+E_X]         ; front edge pixel
        SAR4 ax
        cmp word [di+E_D],0
        jle .f
        add ax,15
.f:     mov [efx],ax
        mov bx,[di+E_Y]
        SAR4 bx
        add bx,8
        call solid              ; wall ahead -> turn round
        jnc .nowall
        mov ax,[esv]
        sub [di+E_X],ax
        neg word [di+E_D]
        jmp       .grav
.nowall:
        cmp word [di+E_T],1     ; walking koopa turns at ledges
        jne .grav
        cmp word [di+E_S],0
        jne .grav
        cmp word [di+E_G],0
        je .grav
        mov ax,[efx]
        add ax,[di+E_D]
        add ax,[di+E_D]
        mov bx,[di+E_Y]
        SAR4 bx
        add bx,17
        call solid
        jc .grav
        mov ax,[esv]
        sub [di+E_X],ax
        neg word [di+E_D]
.grav:  mov ax,[di+E_VY]
        add ax,4
        cmp ax,64
        jle .vy
        mov ax,64
.vy:    mov [di+E_VY],ax
        add [di+E_Y],ax
        mov word [di+E_G],0
        mov ax,[di+E_X]
        SAR4 ax
        add ax,8
        mov bx,[di+E_Y]
        SAR4 bx
        add bx,16
        call solid
        jnc .e2
        cmp word [di+E_VY],0
        jl .e2
        mov ax,[di+E_Y]         ; land on the tile
        SAR4 ax
        add ax,16
        SAR4 ax
        SHL4 ax
        sub ax,16
        SHL4 ax
        mov [di+E_Y],ax
        mov word [di+E_VY],0
        mov word [di+E_G],1
.e2:    mov ax,[di+E_X]         ; enemy vs enemy (sliding shell kills, others bounce)
        add ax,32
        mov [recA],ax
        mov ax,[di+E_Y]
        mov [recA+2],ax
        mov word [recA+4],192
        mov word [recA+6],256
        mov si,ens
        mov cx,NEN
.o:     cmp si,di
        jne .farj2321        ; long jump: skip the jmp
        jmp .on
.farj2321:
        cmp word [si+E_DEAD],0
        je .farj2323        ; long jump: skip the jmp
        jmp .on
.farj2323:
        cmp word [si+E_ACT],0
        jne .farj2325        ; long jump: skip the jmp
        jmp .on
.farj2325:
        mov ax,[si+E_X]
        add ax,32
        mov [recB],ax
        mov ax,[si+E_Y]
        mov [recB+2],ax
        mov word [recB+4],192
        mov word [recB+6],256
        call ovl
        jnc .on
        cmp word [di+E_S],2
        jne .k1
        mov word [si+E_DEAD],1
        SCORE 500
        jmp short .on
.k1:    cmp word [di+E_S],0
        jne .on
        cmp word [si+E_S],2
        je .on
        neg word [di+E_D]
.on:    add si,ESZ
        dec cx
        jz .next
        jmp .o
.next:  add di,ESZ
        dec word [ecnt]
        jz .end
        jmp .loop
.end:   ret

; ----------------------------------------------------------------------
; PROCEDURE : updEnMario
; PURPOSE   : Mario against enemies: stomp, kick, hurt
; INPUTS    : ens table, Mario variables
; OUTPUTS   : score, ens, mvy, hurt/die
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updEnMario
        call setHB
        mov di,ens
        mov word [ecnt],NEN
.l:     cmp word [di+E_DEAD],0
        je .skip7        ; jump is far, so skip over a jmp
        jmp .next
.skip7:
        cmp word [di+E_ACT],0
        jne .skip6        ; jump is far, so skip over a jmp
        jmp .next
.skip6:
        cmp word [di+E_T],0     ; squashed goomba is harmless
        jne .t0
        cmp word [di+E_S],1
        jne .skip5        ; jump is far, so skip over a jmp
        jmp .next
.skip5:
.t0:    mov ax,[di+E_X]
        add ax,32
        mov [recB],ax
        mov ax,[di+E_Y]
        mov [recB+2],ax
        mov word [recB+4],192
        mov word [recB+6],256
        call ovl
        jc .skip4        ; jump is far, so skip over a jmp
        jmp .next
.skip4:
        cmp word [di+E_T],1
        jne .st
        cmp word [di+E_S],0     ; shell recently kicked: ignore for a moment
        jle .kk
        cmp word [di+E_TM],0
        jle .farj2396        ; long jump: skip the jmp
        jmp .next
.farj2396:
.kk:    cmp word [di+E_S],1     ; still shell + touch = kick it
        jne .st
        mov word [di+E_S],2
        mov word [di+E_D],-1
        mov ax,[mx]
        cmp ax,[di+E_X]
        jge .kd
        mov word [di+E_D],1
.kd:    mov word [di+E_TM],8
        SCORE 400
        jmp       .next
.st:    cmp word [mvy],0        ; stomp: falling and feet above the enemy's top half
        jg .farj2409        ; long jump: skip the jmp
        jmp .hurt
.farj2409:
        mov ax,[di+E_Y]
        add ax,128
        cmp [mpb],ax
        jg .hurt
        mov word [di+E_S],1
        mov word [di+E_TM],8
        cmp word [di+E_T],0
        jne .sc
        mov word [di+E_TM],30
.sc:    call stompPts
        mov word [mvy],-48
        cmp byte [keys+K_SPACE],0
        je .bn
        mov word [mvy],-72
.bn:    mov word [mg],0
        jmp short .next
.hurt:  call hurt
.next:  add di,ESZ
        dec word [ecnt]
        jz .skip3        ; jump is far, so skip over a jmp
        jmp .l
.skip3:
        ret

; ----------------------------------------------------------------------
; PROCEDURE : updMush
; PURPOSE   : update the mushrooms: come out of the block, move, fall, turn, collect
; INPUTS    : mush table
; OUTPUTS   : mush, score, mhp, mh
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP updMush
        mov di,mush
        mov word [ecnt],NMUSH
.l:     cmp word [di+M_DEAD],0
        je .skip2        ; jump is far, so skip over a jmp
        jmp .next
.skip2:
        cmp word [di+M_EM],0    ; still coming out of the block: just move up
        je .norm
        sub word [di+M_Y],16
        dec word [di+M_EM]
        jmp .next
.norm:  mov ax,[di+M_VX]
        add [di+M_X],ax
        mov ax,[di+M_X]
        SAR4 ax
        cmp word [di+M_VX],0
        jle .a
        add ax,15
.a:     mov bx,[di+M_Y]
        SAR4 bx
        add bx,8
        call solid
        jnc .g
        mov ax,[di+M_VX]
        sub [di+M_X],ax
        neg word [di+M_VX]
.g:     mov ax,[di+M_VY]
        add ax,4
        cmp ax,64
        jle .v
        mov ax,64
.v:     mov [di+M_VY],ax
        add [di+M_Y],ax
        mov ax,[di+M_X]
        SAR4 ax
        add ax,8
        mov bx,[di+M_Y]
        SAR4 bx
        add bx,16
        call solid
        jnc .k
        cmp word [di+M_VY],0
        jl .k
        mov ax,[di+M_Y]
        SAR4 ax
        add ax,16
        SAR4 ax
        SHL4 ax
        sub ax,16
        SHL4 ax
        mov [di+M_Y],ax
        mov word [di+M_VY],0
.k:     cmp word [di+M_Y],3200
        jg .kill
        mov ax,[di+M_X]
        SAR4 ax
        mov bx,[cam]
        sub bx,32
        cmp ax,bx
        jge .ov
.kill:  mov word [di+M_DEAD],1
        jmp       .next
.ov:    call setHB
        mov ax,[di+M_X]
        add ax,32
        mov [recB],ax
        mov ax,[di+M_Y]
        mov [recB+2],ax
        mov word [recB+4],192
        mov word [recB+6],256
        call ovl
        jnc .next
        mov word [di+M_DEAD],1
        SND 1808,8
        SCORE 1000
        cmp word [mhp],1
        jne .next
        mov word [mhp],2        ; grow
        mov word [mh],32
        sub word [my],256
.next:  add di,MSZ
        dec word [ecnt]
        jz .skip1        ; jump is far, so skip over a jmp
        jmp .l
.skip1:
        ret
