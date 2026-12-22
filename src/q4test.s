; =============================================================================
; q4test.s - phase 4 test program: exercises QOS (memory, files, names,
; search, drives) and writes PASS/FAIL/INFO lines to flp1_q4log. The drive
; letter used for files is Q4DRV (the unit of that letter must be FLP1).
; In: a0 = console channel (unused). Out: d0 = 0.
; =============================================================================
        ifnd    Q4MASK
Q4MASK          equ     63              ; bit n-1: run test group n (memory, files, search, drives, errors, pexec)
        endif
        ifnd    Q4DRV
Q4DRV           equ     'A'
        endif

; ---- calls to QOS
GD_0    macro                           ; fn
        move.w  #\1,-(sp)
        jsr     qos_call
        addq.l  #2,sp
        endm
GD_W    macro                           ; fn, word
        move.w  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        addq.l  #4,sp
        endm
GD_L    macro                           ; fn, long
        move.l  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        addq.l  #6,sp
        endm
GD_LW   macro                           ; fn, long, word
        move.w  \3,-(sp)
        move.l  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        lea     8(sp),sp
        endm
GD_LWW  macro                           ; fn, long, word, word
        move.w  \4,-(sp)
        move.w  \3,-(sp)
        move.l  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        lea     10(sp),sp
        endm
GD_WLL  macro                           ; fn, word, long, long
        move.l  \4,-(sp)
        move.l  \3,-(sp)
        move.w  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        lea     12(sp),sp
        endm

GD_WLLL macro                          ; fn, word, long, long, long
        move.l  \5,-(sp)
        move.l  \4,-(sp)
        move.l  \3,-(sp)
        move.w  \2,-(sp)
        move.w  #\1,-(sp)
        jsr     qos_call
        lea     16(sp),sp
        endm

; ---- expectations: bsr t_xxx, then inline data
;   t_eq:    dc.l expected / dc.b "name",0          d0 == expected
;   t_ge:    dc.l minimum  / dc.b "name",0          d0 >= minimum (signed)
;   t_info:  dc.b "name",0                          log d0
;   t_str:   dc.b "expected",0,"name",0             string at a0
t_eq:   moveq   #0,d4
        bra.s   t_cmp
t_ge:   moveq   #1,d4
t_cmp:  move.l  (sp)+,a5
        move.l  d0,d6
        move.l  (a5)+,d7
        move.l  a5,a4                   ; the name
.sk     tst.b   (a5)+
        bne.s   .sk
        move.l  a5,d0
        addq.l  #1,d0
        and.l   #-2,d0
        move.l  d0,-(sp)                ; where to go back to
        tst.w   d4
        bne.s   .ge
        cmp.l   d7,d6
        seq     d5
        bra.s   .r
.ge     cmp.l   d7,d6
        sge     d5
.r      tst.b   d5
        bne.s   t_pass
        bra.s   t_fail
t_pass: lea     s_pass(pc),a0
        bsr     t_puts
        bsr     t_name
        bsr     t_nl
        bra.s   t_ret
t_fail: addq.w  #1,t_nfail
        lea     s_fail(pc),a0
        bsr     t_puts
        bsr     t_name
        lea     s_got(pc),a0
        bsr     t_puts
        move.l  d6,d0
        bsr     t_hex
        lea     s_exp(pc),a0
        bsr     t_puts
        move.l  d7,d0
        bsr     t_hex
        bsr     t_nl
t_ret:  move.l  (sp)+,a0
        jmp     (a0)
t_name: move.l  a4,a0
        bra     t_puts

t_info: move.l  (sp)+,a4
        move.l  d0,d6
        move.l  a4,a5
.sk     tst.b   (a5)+
        bne.s   .sk
        move.l  a5,d0
        addq.l  #1,d0
        and.l   #-2,d0
        move.l  d0,-(sp)
        lea     s_info(pc),a0
        bsr     t_puts
        bsr     t_name
        lea     s_got(pc),a0
        bsr     t_puts
        move.l  d6,d0
        bsr     t_hex
        bsr     t_nl
        bra.s   t_ret

t_str:  move.l  (sp)+,a5                ; a0 = the text to compare
        move.l  a0,a1
        move.l  a5,a2                   ; expected
.e      tst.b   (a5)+
        bne.s   .e
        move.l  a5,a4                   ; name
.n      tst.b   (a5)+
        bne.s   .n
        move.l  a5,d0
        addq.l  #1,d0
        and.l   #-2,d0
        move.l  d0,-(sp)
        moveq   #-1,d5
