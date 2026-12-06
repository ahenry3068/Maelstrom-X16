; Sound: the original's 4-channel mixer (maclib/Mac_Sound.cpp) feeding VERA PCM.
; 8-bit signed mono samples live in banked RAM: the full set from bank 64 on 1 MB+ machines,
; a smaller set at half the sample rate in banks 59-63 on a 512 KB machine.
; The mixer is fed from the main loop: update() works out from the 60 Hz jiffy clock how many
; samples have played since the last call and mixes that many more.

sound {
    %option ignore_unused

    ; sound ids (Maelstrom_Globals.h)
    const ubyte SHOT = 100
    const ubyte MULTIPLIER = 101
    const ubyte EXPLOSION = 102
    const ubyte SHIP_HIT = 103
    const ubyte BOOM1 = 104
    const ubyte BOOM2 = 105
    const ubyte MULT_GONE = 106
    const ubyte MULT_SHOT = 107
    const ubyte STEEL_HIT = 108
    const ubyte BONK = 109
    const ubyte RIFF = 110
    const ubyte PRIZE_APPEARS = 111
    const ubyte GOT_PRIZE = 112
    const ubyte GAME_OVER = 113
    const ubyte NEW_LIFE = 114
    const ubyte BONUS_APPEARS = 115
    const ubyte BONUS_SHOT = 116
    const ubyte NO_BONUS = 117
    const ubyte GRAV_APPEARS = 118
    const ubyte HOMING_APPEARS = 119
    const ubyte SHIELD_ON = 120
    const ubyte NO_SHIELD = 121
    const ubyte NOVA_APPEARS = 122
    const ubyte NOVA_BOOM = 123
    const ubyte LUCKY = 124
    const ubyte DAMAGED_APPEARS = 125
    const ubyte SAVED_SHIP = 126
    const ubyte FUNK = 127
    const ubyte ENEMY_APPEARS = 128
    const ubyte PRETTY_GOOD = 131
    const ubyte THRUSTER = 132
    const ubyte ENEMY_FIRE = 133
    const ubyte FREEZE = 134
    const ubyte IDIOT = 135
    const ubyte PAUSE = 136

    const ubyte NUM_CH = 4
    const ubyte MAX_JIFFIES = 12          ; never mix more than 12/60 s at once

    bool enabled
    bool full_set
    ubyte volume = 8                      ; 0-8 like the original's sound level; 8 = loudest
    ubyte[9] vera_volume = [0, 4, 6, 8, 10, 11, 12, 14, 15]
    ubyte per_jiffy_int                   ; samples per 1/60 s, 8.8 fixed point
    ubyte per_jiffy_frac
    ubyte acc_frac
    uword last_jiffy

    ; channel state (read and written by the assembly mixer)
    ubyte[NUM_CH] ch_on
    ubyte[NUM_CH] ch_bank
    ubyte[NUM_CH] ch_plo
    ubyte[NUM_CH] ch_phi
    ubyte[NUM_CH] ch_llo
    ubyte[NUM_CH] ch_lhi
    ubyte[NUM_CH] ch_prio
    ubyte[NUM_CH] ch_id
    ubyte[NUM_CH] ch_loop
    ubyte[NUM_CH] ch_restart

    ; mixer scratch
    ubyte[256] mix_lo
    ubyte[256] mix_hi
    ubyte mix_n
    ubyte mix_ch
    ubyte mix_o
    ubyte mix_run
    ubyte mix_t

    sub load() -> bool {
        ; pick the set by the amount of banked RAM, load it, start the PCM output
        enabled = false
        full_set = cx16.numbanks() > assets.SND_FULL_LAST
        if full_set {
            cx16.rambank(assets.SND_FULL_BANK)
            if diskio.load_raw("sndfull.bin", $a000) == 0
                return false
        } else {
            cx16.rambank(assets.SND_LITE_BANK)
            if diskio.load_raw("sndlite.bin", $a000) == 0
                return false
        }
        return true
    }

    sub start() {
        ubyte c
        for c in 0 to NUM_CH-1 {
            ch_on[c] = 0
            ch_loop[c] = 0
            ch_restart[c] = 0
        }
        cx16.VERA_AUDIO_RATE = 0
        cx16.VERA_AUDIO_CTRL = %10000000 | vera_volume[volume]    ; reset FIFO, 8-bit mono
        if full_set {
            ; 11062.5 Hz = 184.375 samples per jiffy
            per_jiffy_int = 184
            per_jiffy_frac = 96
        } else {
            ; 5722 Hz = 95.37 samples per jiffy
            per_jiffy_int = 95
            per_jiffy_frac = 94
        }
        acc_frac = 0
        mix_lo[0] = 0                         ; (the mixer scratch is otherwise only used from assembly)
        mix_hi[0] = 0
        mix_n = 0
        mix_ch = 0
        mix_o = 0
        mix_run = 0
        mix_t = 0
        ; a little silence first so the FIFO never runs dry between frames
        repeat (per_jiffy_int as uword) * 3
            cx16.VERA_AUDIO_DATA = 0
        if full_set
            cx16.VERA_AUDIO_RATE = assets.SND_FULL_RATE
        else
            cx16.VERA_AUDIO_RATE = assets.SND_LITE_RATE
        last_jiffy = cbm.RDTIM16()
        enabled = true
    }

    sub set_volume(ubyte v) {
        if v > 8
            v = 8
        volume = v
        ; volume bits only: writing bit 7 would reset the FIFO
        cx16.VERA_AUDIO_CTRL = vera_volume[volume]
    }

    sub stop() {
        enabled = false
        cx16.VERA_AUDIO_RATE = 0
        cx16.VERA_AUDIO_CTRL = %10000000
    }

    ; ---------------------------------------------------------------- playing

    sub length_of(ubyte id) -> uword {
        if id < assets.SND_FIRST_ID or id >= assets.SND_FIRST_ID + assets.SND_COUNT
            return 0
        ubyte i = id - assets.SND_FIRST_ID
        if full_set
            return assets.snd_full_len[i]
        return assets.snd_lite_len[i]
    }

    sub begin(ubyte c, ubyte id, ubyte prio, bool looping) {
        ubyte i = id - assets.SND_FIRST_ID
        uword saddr
        uword slen
        ch_on[c] = 0
        if full_set {
            ch_bank[c] = assets.snd_full_bank[i]
            saddr = assets.snd_full_addr[i]
            slen = assets.snd_full_len[i]
        } else {
            ch_bank[c] = assets.snd_lite_bank[i]
            saddr = assets.snd_lite_addr[i]
            slen = assets.snd_lite_len[i]
        }
        ch_plo[c] = lsb(saddr)
        ch_phi[c] = msb(saddr)
        ch_llo[c] = lsb(slen)
        ch_lhi[c] = msb(slen)
        ch_prio[c] = prio
        ch_id[c] = id
        ch_loop[c] = looping as ubyte
        ch_restart[c] = 0
        ch_on[c] = 1
    }

    sub play(ubyte id, ubyte prio) {
        ; PlaySound(id, priority): a free channel, else one playing something less important
        if not enabled or length_of(id) == 0
            return
        ubyte c
        for c in 0 to NUM_CH-1 {
            if ch_on[c] == 0 {
                begin(c, id, prio, false)
                return
            }
        }
        for c in 0 to NUM_CH-1 {
            if prio > ch_prio[c] {
                begin(c, id, prio, false)
                return
            }
        }
    }

    sub play_on(ubyte id, ubyte prio, ubyte c, bool looping) {
        ; PlaySound(id, priority, channel): only if that channel is free or less important
        if not enabled or length_of(id) == 0
            return
        if ch_on[c] != 0 and prio <= ch_prio[c]
            return
        begin(c, id, prio, looping)
    }

    sub halt_all() {
        ubyte c
        for c in 0 to NUM_CH-1 {
            ch_on[c] = 0
            ch_loop[c] = 0
        }
    }

    sub halt_id(ubyte id) {
        ubyte c
        for c in 0 to NUM_CH-1 {
            if ch_on[c] != 0 and ch_id[c] == id {
                ch_on[c] = 0
                ch_loop[c] = 0
            }
        }
    }

    sub playing(ubyte id) -> bool {
        ; Playing(id); id 0 = any sound at all
        ubyte c
        for c in 0 to NUM_CH-1 {
            if ch_on[c] != 0 and (id == 0 or ch_id[c] == id)
                return true
        }
        return false
    }

    ; ---------------------------------------------------------------- mixing

    sub update() {
        ; mix as many samples as have played since the last call
        if not enabled
            return
        uword now = cbm.RDTIM16()
        uword elapsed = now - last_jiffy
        last_jiffy = now
        if elapsed == 0
            return
        if elapsed > MAX_JIFFIES
            elapsed = MAX_JIFFIES
        uword fr = elapsed * per_jiffy_frac + acc_frac
        acc_frac = lsb(fr)
        uword total = elapsed * per_jiffy_int + msb(fr)
        while total != 0 {
            if (cx16.VERA_AUDIO_CTRL & $80) != 0
                break                         ; FIFO full: we are ahead, skip the rest
            ubyte n = 255
            if total < 255
                n = lsb(total)
            mix_block(n)
            total -= n
            ; looping sounds (the thruster) start over when they end
            ubyte c
            for c in 0 to NUM_CH-1 {
                if ch_restart[c] != 0 {
                    ch_restart[c] = 0
                    begin(c, ch_id[c], ch_prio[c], true)
                }
            }
        }
    }

    asmsub mix_block(ubyte n @A) clobbers(A, X, Y) {
        ; mix n (1-255) samples of every playing channel and write them to the VERA PCM FIFO.
        ; Per sample: sum of signed channel samples, halved (the original's volume 4 of 8), clipped.
        %asm {{
            sta  p8v_mix_n
            tax
            lda  #0
-           dex
            sta  p8v_mix_lo,x
            sta  p8v_mix_hi,x
            cpx  #0
            bne  -

            stz  p8v_mix_ch
_chloop     ldx  p8v_mix_ch
            lda  p8v_ch_on,x
            bne  +
            jmp  _nextch
+           stz  p8v_mix_o

_run        lda  p8v_mix_n              ; run = samples left in this block
            sec
            sbc  p8v_mix_o
            bne  +
            jmp  _nextch
+           sta  p8v_mix_run
            ldx  p8v_mix_ch
            lda  p8v_ch_lhi,x           ; ... but no more than the sound has left
            bne  +
            lda  p8v_ch_llo,x
            cmp  p8v_mix_run
            bcs  +
            sta  p8v_mix_run
+           lda  p8v_ch_plo,x           ; ... and not past the end of this page
            beq  +
            eor  #$ff
            clc
            adc  #1
            cmp  p8v_mix_run
            bcs  +
            sta  p8v_mix_run
+           lda  p8v_ch_bank,x
            sta  $00                    ; RAM bank
            lda  p8v_ch_plo,x
            sta  cx16.r0
            lda  p8v_ch_phi,x
            sta  cx16.r0+1
            ldx  p8v_mix_o
            ldy  #0
_add        lda  (cx16.r0),y
            bmi  _neg
            clc
            adc  p8v_mix_lo,x
            sta  p8v_mix_lo,x
            bcc  _addnext
            inc  p8v_mix_hi,x
            bra  _addnext
_neg        clc
            adc  p8v_mix_lo,x
            sta  p8v_mix_lo,x
            bcs  _addnext
            dec  p8v_mix_hi,x
_addnext    inx
            iny
            cpy  p8v_mix_run
            bne  _add
            stx  p8v_mix_o

            ldx  p8v_mix_ch             ; pointer += run, wrapping into the next RAM bank
            lda  p8v_ch_plo,x
            clc
            adc  p8v_mix_run
            sta  p8v_ch_plo,x
            bcc  +
            inc  p8v_ch_phi,x
            lda  p8v_ch_phi,x
            cmp  #$c0
            bne  +
            lda  #$a0
            sta  p8v_ch_phi,x
            inc  p8v_ch_bank,x
+           lda  p8v_ch_llo,x           ; length -= run
            sec
            sbc  p8v_mix_run
            sta  p8v_ch_llo,x
            bcs  +
            dec  p8v_ch_lhi,x
+           lda  p8v_ch_llo,x
            ora  p8v_ch_lhi,x
            beq  +
            jmp  _run
+           stz  p8v_ch_on,x            ; finished
            lda  p8v_ch_loop,x
            beq  _nextch
            lda  #1
            sta  p8v_ch_restart,x

_nextch     inc  p8v_mix_ch
            lda  p8v_mix_ch
            cmp  #4
            beq  +
            jmp  _chloop

+           ldx  #0                     ; halve, clip to -128..127, output
_out        lda  p8v_mix_hi,x
            cmp  #$80
            ror  a
            sta  p8v_mix_t
            lda  p8v_mix_lo,x
            ror  a
            ldy  p8v_mix_t
            beq  _pos
            cpy  #$ff
            beq  _negv
            cpy  #$80
            bcs  _lo
            lda  #$7f
            bra  _store
_lo         lda  #$80
            bra  _store
_pos        cmp  #$80
            bcc  _store
            lda  #$7f
            bra  _store
_negv       cmp  #$80
            bcs  _store
            lda  #$80
_store      sta  cx16.VERA_AUDIO_DATA
            inx
            cpx  p8v_mix_n
            bne  _out
            rts
        }}
    }
}
