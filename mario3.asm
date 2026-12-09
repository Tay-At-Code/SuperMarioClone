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
; ----------------------------------------------------------------------
; PROCEDURE : drawtile
; PURPOSE   : draw one 16x16 map tile
; INPUTS    : tt = tile code, ox, oy = screen position
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawtile
        mov ax,[tt]
        cmp al,1
        je .far1        ; jump is far, so skip over a jmp
        jmp .t2
.far1:
        RECTO 0,0,16,16,C_DIRT          ; ground: dirt, grass on top, dots
        RECTO 0,0,16,4,C_GRASS
        RECTO 0,4,16,1,C_GRASS2
        PIXO 3,9,C_DIRT2
        PIXO 11,7,C_DIRT2
        PIXO 7,13,C_DIRT2
        PIXO 14,12,C_DIRT2
        ret
.t2:    cmp al,2
        je .skip24        ; jump is far, so skip over a jmp
        jmp .t3
.skip24:
        RECTO 0,0,16,16,C_BRICK         ; brick
        RECTO 0,0,16,1,C_QBLK
        RECTO 0,5,16,1,C_OUT
        RECTO 0,10,16,1,C_OUT
        RECTO 0,15,16,1,C_OUT
        RECTO 8,0,1,5,C_OUT
        RECTO 4,5,1,5,C_OUT
        RECTO 12,5,1,5,C_OUT
        RECTO 8,10,1,5,C_OUT
        RECTO 0,0,1,16,C_OUT
        ret
.t3:    cmp al,3
        je .q
        cmp al,4
        je .far2        ; jump is far, so skip over a jmp
        jmp .t5
.far2:
.q:     RECTO 0,0,16,16,C_OUT           ; ? block
        RECTO 1,1,14,14,C_QBLK
        RECTO 1,1,14,1,C_YELLOW
        PIXO 2,2,C_OUT
        PIXO 13,2,C_OUT
        PIXO 2,13,C_OUT
        PIXO 13,13,C_OUT
        mov ax,[ox]
        add ax,5
        mov [tx],ax
        mov ax,[oy]
        add ax,5
        mov [ty],ax
        mov word [tcol],C_STAIRB        ; dark shadow, then white '?'
        mov word [tscale],1
        mov al,'?'
        call putch
        mov ax,[ox]
        add ax,4
        mov [tx],ax
        mov ax,[oy]
        add ax,4
        mov [ty],ax
        mov word [tcol],C_WHITE
        mov al,'?'
        call putch
        ret
.t5:    cmp al,5
        je .far3        ; jump is far, so skip over a jmp
        jmp .t6
.far3:
        RECTO 0,0,16,16,C_OUT           ; used block
        RECTO 1,1,14,14,C_USED
        RECTO 2,2,12,12,C_USED2
        PIXO 2,2,C_OUT
        PIXO 13,2,C_OUT
        PIXO 2,13,C_OUT
        PIXO 13,13,C_OUT
        ret
.t6:    cmp al,9
        jbe .skip23        ; jump is far, so skip over a jmp
        jmp .t10
.skip23:
        cmp al,6
        jae .skip22        ; jump is far, so skip over a jmp
        jmp .t10
.skip22:
        RECTO 0,0,16,16,C_PIPE          ; pipe 6..9 (6,7 = top, 8,9 = body)
        mov ax,[tt]
        test al,1
        jz .farj2750        ; long jump: skip the jmp
        jmp .odd
.farj2750:
        RECTO 0,0,2,16,C_OUT            ; left half: dark edge + light stripe
        RECTO 4,0,3,16,C_PIPEH
        jmp       .pt
.odd:   RECTO 14,0,2,16,C_OUT           ; right half: dark edge + shadow
        RECTO 9,0,4,16,C_PIPED
.pt:    cmp word [tt],7
        ja .pe
        RECTO 0,0,16,2,C_OUT            ; pipe lip
        RECTO 0,14,16,2,C_OUT
.pe:    ret
.t10:   cmp al,10
        je .far4        ; jump is far, so skip over a jmp
        jmp .t11
.far4:
        RECTO 0,0,16,16,C_STAIR         ; stair block
        RECTO 0,0,16,1,C_PIPEH
        RECTO 0,0,1,16,C_PIPEH
        RECTO 0,15,16,1,C_STAIRB
        RECTO 15,0,1,16,C_STAIRB
        ret
.t11:   cmp al,11
        jne .t12
        SPR [ox],[oy],sprCoin,0         ; coin
        ret
.t12:   cmp al,12
        je .far5        ; jump is far, so skip over a jmp
        jmp .r