.c      move.b  (a1)+,d0
        cmp.b   (a2)+,d0
        bne.s   .d
        tst.b   d0
        bne.s   .c
        moveq   #0,d5
.d      tst.l   d5
        bne.s   .bad
        lea     s_pass(pc),a0
        bsr     t_puts
        bsr     t_name
        bsr     t_nl
        bra.s   t_ret
.bad    addq.w  #1,t_nfail
        lea     s_fail(pc),a0
        bsr     t_puts
        bsr     t_name
        bsr     t_nl
        bra   t_ret

; ---- the log: a QDOS file written directly
t_puts: movem.l d0/a0-a1,-(sp)          ; a0 = C string -> the log buffer
        move.l  t_lp,a1
.l      move.b  (a0)+,d0
        beq.s   .x
        cmp.l   #t_lbuf+T_LBSZ-2,a1
        bhs.s   .l                      ; (full: the rest is dropped)
        move.b  d0,(a1)+
        bra.s   .l
.x      move.l  a1,t_lp
        movem.l (sp)+,d0/a0-a1
        rts
; the whole log in one go, at the end
t_wlog: movem.l d0-d3/a0-a1,-(sp)
        move.l  t_log,d0
        beq.s   .x
        move.l  d0,a0
        lea     t_lbuf,a1
        move.l  t_lp,d2
        sub.l   a1,d2                   ; bytes
.c      tst.l   d2
        ble.s   .x
        move.l  d2,d3
        cmp.l   #4096,d3
        bls.s   .w
        move.l  #4096,d3
.w      movem.l d2-d3/a0-a1,-(sp)
        move.l  d3,d2
        moveq   #0,d1
        moveq   #IO_SSTRG,d0
        moveq   #-1,d3
        trap    #3
        movem.l (sp)+,d2-d3/a0-a1
        add.l   d3,a1
        sub.l   d3,d2
        bra.s   .c
.x      movem.l (sp)+,d0-d3/a0-a1
        rts
t_nl:   lea     s_nl(pc),a0
        bra     t_puts
t_hex:  movem.l d0-d3/a0,-(sp)          ; d0 = value -> 8 hex digits
        lea     t_hexbuf,a0
        moveq   #7,d2
.h      rol.l   #4,d0
        move.b  d0,d1
        and.b   #15,d1
        add.b   #'0',d1
        cmp.b   #'9',d1
        bls.s   .o
        addq.b  #7,d1
.o      move.b  d1,(a0)+
        dbra    d2,.h
        clr.b   (a0)
        lea     t_hexbuf,a0
        bsr     t_puts
        movem.l (sp)+,d0-d3/a0
        rts
s_pass: dc.b    "PASS ",0
s_fail: dc.b    "FAIL ",0
s_info: dc.b    "INFO ",0
s_got:  dc.b    " got=",0
s_exp:  dc.b    " exp=",0
s_start: dc.b   "START",0
s_nl:   dc.b    10,0
        even

; ---- strings used by the tests
        macro   PATH                    ; (none: strings are written out below)
        endm
p_t4:   dc.b    Q4DRV,":\T4.TXT",0
p_t4b:  dc.b    Q4DRV,":\T4B.TXT",0
p_none: dc.b    Q4DRV,":\NOEXIST.X",0
p_one:  dc.b    Q4DRV,":\ONE.TXT",0
p_two:  dc.b    Q4DRV,":\TWO.PRG",0
p_three:dc.b    Q4DRV,":\three.txt",0  ; (lower case on purpose)
p_noext:dc.b    Q4DRV,":\NOEXT",0
p_abc:  dc.b    Q4DRV,":\A_B.C",0
p_zdrv: dc.b    "Z:\X.Y",0
p_big:  dc.b    Q4DRV,":\BIG.DAT",0
p_rel:  dc.b    "REL.TXT",0
p_all:  dc.b    Q4DRV,":\*.*",0
p_txt:  dc.b    Q4DRV,":\*.TXT",0
p_prg:  dc.b    Q4DRV,":\*.PRG",0
p_qne:  dc.b    Q4DRV,":\?NE.*",0
p_noxs: dc.b    Q4DRV,":\NOEXT",0
p_gall: dc.b    Q4DRV,":\games\*.*",0
p_games:dc.b    Q4DRV,":\games",0
p_gsub: dc.b    Q4DRV,":\games\sub",0
p_nope: dc.b    Q4DRV,":\NOPE",0
p_root: dc.b    Q4DRV,":\",0
p_dotdot: dc.b  "..",0
p_star: dc.b    "*.*",0
p_pong: dc.b    "PONG.PRG",0
p_newdir: dc.b  Q4DRV,":\newdir",0
p_nsub: dc.b    Q4DRV,":\games\nsub",0
p_nsubf: dc.b   Q4DRV,":\games\nsub\f.txt",0
p_dir:  dc.b    Q4DRV,":\GAMES",0
p_hello:dc.b    Q4DRV,":\HELLO5.PRG",0
p_hout: dc.b    Q4DRV,":\HELLO5.OUT",0
s_cmd:  dc.b    3,"abc",0
        even
