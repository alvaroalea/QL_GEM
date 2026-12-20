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