.far5:
        RECTO 7,0,2,16,C_POLE           ; flag pole (+ ball and flag at the top)
        cmp word [oy],32
        je .far6        ; jump is far, so skip over a jmp
        jmp .r
.far6:
        RECTO 5,0,6,6,C_POLE
        RECTO 6,1,2,2,C_PIPEH
        RECTO -7,7,14,2,C_WHITE
        RECTO -5,9,12,2,C_WHITE
        RECTO -3,11,10,2,C_WHITE
        RECTO -1,13,8,2,C_WHITE
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : drawmario
; PURPOSE   : draw Mario (small / super, stand / run / jump, mirrored)
; INPUTS    : ox, oy, dmh, dmf, dmp
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawmario
        mov ax,[dmp]
        cmp ax,1
        jne .pose
        test word [fc],4                ; walking: swap run / stand frames
        jz .pose
        xor ax,ax
.pose:  xor si,si                       ; flags: bit0 mirror when facing left
        cmp word [dmf],0
        jge .face
        mov si,1
.face:  mov cl,8                        ; pose * 256 bytes
        shl ax,cl
        mov bx,sprSmall
        cmp word [dmh],16
        jbe .go
        add ax,ax                       ; super sprites are 512 bytes each
        mov bx,sprSuper
        or si,2
.go:    add bx,ax
        mov ax,[ox]
        push ax
        mov ax,[oy]
        push ax
        push bx
        push si
        call drawsprite
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawenemy
; PURPOSE   : draw a Goomba, flat Goomba, Koopa or shell
; INPUTS    : DI = enemy record, ox, oy
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawenemy
        xor si,si                       ; flags: bit0 = mirror
        cmp word [di+E_T],0
        je .skip21        ; jump is far, so skip over a jmp
        jmp .koopa
.skip21:
        cmp word [di+E_S],1
        jne .g0
        SPR [ox],[oy],sprGoombaFlat,0   ; squashed goomba
        ret
.g0:    test word [fc],8                ; feet shuffle = flip the sprite
        jz .g1
        mov si,1
.g1:    SPR [ox],[oy],sprGoomba,si
        ret
.koopa: cmp word [di+E_S],0
        je .k0
        SPR [ox],[oy],sprShell,0        ; shell
        ret
.k0:    cmp word [di+E_D],0             ; sprite looks left, flip when walking right
        jle .k1
        mov si,1
.k1:    SPR [ox],[oy],sprKoopa,si
        ret
; ----------------------------------------------------------------------
; PROCEDURE : drawcloud
; PURPOSE   : draw one cloud
; INPUTS    : ox, oy
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawcloud
        ; cloud shape at [ox],[oy] (56 x 22)
        RECTO 4,10,48,10,C_WHITE
        RECTO 10,5,18,8,C_WHITE
        RECTO 22,0,18,14,C_WHITE
        RECTO 34,5,16,8,C_WHITE
        RECTO 0,12,56,6,C_WHITE
        RECTO 6,19,44,3,C_CLOUD2
        RECTO 2,17,4,2,C_CLOUD2
        RECTO 50,17,4,2,C_CLOUD2
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawbush
; PURPOSE   : draw one bush
; INPUTS    : ox, oy
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawbush
        ; bush shape at [ox],[oy] (48 x 24)
        RECTO 2,12,44,12,C_BUSHD
        RECTO 6,6,14,10,C_BUSHD
        RECTO 18,0,16,12,C_BUSHD
        RECTO 30,7,14,10,C_BUSHD
        RECTO 4,14,40,10,C_BUSH
        RECTO 8,8,10,8,C_BUSH
        RECTO 20,2,12,10,C_BUSH
        RECTO 32,9,10,8,C_BUSH
        RECTO 12,12,3,3,C_BUSHD
        RECTO 26,9,3,3,C_BUSHD
        RECTO 36,14,3,3,C_BUSHD
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawdeco
; PURPOSE   : draw clouds (half speed) and bushes
; INPUTS    : cam, clouds, bushes
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawdeco
        mov si,clouds
.c:     cmp word [si],-1
        je .b0
        mov ax,[cam]
        shr ax,1
        neg ax
        add ax,[si]
        cmp ax,-56
        jle .cn
        cmp ax,SCRW
        jge .cn
        mov [ox],ax
        mov ax,[si+2]
        mov [oy],ax
        call drawcloud
.cn:    add si,4
        jmp .c
.b0:    mov si,bushes
.b:     cmp word [si],-1
        je .end
        mov ax,[si]
        sub ax,[cam]
        cmp ax,-48
        jle .bn
        cmp ax,SCRW
        jge .bn
        mov [ox],ax
        mov word [oy],136
        call drawbush
.bn:    add si,2
        jmp .b
.end:   ret