p_pongp:dc.b    Q4DRV,":\games\pong.prg",0
q_systab:
        dc.l    qos_call
s_digits: dc.b  "0123456789",0
s_gp:   dc.b    "\games",0
s_gps:  dc.b    "\GAMES\SUB",0
s_gr:   dc.b    "\",0
s_t4a:  dc.b    "0123",0
s_t4b:  dc.b    "3456",0
s_t4c:  dc.b    "67",0
s_pong: dc.b    "pong",0
s_one:  dc.b    "ONE.TXT",0
s_three:dc.b    "THREE.TXT",0
s_games:dc.b    "GAMES",0
s_pongp:dc.b    "PONG.PRG",0
s_noext:dc.b    "NOEXT",0
s_abc:  dc.b    "A_B.C",0
s_rel:  dc.b    "REL.TXT",0
        even

q4_main:
        movem.l d1-d7/a0-a6,-(sp)
        move.l  a3,t_cmd                ; the command string qboot gives us
        move.l  a1,t_hp                 ; the heap qboot gives us
        move.l  d1,t_hl
        clr.w   t_nfail
        moveq   #IO_OPEN,d0             ; the log
        moveq   #-1,d1
        moveq   #2,d3
        lea     t_logname(pc),a0
        trap    #2
        tst.l   d0
        bne     .out
        move.l  a0,t_log
        move.l  #t_lbuf,t_lp
        lea     s_start(pc),a0
        bsr     t_puts
        bsr     t_nl
        move.l  t_hp,a1
        move.l  t_hl,d1
        move.l  t_cmd,a3
        bsr     qos_init
        bsr     t_eq
        dc.l    0
        dc.b    "init",0
        even
        ifnd    Q4SKIP
        if      (Q4MASK>>0)&1
        bsr     t_memory
        endif
        if      (Q4MASK>>1)&1
        bsr     t_files
        endif
        if      (Q4MASK>>2)&1
        bsr     t_search
        endif
        if      (Q4MASK>>3)&1
        bsr     t_drives
        endif
        if      (Q4MASK>>4)&1
        bsr     t_errors
        endif
        if      (Q4MASK>>5)&1
        bsr     t_pexec
        endif
        endif
        move.w  t_nfail,d0
        ext.l   d0
        bsr     t_eq
        dc.l    0
        dc.b    "failures so far",0
        even
        bsr     qos_exit
        bsr     t_wlog
        move.l  t_log,a0
        moveq   #IO_CLOSE,d0
        trap    #2
.out    moveq   #0,d0
        movem.l (sp)+,d1-d7/a0-a6
        rts
        even
t_logname:
        dc.w    10
        dc.b    "flp1_q4log"

