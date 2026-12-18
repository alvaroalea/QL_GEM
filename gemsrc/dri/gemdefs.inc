; gemdefs.inc - names for the numbers that the GEM programs use
; (GEMDOS/BIOS/XBIOS functions, AES opcodes of GEMBIND.H of the GEM/3
; sources, object types, flags and states of OBDEFS.H, structures)
; written by tools/prgannot.py

; trap #2: d0 = function
TRAP2_VDI                equ     $73
TRAP2_AES                equ     $c8

; GEMDOS (trap #1)
GEMDOS_Pterm0            equ     $00
GEMDOS_Cconin            equ     $01
GEMDOS_Cconout           equ     $02
GEMDOS_Cauxin            equ     $03
GEMDOS_Cauxout           equ     $04
GEMDOS_Cprnout           equ     $05
GEMDOS_Crawio            equ     $06
GEMDOS_Crawcin           equ     $07
GEMDOS_Cnecin            equ     $08
GEMDOS_Cconws            equ     $09
GEMDOS_Cconrs            equ     $0a
GEMDOS_Cconis            equ     $0b
GEMDOS_Dsetdrv           equ     $0e
GEMDOS_Cconos            equ     $10
GEMDOS_Cprnos            equ     $11
GEMDOS_Cauxis            equ     $12
GEMDOS_Cauxos            equ     $13
GEMDOS_Dgetdrv           equ     $19
GEMDOS_Fsetdta           equ     $1a
GEMDOS_Super             equ     $20
GEMDOS_Tgetdate          equ     $2a
GEMDOS_Tsetdate          equ     $2b
GEMDOS_Tgettime          equ     $2c
GEMDOS_Tsettime          equ     $2d
GEMDOS_Fgetdta           equ     $2f
GEMDOS_Sversion          equ     $30
GEMDOS_Ptermres          equ     $31
GEMDOS_Dfree             equ     $36
GEMDOS_Dcreate           equ     $39
GEMDOS_Ddelete           equ     $3a
GEMDOS_Dsetpath          equ     $3b
GEMDOS_Fcreate           equ     $3c
GEMDOS_Fopen             equ     $3d
GEMDOS_Fclose            equ     $3e
GEMDOS_Fread             equ     $3f
GEMDOS_Fwrite            equ     $40
GEMDOS_Fdelete           equ     $41
GEMDOS_Fseek             equ     $42
GEMDOS_Fattrib           equ     $43
GEMDOS_Fdup              equ     $45
GEMDOS_Fforce            equ     $46
GEMDOS_Dgetpath          equ     $47
GEMDOS_Malloc            equ     $48
GEMDOS_Mfree             equ     $49
GEMDOS_Mshrink           equ     $4a
GEMDOS_Pexec             equ     $4b
GEMDOS_Pterm             equ     $4c
GEMDOS_Fsfirst           equ     $4e
GEMDOS_Fsnext            equ     $4f
GEMDOS_Frename           equ     $56
GEMDOS_Fdatime           equ     $57

; BIOS (trap #13)
BIOS_Getmpb              equ     $00
BIOS_Bconstat            equ     $01
BIOS_Bconin              equ     $02
BIOS_Bconout             equ     $03
BIOS_Rwabs               equ     $04
BIOS_Setexc              equ     $05
BIOS_Tickcal             equ     $06
BIOS_Getbpb              equ     $07
BIOS_Bcostat             equ     $08
BIOS_Mediach             equ     $09
BIOS_Drvmap              equ     $0a
BIOS_Kbshift             equ     $0b

; XBIOS (trap #14)
XBIOS_Initmouse          equ     $00
XBIOS_Physbase           equ     $02
XBIOS_Logbase            equ     $03
XBIOS_Getrez             equ     $04
XBIOS_Setscreen          equ     $05
XBIOS_Setpalette         equ     $06
XBIOS_Setcolor           equ     $07
XBIOS_Floprd             equ     $08
XBIOS_Flopwr             equ     $09
XBIOS_Flopfmt            equ     $0a
XBIOS_Mfpint             equ     $0c
XBIOS_Iorec              equ     $0d
XBIOS_Rsconf             equ     $0e
XBIOS_Keytbl             equ     $0f
XBIOS_Random             equ     $11
XBIOS_Protobt            equ     $12
XBIOS_Flopver            equ     $13
XBIOS_Scrdmp             equ     $14
XBIOS_Cursconf           equ     $15
XBIOS_Settime            equ     $16
XBIOS_Gettime            equ     $17
XBIOS_Bioskeys           equ     $18
XBIOS_Ikbdws             equ     $19
XBIOS_Jdisint            equ     $1a
XBIOS_Jenabint           equ     $1b
XBIOS_Giaccess           equ     $1c
XBIOS_Offgibit           equ     $1d
XBIOS_Ongibit            equ     $1e
XBIOS_Xbtimer            equ     $1f
XBIOS_Dosound            equ     $20
XBIOS_Setprt             equ     $21
XBIOS_Kbdvbase           equ     $22
XBIOS_Kbrate             equ     $23
XBIOS_Prtblk             equ     $24
XBIOS_Vsync              equ     $25
XBIOS_Supexec            equ     $26
XBIOS_Puntaes            equ     $27

; AES opcodes (control[0])
OP_APPL_INIT             equ     10
OP_APPL_READ             equ     11
OP_APPL_WRITE            equ     12
OP_APPL_FIND             equ     13
OP_APPL_TPLAY            equ     14
OP_APPL_TRECORD          equ     15
OP_APPL_BVSET            equ     16
OP_APPL_EXIT             equ     19
OP_EVNT_KEYBD            equ     20
OP_EVNT_BUTTON           equ     21
OP_EVNT_MOUSE            equ     22
OP_EVNT_MESAG            equ     23
OP_EVNT_TIMER            equ     24
OP_EVNT_MULTI            equ     25
OP_EVNT_DCLICK           equ     26
OP_MENU_BAR              equ     30
OP_MENU_ICHECK           equ     31
OP_MENU_IENABLE          equ     32
OP_MENU_TNORMAL          equ     33
OP_MENU_TEXT             equ     34
OP_MENU_REGISTER         equ     35
OP_MENU_UNREGISTER       equ     36
OP_MENU_CLICK            equ     37
OP_OBJC_ADD              equ     40
OP_OBJC_DELETE           equ     41
OP_OBJC_DRAW             equ     42
OP_OBJC_FIND             equ     43
OP_OBJC_OFFSET           equ     44
OP_OBJC_ORDER            equ     45
OP_OBJC_EDIT             equ     46
OP_OBJC_CHANGE           equ     47
OP_FORM_DO               equ     50
OP_FORM_DIAL             equ     51
OP_FORM_ALERT            equ     52
OP_FORM_ERROR            equ     53
OP_FORM_CENTER           equ     54
OP_FORM_KEYBD            equ     55
OP_FORM_BUTTON           equ     56
OP_PROC_CREATE           equ     60
OP_PROC_RUN              equ     61
OP_PROC_DELETE           equ     62
OP_PROC_INFO             equ     63
OP_PROC_MALLOC           equ     64
OP_PROC_SWITCH           equ     66
OP_PROC_SHRINK           equ     67
OP_GRAF_RUBBOX           equ     70
OP_GRAF_DRAGBOX          equ     71
OP_GRAF_MBOX             equ     72
OP_GRAF_GROWBOX          equ     73
OP_GRAF_SHRINKBOX        equ     74
OP_GRAF_WATCHBOX         equ     75
OP_GRAF_SLIDEBOX         equ     76
OP_GRAF_HANDLE           equ     77
OP_GRAF_MOUSE            equ     78
OP_GRAF_MKSTATE          equ     79
OP_SCRP_READ             equ     80
OP_SCRP_WRITE            equ     81
OP_SCRP_PUT              equ     82
OP_FSEL_INPUT            equ     90
OP_WIND_CREATE           equ     100
OP_WIND_OPEN             equ     101
OP_WIND_CLOSE            equ     102
OP_WIND_DELETE           equ     103
OP_WIND_GET              equ     104
OP_WIND_SET              equ     105
OP_WIND_FIND             equ     106
OP_WIND_UPDATE           equ     107
OP_WIND_CALC             equ     108
OP_RSRC_LOAD             equ     110
OP_RSRC_FREE             equ     111
OP_RSRC_GADDR            equ     112
OP_RSRC_SADDR            equ     113
OP_RSRC_OBFIX            equ     114
OP_SHEL_READ             equ     120
OP_SHEL_WRITE            equ     121
OP_SHEL_GET              equ     122
OP_SHEL_PUT              equ     123
OP_SHEL_FIND             equ     124
OP_SHEL_ENVRN            equ     125
OP_SHEL_RDEF             equ     126
OP_SHEL_WDEF             equ     127
OP_XGRF_STEPCALC         equ     130
OP_XGRF_2BOX             equ     131

; object types (ob_type)
G_BOX           equ     20
G_TEXT          equ     21
G_BOXTEXT       equ     22
G_IMAGE         equ     23
G_USERDEF       equ     24
G_IBOX          equ     25
G_BUTTON        equ     26
G_BOXCHAR       equ     27
G_STRING        equ     28
G_FTEXT         equ     29
G_FBOXTEXT      equ     30
G_ICON          equ     31
G_TITLE         equ     32

; object flags (ob_flags)
OF_SELECTABLE   equ     $0001
OF_DEFAULT      equ     $0002
OF_EXIT         equ     $0004
OF_EDITABLE     equ     $0008
OF_RBUTTON      equ     $0010
OF_LASTOB       equ     $0020
OF_TOUCHEXIT    equ     $0040
OF_HIDETREE     equ     $0080
OF_INDIRECT     equ     $0100

; object states (ob_state)
OS_SELECTED     equ     $0001
OS_CROSSED      equ     $0002
OS_CHECKED      equ     $0004
OS_DISABLED     equ     $0008
OS_OUTLINED     equ     $0010
OS_SHADOWED     equ     $0020

; OBJECT (24 bytes): the tree of a dialog, a menu or the desktop
OB_NEXT         equ     0       ; word: next sibling (-1: none)
OB_HEAD         equ     2       ; word: first child
OB_TAIL         equ     4       ; word: last child
OB_TYPE         equ     6       ; word
OB_FLAGS        equ     8       ; word
OB_STATE        equ     10      ; word
OB_SPEC         equ     12      ; long: string, TEDINFO, ICONBLK... or colour word
OB_X            equ     16      ; word, relative to the parent
OB_Y            equ     18
OB_W            equ     20
OB_H            equ     22
OB_SIZE         equ     24

; the AES parameter arrays (offsets in words)
; control[0]=opcode [1]=ints in [2]=ints out [3]=addresses in [4]=addresses out
; global[0]=version [1]=number of applications [2]=ap_id

; window gadget kinds (wind_create)
NAME            equ     $0001
CLOSER          equ     $0002
FULLER          equ     $0004
MOVER           equ     $0008
INFO            equ     $0010
SIZER           equ     $0020
UPARROW         equ     $0040
DNARROW         equ     $0080
VSLIDE          equ     $0100
LFARROW         equ     $0200
RTARROW         equ     $0400
HSLIDE          equ     $0800

; messages (msg[0])
MN_SELECTED     equ     10
WM_REDRAW       equ     20
WM_TOPPED       equ     21
WM_CLOSED       equ     22
WM_FULLED       equ     23
WM_ARROWED      equ     24
WM_HSLID        equ     25
WM_VSLID        equ     26
WM_SIZED        equ     27
WM_MOVED        equ     28
WM_NEWTOP       equ     29
AC_OPEN         equ     40
AC_CLOSE        equ     41