; ----------------------------------------------------------------------
; PROCEDURE : drawcastle
; PURPOSE   : draw the castle at the end of the level
; INPUTS    : cam
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawcastle
        ; castle behind the flag pole (world x 928)
        mov ax,928
        sub ax,[cam]
        cmp ax,SCRW
        jl .far7        ; jump is far, so skip over a jmp
        jmp .r
.far7:
        mov [ox],ax
        mov word [oy],112
        RECTO 0,10,32,38,C_BRICK
        RECTO 0,0,6,12,C_BRICK
        RECTO 9,0,6,12,C_BRICK
        RECTO 18,0,6,12,C_BRICK
        RECTO 26,0,6,12,C_BRICK
        RECTO 0,10,32,2,C_STAIRB
        RECTO 0,22,32,1,C_OUT
        RECTO 0,34,32,1,C_OUT
        RECTO 5,16,4,6,C_OUT            ; windows
        RECTO 23,16,4,6,C_OUT
        RECTO 12,28,8,20,C_BLACK        ; door
        RECTO 13,25,6,4,C_BLACK
.r:     ret

; ----------------------------------------------------------------------
; PROCEDURE : drawpops
; PURPOSE   : draw the floating score numbers and the coins jumping out of blocks
; INPUTS    : pops, cam
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawpops
        mov bx,pops
        mov cx,NPOP
.l:     cmp word [bx+P_T],0
        jg .farx3026        ; long jump: skip the jmp
        jmp .n
.farx3026:
        mov ax,[bx+P_X]
        sub ax,[cam]
        mov [ox],ax
        mov ax,40
        sub ax,[bx+P_T]
        shr ax,1
        neg ax
        add ax,[bx+P_Y]
        mov [oy],ax
        cmp word [bx+P_V],0     ; value 0 = a coin jumping out of a block
        jne .txt
        cmp word [bx+P_T],24
        jge .farj2997        ; long jump: skip the jmp
        jmp .n
.farj2997:
        SPR [ox],[oy],sprCoin,0
        jmp .n
.txt:   mov di,sbuf
        mov ax,[bx+P_V]
        call putnuma
        ENDS
        mov word [tscale],1
        mov word [talign],0
        mov ax,[ox]
        inc ax
        mov [tx],ax
        mov ax,[oy]
        inc ax
        mov [ty],ax
        mov word [tcol],C_OUT           ; shadow
        mov si,sbuf
        call drawstr
        mov ax,[ox]
        mov [tx],ax
        mov ax,[oy]
        mov [ty],ax
        mov word [tcol],C_WHITE
        mov si,sbuf
        call drawstr
.n:     add bx,PSZ
        dec cx
        jz .farx3068        ; long jump: skip the jmp
        jmp .l
.farx3068:
        ret

; ----------------------------------------------------------------------
; PROCEDURE : drawscene
; PURPOSE   : draw the whole game picture: sky, scenery, tiles, mushrooms, castle, enemies, Mario, pop-ups, HUD
; INPUTS    : all game variables
; OUTPUTS   : back buffer
; CHANGES   : none (saved and restored)
; ----------------------------------------------------------------------
WRAP drawscene
        mov al,C_SKY
        call clrscr
        call drawdeco                   ; clouds and bushes
        mov di,mush                     ; ---- mushrooms
        mov word [dcnt],NMUSH
.m:     cmp word [di+M_DEAD],0
        jne .mn
        mov ax,[di+M_X]
        SAR4 ax
        sub ax,[cam]
        mov [ox],ax
        mov ax,[di+M_Y]
        SAR4 ax
        mov [oy],ax
        SPR [ox],[oy],sprMush,0
.mn:    add di,MSZ
        dec word [dcnt]
        jz .farj3052        ; long jump: skip the jmp
        jmp .m
.farj3052:
        mov ax,[cam]                    ; ---- visible tiles (rows 1..11)
        SAR4 ax
        mov [sc0],ax
        mov ax,[cam]
        and ax,15
        mov [scoff],ax
        mov word [srr],1
.r:     mov ax,[sc0]
        mov [scc],ax
.c:     cmp word [scc],LW
        jl .farj3063        ; long jump: skip the jmp
        jmp .cn
.farj3063:
        mov ax,[srr]
        mov dx,LW
        mul dx
        add ax,[scc]
        mov si,ax
        mov al,[map+si]
        or al,al
        jz .cn
        xor ah,ah
        mov [tt],ax
        mov ax,[scc]
        sub ax,[sc0]
        SHL4 ax
        sub ax,[scoff]
        mov [ox],ax
        mov ax,[srr]
        SHL4 ax
        mov [oy],ax
        call drawtile