; ------------------------------------------------------------------ memory
t_memory:
        GD_L    $48,#-1
        move.l  d0,t_largest
        bsr     t_ge
        dc.l    200000
        dc.b    "Malloc(-1): big heap",0
        even
        GD_L    $48,#1000
        move.l  d0,t_a
        bsr     t_ge
        dc.l    1
        dc.b    "Malloc(1000)",0
        even
        GD_L    $48,#2000
        move.l  d0,t_b
        bsr     t_ge
        dc.l    1
        dc.b    "Malloc(2000)",0
        even
        GD_L    $48,#100
        move.l  d0,t_c
        move.l  t_b,d0
        sub.l   t_a,d0
        bsr     t_eq
        dc.l    1008
        dc.b    "blocks follow each other (1000 -> 1008 + header)",0
        even
        GD_L    $49,t_a
        bsr     t_eq
        dc.l    0
        dc.b    "Mfree(a)",0
        even
        GD_L    $48,#500
        move.l  d0,t_d
        sub.l   t_a,d0
        bsr     t_eq
        dc.l    0
        dc.b    "first fit reuses the freed block",0
        even
        move.l  t_a,d0
        addq.l  #1,d0
        GD_L    $49,d0
        bsr     t_eq
        dc.l    -40
        dc.b    "Mfree(bad address) = -40",0
        even
        GD_L    $49,t_a
        bsr     t_eq
        dc.l    0
        dc.b    "Mfree(a) again... d is in a",0
        even
        GD_L    $49,t_a
        bsr     t_eq
        dc.l    -40
        dc.b    "double Mfree = -40",0
        even
        GD_WLL  $4A,#0,t_b,#500
        bsr     t_eq
        dc.l    0
        dc.b    "Mshrink(b,500)",0
        even
        GD_L    $48,#1000                       ; (fills the hole of a)
        move.l  d0,t_d
        GD_L    $48,#1000
        move.l  d0,t_e
        sub.l   t_b,d0
        bsr     t_eq
        dc.l    512
        dc.b    "the tail of b is reused",0
        even
        GD_L    $49,t_b
        GD_L    $49,t_c
        GD_L    $49,t_d
        GD_L    $49,t_e
        GD_L    $48,#-1
        sub.l   t_largest,d0
        bsr     t_eq
        dc.l    0
        dc.b    "everything freed: heap whole again",0
        even
        rts

; ------------------------------------------------------------------ files
t_files:
        GD_LW   $3C,#p_t4,#0
        move.w  d0,t_h
        ext.l   d0
        bsr     t_ge
        dc.l    6
        dc.b    "Fcreate",0
        even
        GD_WLL  $40,t_h,#10,#s_digits
        bsr     t_eq
        dc.l    10
        dc.b    "Fwrite 10",0
        even
        GD_W    $3E,t_h
        bsr     t_eq
        dc.l    0
        dc.b    "Fclose",0
        even
        GD_LW   $3D,#p_t4,#0
        move.w  d0,t_h
        ext.l   d0
        bsr     t_ge
        dc.l    6
        dc.b    "Fopen",0
        even
        lea     t_buf,a0
        clr.l   (a0)
        GD_WLL  $3F,t_h,#4,#t_buf
        bsr     t_eq
        dc.l    4
        dc.b    "Fread 4",0
        even
        clr.b   t_buf+4
        lea     t_buf,a0
        bsr     t_str
        dc.b    "0123",0,"read data",0
        even
        GD_LWW  $42,#3,t_h,#0
        bsr     t_eq
        dc.l    3
        dc.b    "Fseek(3,start)",0
        even
        GD_WLL  $3F,t_h,#4,#t_buf
        clr.b   t_buf+4
        lea     t_buf,a0
        bsr     t_str
        dc.b    "3456",0,"read after seek",0
        even
        GD_LWW  $42,#2,t_h,#1
        bsr     t_eq
        dc.l    9
        dc.b    "Fseek(+2,here)",0
        even
        GD_WLL  $3F,t_h,#5,#t_buf
        bsr     t_eq
        dc.l    1
        dc.b    "Fread at the end gives what is left",0
        even
        GD_LWW  $42,#0,t_h,#2
        bsr     t_info
        dc.b    "Fseek(0,end): length",0
        even
        GD_LWW  $42,#-4,t_h,#2
        bsr     t_eq
        dc.l    6
        dc.b    "Fseek(-4,end)",0
        even
        GD_WLL  $3F,t_h,#2,#t_buf
        clr.b   t_buf+2
        lea     t_buf,a0
        bsr     t_str
        dc.b    "67",0,"read after seek from the end",0
        even
        GD_LWW  $43,#p_t4,#0,#0
        bsr     t_eq
        dc.l    0
        dc.b    "Fattrib of an existing file",0
        even
        GD_LWW  $57,#t_buf,t_h,#0
        bsr     t_eq
        dc.l    0
        dc.b    "Fdatime",0
        even
        moveq   #0,d0
        move.w  t_buf+2,d0              ; date word
        lsr.w   #8,d0
        lsr.w   #1,d0
        add.w   #1980,d0
        bsr     t_ge
        dc.l    2025
        dc.b    "file year",0
        even
        GD_W    $3E,t_h
        GD_WLL  $56,#0,#p_t4,#p_t4b
        move.l  d0,-(sp)
        move.l  qos_lerr,d0
        bsr     t_info
        dc.b    "Frename: last QDOS error",0
        even
        move.l  (sp)+,d0
        bsr     t_eq
        dc.l    0
        dc.b    "Frename",0
        even
        GD_LW   $3D,#p_t4,#0
        ext.l   d0
        bsr     t_eq
        dc.l    -33
        dc.b    "old name is gone (-33)",0
        even
        GD_LW   $3D,#p_t4b,#0
        move.w  d0,t_h
        ext.l   d0
        bsr     t_ge
        dc.l    6
        dc.b    "new name opens",0
        even
        GD_W    $3E,t_h
        GD_LW   $3C,#p_t4b,#0           ; overwrite
        move.w  d0,t_h
        GD_W    $3E,t_h
        GD_LW   $3D,#p_t4b,#0
        move.w  d0,t_h
        GD_WLL  $3F,t_h,#4,#t_buf
        bsr     t_eq
        dc.l    0
        dc.b    "Fcreate truncates",0
        even
        GD_W    $3E,t_h
        GD_L    $41,#p_t4b
        bsr     t_eq
        dc.l    0
        dc.b    "Fdelete",0
        even
        GD_L    $41,#p_t4b
        bsr     t_eq
        dc.l    -33
        dc.b    "Fdelete again (-33)",0
        even
        GD_LWW  $43,#p_none,#0,#0
        bsr     t_eq
        dc.l    -33
        dc.b    "Fattrib of nothing (-33)",0
        even
        ; ---- 40000 bytes written and read back
        GD_L    $48,#40000
        move.l  d0,t_a
        GD_L    $48,#40000
        move.l  d0,t_b
        move.l  t_a,a0
        move.w  #40000/2-1,d1
        moveq   #0,d0
