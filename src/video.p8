; VERA helpers: 640x480 text/tile layer, text output, frame copies, sprite attributes.

video {
    %option ignore_unused

    const ubyte STAR_GLYPH0 = $f0     ; 16 single-pixel glyphs written over chars $f0-$ff
    const ubyte CH_BLANK = $20
    const ubyte CH_HLINE = $40        ; PETSCII horizontal line
    const ubyte CH_BLOCK = $a0        ; reversed space = solid cell

    ; dynamic 1K frame slots in VRAM bank 1 ($10000-$1AFFF, up to the text map at $1B000),
    ; for 8bpp objects copied from hiram
    const ubyte NUM_SLOTS = 44
    bool[NUM_SLOTS] slot_used

    ; the palette the screen should show; while faded the VRAM palette is black and loads
    ; only go here, so pictures can be set up unseen and then faded in
    uword pal_master = memory("pal_master", 512, 0)
    uword pal_black = memory("pal_black", 512, 0)
    bool faded

    ; layer 1 map location, read back from VERA
    ubyte map_bank
    uword map_addr
    uword map_stride

    sub setup_screen() {
        cx16.set_screen_mode(0)                 ; 80x60 text = 640x480
        cx16.VERA_DC_VIDEO = (cx16.VERA_DC_VIDEO & %10001111) | %00100000   ; layer 1 only; sprites enabled later
        cx16.VERA_L1_CONFIG |= %00001000        ; T256C: tile colour byte is a full 8-bit foreground index
        cx16.VERA_L1_HSCROLL = 0
        cx16.VERA_L1_VSCROLL = 0

        ubyte mb = cx16.VERA_L1_MAPBASE         ; map address bits 16:9
        map_bank = mb >> 7
        map_addr = (mb & $7f) as uword << 9
        map_stride = $0040 << ((cx16.VERA_L1_CONFIG >> 4) & 3)   ; 2 bytes * (32 << width code)

        ; star glyphs: one lit pixel at a random spot in the 8x8 cell
        ubyte tb = cx16.VERA_L1_TILEBASE        ; tile address bits 16:11
        ; note: 'as' binds more loosely than + - * in Prog8, so casts get their own parentheses
        vera_set(tb >> 7, ((tb & $7c) as uword << 9) + (STAR_GLYPH0 as uword) * 8)
        repeat 16 {
            ubyte lit_row = math.rnd() & 7
            ubyte lit_bit = $80 >> (math.rnd() & 7)
            ubyte r
            for r in 0 to 7 {
                if r == lit_row
                    cx16.VERA_DATA0 = lit_bit
                else
                    cx16.VERA_DATA0 = 0
            }
        }
        clear_rows(0, 60)
        sys.memset(pal_black, 512, 0)
        set_black()
        ; every sprite hidden, then sprites on (the splash is made of them)
        hide_sprites(0, 128)
        cx16.VERA_DC_VIDEO |= %01000000
    }

    ; ---------------------------------------------------------------- palette and fades

    sub set_black() {
        ; the screen goes black at once (startup)
        vera_set(1, $fa00)
        repeat 512
            cx16.VERA_DATA0 = 0
        faded = true
    }

    sub write_master() {
        vera_set(1, $fa00)
        uword i
        for i in 0 to 511
            cx16.VERA_DATA0 = @(pal_master + i)
    }

    sub load_palette(str name, ubyte slot) -> bool {
        ; a palette file (VERA format, 2 bytes per colour) into the master palette from 'slot'
        if diskio.load_raw(name, pal_master + (slot as uword) * 2) == 0
            return false
        if not faded
            write_master()
        return true
    }

    sub fade_out() {
        if faded
            return
        fade_to(pal_black)
        faded = true
    }

    sub fade_in() {
        fade_to(pal_master)
        faded = false
    }

    sub fade_to(uword target) {
        ; Adapted from VIDKIT's FadeInPal by Anthony W. Henry (MIT No Attribution):
        ; every step moves each red, green and blue value one notch towards the target palette.
        ; Port 0 reads the palette, port 1 writes the same entries back.
        repeat 15 {
            sys.waitvsync()
            sound.update()
            cx16.VERA_CTRL = 1
            cx16.VERA_ADDR_L = 0
            cx16.VERA_ADDR_M = $fa
            cx16.VERA_ADDR_H = %00010001
            cx16.VERA_CTRL = 0
            cx16.VERA_ADDR_L = 0
            cx16.VERA_ADDR_M = $fa
            cx16.VERA_ADDR_H = %00010001
            uword t = target
            repeat 256 {
                ubyte gb_in = cx16.VERA_DATA0
                ubyte r_in = cx16.VERA_DATA0 & $0f
                ubyte gb_out = @(t)
                ubyte r_out = @(t + 1) & $0f
                t += 2
                ubyte g = step_to(gb_in >> 4, gb_out >> 4)
                ubyte b = step_to(gb_in & $0f, gb_out & $0f)
                cx16.VERA_DATA1 = (g << 4) | b
                cx16.VERA_DATA1 = step_to(r_in, r_out)
            }
        }
    }

    sub step_to(ubyte v, ubyte goal) -> ubyte {
        if v < goal
            return v + 1
        if v > goal
            return v - 1
        return v
    }

    sub hide_sprites(ubyte first, ubyte count) {
        sprite_regs(first)
        repeat count
            sprite_off()
    }

    sub restore_screen() {
        sprites.reset(1, 127)
        cx16.VERA_L1_CONFIG &= %11110111
        cx16.VERA_DC_VIDEO &= %10111111         ; sprites off
        cx16.set_screen_mode(0)
        palette.set_default16()
        txt.clear_screen()
    }

    sub vera_set(ubyte bank, uword addr) {
        ; VERA data port 0 address, auto-increment 1
        cx16.VERA_CTRL = 0
        cx16.VERA_ADDR_L = lsb(addr)
        cx16.VERA_ADDR_M = msb(addr)
        cx16.VERA_ADDR_H = bank | %00010000
    }

    sub text_at(ubyte col, ubyte row) {
        vera_set(map_bank, map_addr + (row as uword) * map_stride + (col as uword) * 2)
    }

    sub clear_rows(ubyte first, ubyte count) {
        ubyte row
        for row in first to first + count - 1 {
            text_at(0, row)
            repeat 80 {
                cx16.VERA_DATA0 = CH_BLANK
                cx16.VERA_DATA0 = 0
            }
        }
    }

    sub put_tile(ubyte col, ubyte row, ubyte ch, ubyte color) {
        text_at(col, row)
        cx16.VERA_DATA0 = ch
        cx16.VERA_DATA0 = color
    }

    sub put_text(ubyte col, ubyte row, str s, ubyte color) {
        text_at(col, row)
        ubyte i = 0
        while s[i] != 0 {
            cx16.VERA_DATA0 = s[i]
            cx16.VERA_DATA0 = color
            i++
        }
    }

    sub put_centered(ubyte row, str s, ubyte color) {
        put_text(40 - strings.length(s) / 2, row, s, color)
    }

    sub put_number(ubyte col, ubyte row, uword value, ubyte digits, ubyte color) {
        ; right-aligned, zero padded to 'digits' places
        ubyte[5] buf
        ubyte i
        for i in 4 downto 0 {
            buf[i] = lsb(value % 10)
            value /= 10
        }
        text_at(col, row)
        for i in 5 - digits to 4 {
            cx16.VERA_DATA0 = $30 + buf[i]
            cx16.VERA_DATA0 = color
        }
    }

    sub put_right(ubyte col, ubyte row, uword value, ubyte width, ubyte color) {
        ; right-aligned in 'width' cells without leading zeros
        ubyte[5] buf
        ubyte n = 0
        do {
            buf[n] = lsb(value % 10)
            value /= 10
            n++
        } until value == 0
        text_at(col, row)
        while width > n {
            cx16.VERA_DATA0 = CH_BLANK
            cx16.VERA_DATA0 = 0
            width--
        }
        while n != 0 {
            n--
            cx16.VERA_DATA0 = $30 + buf[n]
            cx16.VERA_DATA0 = color
        }
    }

    sub put_number_left(ubyte col, ubyte row, uword value, ubyte width, ubyte color) {
        ; left-aligned without leading zeros, blank padded to 'width' cells
        ubyte[5] buf
        ubyte n = 0
        do {
            buf[n] = lsb(value % 10)
            value /= 10
            n++
        } until value == 0
        text_at(col, row)
        ubyte w = 0
        while n != 0 {
            n--
            cx16.VERA_DATA0 = $30 + buf[n]
            cx16.VERA_DATA0 = color
            w++
        }
        while w < width {
            cx16.VERA_DATA0 = CH_BLANK
            cx16.VERA_DATA0 = 0
            w++
        }
    }

    ; ---------------------------------------------------------------- frame copies

    asmsub copy_to_vera(uword src @R0, ubyte pages @X) clobbers(A, Y) {
        ; copy X pages from src (current RAM bank) to VERA_DATA0, address already set
        %asm {{
            ldy  #0
-           lda  (cx16.r0),y
            sta  cx16.VERA_DATA0
            iny
            lda  (cx16.r0),y
            sta  cx16.VERA_DATA0
            iny
            lda  (cx16.r0),y
            sta  cx16.VERA_DATA0
            iny
            lda  (cx16.r0),y
            sta  cx16.VERA_DATA0
            iny
            bne  -
            inc  cx16.r0+1
            dex
            bne  -
            rts
        }}
    }

    sub copy_frame32(uword gframe, ubyte vbank, uword vaddr) {
        ; 32x32 8bpp frame G: hiram bank HIRAM_FIRST + G/8, offset (G%8)*1024
        cx16.rambank(assets.HIRAM_FIRST + lsb(gframe >> 3))
        vera_set(vbank, vaddr)
        copy_to_vera($a000 + ((lsb(gframe) & 7) as uword << 10), 4)
    }

    sub copy_frame16(ubyte sframe, uword vaddr) {
        ; 16x16 8bpp thrust frame S: hiram bank THRUST_BANK + S/32, offset (S%32)*256
        cx16.rambank(assets.THRUST_BANK + (sframe >> 5))
        vera_set(0, vaddr)
        copy_to_vera($a000 + ((sframe & 31) as uword << 8), 1)
    }

    sub span_ptr(uword rec) -> uword {
        ; select the hiram bank of collision span record 'rec' and return its address
        cx16.rambank(assets.SPAN_BANK + lsb(rec >> 7))
        return $a000 + ((lsb(rec) & 127) as uword << 6)
    }

    ; ---------------------------------------------------------------- dynamic slots

    sub alloc_slot() -> ubyte {
        ubyte s
        for s in 0 to NUM_SLOTS-1 {
            if not slot_used[s] {
                slot_used[s] = true
                return s
            }
        }
        return 255
    }

    sub free_slot(ubyte s) {
        if s < NUM_SLOTS
            slot_used[s] = false
    }

    sub free_all_slots() {
        ubyte s
        for s in 0 to NUM_SLOTS-1
            slot_used[s] = false
    }

    sub slot_addr(ubyte s) -> uword {
        return (s as uword) << 10            ; in VRAM bank 1
    }

    sub slot_acode(ubyte s) -> uword {
        return $0800 + ((s as uword) << 5)   ; sprite address code: VRAM address >> 5
    }

    ; ---------------------------------------------------------------- sprite attributes

    sub sprite_regs(ubyte num) {
        ; point data port 0 at sprite 'num' attributes, auto-increment 1
        cx16.VERA_CTRL = 0
        cx16.VERA_ADDR = $fc00 + (num as uword) * 8
        cx16.VERA_ADDR_H = %00010001
    }

    sub sprite_write(uword acode, ubyte mode, word sx, word sy, ubyte attr7) {
        ; write all 8 attribute bytes at the current data port position, sprite in front of the layers
        cx16.VERA_DATA0 = lsb(acode)
        cx16.VERA_DATA0 = mode | msb(acode)
        cx16.VERA_DATA0 = lsb(sx)
        cx16.VERA_DATA0 = msb(sx)
        cx16.VERA_DATA0 = lsb(sy)
        cx16.VERA_DATA0 = msb(sy)
        cx16.VERA_DATA0 = %00001100
        cx16.VERA_DATA0 = attr7
    }

    sub sprite_off() {
        ; write 8 zero bytes at the current data port position: z-depth 0 hides it
        repeat 8
            cx16.VERA_DATA0 = 0
    }

    sub sprite_set(ubyte num, uword acode, ubyte mode, word sx, word sy, ubyte attr7) {
        sprite_regs(num)
        sprite_write(acode, mode, sx, sy, attr7)
    }

    sub sprite_write_z(uword acode, ubyte mode, word sx, word sy, ubyte attr6, ubyte attr7) {
        ; as sprite_write, with byte 6 (collision mask, z-depth, flips) given
        cx16.VERA_DATA0 = lsb(acode)
        cx16.VERA_DATA0 = mode | msb(acode)
        cx16.VERA_DATA0 = lsb(sx)
        cx16.VERA_DATA0 = msb(sx)
        cx16.VERA_DATA0 = lsb(sy)
        cx16.VERA_DATA0 = msb(sy)
        cx16.VERA_DATA0 = attr6
        cx16.VERA_DATA0 = attr7
    }

    sub sprite_hide(ubyte num) {
        sprite_regs(num)
        sprite_off()
    }

    ; attribute byte 7 values: height<<6 | width<<4 | palette offset
    const ubyte ATTR_32 = %10100000
    const ubyte ATTR_16 = %01010000
    const ubyte ATTR_8 = %00000000
}
