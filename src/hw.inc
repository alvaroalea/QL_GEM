; =============================================================================
; hw.inc - Sinclair QL + Trump Card + QICT OS card hardware definitions
; =============================================================================

; ---- ZX8302 peripheral chip (see Minerva inc/pc) ----
PC_CLOCK        equ     $18000          ; RTC, seconds (long)
PC_TCTRL        equ     $18002          ; transmit control (write)
PC_IPCWR        equ     $18003          ; IPC write  %000011x0 / %00001110
PC_IPCRD        equ     $18020          ; IPC read: bit7 data, bit6 busy
PC_MCTRL        equ     $18020          ; microdrive control (write)
PC_INTR         equ     $18021          ; read: pending ints 4..0, bit5 = 32768 Hz
                                        ; write: 7..5 masks, 4..0 clear
PC_INTRF        equ     $08             ; frame interrupt
PC_INTRE        equ     $10             ; external interrupt
PC_INTRI        equ     $02             ; IPC interface interrupt

; ---- ZX8301 ----
MC_STAT         equ     $18063          ; display control: 0 = mode 4, scr 0, on
SCREEN          equ     $20000          ; screen 0, 512x256 mode 4, 128 bytes/line

; ---- IPC (8049) commands ----
IPC_STAT        equ     1
IPC_RDKB        equ     8
IPC_INSO        equ     10              ; initiate sound

; ---- Trump Card floppy controller ----
FDC             equ     $1C000          ; WD1770: +0 cmd/stat +1 trk +2 sec +3 data
FDC_CMD         equ     0
FDC_STAT        equ     0
FDC_TRK         equ     1
FDC_SEC         equ     2
FDC_DATA        equ     3
FDCCTL          equ     $1E000          ; drive control latch (write only)
                                        ; D0=DS1 D1=DS0 D2=MOTOR D3=SIDE D4=DS3 D5=DS2
FDCTL_MOTOR     equ     $04
FDCTL_SIDE      equ     $08

; WD1770 commands (h=1: no spin-up sequence, motor is driven by FDCCTL)
WD_RESTORE      equ     $08
WD_SEEK         equ     $18
WD_READ         equ     $88
WD_WRITE        equ     $AA             ; P=1 (no precompensation), as Trump Card
WD_WTRACK       equ     $FA
WD_FINT         equ     $D0
WD_E            equ     $04             ; 30 ms head settle on type II/III

; ---- QICT OS card ----
; Writing a byte to $3FE toggles (original board) / sets (latch mod) the
; flip-flop that overlays 1 KB of RAM on $000-$3FF. NEVER write to $3FE/$3FF
; once CP/M runs: exception vector 255 is not usable.
OSCARD_TOGGLE   equ     $3FE
