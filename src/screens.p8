; Title, controls, zap-scores, about and game-over screens (main.cpp, controls.cpp,
; scores.cpp, netlogic/game.cpp DoGameOver). Pictures go on layer 0 as 8bpp tiles in VRAM
; the game's rock and sprite data normally use; main.game_vram_dirty makes play reload it.

screens {
    %option ignore_unused

    const ubyte PLAY = 1
    const ubyte CONTROLS = 2
    const ubyte ZAP = 3
    const ubyte ABOUT = 4
    const ubyte QUIT = 5

    const ubyte IMG_LOGO = 0
    const ubyte IMG_GAMEOVER = 1
    const ubyte IMG_ZAP = 2

    const uword L0_MAP = $c000          ; layer 0 map, 128x64 entries (VRAM bank 0)
    const uword L0_TILES = $0000        ; layer 0 tiles; tile 0 stays blank

    ; box-drawing screen codes
    const ubyte BOX_TL = $70
    const ubyte BOX_TR = $6e
    const ubyte BOX_BL = $6d
    const ubyte BOX_BR = $7d
    const ubyte BOX_H = $40
    const ubyte BOX_V = $5d

    ; ---------------------------------------------------------------- pictures

    sub show_image(ubyte which) {
        ubyte col
        ubyte row
        ubyte w
        ubyte h
        main.game_vram_dirty = true
        when which {
            IMG_LOGO -> {
                void diskio.vload_raw("logo.til", 0, L0_TILES + 64)
                void diskio.vload_raw("logo.pal", 1, $fa00 + assets.IMAGE_PAL_FIRST * 2)
                col = assets.LOGO_COL
                row = assets.LOGO_ROW
                w = assets.LOGO_W
                h = assets.LOGO_H
            }
            IMG_GAMEOVER -> {
                void diskio.vload_raw("gameover.til", 0, L0_TILES + 64)
                void diskio.vload_raw("gameover.pal", 1, $fa00 + assets.IMAGE_PAL_FIRST * 2)
                col = assets.GAMEOVER_COL
                row = assets.GAMEOVER_ROW
                w = assets.GAMEOVER_W
                h = assets.GAMEOVER_H
            }
            else -> {
                void diskio.vload_raw("zap.til", 0, L0_TILES + 64)
                void diskio.vload_raw("zap.pal", 1, $fa00 + assets.IMAGE_PAL_FIRST * 2)
                col = assets.ZAP_COL
                row = assets.ZAP_ROW
                w = assets.ZAP_W
                h = assets.ZAP_H
            }
        }
        ; blank tile 0
        video.vera_set(0, L0_TILES)
        repeat 64
            cx16.VERA_DATA0 = 0
        clear_map()
        ; tiles 1.. in reading order
        uword k = 1
        ubyte r
        for r in 0 to h-1 {
            video.vera_set(0, map_cell(col, row + r))
            repeat w {
                cx16.VERA_DATA0 = lsb(k)
                cx16.VERA_DATA0 = msb(k)
                k++
            }
        }
        cx16.VERA_L0_CONFIG = %01100011        ; map 64 tall, 128 wide, tile mode, 8bpp
        cx16.VERA_L0_MAPBASE = lsb(L0_MAP >> 9)
        cx16.VERA_L0_TILEBASE = 0              ; tiles at $00000, 8x8
        cx16.VERA_L0_HSCROLL = 0
        cx16.VERA_L0_VSCROLL = 0
        cx16.VERA_DC_VIDEO |= %00010000        ; layer 0 on
    }

    sub clear_map() {
        ubyte r
        for r in 0 to 59 {
            video.vera_set(0, map_cell(0, r))
            repeat 160
                cx16.VERA_DATA0 = 0
        }
    }

    sub map_cell(ubyte col, ubyte row) -> uword {
        ; address of a layer 0 map entry (L0_MAP + row*256 + col*2)
        uword a = row as uword
        a <<= 8
        a += L0_MAP
        uword c = col as uword
        c <<= 1
        a += c
        return a
    }

    sub hide_image() {
        cx16.VERA_DC_VIDEO &= %11101111
    }

    sub blank_screen() {
        ; no picture, no text, no sprites
        hide_image()
        obj.clear_all()
        player.hide_all()
        video.clear_rows(0, 60)
    }

    sub box(ubyte left, ubyte top, ubyte right, ubyte bottom, ubyte color) {
        video.put_tile(left, top, BOX_TL, color)
        video.put_tile(right, top, BOX_TR, color)
        video.put_tile(left, bottom, BOX_BL, color)
        video.put_tile(right, bottom, BOX_BR, color)
        hline(left + 1, right - 1, top, color)
        hline(left + 1, right - 1, bottom, color)
        vline(left, top + 1, bottom - 1, color)
        vline(right, top + 1, bottom - 1, color)
    }

    sub hline(ubyte c1, ubyte c2, ubyte row, ubyte color) {
        video.text_at(c1, row)
        repeat c2 - c1 + 1 {
            cx16.VERA_DATA0 = BOX_H
            cx16.VERA_DATA0 = color
        }
    }

    sub vline(ubyte col, ubyte r1, ubyte r2, ubyte color) {
        ubyte r
        for r in r1 to r2
            video.put_tile(col, r, BOX_V, color)
    }

    sub keycap(ubyte col, ubyte row, ubyte ch) {
        ; a key letter in reverse video, like the original's key icon
        video.put_tile(col, row, ch | $80, assets.COLOR_YELLOW)
    }

    sub wait_menu_key() -> ubyte {
        input.set_mode(input.MODE_MENU)
        ubyte k = 0
        while k == 0 {
            sys.waitvsync()
            sound.update()
            k = input.take_menu_key()
        }
        return k
    }

    ; ---------------------------------------------------------------- title

    sub title() -> ubyte {
        ; DrawMainScreen() and its key loop
        blank_screen()
        show_image(IMG_LOGO)
        ; the frame around the 512x384 area, and the dividers
        box(7, 5, 72, 54, assets.COLOR_GREY)
        box(6, 4, 73, 55, assets.COLOR_DKGREY)
        hline(8, 45, 25, assets.COLOR_GREY)
        vline(46, 6, 53, assets.COLOR_GREY)
        hline(47, 71, 38, assets.COLOR_GREY)

        ; high scores
        video.put_text(9, 27, sc:"name", assets.COLOR_YELLOW)
        video.put_text(31, 27, sc:"score", assets.COLOR_YELLOW)
        video.put_text(39, 27, sc:"wave", assets.COLOR_YELLOW)
        hline(9, 12, 28, assets.COLOR_YELLOW)
        hline(31, 35, 28, assets.COLOR_YELLOW)
        hline(39, 42, 28, assets.COLOR_YELLOW)
        ubyte i
        for i in 0 to scores.NUM-1 {
            ubyte color = assets.COLOR_MIDGREY
            if i == scores.last_high
                color = assets.COLOR_WHITE
            ubyte row = 30 + i * 2
            uword r = scores.rec(i)
            video.put_text(9, row, r, color)
            put_digits(29, row, r + scores.SCORE_OFS, color)
            video.put_right(40, row, r[scores.WAVE_OFS], 3, color)
        }
        video.put_text(9, 51, sc:"last score:", assets.COLOR_WHITE)
        put_digits(21, 51, &main.score_d, assets.COLOR_WHITE)

        ; the instructions
        keycap(48, 8, $10)          ; P
        video.put_text(51, 8, sc:"start playing", assets.COLOR_WHITE)
        keycap(48, 12, $03)         ; C
        video.put_text(51, 12, sc:"configure controls", assets.COLOR_WHITE)
        keycap(48, 16, $1a)         ; Z
        video.put_text(51, 16, sc:"zap the high scores", assets.COLOR_WHITE)
        keycap(48, 20, $01)         ; A
        video.put_text(51, 20, sc:"about maelstrom", assets.COLOR_WHITE)
        keycap(48, 26, $11)         ; Q
        video.put_text(51, 26, sc:"quit maelstrom", assets.COLOR_WHITE)
        keycap(48, 31, $30)         ; 0
        video.put_text(50, 31, sc:"-", assets.COLOR_YELLOW)
        keycap(52, 31, $38)         ; 8
        video.put_text(54, 31, sc:"sound volume", assets.COLOR_WHITE)
        draw_volume()

        video.put_text(48, 41, sc:"(c) 1992-4", assets.COLOR_WHITE)
        video.put_text(48, 42, sc:"ambrosia software, inc.", assets.COLOR_WHITE)
        video.put_text(48, 45, sc:"sdl port by sam lantinga", assets.COLOR_YELLOW)
        video.put_text(48, 48, sc:"commander x16 version", assets.COLOR_YELLOW)
        video.put_text(48, 49, sc:"written in prog8", assets.COLOR_YELLOW)
        if not sound.enabled
            video.put_text(48, 52, sc:"(no sound file found)", assets.COLOR_MIDGREY)
        else if not sound.full_set
            video.put_text(48, 52, sc:"512k: reduced sound set", assets.COLOR_MIDGREY)

        ubyte choice = 0
        while choice == 0 {
            when wait_menu_key() {
                input.KEY_P, input.KEY_ENTER -> choice = PLAY
                input.KEY_C -> choice = CONTROLS
                input.KEY_Z -> choice = ZAP
                input.KEY_A -> choice = ABOUT
                input.KEY_Q -> choice = QUIT
                input.KEY_0 -> {
                    if sound.volume != 0 {
                        sound.set_volume(sound.volume - 1)
                        changed_volume()
                    }
                }
                input.KEY_8 -> {
                    if sound.volume != 8 {
                        sound.set_volume(sound.volume + 1)
                        changed_volume()
                    }
                }
            }
        }
        return choice
    }

    sub changed_volume() {
        draw_volume()
        input.save_config()
        sound.play(sound.NEW_LIFE, 5)
    }

    sub draw_volume() {
        video.put_text(51, 33, sc:"volume:", assets.COLOR_GREY)
        video.put_number(59, 33, sound.volume, 1, assets.COLOR_WHITE)
    }

    sub put_digits(ubyte col, ubyte row, uword digits, ubyte color) {
        ; a 7-digit score, right-aligned in 7 cells, without leading zeros
        video.text_at(col, row)
        bool lead = true
        ubyte d
        for d in 0 to 6 {
            ubyte v = digits[d]
            if lead and v == 0 and d != 6 {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            } else {
                lead = false
                cx16.VERA_DATA0 = $30 + v
                cx16.VERA_DATA0 = color
            }
        }
    }

    ; ---------------------------------------------------------------- controls

    str[input.NUM_KEYS] control_names = [sc:"pause", sc:"shield", sc:"thrust", sc:"air brakes",
                                         sc:"turn clockwise", sc:"turn counter-clockwise",
                                         sc:"fire", sc:"abort game"]
    ubyte[input.NUM_KEYS] saved_keys

    sub controls() {
        ; ConfigureControls(): pick a control with 1-8, then press its new key
        blank_screen()
        box(7, 5, 72, 54, assets.COLOR_GREY)
        video.put_centered(9, sc:"configure the game controls", assets.COLOR_YELLOW)
        sys.memcopy(&input.keymap, &saved_keys, input.NUM_KEYS)
        ubyte selected = 255
        repeat {
            draw_controls(selected)
            ubyte k = wait_menu_key()
            if selected != 255 {
                ; any key at all becomes the new key; one already in use swaps places
                ubyte other
                for other in 0 to input.NUM_KEYS-1 {
                    if input.keymap[other] == k
                        input.keymap[other] = input.keymap[selected]
                }
                input.keymap[selected] = k
                sound.play(sound.SHOT, 5)
                selected = 255
                continue
            }
            if k >= input.KEY_1 and k <= input.KEY_8 {
                selected = k - input.KEY_1
                sound.play(sound.BONK, 5)
            } else if k == input.KEY_D {
                sys.memcopy(&input.default_keys, &input.keymap, input.NUM_KEYS)
                sound.play(sound.EXPLOSION, 5)
            } else if k == input.KEY_ENTER {
                input.save_config()
                return
            } else if k == input.KEY_ESC {
                sys.memcopy(&saved_keys, &input.keymap, input.NUM_KEYS)
                return
            }
        }
    }

    sub draw_controls(ubyte selected) {
        ubyte i
        for i in 0 to input.NUM_KEYS-1 {
            ubyte row = 14 + i * 3
            ubyte color = assets.COLOR_WHITE
            if i == selected
                color = assets.COLOR_YELLOW
            video.text_at(12, row)
            repeat 56 {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
            keycap(13, row, $31 + i)
            video.put_text(16, row, control_names[i], color)
            video.put_text(44, row, assets.keynames[input.keymap[i]], color)
        }
        ; clear the help text inside the frame only (columns 8-71), keeping the border
        ubyte hr
        for hr in 40 to 47 {
            video.text_at(8, hr)
            repeat 64 {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
        }
        if selected == 255 {
            video.put_centered(41, sc:"press 1-8 to choose a control, then press its new key.", assets.COLOR_GREY)
            video.put_centered(44, sc:"d: default keys     return: save and go back     esc: cancel", assets.COLOR_GREY)
        } else {
            video.put_centered(41, sc:"press the new key for", assets.COLOR_GREY)
            video.put_centered(43, control_names[selected], assets.COLOR_YELLOW)
        }
        video.put_centered(50, sc:"(air brakes only work once you have the power-up)", assets.COLOR_MIDGREY)
    }

    ; ---------------------------------------------------------------- zap

    sub zap() {
        blank_screen()
        box(20, 22, 59, 38, assets.COLOR_GREY)
        show_image(IMG_ZAP)
        keycap(25, 35, $19)         ; Y
        video.put_text(27, 35, sc:"clear", assets.COLOR_WHITE)
        keycap(45, 35, $0e)         ; N
        video.put_text(47, 35, sc:"cancel", assets.COLOR_WHITE)
        repeat {
            ubyte k = wait_menu_key()
            if k == input.KEY_Y {
                scores.zap()
                sound.play(sound.EXPLOSION, 5)
                return
            }
            if k == input.KEY_N or k == input.KEY_ESC
                return
        }
    }

    ; ---------------------------------------------------------------- about

    sub about() {
        ; the credits (the full-screen story pictures come later)
        blank_screen()
        box(7, 5, 72, 54, assets.COLOR_GREY)
        video.put_centered(9, sc:"maelstrom", assets.COLOR_YELLOW)
        video.put_centered(13, sc:"programming: andrew welch", assets.COLOR_WHITE)
        video.put_centered(15, sc:"animation artwork: ian gilman", assets.COLOR_WHITE)
        video.put_centered(17, sc:"title artwork: mark w lewis", assets.COLOR_WHITE)
        video.put_centered(21, sc:"(c) 1992-4 ambrosia software, inc.", assets.COLOR_GREY)
        video.put_centered(24, sc:"gpl sdl port by sam lantinga", assets.COLOR_GREY)
        video.put_centered(26, sc:"art and sounds released under creative commons attribution", assets.COLOR_GREY)
        video.put_centered(30, sc:"commander x16 version written in prog8", assets.COLOR_YELLOW)
        video.put_centered(32, sc:"based on richard schneider's fork", assets.COLOR_GREY)
        video.put_centered(36, sc:"shoot the rocks. avoid everything else.", assets.COLOR_WHITE)
        video.put_centered(38, sc:"extra ship every 50,000 points.", assets.COLOR_WHITE)
        video.put_centered(48, sc:"press any key", assets.COLOR_MIDGREY)
        void wait_menu_key()
    }

    ; ---------------------------------------------------------------- game over

    ubyte[scores.NAME_LEN] name_buf

    sub game_over() {
        ; DoGameOver(): picture, sound, then the name if the score made the list
        sound.halt_all()
        blank_screen()
        show_image(IMG_GAMEOVER)
        video.put_text(31, 26, sc:"final score:", assets.COLOR_GREY)
        put_digits(43, 26, &main.score_d, assets.COLOR_WHITE)
        sound.play(sound.GAME_OVER, 5)
        main.wait_sound()

        scores.last_high = 255
        ubyte place = scores.find_place(&main.score_d)
        if place == 255 {
            main.wait_frames(30)
            return
        }
        sound.play(sound.BONUS_SHOT, 5)
        scores.insert(place, &main.score_d, main.wave)
        video.put_centered(31, sc:"you made the high score list!", assets.COLOR_YELLOW)
        video.put_text(24, 34, sc:"enter your name:", assets.COLOR_GREY)
        ubyte length = read_name(41, 34)
        scores.set_name(place, &name_buf, length)
        scores.save()
    }

    sub read_name(ubyte col, ubyte row) -> ubyte {
        ; up to 15 characters; return ends, backspace deletes (with the original's sounds)
        ubyte length = 0
        input.set_mode(input.MODE_TEXT)
        draw_name(col, row, length)
        repeat {
            sys.waitvsync()
            sound.update()
            ubyte ch = cbm.GETIN2()
            if ch == 0
                continue
            if ch == 13
                break
            if ch == 20 {
                ; DEL (backspace)
                if length != 0 {
                    length--
                    sound.play(sound.EXPLOSION, 5)
                }
            } else {
                ubyte s = petscii_to_screen(ch)
                if s != 0 {
                    if length < scores.NAME_LEN {
                        name_buf[length] = s
                        length++
                        sound.play(sound.SHOT, 5)
                    } else {
                        sound.play(sound.BONK, 5)
                    }
                }
            }
            draw_name(col, row, length)
        }
        input.set_mode(input.MODE_MENU)
        return length
    }

    sub draw_name(ubyte col, ubyte row, ubyte length) {
        video.text_at(col, row)
        ubyte i
        for i in 0 to scores.NAME_LEN {
            if i < length {
                cx16.VERA_DATA0 = name_buf[i]
                cx16.VERA_DATA0 = assets.COLOR_WHITE
            } else if i == length {
                cx16.VERA_DATA0 = $a0           ; cursor
                cx16.VERA_DATA0 = assets.COLOR_GREY
            } else {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
        }
    }

    sub petscii_to_screen(ubyte ch) -> ubyte {
        ; letters (either case) become capitals; digits and punctuation stay; 0 = not allowed
        if ch >= $41 and ch <= $5a
            return ch - $40
        if ch >= $c1 and ch <= $da
            return ch - $c0
        if ch >= $20 and ch <= $3f
            return ch
        return 0
    }
}