.fill   move.w  d0,(a0)+
        add.w   #7,d0
        dbra    d1,.fill
        GD_LW   $3C,#p_big,#0
        move.w  d0,t_h
        GD_WLL  $40,t_h,#40000,t_a
        bsr     t_eq
        dc.l    40000
        dc.b    "Fwrite 40000 (chunks)",0
        even
        GD_W    $3E,t_h
        GD_LW   $3D,#p_big,#0
        move.w  d0,t_h
        GD_WLL  $3F,t_h,#40000,t_b
        bsr     t_eq
        dc.l    40000
        dc.b    "Fread 40000 (chunks)",0
        even
        GD_W    $3E,t_h
        move.l  t_a,a0
        move.l  t_b,a1
        move.w  #40000/4-1,d1
.cmp    cmpm.l  (a0)+,(a1)+
        dbne    d1,.cmp
        seq     d0
        and.l   #1,d0
        bsr     t_eq
        dc.l    1
        dc.b    "40000 bytes come back equal",0
        even
        GD_L    $41,#p_big
        GD_L    $49,t_a
        GD_L    $49,t_b
        rts

; ------------------------------------------------------------------ search
t_mk:   ; a0 = path: creates the file with the 7 bytes "ONE.TXT" (d0 = result)
        GD_LW   $3C,a0,#0
        move.w  d0,t_h
        GD_WLL  $40,t_h,#7,#s_one
        GD_W    $3E,t_h
        rts

t_count: ; a0 = pattern, d1 = attr -> d0 = how many (names in t_names)
        move.w  d1,-(sp)
        move.l  a0,-(sp)
        GD_L    $1A,#t_dta
        move.l  (sp)+,a0
        move.w  (sp)+,d1
        clr.w   t_n
        GD_LW   $4E,a0,d1
.l      tst.l   d0
        bne.s   .d
        addq.w  #1,t_n
        GD_0    $4F
        bra.s   .l
.d      moveq   #0,d0
        move.w  t_n,d0
        rts