.cn:    inc word [scc]
        mov ax,[sc0]
        add ax,20
        cmp [scc],ax
        jg .farj3087        ; long jump: skip the jmp
        jmp .c
.farj3087:
        inc word [srr]
        cmp word [srr],LH
        jge .farj3090        ; long jump: skip the jmp
        jmp .r
.farj3090:
        call drawcastle
        mov di,ens                      ; ---- enemies
        mov word [dcnt],NEN
.e:     cmp word [di+E_DEAD],0
        jne .en
        cmp word [di+E_ACT],0
        je .en
        mov ax,[di+E_X]
        SAR4 ax
        sub ax,[cam]
        cmp ax,-16
        jle .en
        cmp ax,320
        jge .en
        mov [ox],ax
        mov ax,[di+E_Y]
        SAR4 ax
        mov [oy],ax
        call drawenemy
.en:    add di,ESZ
        dec word [dcnt]
        jz .farj3112        ; long jump: skip the jmp
        jmp .e
.farj3112:
        ; Mario (hidden behind the castle at the end, blinks when hurt)
        mov ax,[mx]
        SAR4 ax
        cmp word [st],S_WIN
        jne .v1
        cmp word [wp],1
        jne .v1
        cmp ax,LW*TS-16
        jle .farj3121        ; long jump: skip the jmp
        jmp .hud
.farj3121:
.v1:    cmp word [minv],0
        jle .v2
        test word [fc],1
        jz .farj3125        ; long jump: skip the jmp
        jmp .hud
.farj3125:
.v2:    sub ax,[cam]
        mov [ox],ax
        mov ax,[my]
        SAR4 ax
        mov [oy],ax
        mov ax,[mh]
        mov [dmh],ax
        mov ax,[mf]
        mov [dmf],ax
        mov ax,2                        ; pose
        cmp word [st],S_DYING
        je .ps
        cmp word [mg],0
        je .ps
        mov ax,[mvx]
        cmp ax,3
        jg .walk
        cmp ax,-3
        jl .walk
        xor ax,ax
        jmp short .ps
.walk:  mov ax,1
.ps:    mov [dmp],ax
        call drawmario
        call drawpops
; HUD bars
.hud:   RECT 0,192,320,8,C_BLACK
        RECT 0,0,320,16,C_BLACK
        TXTS "SCORE",8,1,C_GOLD,1,0
        mov di,sbuf
        mov ax,[score]
        mov dx,[score+2]
        call putscore
        ENDS
        TXT sbuf,8,9,C_WHITE,1,0
        TXTS "COINS",70,1,C_GOLD,1,0
        mov di,sbuf
        PUTC 'x'
        mov ax,[coins]
        mov cx,2
        mov dl,'0'
        call putnum
        ENDS
        TXT sbuf,70,9,C_WHITE,1,0
        TXTS "WORLD",122,1,C_GOLD,1,0
        TXTS "1-1",122,9,C_WHITE,1,0
        TXTS "TIME",172,1,C_GOLD,1,0
        mov di,sbuf
        mov ax,[time]
        mov cx,3
        mov dl,'0'
        call putnum
        ENDS
        mov ax,C_WHITE          ; "hurry" blink below 100 seconds
        cmp word [time],100
        jge .tmc
        test word [fc],8
        jz .tmc
        mov ax,C_RED
.tmc:   TXT sbuf,172,9,ax,1,0
        TXTS "LIVES",216,1,C_GOLD,1,0
        mov di,sbuf
        PUTC 'x'
        mov ax,[lives]
        call putnuma
        ENDS
        TXT sbuf,216,9,C_WHITE,1,0
        TXTS "HEALTH",266,1,C_GOLD,1,0
        TXT hearts,266,9,C_HEART,1,0            ; CP437 char 3 = heart
        mov ax,C_GRAY
        cmp word [mhp],2
        jne .h2
        mov ax,C_HEART
.h2:    TXT hearts,278,9,ax,1,0
        ret
; DATA (part 3)
; palette colours (setpal in mario.asm loads them)
; 32-colour palette, 8-bit RGB (the VGA DAC takes 6 bits)
%macro RGB 3
        db %1>>2,%2>>2,%3>>2
