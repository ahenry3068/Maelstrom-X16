; High scores (scores.cpp): 10 entries of name, score and wave, saved to maelstrom.hi.
; Record layout, 24 bytes: name as 15 ASCII characters + 0, score as 7 decimal digits, wave.

scores {
    %option ignore_unused

    const ubyte NUM = 10
    const ubyte REC = 24
    const ubyte NAME_LEN = 15
    const ubyte SCORE_OFS = 16
    const ubyte WAVE_OFS = 23
    const uword FILE_SIZE = 2 + NUM * REC

    ubyte[FILE_SIZE] table             ; 'M','2' (ASCII names), then the 10 records
    ubyte last_high = 255              ; entry made by the last game, shown highlighted

    sub load() {
        if diskio.load_raw("maelstrom.hi", &table) == 0 or table[0] != $4d or table[1] != $32
            defaults()
    }

    sub defaults() {
        ; the original's shipped score list
        table[0] = $4d
        table[1] = $32
        sys.memcopy(&assets.default_scores, &table + 2, NUM * REC)
    }

    sub zap() {
        ; ZapHighScores(): everything cleared to empty names and zero
        sys.memset(&table + 2, NUM * REC, 0)
        last_high = 255
        save()
    }

    sub save() {
        table[0] = $4d
        table[1] = $32
        diskio.delete("maelstrom.hi")
        void diskio.save_raw("maelstrom.hi", &table, FILE_SIZE)
    }

    sub rec(ubyte i) -> uword {
        return &table + 2 + (i as uword) * REC
    }

    sub find_place(uword digits) -> ubyte {
        ; first entry the 7-digit score beats (strictly greater, like the original), else 255
        ubyte i
        for i in 0 to NUM-1 {
            uword r = rec(i) + SCORE_OFS
            ubyte d
            for d in 0 to 6 {
                if digits[d] > r[d]
                    return i
                if digits[d] < r[d]
                    break
            }
        }
        return 255
    }

    sub insert(ubyte i, uword digits, ubyte wave) {
        ; move the lower entries down one and put an empty-named entry at i
        ubyte j = NUM - 1
        while j > i {
            sys.memcopy(rec(j - 1), rec(j), REC)
            j--
        }
        uword r = rec(i)
        sys.memset(r, SCORE_OFS, 0)
        sys.memcopy(digits, r + SCORE_OFS, 7)
        r[WAVE_OFS] = wave
        last_high = i
    }

    sub set_name(ubyte i, uword name, ubyte length) {
        uword r = rec(i)
        sys.memset(r, SCORE_OFS, 0)
        if length != 0
            sys.memcopy(name, r, length)
    }
}