t_search:
        lea     p_one(pc),a0
        bsr     t_mk
        lea     p_two(pc),a0
        bsr     t_mk
        lea     p_three(pc),a0
        bsr     t_mk
        lea     p_noext(pc),a0
        bsr     t_mk
        lea     p_abc(pc),a0
        bsr     t_mk
        lea     p_txt(pc),a0
        moveq   #0,d1
        bsr     t_count
        bsr     t_eq
        dc.l    2
        dc.b    "*.TXT finds ONE and THREE (2)",0
        even
        lea     p_prg(pc),a0
        moveq   #0,d1
        bsr     t_count
        bsr     t_eq
        dc.l    2
        dc.b    "*.PRG finds TWO and HELLO5 (2)",0
        even
        lea     p_qne(pc),a0
        moveq   #0,d1
        bsr     t_count
        bsr     t_eq
        dc.l    1
        dc.b    "?NE.* finds ONE (1)",0
        even
        lea     p_noxs(pc),a0
        moveq   #0,d1
        bsr     t_count
        bsr     t_eq
        dc.l    1
        dc.b    "NOEXT (no extension) finds itself (1)",0
        even
        ; fields of the first match of ONE.TXT
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_one,#0
        bsr     t_eq
        dc.l    0
        dc.b    "Fsfirst(ONE.TXT)",0
        even
        lea     t_dta+30,a0
        bsr     t_str
        dc.b    "ONE.TXT",0,"DTA name",0
        even
        move.l  t_dta+26,d0
        bsr     t_eq
        dc.l    7
        dc.b    "DTA size",0
        even
        moveq   #0,d0
        move.b  t_dta+21,d0
        bsr     t_eq
        dc.l    0
        dc.b    "DTA attribute (file)",0
        even
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_three,#0
        bsr     t_eq
        dc.l    0
        dc.b    "Fsfirst(lower case three.txt)",0
        even
        lea     t_dta+30,a0
        bsr     t_str
        dc.b    "THREE.TXT",0,"names come in capitals",0
        even
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_abc,#0
        bsr     t_eq
        dc.l    0
        dc.b    "Fsfirst(A_B.C)",0
        even
        lea     t_dta+30,a0
        bsr     t_str
        dc.b    "A_B.C",0,"name with an underscore: extension after the last one",0
        even
        ; directories: shown only with attribute $10
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_games,#$10
        bsr     t_eq
        dc.l    0
        dc.b    "Fsfirst(GAMES, dir attr)",0
        even
        moveq   #0,d0
        move.b  t_dta+21,d0
        bsr     t_eq
        dc.l    $10
        dc.b    "GAMES has the directory attribute",0
        even
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_games,#0
        bsr     t_eq
        dc.l    -49
        dc.b    "GAMES is hidden without the attribute",0
        even
        lea     p_gall(pc),a0
        moveq   #0,d1
        bsr     t_count
        bsr     t_eq
        dc.l    1
        dc.b    "GAMES dir *.* finds PONG.PRG (1)",0
        even
        lea     p_gall(pc),a0
        moveq   #$10,d1
        bsr     t_count
        bsr     t_eq
        dc.l    2
        dc.b    "GAMES dir *.* with dirs finds PONG.PRG and SUB (2)",0
        even
        rts