%endmacro
pal:    RGB 0x00,0x00,0x00      ; 0  black
        RGB 0x5c,0x94,0xfc      ; 1  sky
        RGB 0xff,0xff,0xff      ; 2  white
        RGB 0xa8,0x5a,0x1c      ; 3  dirt
        RGB 0x2f,0xa8,0x20      ; 4  grass
        RGB 0xc8,0x4c,0x0c      ; 5  brick
        RGB 0xe8,0xa0,0x20      ; 6  ? block
        RGB 0x7a,0x5a,0x30      ; 7  used block
        RGB 0x8c,0x6a,0x3a      ; 8  used block (inner)
        RGB 0x18,0xa0,0x18      ; 9  pipe
        RGB 0x80,0xe0,0x80      ; 10 pipe highlight / light green
        RGB 0x0c,0x68,0x0c      ; 11 pipe dark
        RGB 0xc8,0x98,0x50      ; 12 stair block
        RGB 0x4a,0x2a,0x10      ; 13 stair edge
        RGB 0xf8,0xd8,0x20      ; 14 coin / koopa head
        RGB 0x20,0x80,0x20      ; 15 flag pole
        RGB 0xd8,0x28,0x00      ; 16 red
        RGB 0xf8,0xb8,0x78      ; 17 skin
        RGB 0x20,0x38,0xe8      ; 18 overalls blue
        RGB 0x6a,0x30,0x00      ; 19 shoes
        RGB 0xa0,0x50,0x10      ; 20 goomba body
        RGB 0xf0,0xc8,0x90      ; 21 goomba face
        RGB 0x18,0xb0,0x28      ; 22 koopa green
        RGB 0xa0,0xf0,0xa0      ; 23 koopa shell
        RGB 0xf0,0xa0,0x00      ; 24 koopa feet
        RGB 0xe8,0x30,0x30      ; 25 mushroom red
        RGB 0xf8,0xd8,0xa0      ; 26 mushroom stem
        RGB 0xff,0xcc,0x00      ; 27 gold text
        RGB 0xff,0x33,0x33      ; 28 heart
        RGB 0x55,0x55,0x55      ; 29 grey
        RGB 0x00,0x00,0x28      ; 30 navy
        RGB 0xe0,0x30,0x00      ; 31 game-over red
        RGB 0x20,0x10,0x10      ; 32 sprite outline
        RGB 0xb8,0xd8,0xff      ; 33 cloud shade
        RGB 0x30,0xc0,0x38      ; 34 bush
        RGB 0x0c,0x70,0x18      ; 35 bush dark
        RGB 0x7a,0x3c,0x10      ; 36 dirt dots
        RGB 0x1c,0x78,0x14      ; 37 dark grass
        RGB 0x70,0x10,0x00      ; 38 title shadow
        RGB 0xc8,0x88,0x00      ; 39 coin shade

; enemy list and original level map (Section 5.15)
EN:     dw 0,18, 0,30, 0,37, 0,46, 1,25, 1,39    ; (type 0=goomba 1=koopa, column)

; level: 60 x 12 tile codes (Appendix A.2)
; 0 air 1 ground 2 brick 3 ?coin 4 ?mushroom 5 used 6-9 pipe 10 stair
; 11 coin 12 flag pole
map0:
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 0
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ; row 1
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0   ; row 2
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0   ; row 3
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0   ; row 4
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,12,0,0   ; row 5
        db 0,0,0,0,0,0,0,0,0,3,0,0,4,0,2,2,3,2,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,2,2,3,4,2,0,0,0,10,0,0,0,0,12,0,0   ; row 6
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,11,11,11,0,0,0,0,0,0,0,0,0,0,0,6,7,0,0,11,11,11,0,0,0,0,0,0,0,0,0,0,10,10,0,0,0,0,12,0,0   ; row 7
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,7,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,0,0,0,0,12,0,0   ; row 8
        db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,9,0,0,0,0,8,9,0,0,0,0,0,0,0,0,0,0,0,0,0,10,10,10,10,0,0,0,0,10,0,0   ; row 9
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1   ; row 10
        db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1   ; row 11



; scenery positions: clouds (world x at half speed, y), bushes (world x)
clouds: dw 24,40, 130,66, 232,30, 340,58, 440,34, 530,70, 610,42, -1
bushes: dw 64,250,500,720,-1
hearts: db 3,0
tmpE:   dw 0,0,0,0,-1,0,0,0,0,0         ; a plain goomba for the title screen
tt:     dw 0
ox:     dw 0
oy:     dw 0
dmh:    dw 16
dmf:    dw 1
dmp:    dw 0
v1:     dw 0
v2:     dw 0
v3:     dw 0
v4:     dw 0
sc0:    dw 0
scoff:  dw 0
scc:    dw 0
srr:    dw 0
dcnt:   dw 0

