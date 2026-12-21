; qdos.inc - QDOS calls used by the QDOS port (numbers taken from the
; disassembly of qdos-gcc's libc.a and checked by running them: phase0/)
; trap #1 (managers)
MT_INF          equ     0               ; -> d1 = job id of the caller
MT_FRJOB        equ     5               ; d1 = job, d3 = error code
MT_FREE         equ     6               ; -> d1 = free memory
MT_DMODE        equ     16              ; d1 = mode, d2 = display (-1: read)
MT_ALCHP        equ     24              ; d1 = size, d2 = owner (-1: self) -> a0
MT_RECHP        equ     25              ; a0 = block
; trap #2 (open/close)
IO_OPEN         equ     1               ; d1 = owner job, d3 = mode, a0 = name -> a0
IO_CLOSE        equ     2               ; a0 = channel
; trap #3 (input/output); a0 = channel, d3 = timeout
IO_FBYTE        equ     1               ; -> d1.b = byte
SD_DCUR         equ     15
SD_CLEAR        equ     32
; errors
ERR_NC          equ     -1
; more trap #1
MT_RCLCK        equ     19              ; -> d1 = seconds since 1961-01-01
MT_IPCOM        equ     17              ; a3 = command block -> d1.b
MT_LXINT        equ     26              ; a0 = link {next, routine}
MT_RXINT        equ     27
MT_LPOLL        equ     28
MT_RPOLL        equ     29
MT_SUSJB        equ     8               ; d1 = job, d3 = frames, a1 = flag
MT_ALRES        equ     14
; trap #2 / #3
IO_DELET        equ     4
IO_FSTRG        equ     3               ; d2 = bytes, a1 = buffer -> d1 = count
IO_SSTRG        equ     7               ; d2 = bytes, a1 = buffer
; errors
ERR_EF          equ     -10
; more file system calls (trap #3)
FS_POSAB        equ     66              ; d1 = position -> d1
FS_POSRE        equ     67              ; d1 = offset (signed) -> d1
FS_MDINF        equ     69              ; a1 = 16 byte name buffer -> d1 = free | good << 16
FS_HEADR        equ     71              ; d2 = length, a1 = buffer -> d1 = bytes
FS_RENAME       equ     74              ; a1 = new name (QL string, no device)
ERR_NF          equ     -7
ERR_EX          equ     -8
ERR_IU          equ     -9
; GEMDOS errors
E_OK            equ     0
E_ERROR         equ     -1
E_INVFN         equ     -32
E_FILNF         equ     -33
E_PTHNF         equ     -34
E_NHNDL         equ     -35
E_ACCDN         equ     -36
E_IHNDL         equ     -37
E_NSMEM         equ     -39
E_PLFMT         equ     -66
E_IMBA          equ     -40
E_DRIVE         equ     -46
E_NMFIL         equ     -49
E_WRITF         equ     -10
FS_FLUSH       equ     65
FS_HEADS       equ     70              ; a1 = 14 byte header, d2 = 14
; console and clock (QOS: Cconws, Fwrite to the console, Tsetdate...)
IO_PEND         equ     0               ; -> d0 = 0 if a byte is waiting
IO_FLINE        equ     2               ; d2 = max bytes, a1 = buffer -> d1 = count (with the LF)
IO_SBYTE        equ     5               ; d1.b = byte
MT_SCLCK        equ     20              ; d1 = seconds since 1961-01-01
