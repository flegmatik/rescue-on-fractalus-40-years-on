; patch.inc - redirect the game's VVBLKI stores into hook.s "chain" and put
; the hook's VBI entry into VVBLKI (shared by installer_hr.s and init.s).
; Expects NMIs off. The four sites install a VBI routine with
; sta $0222 / sta $0223; their operands become chain / chain+1.
HOOK_VBI = $0480                ; hook.s entry (first byte of CODE)
CHAIN    = $0483                ; hook.s: .word right after "jmp vbi_body"
VVBLKI   = $0222

.macro site lo_operand, hi_operand
        lda #<CHAIN
        sta lo_operand
        lda #>CHAIN
        sta lo_operand+1
        lda #<(CHAIN+1)
        sta hi_operand
        lda #>(CHAIN+1)
        sta hi_operand+1
.endmacro

.macro patch_vbi
        site $3D4D, $3D52       ; -> $53C5
        site $3E3A, $3E3F       ; -> $4FE1 (flight)
        site $52BA, $52BF       ; -> $52A5
        site $5C96, $5C9B       ; -> $52D0
        lda VVBLKI              ; whatever runs now continues behind the hook
        sta CHAIN
        lda VVBLKI+1
        sta CHAIN+1
        lda #<HOOK_VBI
        sta VVBLKI
        lda #>HOOK_VBI
        sta VVBLKI+1
.endmacro