; ---- sprite art: one number per pixel (palette index), 0 = transparent.
; The letters below are just colour names so the art can be read and edited.
%define _ 0
%define R C_RED
%define S C_SKIN
%define B C_BLUE
%define N C_SHOE
%define K C_OUT
%define W C_WHITE
%define Y C_YELLOW
%define G C_KGREEN
%define L C_KSHELL
%define F C_KFEET
%define M C_MRED
%define T C_MSTEM
%define O C_GBODY
%define C C_GFACE
%define D C_COIN2
sprSmall:
        ; small_stand
        db _,_,_,_,_,R,R,R,R,R,_,_,_,_,_,_
        db _,_,_,_,R,R,R,R,R,R,R,R,R,_,_,_
        db _,_,_,_,N,N,N,S,S,N,S,_,_,_,_,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,_,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,_,_,_,S,S,S,S,S,S,S,_,_,_,_
        db _,_,_,_,R,R,B,R,R,R,_,_,_,_,_,_
        db _,_,_,R,R,R,B,R,R,B,R,R,R,_,_,_
        db _,_,R,R,R,R,B,B,B,B,R,R,R,R,_,_
        db _,_,S,S,R,B,Y,B,B,Y,B,R,S,S,_,_
        db _,_,S,S,S,B,B,B,B,B,B,S,S,S,_,_
        db _,_,S,S,B,B,B,B,B,B,B,B,S,S,_,_
        db _,_,_,_,B,B,B,_,_,B,B,B,_,_,_,_
        db _,_,_,N,N,N,_,_,_,_,N,N,N,_,_,_
        db _,_,N,N,N,N,_,_,_,_,N,N,N,N,_,_
        ; small_run
        db _,_,_,_,_,R,R,R,R,R,_,_,_,_,_,_
        db _,_,_,_,R,R,R,R,R,R,R,R,R,_,_,_
        db _,_,_,_,N,N,N,S,S,N,S,_,_,_,_,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,_,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,_,_,R,R,S,S,S,S,S,_,_,_,_,_
        db _,_,_,R,R,R,R,B,R,R,R,B,_,_,_,_
        db _,_,R,R,R,R,R,B,R,R,B,R,R,_,_,_
        db _,_,S,S,R,R,B,B,B,B,B,B,R,_,_,_
        db _,_,S,S,S,B,Y,B,B,Y,B,B,B,_,_,_
        db _,_,_,S,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,_,B,B,B,B,B,B,B,B,_,_,_,_
        db _,_,_,N,N,B,B,B,_,B,B,B,B,_,_,_
        db _,_,N,N,N,N,_,_,_,_,N,N,N,N,_,_
        db _,_,N,N,N,_,_,_,_,_,_,_,_,N,N,_
        ; small_jump
        db _,_,_,_,_,_,_,_,_,_,_,_,_,S,S,S
        db _,_,_,_,_,R,R,R,R,R,_,_,S,S,S,S
        db _,_,_,_,R,R,R,R,R,R,R,R,R,S,S,S
        db _,_,_,_,N,N,N,S,S,N,S,S,S,S,S,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,S,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,R,R,R,R,B,R,R,R,B,_,_,_,_,_
        db _,R,R,R,R,R,R,B,R,R,B,R,R,R,_,_
        db S,S,R,R,R,R,B,B,B,B,B,R,R,R,_,_
        db S,S,S,R,B,B,Y,B,B,Y,B,B,R,_,_,_
        db _,S,S,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,N,N,N,B,_,_,_,_,B,B,B,N,N,_
        db _,N,N,N,N,_,_,_,_,_,_,_,N,N,N,N
        db _,N,N,N,_,_,_,_,_,_,_,_,_,N,N,_