; ------------------------------------------------------------------ drives
t_drives:
        ifd     Q4PARAM
        lea     qos_drv+6*4,a0          ; G= from the EXEC string
        move.l  (a0),d0
        bsr     t_eq
        dc.l    'RAM1'
        dc.b    "EXEC string: G=RAM1 reached the drive table",0
        even
        lea     qos_drv,a0
        move.l  (a0),d0
        bsr     t_eq
        dc.l    'FLP1'
        dc.b    "EXEC string: A=FLP1",0
        even
        endif
        GD_L    $39,#p_newdir
        bsr     t_eq
        dc.l    0
        dc.b    "Dcreate(newdir)",0
        even
        move.l  qos_lerr,d0
        bsr     t_info
        dc.b    "Dcreate: last QDOS error",0
        even
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_newdir,#$10
        bsr     t_eq
        dc.l    0
        dc.b    "the new directory is listed with attribute $10",0
        even
        moveq   #0,d0
        move.b  t_dta+21,d0
        bsr     t_eq
        dc.l    $10
        dc.b    "and it is a directory",0
        even
        GD_0    $4F                     ; (finish the search: one listing at a time)
        GD_L    $3B,#p_newdir
        bsr     t_eq
        dc.l    0
        dc.b    "Dsetpath into it works",0
        even
        GD_L    $3B,#p_root
        GD_L    $39,#p_nsub
        bsr     t_eq
        dc.l    0
        dc.b    "Dcreate(games\nsub) inside another directory",0
        even
        lea     p_nsubf(pc),a0
        bsr     t_mk
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_nsubf,#0
        bsr     t_eq
        dc.l    0
        dc.b    "a file can be created inside the new directory",0
        even
        GD_L    $41,#p_nsubf
        GD_L    $3A,#p_nsub
        bsr     t_eq
        dc.l    0
        dc.b    "Ddelete(games\nsub)",0
        even
        GD_L    $3A,#p_newdir
        bsr     t_eq
        dc.l    0
        dc.b    "Ddelete(newdir)",0
        even
        GD_W    $0E,#Q4DRV-'A'          ; the current drive at start is P: (the system drive): the
                                        ; relative paths below are those of the drive of the test
        GD_L    $3B,#p_games
        bsr     t_eq
        dc.l    0
        dc.b    "Dsetpath(GAMES)",0
        even
        GD_LW   $47,#t_buf,#0
        lea     t_buf,a0
        bsr     t_str
        dc.b    "\games",0,"Dgetpath = games",0
        even
        GD_L    $1A,#t_dta
        GD_LW   $4E,#p_star,#0          ; relative to the current directory
        bsr     t_eq
        dc.l    0
        dc.b    "Fsfirst(*.*) inside GAMES",0
        even
        lea     t_dta+30,a0
        bsr     t_str
        dc.b    "PONG.PRG",0,"it is PONG.PRG",0
        even
        GD_LW   $3D,#p_pong,#0          ; relative open
        move.w  d0,t_h
        ext.l   d0
        bsr     t_ge
        dc.l    6
        dc.b    "Fopen(PONG.PRG) relative",0
        even
        clr.l   t_buf
        GD_WLL  $3F,t_h,#4,#t_buf
        clr.b   t_buf+4
        lea     t_buf,a0
        bsr     t_str
        dc.b    "pong",0,"content of the host file",0
        even
        GD_W    $3E,t_h
        GD_LW   $3C,#p_rel,#0           ; relative create
        move.w  d0,t_h
        GD_W    $3E,t_h
        GD_L    $3B,#p_gsub
        bsr     t_eq
        dc.l    0
        dc.b    "Dsetpath(GAMES sub): nested directory",0
        even
        GD_L    $3B,#p_dotdot
        bsr     t_eq
        dc.l    0
        dc.b    "Dsetpath(..)",0
        even
        GD_LW   $47,#t_buf,#0
        lea     t_buf,a0
        bsr     t_str
        dc.b    "\games",0,"back in games",0
        even
        GD_L    $41,#p_rel
        bsr     t_eq
        dc.l    0
        dc.b    "Fdelete(REL.TXT) relative",0
        even
        GD_L    $3B,#p_nope
        bsr     t_eq
        dc.l    -34
        dc.b    "Dsetpath(NOPE) = -34",0
        even
        GD_L    $3B,#p_root
        bsr     t_eq
        dc.l    0
        dc.b    "Dsetpath(root)",0
        even
        GD_LW   $47,#t_buf,#0
        lea     t_buf,a0
        bsr     t_str
        dc.b    "\",0,"Dgetpath = root",0
        even
        GD_W    $0E,#Q4DRV-'A'
        move.l  d0,t_map
        bsr     t_info
        dc.b    "Dsetdrv: drive map",0
        even
        btst    #(Q4DRV-'A')&7,t_map+3-((Q4DRV-'A')>>3)
        sne     d0
        and.l   #1,d0
        bsr     t_eq
        dc.l    1
        dc.b    "the drive is in the map",0
        even
        GD_0    $19
        bsr     t_eq
        dc.l    Q4DRV-'A'
        dc.b    "Dgetdrv",0
        even
        GD_LW   $36,#t_buf,#0
        bsr     t_info
        dc.b    "Dfree result (host directory: informative)",0
        even
        move.l  t_buf,d0
        bsr     t_info
        dc.b    "Dfree free clusters",0
        even
        rts

; ------------------------------------------------------------------ errors
t_errors:
        GD_LW   $3D,#p_zdrv,#0
        ext.l   d0
        bsr     t_eq
        dc.l    -46
        dc.b    "Fopen on an unknown drive (-46)",0
        even
        GD_WLL  $3F,#99,#1,#t_buf
        bsr     t_eq
        dc.l    -37
        dc.b    "Fread on a bad handle (-37)",0
        even
        GD_W    $3E,#99
        bsr     t_eq
        dc.l    -37
        dc.b    "Fclose on a bad handle (-37)",0
        even
        GD_0    $77
        bsr     t_eq
        dc.l    -32
        dc.b    "unknown function (-32)",0
        even
        ; the handle table: 16 files open, the 17th fails
        clr.w   t_n
