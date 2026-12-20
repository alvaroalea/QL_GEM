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