sprSuper:
        ; super_stand
        db _,_,_,_,_,_,R,R,R,R,R,_,_,_,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,R,_
        db _,_,_,_,N,N,N,S,S,N,S,_,_,_,_,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,_,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,_,_,_,S,S,S,S,S,S,S,_,_,_,_
        db _,_,_,_,R,R,B,R,R,R,_,_,_,_,_,_
        db _,_,_,R,R,R,B,R,R,B,R,R,R,_,_,_
        db _,_,R,R,R,R,B,B,B,B,R,R,R,R,_,_
        db _,_,R,R,R,B,Y,B,B,Y,B,R,R,R,_,_
        db _,_,R,R,B,B,B,B,B,B,B,B,R,R,_,_
        db _,_,S,S,B,B,B,B,B,B,B,B,S,S,_,_
        db _,_,S,S,B,B,B,B,B,B,B,B,S,S,_,_
        db _,_,_,S,S,B,B,B,B,B,B,S,S,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,N,N,N,N,N,_,_,N,N,N,N,N,_,_
        db _,N,N,N,N,N,N,_,_,N,N,N,N,N,N,_
        db _,N,N,N,N,N,N,_,_,N,N,N,N,N,N,_
        db _,N,N,N,N,N,N,_,_,N,N,N,N,N,N,_
        ; super_run
        db _,_,_,_,_,_,R,R,R,R,R,_,_,_,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,R,_
        db _,_,_,_,N,N,N,S,S,N,S,_,_,_,_,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,_,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,_,_,_,S,S,S,S,S,S,S,_,_,_,_
        db _,_,_,_,R,R,B,R,R,R,_,_,_,_,_,_
        db _,_,_,R,R,R,B,R,R,B,R,R,R,_,_,_
        db _,_,R,R,R,R,B,B,B,B,R,R,R,R,_,_
        db _,R,R,R,R,B,Y,B,B,Y,B,R,R,R,_,_
        db _,R,R,R,B,B,B,B,B,B,B,B,R,S,S,_
        db _,S,S,S,B,B,B,B,B,B,B,B,R,S,S,_
        db _,_,S,S,B,B,B,B,B,B,B,B,_,S,S,_
        db _,_,_,_,B,B,B,B,B,B,B,B,_,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,_,_,_,B,B,B,B,_,_
        db _,_,B,B,B,B,_,_,_,_,B,B,B,B,_,_
        db _,_,B,B,B,B,_,_,_,_,_,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db N,N,N,N,N,_,_,_,_,_,_,N,N,N,N,N
        db N,N,N,N,N,N,_,_,_,_,N,N,N,N,N,N
        db _,N,N,N,N,N,_,_,_,_,N,N,N,N,N,N
        db _,_,_,_,_,_,_,_,_,_,N,N,N,N,N,N
        ; super_jump
        db _,_,_,_,_,_,R,R,R,R,R,_,_,_,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,_,_
        db _,_,_,_,_,R,R,R,R,R,R,R,R,R,R,_
        db _,_,_,_,N,N,N,S,S,N,S,_,_,_,_,_
        db _,_,_,N,S,N,S,S,S,N,S,S,S,_,_,_
        db _,_,_,N,S,N,N,S,S,S,N,S,S,S,_,_
        db _,_,_,N,N,S,S,S,S,N,N,N,N,_,_,_
        db _,_,_,_,_,S,S,S,S,S,S,S,_,_,_,_
        db _,_,_,_,R,R,B,R,R,R,_,_,_,_,_,_
        db _,_,_,R,R,R,B,R,R,B,R,R,R,R,_,_
        db _,_,R,R,R,R,B,B,B,B,R,R,R,R,S,_
        db _,_,R,R,R,B,Y,B,B,Y,B,R,R,S,S,_
        db _,_,R,R,B,B,B,B,B,B,B,B,R,S,S,_
        db _,S,S,R,B,B,B,B,B,B,B,B,S,S,_,_
        db _,S,S,_,B,B,B,B,B,B,B,B,_,_,_,_
        db _,_,_,_,B,B,B,B,B,B,B,B,_,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,_,_,_
        db _,_,_,B,B,B,B,B,B,B,B,B,B,B,_,_
        db _,_,_,B,B,B,B,_,_,B,B,B,B,B,_,_
        db _,_,B,B,B,B,_,_,_,B,B,B,B,B,B,_
        db _,_,B,B,B,B,_,_,_,_,B,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db _,B,B,B,B,_,_,_,_,_,_,B,B,B,B,_
        db B,B,B,B,_,_,_,_,_,_,_,B,B,B,B,_
        db B,B,B,B,_,_,_,_,_,_,_,B,B,B,B,_
        db N,N,N,N,N,_,_,_,_,_,N,N,N,N,N,N
        db N,N,N,N,N,N,_,_,_,_,N,N,N,N,N,N
        db _,N,N,N,N,N,_,_,_,_,N,N,N,N,N,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
sprGoomba:
        ; goomba
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,O,O,O,O,_,_,_,_,_,_
        db _,_,_,_,O,O,O,O,O,O,O,O,_,_,_,_
        db _,_,_,O,O,O,O,O,O,O,O,O,O,_,_,_
        db _,_,O,O,O,O,O,O,O,O,O,O,O,O,_,_
        db _,O,O,K,K,O,O,O,O,O,O,K,K,O,O,_
        db _,O,O,O,K,K,O,O,O,O,K,K,O,O,O,_
        db O,O,O,W,W,K,O,O,O,O,K,W,W,O,O,O
        db O,O,O,W,W,W,O,O,O,O,W,W,W,O,O,O
        db O,O,O,W,K,W,O,O,O,O,W,K,W,O,O,O
        db _,O,O,O,O,O,O,O,O,O,O,O,O,O,O,_
        db _,_,O,O,O,C,C,C,C,C,C,O,O,O,_,_
        db _,_,_,_,C,C,C,C,C,C,C,C,_,_,_,_
        db _,_,_,K,C,C,C,C,C,C,C,C,K,_,_,_
        db _,_,K,K,K,K,_,_,_,_,K,K,K,K,_,_
        db _,_,K,K,K,_,_,_,_,_,_,K,K,K,_,_