.o      GD_LW   $3D,#p_one,#0
        ext.l   d0
        tst.l   d0
        bmi.s   .full
        move.w  t_n,d1
        add.w   d1,d1
        lea     t_hs,a0
        move.w  d0,0(a0,d1.w)
        addq.w  #1,t_n
        cmp.w   #20,t_n
        blo.s   .o
.full   moveq   #0,d1
        move.w  t_n,d1
        move.l  d0,-(sp)
        move.l  d1,d0
        bsr     t_eq
        dc.l    16
        dc.b    "16 files can be open",0
        even
        move.l  (sp)+,d0
        bsr     t_eq
        dc.l    -35
        dc.b    "the 17th gives -35",0
        even
.cl     move.w  t_n,t_i                 ; close them in the order they were opened
        clr.w   t_j
.cl2    move.w  t_j,d1
        cmp.w   t_i,d1
        bhs.s   .z
        add.w   d1,d1
        lea     t_hs,a0
        move.w  0(a0,d1.w),d0
        GD_W    $3E,d0
        addq.w  #1,t_j
        bra.s   .cl2
.z      rts

; ------------------------------------------------------------------ pexec
t_pexec:
        move.l  #q_systab,qos_systab
        GD_L    $48,#-1
        move.l  d0,t_largest
        ; mode 3: load only
        GD_WLLL $4B,#3,#p_hello,#s_cmd,#0
        move.l  d0,t_a
        bsr     t_ge
        dc.l    $1000
        dc.b    "Pexec(3) returns a basepage",0
        even
        move.l  t_a,a0
        move.l  8(a0),d0
        sub.l   t_a,d0
        bsr     t_eq
        dc.l    $100
        dc.b    "basepage: tbase = base + $100",0
        even
        move.l  t_a,a0
        move.l  $C(a0),d0
        bsr     t_eq
        dc.l    $94
        dc.b    "basepage: text length from the header",0
        even
        move.l  t_a,a0
        move.l  $30(a0),d0
        bsr     t_eq
        dc.l    q_systab
        dc.b    "basepage: system table at +$30",0
        even
        move.l  t_a,a0
        move.b  $80(a0),d0
        ext.w   d0
        ext.l   d0
        bsr     t_eq
        dc.l    3
        dc.b    "basepage: command line length",0
        even
        move.l  t_a,a0
        move.l  8(a0),a1
        move.l  $90(a1),d0              ; the relocated long (chk)
        lea     $80(a1),a2              ; (fname)
        sub.l   a2,d0
        bsr     t_eq
        dc.l    0
        dc.b    "relocation: chk = address of fname",0
        even
        move.l  t_a,d0
        GD_L    $49,d0
        bsr     t_eq
        dc.l    0
        dc.b    "Mfree of the loaded program",0
        even
        GD_L    $48,#-1
        sub.l   t_largest,d0
        bsr     t_eq
        dc.l    0
        dc.b    "memory back to what it was",0
        even
        ; mode 0: load and run
        GD_WLLL $4B,#0,#p_hello,#0,#0
        bsr     t_eq
        dc.l    7
        dc.b    "Pexec(0) returns the exit code (7)",0
        even
        GD_LW   $3D,#p_hout,#0
        move.l  d0,t_h
        bsr     t_ge
        dc.l    0
        dc.b    "the program wrote A:\HELLO5.OUT",0
        even
        GD_WLL  $3F,t_h+2,#8,#t_buf
        bsr     t_eq
        dc.l    2
        dc.b    "read back 2 bytes",0
        even
        lea     t_buf,a0
        move.w  (a0),d0
        ext.l   d0
        and.l   #$FFFF,d0
        bsr     t_eq
        dc.l    $6869
        dc.b    "content is hi",0
        even
        GD_W    $3E,t_h+2
        GD_L    $41,#p_hout
        GD_L    $48,#-1
        sub.l   t_largest,d0
        bsr     t_eq
        dc.l    0
        dc.b    "memory back to what it was after Pexec(0)",0
        even
        GD_WLLL $4B,#0,#p_none,#0,#0
        bsr     t_eq
        dc.l    -33
        dc.b    "Pexec of a missing file: -33",0
        even
        GD_WLLL $4B,#0,#p_pongp,#0,#0
        bsr     t_eq
        dc.l    -66
        dc.b    "Pexec of a file that is no program: -66",0
        even
        GD_0    $4C                     ; Pterm without a Pexec(0): refused
        bsr     t_eq
        dc.l    -32
        dc.b    "Pterm outside of Pexec: -32",0
        even
        rts
