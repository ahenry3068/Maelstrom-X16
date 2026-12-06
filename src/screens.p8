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
                void video.load_palette("logo.pal", assets.IMAGE_PAL_FIRST)
                col = assets.LOGO_COL
                row = assets.LOGO_ROW
                w = assets.LOGO_W
                h = assets.LOGO_H
            }
            IMG_GAMEOVER -> {
                void diskio.vload_raw("gameover.til", 0, L0_TILES + 64)
                void video.load_palette("gameover.pal", assets.IMAGE_PAL_FIRST)
                col = assets.GAMEOVER_COL
                row = assets.GAMEOVER_ROW
                w = assets.GAMEOVER_W
                h = assets.GAMEOVER_H
            }
            else -> {
                void diskio.vload_raw("zap.til", 0, L0_TILES + 64)
                void video.load_palette("zap.pal", assets.IMAGE_PAL_FIRST)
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
        video.hide_sprites(1, 127)
        video.clear_rows(0, video.TEXT_ROWS)
    }

    sub box(ubyte left, ubyte top, ubyte right, ubyte bottom, ubyte color) {
        video.put_tile(left, top, assets.CH_BOX_TL, color)
        video.put_tile(right, top, assets.CH_BOX_TR, color)
        video.put_tile(left, bottom, assets.CH_BOX_BL, color)
        video.put_tile(right, bottom, assets.CH_BOX_BR, color)
        hline(left + 1, right - 1, top, color)
        hline(left + 1, right - 1, bottom, color)
        vline(left, top + 1, bottom - 1, color)
        vline(right, top + 1, bottom - 1, color)
    }

    sub hline(ubyte c1, ubyte c2, ubyte row, ubyte color) {
        video.text_at(c1, row)
        repeat c2 - c1 + 1 {
            cx16.VERA_DATA0 = assets.CH_BOX_H
            cx16.VERA_DATA0 = color
        }
    }

    sub vline(ubyte col, ubyte r1, ubyte r2, ubyte color) {
        ubyte r
        for r in r1 to r2
            video.put_tile(col, r, assets.CH_BOX_V, color)
    }

    sub underline(ubyte c1, ubyte c2, ubyte row) {
        ; a line along the bottom of text cells: the original's underlined column heads
        video.text_at(c1, row)
        repeat c2 - c1 + 1 {
            cx16.VERA_DATA0 = assets.CH_LINE_BOTTOM
            cx16.VERA_DATA0 = assets.COLOR_YELLOW
        }
    }

    sub keycap(ubyte col, ubyte row, ubyte ch) {
        ; a key letter in reverse video, like the original's key icon (ch is ASCII)
        video.put_tile(col, row, ch | $80, assets.COLOR_YELLOW)
    }

    sub wait_menu_key() -> ubyte {
        input.set_mode(input.MODE_MENU)
        void input.menu_pad_key()               ; ignore a button still held from before
        ubyte k = 0
        while k == 0 {
            sys.waitvsync()
            sound.update()
            k = input.take_menu_key()
            if k == 0
                k = input.menu_pad_key()
        }
        return k
    }

    ; ---------------------------------------------------------------- title

    sub title() -> ubyte {
        ; DrawMainScreen() and its key loop
        blank_screen()
        show_image(IMG_LOGO)
        ; the frame around the 512x384 area, and the dividers
        picture_frame()
        hline(8, 45, 12, assets.COLOR_GREY)
        vline(46, 3, 26, assets.COLOR_GREY)
        hline(47, 71, 19, assets.COLOR_GREY)

        ; high scores
        video.put_text(9, 13, iso:"Name", assets.COLOR_YELLOW)
        video.put_text(31, 13, iso:"Score", assets.COLOR_YELLOW)
        video.put_text(39, 13, iso:"Wave", assets.COLOR_YELLOW)
        underline(9, 12, 13)
        underline(31, 35, 13)
        underline(39, 42, 13)
        ubyte i
        for i in 0 to scores.NUM-1 {
            ubyte color = assets.COLOR_MIDGREY
            if i == scores.last_high
                color = assets.COLOR_WHITE
            ubyte row = 15 + i
            uword r = scores.rec(i)
            video.put_text(9, row, r, color)
            put_digits(29, row, r + scores.SCORE_OFS, color)
            video.put_right(40, row, r[scores.WAVE_OFS], 3, color)
        }
        video.put_text(9, 25, iso:"Last Score:", assets.COLOR_WHITE)
        put_digits(21, 25, &main.score_d, assets.COLOR_WHITE)

        ; the instructions
        keycap(48, 4, $50)          ; P
        video.put_text(51, 4, iso:"Start playing", assets.COLOR_WHITE)
        keycap(48, 6, $43)          ; C
        video.put_text(51, 6, iso:"Configure controls", assets.COLOR_WHITE)
        keycap(48, 8, $5a)          ; Z
        video.put_text(51, 8, iso:"Zap the high scores", assets.COLOR_WHITE)
        keycap(48, 10, $41)         ; A
        video.put_text(51, 10, iso:"About Maelstrom...", assets.COLOR_WHITE)
        keycap(48, 13, $51)         ; Q
        video.put_text(51, 13, iso:"Quit Maelstrom", assets.COLOR_WHITE)
        keycap(48, 15, $30)         ; 0
        video.put_text(50, 15, iso:"-", assets.COLOR_YELLOW)
        keycap(52, 15, $38)         ; 8
        video.put_text(54, 15, iso:"Sound volume", assets.COLOR_WHITE)
        draw_volume()

        video.put_text(48, 20, iso:"(C) 1992-4", assets.COLOR_WHITE)
        video.put_text(48, 21, iso:"Ambrosia Software, Inc.", assets.COLOR_WHITE)
        video.put_text(48, 22, iso:"SDL port by Sam Lantinga", assets.COLOR_YELLOW)
        video.put_text(48, 24, iso:"Commander X16 version", assets.COLOR_YELLOW)
        video.put_text(48, 25, iso:"written in Prog8", assets.COLOR_YELLOW)
        if not sound.enabled
            video.put_text(48, 26, iso:"(no sound file found)", assets.COLOR_MIDGREY)
        else if not sound.full_set
            video.put_text(48, 26, iso:"512K: reduced sound set", assets.COLOR_MIDGREY)
        video.fade_in()

        ubyte choice = 0
        while choice == 0 {
            ubyte k = wait_menu_key()
            when k {
                input.KEY_P, input.KEY_ENTER, input.KEY_KP_ENTER -> choice = PLAY
                input.KEY_C -> choice = CONTROLS
                input.KEY_Z -> choice = ZAP
                input.KEY_A -> choice = ABOUT
                input.KEY_Q -> choice = QUIT
                else -> {
                    ; SetSoundLevel(): 0-8 set the volume to that level
                    ubyte level = input.level_of(k)
                    if level != 255 {
                        sound.set_volume(level)
                        changed_volume()
                    }
                }
            }
        }
        video.fade_out()
        return choice
    }

    sub changed_volume() {
        draw_volume()
        input.save_config()
        sound.halt_id(sound.NEW_LIFE)
        sound.play(sound.NEW_LIFE, 5)
    }

    sub draw_volume() {
        video.put_text(51, 16, iso:"Volume:", assets.COLOR_GREY)
        video.put_number(59, 16, sound.volume, 1, assets.COLOR_WHITE)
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

    str[input.NUM_KEYS] control_names = [iso:"Pause", iso:"Shield", iso:"Thrust", iso:"Air Brakes",
                                         iso:"Turn Clockwise", iso:"Turn Counter-Clockwise",
                                         iso:"Fire", iso:"Abort Game"]
    ubyte[input.NUM_KEYS] saved_keys

    sub controls() {
        ; ConfigureControls(): pick a control with 1-8, then press its new key
        blank_screen()
        box(7, 2, 72, 27, assets.COLOR_GREY)
        video.put_centered(4, iso:"Configure the game controls", assets.COLOR_YELLOW)
        sys.memcopy(&input.keymap, &saved_keys, input.NUM_KEYS)
        ubyte selected = 255
        draw_controls(selected)
        video.fade_in()
        repeat {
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
                draw_controls(selected)
                continue
            }
            ubyte digit = input.digit_of(k)
            if digit != 0 {
                selected = digit - 1
                sound.play(sound.BONK, 5)
            } else if k == input.KEY_D {
                sys.memcopy(&input.default_keys, &input.keymap, input.NUM_KEYS)
                sound.play(sound.EXPLOSION, 5)
            } else if k == input.KEY_ENTER or k == input.KEY_KP_ENTER {
                input.save_config()
                video.fade_out()
                return
            } else if k == input.KEY_ESC {
                sys.memcopy(&saved_keys, &input.keymap, input.NUM_KEYS)
                video.fade_out()
                return
            }
            draw_controls(selected)
        }
    }

    sub draw_controls(ubyte selected) {
        ubyte i
        for i in 0 to input.NUM_KEYS-1 {
            ubyte row = 6 + i * 2
            ubyte color = assets.COLOR_WHITE
            if i == selected
                color = assets.COLOR_YELLOW
            video.text_at(12, row)
            repeat 56 {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
            keycap(13, row, $31 + i)      ; '1'-'8'
            video.put_text(16, row, control_names[i], color)
            video.put_text(44, row, assets.keynames[input.keymap[i]], color)
        }
        ; clear the help text inside the frame only (columns 8-71), keeping the border
        ubyte hr
        for hr in 22 to 24 {
            video.text_at(8, hr)
            repeat 64 {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
        }
        if selected == 255 {
            video.put_centered(22, iso:"Press 1-8 to choose a control, then press its new key.", assets.COLOR_GREY)
            video.put_centered(24, iso:"D: Default keys     Return: Save and go back     Esc: Cancel", assets.COLOR_GREY)
        } else {
            video.put_centered(22, iso:"Press the new key for", assets.COLOR_GREY)
            video.put_centered(23, control_names[selected], assets.COLOR_YELLOW)
        }
        video.put_centered(25, iso:"(Air Brakes only work once you have the power-up)", assets.COLOR_MIDGREY)
    }

    ; ---------------------------------------------------------------- zap

    sub zap() {
        blank_screen()
        box(20, 11, 59, 19, assets.COLOR_GREY)
        show_image(IMG_ZAP)
        keycap(25, 17, $59)         ; Y
        video.put_text(27, 17, iso:"Clear", assets.COLOR_WHITE)
        keycap(45, 17, $4e)         ; N
        video.put_text(47, 17, iso:"Cancel", assets.COLOR_WHITE)
        video.fade_in()
        repeat {
            ubyte k = wait_menu_key()
            if k == input.KEY_Y {
                scores.zap()
                sound.play(sound.EXPLOSION, 5)
                break
            }
            if k == input.KEY_N or k == input.KEY_ESC
                break
        }
        video.fade_out()
    }

    ; ---------------------------------------------------------------- full-size pictures

    const ubyte PIC_SPLASH = 0
    const ubyte PIC_ABOUT1 = 1
    const ubyte PIC_ABOUT2 = 2
    const ubyte PIC_ABOUT3 = 3
    const ubyte SPR_PIC0 = 1                ; picture blocks use sprites 1-48
    const ubyte SPR_ABOUT_OBJ0 = 49         ; page 2's objects 49-59, its icons 60-65
    const ubyte ATTR7_BLOCK = %11110000 | assets.BLOCK_PAL_BANK      ; 64x64, palette bank
    const ubyte ATTR6_BEHIND_TEXT = %00001000                         ; z-depth 2: under layer 1

    sub show_picture(ubyte which, word x0, word y0) {
        ; a picture made of 64x64 4bpp sprite blocks, loaded into VRAM from $00000
        uword map
        ubyte cols
        ubyte rows
        main.game_vram_dirty = true
        when which {
            PIC_SPLASH -> {
                void diskio.vload_raw("splash.spr", 0, 0)
                void video.load_palette("splash.pal", assets.BLOCK_PAL_BANK * 16 + 1)
                map = &assets.splash_map
                cols = assets.SPLASH_COLS
                rows = assets.SPLASH_ROWS
            }
            PIC_ABOUT1 -> {
                void diskio.vload_raw("about1.spr", 0, 0)
                void video.load_palette("about1.pal", assets.BLOCK_PAL_BANK * 16 + 1)
                map = &assets.about1_map
                cols = assets.ABOUT1_COLS
                rows = assets.ABOUT1_ROWS
            }
            PIC_ABOUT2 -> {
                void diskio.vload_raw("about2.spr", 0, 0)
                void video.load_palette("about2.pal", assets.BLOCK_PAL_BANK * 16 + 1)
                map = &assets.about2_map
                cols = assets.ABOUT2_COLS
                rows = assets.ABOUT2_ROWS
            }
            else -> {
                void diskio.vload_raw("about3.spr", 0, 0)
                void video.load_palette("about3.pal", assets.BLOCK_PAL_BANK * 16 + 1)
                map = &assets.about3_map
                cols = assets.ABOUT3_COLS
                rows = assets.ABOUT3_ROWS
            }
        }
        video.sprite_regs(SPR_PIC0)
        ubyte k = 0
        ubyte r
        ubyte c
        for r in 0 to rows-1 {
            for c in 0 to cols-1 {
                ubyte blk = map[k]
                k++
                if blk == 255 {
                    video.sprite_off()
                } else {
                    word sx = x0 + (c as word) * 64
                    word sy = y0 + (r as word) * 64
                    video.sprite_write_z((blk as uword) * 64, 0, sx, sy, ATTR6_BEHIND_TEXT, ATTR7_BLOCK)
                }
            }
        }
    }

    sub picture_frame() {
        ; the border round a 512x384 picture (about.cpp draws several lines in blues)
        box(7, 2, 72, 27, assets.COLOR_GREY)
        box(6, 1, 73, 28, assets.COLOR_DKGREY)
    }

    ; ---------------------------------------------------------------- start-up: splash and intro

    sub splash() {
        ; DoSplash(): the Ambrosia picture, shown while the game graphics load
        blank_screen()
        show_picture(PIC_SPLASH, (640 - 260) / 2, (480 - 352) / 2)
        video.fade_in()
    }

    sub intro_start() {
        ; DoIntroScreen(): the intro picture at 320x240, shown while the sounds load
        video.fade_out()
        blank_screen()
        main.game_vram_dirty = true
        void diskio.vload_raw("intro.bin", 0, 0)
        void video.load_palette("intro.pal", assets.IMAGE_PAL_FIRST)
        cx16.VERA_CTRL = 0
        cx16.VERA_DC_HSCALE = 64                ; 320x240
        cx16.VERA_DC_VSCALE = 64
        cx16.VERA_L0_CONFIG = %00000111         ; bitmap, 8bpp
        cx16.VERA_L0_TILEBASE = 0               ; bitmap at $00000, 320 wide
        cx16.VERA_L0_HSCROLL = 0
        cx16.VERA_DC_VIDEO |= %00010000         ; layer 0 on
        ; the text layer is shown at double size now: 40x15 cells
        video.put_text(15, 14, iso:"Loading...", assets.COLOR_YELLOW)
        video.fade_in()
    }

    sub intro_end() {
        sound.play(sound.PRIZE_APPEARS, 1)
        main.wait_frames(30)
        video.fade_out()
        hide_image()
        cx16.VERA_CTRL = 0
        cx16.VERA_DC_HSCALE = 128
        cx16.VERA_DC_VSCALE = 128
        video.clear_rows(0, video.TEXT_ROWS)
    }

    ; ---------------------------------------------------------------- about

    ; page 2's animated objects (about.cpp): where, which frames, how fast
    const ubyte ABOUT_OBJS = 11
    const uword ROCK_FRAMES = $ffff         ; marks the spinning rock (4bpp frames in VRAM)
    uword[ABOUT_OBJS] ao_first = [assets.SHIP_FIRST, assets.PRIZE_FIRST, assets.BONUS_FIRST,
        assets.MULT5_FIRST, assets.DAMAGED_FIRST, ROCK_FRAMES, assets.STEEL_FIRST, assets.NOVA_FIRST,
        assets.MINE_FIRST, assets.VORTEX_FIRST, assets.ENEMY1_FIRST]
    ubyte[ABOUT_OBJS] ao_frames = [assets.SHIP_FRAMES, assets.PRIZE_FRAMES, assets.BONUS_FRAMES,
        assets.MULT5_FRAMES, assets.DAMAGED_FRAMES, assets.ABOUT_ROCK_FRAMES, assets.STEEL_FRAMES,
        assets.NOVA_FRAMES, assets.MINE_FRAMES, assets.VORTEX_FRAMES, assets.ENEMY1_FRAMES]
    ubyte[ABOUT_OBJS] ao_phasetime = [1, 2, 2, 1, 1, 1, 1, 4, 1, 3, 1]
    bool[ABOUT_OBJS] ao_rev = [false, false, false, false, false, false, false, false, true, false, false]
    word[ABOUT_OBJS] ao_x = [80, 80, 80, 80, 80, 340, 340, 340, 340, 340, 340]
    word[ABOUT_OBJS] ao_y = [136, 175, 214, 253, 292, 136, 175, 214, 253, 292, 331]
    ubyte[ABOUT_OBJS] ao_phase
    ubyte[ABOUT_OBJS] ao_next
    ; the icons: shield, air brakes / long range, triple fire / machine guns, luck
    word[6] ai_x = [89, 105, 89, 105, 89, 105]
    word[6] ai_y = [362, 362, 376, 376, 390, 390]

    sub about() {
        ; DoAbout(): Return for the next page, any other key to leave
        ubyte page = PIC_ABOUT1
        void video.load_palette("pal.bin", 0)       ; page 2's objects use the game colours
        repeat {
            blank_screen()
            picture_frame()
            show_picture(page, 64, 48)
            if page == PIC_ABOUT2
                about2_setup()
            if page == PIC_ABOUT3 {
                ; the original covers its port credit and writes its own; so do we
                video.put_text(30, 21, iso:"Port to Linux:", assets.COLOR_YELLOW)
                video.put_text(46, 21, iso:"Sam Lantinga", assets.COLOR_WHITE)
                video.put_text(30, 22, iso:"Commander X16 port:", assets.COLOR_YELLOW)
                video.put_text(30, 23, iso:"Claude, directed by Anthony W. Henry", assets.COLOR_WHITE)
            }
            video.fade_in()
            input.set_mode(input.MODE_MENU)
            ubyte k = 0
            while k == 0 {
                sys.waitvsync()
                sound.update()
                if page == PIC_ABOUT2
                    about2_animate()
                k = input.take_menu_key()
                if k == 0
                    k = input.menu_pad_key()
            }
            video.fade_out()
            if k != input.KEY_ENTER and k != input.KEY_KP_ENTER {
                sound.play(sound.MULT_GONE, 5)
                break
            }
            if page == PIC_ABOUT3 {
                sound.play(sound.PRETTY_GOOD, 5)
                break
            }
            sound.play(sound.EXPLOSION, 5)
            page++
        }
        blank_screen()
    }

    sub about2_setup() {
        ; the extra rock frames and icons go right after page 2's picture blocks
        void diskio.vload_raw("about2x.bin", assets.ABOUT2X_BANK, assets.ABOUT2X_VRAM)
        ubyte i
        for i in 0 to ABOUT_OBJS-1 {
            ao_phase[i] = math.randrange(ao_frames[i])
            ao_next[i] = 0
            about2_frame(i)
        }
        video.sprite_regs(SPR_ABOUT_OBJ0 + ABOUT_OBJS)
        for i in 0 to 5 {
            uword ia = assets.ABOUT2X_VRAM + assets.ABOUT_ICONS_OFS + (i as uword) * 64
            video.sprite_write(acode_of(assets.ABOUT2X_BANK, ia), sprites.COLORS_256, ai_x[i], ai_y[i], video.ATTR_8)
        }
        about2_push()
    }

    sub acode_of(ubyte bank, uword addr) -> uword {
        ; sprite address code: the 17-bit VRAM address >> 5
        uword a = addr >> 5
        if bank != 0
            a |= $0800
        return a
    }

    sub about2_frame(ubyte i) {
        ; copy an 8bpp object's current frame into its own 1K slot
        if ao_first[i] == ROCK_FRAMES
            return
        ubyte f = ao_phase[i]
        if ao_rev[i]
            f = ao_frames[i] - 1 - f
        video.copy_frame32(ao_first[i] + f, assets.ABOUT2_SLOTS_BANK, assets.ABOUT2_SLOTS + (i as uword) * 1024)
    }

    sub about2_animate() {
        ubyte i
        for i in 0 to ABOUT_OBJS-1 {
            ao_next[i]++
            if ao_next[i] > ao_phasetime[i] {
                ao_next[i] = 0
                ao_phase[i]++
                if ao_phase[i] >= ao_frames[i]
                    ao_phase[i] = 0
                about2_frame(i)
            }
        }
        about2_push()
    }

    sub about2_push() {
        video.sprite_regs(SPR_ABOUT_OBJ0)
        ubyte i
        for i in 0 to ABOUT_OBJS-1 {
            if ao_first[i] == ROCK_FRAMES {
                uword ra = assets.ABOUT2X_VRAM + (ao_phase[i] as uword) * 512
                video.sprite_write(acode_of(assets.ABOUT2X_BANK, ra), 0, ao_x[i], ao_y[i],
                                   video.ATTR_32 | assets.ROCK_PAL_BANK)
            } else {
                uword sa = assets.ABOUT2_SLOTS + (i as uword) * 1024
                video.sprite_write(acode_of(assets.ABOUT2_SLOTS_BANK, sa), sprites.COLORS_256,
                                   ao_x[i], ao_y[i], video.ATTR_32)
            }
        }
    }

    ; ---------------------------------------------------------------- game over

    ubyte[scores.NAME_LEN] name_buf

    sub game_over() {
        ; DoGameOver(): picture, sound, then the name if the score made the list
        sound.halt_all()
        video.fade_out()
        blank_screen()
        show_image(IMG_GAMEOVER)
        video.put_text(31, 13, iso:"Final Score:", assets.COLOR_GREY)
        put_digits(43, 13, &main.score_d, assets.COLOR_WHITE)
        video.fade_in()
        sound.play(sound.GAME_OVER, 5)
        main.wait_sound()

        scores.last_high = 255
        ubyte place = scores.find_place(&main.score_d)
        if place == 255 {
            main.wait_frames(30)
            video.fade_out()
            return
        }
        sound.play(sound.BONUS_SHOT, 5)
        scores.insert(place, &main.score_d, main.wave)
        video.put_centered(15, iso:"You made the high score list!", assets.COLOR_YELLOW)
        video.put_text(24, 17, iso:"Enter your name:", assets.COLOR_GREY)
        ubyte length = read_name(41, 17)
        scores.set_name(place, &name_buf, length)
        scores.save()
        video.fade_out()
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
                ubyte s = petscii_to_ascii(ch)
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
                cx16.VERA_DATA0 = assets.CH_BLOCK   ; cursor
                cx16.VERA_DATA0 = assets.COLOR_GREY
            } else {
                cx16.VERA_DATA0 = $20
                cx16.VERA_DATA0 = 0
            }
        }
    }

    sub petscii_to_ascii(ubyte ch) -> ubyte {
        ; unshifted letters are lower case, shifted ones capitals; digits and punctuation
        ; stay; 0 = not allowed
        if ch >= $41 and ch <= $5a
            return ch + $20
        if ch >= $c1 and ch <= $da
            return ch - $80
        if ch >= $20 and ch <= $3f
            return ch
        return 0
    }
}