sprGoombaFlat:
        ; goomba_flat
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,O,O,O,O,O,O,O,O,_,_,_,_
        db _,_,O,O,O,O,O,O,O,O,O,O,O,O,_,_
        db _,O,O,K,W,O,O,O,O,O,O,W,K,O,O,_
        db _,O,O,O,O,O,O,O,O,O,O,O,O,O,O,_
        db _,_,C,C,C,C,C,C,C,C,C,C,C,C,_,_
        db _,_,K,K,K,K,_,_,_,_,K,K,K,K,_,_
sprKoopa:
        ; koopa
        db _,_,_,_,Y,Y,Y,Y,Y,_,_,_,_,_,_,_
        db _,_,_,Y,Y,Y,Y,Y,Y,Y,_,_,_,_,_,_
        db _,_,_,Y,W,K,Y,Y,Y,Y,_,_,_,_,_,_
        db _,_,_,Y,Y,Y,Y,Y,Y,Y,Y,_,_,_,_,_
        db _,_,_,_,Y,Y,Y,Y,Y,_,_,_,_,_,_,_
        db _,_,_,K,G,G,G,G,G,K,K,_,_,_,_,_
        db _,_,K,G,L,L,G,G,L,L,G,K,_,_,_,_
        db _,K,G,L,G,G,L,L,G,G,L,G,K,_,_,_
        db _,K,G,G,L,L,G,G,L,L,G,G,K,_,_,_
        db _,K,G,L,L,G,G,L,L,G,G,G,K,_,_,_
        db _,_,K,G,G,G,G,G,G,G,G,K,_,_,_,_
        db _,_,K,F,F,G,G,G,G,G,F,K,_,_,_,_
        db _,K,F,F,F,K,K,K,K,K,F,F,K,_,_,_
        db _,K,F,F,F,K,_,_,_,K,F,F,F,K,_,_
        db _,_,K,K,K,_,_,_,_,_,K,K,K,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
sprShell:
        ; shell
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,K,K,K,K,_,_,_,_,_,_
        db _,_,_,_,K,K,G,G,G,G,K,K,_,_,_,_
        db _,_,_,K,G,G,L,L,G,G,L,G,K,_,_,_
        db _,_,K,G,G,L,G,G,L,L,G,G,G,K,_,_
        db _,_,K,G,L,L,G,G,L,L,G,G,G,K,_,_
        db _,_,K,G,G,G,G,G,G,G,G,G,G,K,_,_
        db _,_,K,L,L,L,L,L,L,L,L,L,L,K,_,_
        db _,_,K,W,K,W,K,W,K,W,K,W,W,K,_,_
        db _,_,_,K,K,K,K,K,K,K,K,K,K,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
sprMush:
        ; mush
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,M,M,M,M,M,M,_,_,_,_,_
        db _,_,_,M,M,M,W,W,W,M,M,M,M,_,_,_
        db _,_,M,M,M,W,W,W,W,M,M,M,M,M,_,_
        db _,M,M,M,M,W,W,W,W,M,M,W,W,M,M,_
        db _,M,W,W,M,M,W,W,M,M,M,W,W,W,M,_
        db M,M,W,W,W,M,M,M,M,M,M,W,W,W,M,M
        db M,M,W,W,W,M,M,M,M,M,M,M,W,W,M,M
        db M,M,M,W,M,M,M,M,M,M,M,M,M,M,M,M
        db _,M,M,M,M,M,M,M,M,M,M,M,M,M,M,_
        db _,_,_,K,K,T,T,T,T,T,T,K,K,_,_,_
        db _,_,_,_,T,T,K,T,T,K,T,T,_,_,_,_
        db _,_,_,_,T,T,K,T,T,K,T,T,_,_,_,_
        db _,_,_,_,T,T,T,T,T,T,T,T,_,_,_,_
        db _,_,_,_,_,T,T,T,T,T,T,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
sprCoin:
        ; coin
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,Y,Y,Y,Y,_,_,_,_,_,_
        db _,_,_,_,_,Y,Y,Y,Y,Y,Y,_,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,W,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,Y,Y,Y,Y,Y,D,D,Y,_,_,_,_
        db _,_,_,_,_,Y,Y,Y,Y,Y,Y,_,_,_,_,_
        db _,_,_,_,_,_,Y,Y,Y,Y,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
        db _,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_
%undef _
%undef R
%undef S
%undef B
%undef N
%undef K
%undef W
%undef Y
%undef G
%undef L
%undef F
%undef M
%undef T
%undef O
%undef C
%undef D
