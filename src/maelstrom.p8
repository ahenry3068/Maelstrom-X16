; Maelstrom for the Commander X16 -- milestone 5
; 640x480: text/tile layer for stars and status, VERA sprites for everything else.
; Game rules follow the original netlogic/ code (game.cpp, player.cpp, objects.h).
;
; Keys (remappable table in input.p8): Left/Right turn, Up thrust, Tab fire,
; Space shield, P pause, Esc quit.

%import textio
%import diskio
%import math
%import strings
%import sprites
%import palette
%import assets
%import video
%import input
%import objects
%import player
%import sound
%import scores
%import screens
%zeropage basicsafe

main {
    ; playfield in 12.4 fixed point (SPRITE_PRECISION 4); the status bar is the bottom 14 lines
    const word PLAY_RIGHT = 640 * 16
    const word PLAY_BOTTOM = (480 - 14) * 16

    const ubyte MAX_STARS = 30
    const ubyte STAR_DELAY = 15
    const ubyte PLAY_ROWS = 28            ; text rows that hold stars (28*16 = 448)
    const ubyte STATUS_ROW = 29

    ubyte wave
    ubyte when_done                       ; gWhenDone: delay after the last rock before the next wave
    ; frames until each visitor shows up this wave, 0 = not this wave (NextWave)
    uword when_mult
    uword when_prize
    uword when_bonus
    uword when_enemy
    uword when_grav
    uword when_damaged
    uword when_homing
    uword when_nova
    ubyte star_timer
    const ubyte BOOM_MIN = 10             ; BOOM_MIN (20/FRAME_DELAY)
    ubyte boom_delay                      ; gBoomDelay
    ubyte next_boom                       ; gNextBoom
    bool boom_phase                       ; gBoomPhase
    bool paused
    bool game_vram_dirty                  ; a title picture overwrote the rock/sprite VRAM

    ; score as 7 decimal digits, most significant first
    ubyte[7] score_d
    uword next_life_tenk                  ; next extra life, in units of 10000 points

    ; stars
    ubyte[MAX_STARS] star_col
    ubyte[MAX_STARS] star_row

    ; what the status bar last showed, so it is only redrawn on change
    bool score_dirty
    ubyte shown_shield
    ubyte shown_lives
    uword shown_bonus

    sub start() {
        math.rndseed(cbm.RDTIM16(), $5a17)
        txt.print("loading maelstrom...\n")
        input.load_config()
        scores.load()
        video.setup_screen()                ; black until the first fade in
        if not video.load_palette("pal.bin", 0) {
            video.restore_screen()
            txt.print("can't find pal.bin. run maelstrom from the folder with its data files.\n")
            return
        }

        ; the Ambrosia splash while the game graphics load (at least 2 seconds)
        uword shown = cbm.RDTIM16()
        screens.splash()
        if not load_assets() {
            video.restore_screen()
            txt.print("asset load failed: spr8.bin, thr8.bin and spans.bin are needed.\n")
            return
        }
        while cbm.RDTIM16() - shown < 120
            sys.waitvsync()

        ; the intro picture while the sounds load
        screens.intro_start()
        if sound.load()
            sound.start()
        screens.intro_end()

        game_vram_dirty = true
        player.init_sprites()
        obj.clear_all()
        input.install()

        repeat {
            when screens.title() {
                screens.PLAY -> {
                    prepare_game()
                    play_game()
                    screens.game_over()
                }
                screens.CONTROLS -> screens.controls()
                screens.ZAP -> screens.zap()
                screens.ABOUT -> screens.about()
                screens.QUIT -> break
            }
        }

        input.remove()
        video.fade_out()
        sound.stop()
        video.restore_screen()
        txt.print("thanks for playing maelstrom x16\n")
    }

    ; ---------------------------------------------------------------- loading

    sub load_assets() -> bool {
        ; graphics into banked RAM; the VRAM parts load in prepare_game()
        cx16.rambank(assets.HIRAM_FIRST)
        if diskio.load_raw("spr8.bin", $a000) == 0
            return false
        cx16.rambank(assets.THRUST_BANK)
        if diskio.load_raw("thr8.bin", $a000) == 0
            return false
        cx16.rambank(assets.SPAN_BANK)
        if diskio.load_raw("spans.bin", $a000) == 0
            return false
        return true
    }

    ; ---------------------------------------------------------------- game

    sub prepare_game() {
        ; put back what the title pictures overwrote
        screens.hide_image()
        if game_vram_dirty {
            void diskio.vload_raw("rocks.s4", 0, $0000)
            void diskio.vload_raw("sprvram.bin", 0, assets.SPRVRAM_BASE)
            void video.load_palette("pal.bin", 0)
            game_vram_dirty = false
        }
    }

    sub play_game() {
        ; NewGame()
        ubyte i
        for i in 0 to 6
            score_d[i] = 0
        next_life_tenk = 5                ; NEW_LIFE 50000
        wave = 0
        paused = false
        star_timer = STAR_DELAY
        video.clear_rows(0, video.TEXT_ROWS)
        init_stars()
        draw_status_frame()
        player.new_game()
        next_wave()
        input.set_mode(input.MODE_GAME)

        repeat {
            ; the original runs its logic every 2/60 s (FRAME_DELAY 2)
            sys.waitvsync()
            sys.waitvsync()
            player.push_sprites()
            player.push_icons()
            obj.push_sprites()
            sound.update()

            input.poll_joystick()
            if input.take(input.K_QUIT)
                return
            if input.take(input.K_PAUSE) {
                paused = not paused
                if paused
                    video.put_centered(14, iso:"Paused", assets.COLOR_WHITE)
                else
                    video.clear_rows(14, 1)
            }
            if paused
                continue

            ; the background boom, faster as rocks blow up (RunFrame)
            next_boom--
            if next_boom == 0 {
                if boom_phase
                    sound.play(sound.BOOM1, 0)
                else
                    sound.play(sound.BOOM2, 0)
                boom_phase = not boom_phase
                next_boom = boom_delay
            }

            player.update()
            obj.update_all()
            if not player.playing
                return
            housekeeping()
        }
    }

    sub housekeeping() {
        ; DoHouseKeeping(): the visitors, stars, end of wave, status
        if countdown(&when_mult)
            obj.make_multiplier()
        if countdown(&when_prize)
            obj.make_prize()
        if countdown(&when_bonus)
            obj.make_bonus()
        if countdown(&when_enemy)
            obj.make_enemy()
        if countdown(&when_grav)
            obj.make_gravity()
        if countdown(&when_damaged)
            obj.make_damaged_ship()
        if countdown(&when_homing)
            obj.make_homing()
        if countdown(&when_nova)
            obj.make_nova()

        star_timer--
        if star_timer == 0 {
            star_timer = STAR_DELAY
            twinkle_star()
        }
        if obj.num_rocks == 0 {
            if when_done == 0
                when_done = player.DEAD_DELAY
            else {
                when_done--
                if when_done == 0
                    next_wave()
            }
        }
        update_status()
    }

    sub countdown(uword timer) -> bool {
        ; true on the frame a running timer reaches 0
        uword v = peekw(timer)
        if v == 0
            return false
        v--
        pokew(timer, v)
        return v == 0
    }

    sub maybe_time(bool comes, ubyte seconds) -> uword {
        ; 'if (chance) when = FastRandom(seconds) * 60 / FRAME_DELAY else 0'
        if not comes
            return 0
        return (math.randrange(seconds) as uword) * 30
    }

    sub next_wave() {
        ; NextWave()
        if wave != 0
            do_bonus()
        wave++
        when_done = 0

        ; which visitors come this wave, and when
        when_mult = maybe_time(math.randrange(2) != 0, 30)
        when_prize = maybe_time(math.randrange(2) != 0, 30)
        when_bonus = maybe_time(math.randrange(2) != 0, 30)
        when_grav = maybe_time(chance(11), 30)
        when_nova = maybe_time(chance(13), 30)
        when_enemy = maybe_time(math.randrange(3) == 0, 30)
        when_damaged = maybe_time(math.randrange(10) == 0, 60)
        when_homing = maybe_time(chance(12), 60)

        ubyte temp = wave / 4
        if temp < 1
            temp = 1
        ubyte new_roids = math.randrange(temp) + wave / 5 + 3

        boom_delay = 30                   ; 60/FRAME_DELAY
        next_boom = boom_delay
        boom_phase = false

        obj.clear_all()
        player.new_wave()
        player.hide_shots(player.MAX_SHOTS)
        player.shots_shown = 0
        draw_status_values()

        repeat new_roids {
            ; 1 in 10 is a steel asteroid
            word rx = (math.randrangew(640) as word) * 16
            if math.randrange(10) == 0
                obj.make_steel_rock(rx, 0)
            else
                obj.make_large_rock(rx, 0)
        }

        ; show the new wave, then fade it in
        player.push_sprites()
        player.push_icons()
        obj.push_sprites()
        video.fade_in()
    }

    sub chance(ubyte above) -> bool {
        ; FastRandom(10 + gWave) > above
        uword r = math.randrangew((wave as uword) + 10)
        return r > above
    }

    sub do_bonus() {
        ; DoBonus(): show the wave result and add the bonus to the score
        sound.halt_all()
        video.fade_out()
        obj.clear_all()
        player.hide_all()
        video.fade_in()
        sound.play(sound.RIFF, 6)

        video.put_text(31, 12, iso:"Wave ", assets.COLOR_WHITE)
        video.put_number_left(36, 12, wave, 3, assets.COLOR_WHITE)
        video.put_text(40, 12, iso:"completed.", assets.COLOR_WHITE)
        video.put_text(31, 14, iso:"Bonus Score:", assets.COLOR_GREY)
        wait_frames(3)
        sound.play(sound.FUNK, 5)
        video.put_number_left(44, 14, player.bonus, 5, assets.COLOR_WHITE)
        wait_frames(30)
        if player.bonus == 0 {
            sound.play(sound.NO_BONUS, 5)
            video.put_centered(16, iso:"Try a little harder next time!", assets.COLOR_GREY)
        } else if player.bonus > 10000 {
            sound.play(sound.PRETTY_GOOD, 5)
            video.put_centered(16, iso:"Pretty good!", assets.COLOR_GREY)
        }
        wait_sound()

        ; a multiplier shot this wave counts the bonus that many times
        ubyte passes = player.bonus_mult
        if passes > 1 {
            video.put_text(31, 15, iso:"Multiplier:", assets.COLOR_GREY)
            video.put_number_left(44, 15, passes, 1, assets.COLOR_WHITE)
            sound.play(sound.MULTIPLIER, 5)
            wait_sound()
        }
        uword one_pass = player.bonus
        repeat passes {
            player.bonus = one_pass
            count_bonus()
            if passes > 1 {
                passes--
                video.put_number_left(44, 15, passes, 1, assets.COLOR_WHITE)
            }
        }
        wait_frames(60)
        video.fade_out()
        video.clear_rows(12, 5)
        init_stars_redraw()
    }

    sub count_bonus() {
        ; count the bonus into the score, 500 at a time
        while player.bonus != 0 {
            wait_sound()
            sound.play(sound.BONK, 5)
            if player.bonus >= 500 {
                add_score(500)
                player.bonus -= 500
            } else {
                add_score(player.bonus)
                player.bonus = 0
            }
            video.put_number_left(44, 14, player.bonus, 5, assets.COLOR_WHITE)
            update_status()
            wait_frames(2)
        }
    }

    sub wait_frames(ubyte n) {
        repeat n {
            sys.waitvsync()
            sys.waitvsync()
            sound.update()
        }
    }

    sub wait_sound() {
        ; wait until every channel is quiet (at most 6 seconds)
        ubyte limit = 180
        while sound.playing(0) and limit != 0 {
            wait_frames(1)
            limit--
        }
    }

    ; ---------------------------------------------------------------- score

    sub add_score(uword pts) {
        ; decimal add into score_d, then the extra life every 50000 points
        ubyte carry = 0
        ubyte idx
        for idx in 6 downto 0 {
            ubyte d = score_d[idx] + lsb(pts % 10) + carry
            pts /= 10
            if d >= 10 {
                d -= 10
                carry = 1
            } else {
                carry = 0
            }
            score_d[idx] = d
        }
        score_dirty = true
        uword tenk = (score_d[0] as uword) * 100 + (score_d[1] as uword) * 10 + score_d[2]
        if tenk >= next_life_tenk {
            player.lives++
            sound.play(sound.NEW_LIFE, 5)
            next_life_tenk = (tenk / 5 + 1) * 5
        }
    }

    ; ---------------------------------------------------------------- status bar

    sub draw_status_frame() {
        ; a line across the top of the status area, then the labels (game.cpp DrawStatus)
        video.text_at(0, STATUS_ROW - 1)
        repeat 80 {
            cx16.VERA_DATA0 = assets.CH_LINE_BOTTOM
            cx16.VERA_DATA0 = assets.COLOR_GREY
        }
        video.put_text(1, STATUS_ROW, iso:"Score:", assets.COLOR_GREY)
        video.put_text(17, STATUS_ROW, iso:"Shield:", assets.COLOR_GREY)
        video.put_text(38, STATUS_ROW, iso:"Wave:", assets.COLOR_GREY)
        video.put_text(49, STATUS_ROW, iso:"Lives:", assets.COLOR_GREY)
        video.put_text(60, STATUS_ROW, iso:"Bonus:", assets.COLOR_GREY)
    }

    sub draw_status_values() {
        score_dirty = true
        shown_shield = 255
        shown_lives = 255
        shown_bonus = $ffff
        video.put_number_left(44, STATUS_ROW, wave, 3, assets.COLOR_WHITE)
        update_status()
    }

    sub update_status() {
        if score_dirty {
            score_dirty = false
            video.text_at(8, STATUS_ROW)
            ubyte i
            for i in 0 to 6 {
                cx16.VERA_DATA0 = $30 + score_d[i]
                cx16.VERA_DATA0 = assets.COLOR_WHITE
            }
        }
        ubyte cells = lsb(player.shield_level * 10 / player.MAX_SHIELD)
        if cells != shown_shield {
            shown_shield = cells
            video.text_at(25, STATUS_ROW)
            ubyte c
            for c in 0 to 9 {
                cx16.VERA_DATA0 = assets.CH_BLOCK
                if c < cells
                    cx16.VERA_DATA0 = assets.COLOR_WHITE
                else
                    cx16.VERA_DATA0 = assets.COLOR_DKGREY
            }
        }
        if player.lives != shown_lives {
            shown_lives = player.lives
            video.put_number_left(56, STATUS_ROW, player.lives, 3, assets.COLOR_WHITE)
        }
        if player.bonus != shown_bonus {
            shown_bonus = player.bonus
            video.put_number_left(67, STATUS_ROW, player.bonus, 5, assets.COLOR_WHITE)
        }
    }

    ; ---------------------------------------------------------------- stars

    sub init_stars() {
        ubyte i
        for i in 0 to MAX_STARS-1
            new_star(i)
    }

    sub init_stars_redraw() {
        ; after clearing text rows: move every star, erasing whatever is left of the old one
        ubyte i
        for i in 0 to MAX_STARS-1 {
            video.put_tile(star_col[i], star_row[i], video.CH_BLANK, 0)
            new_star(i)
        }
    }

    sub new_star(ubyte i) {
        ; SetStar(): random spot in the playfield, random one of the 20 star colours
        star_col[i] = math.randrange(80)
        star_row[i] = math.randrange(PLAY_ROWS)
        video.put_tile(star_col[i], star_row[i], assets.CH_STAR0 + (math.rnd() & 15),
                       assets.star_colors[math.randrange(20)])
    }

    sub twinkle_star() {
        ; TwinkleStars(): one random star moves somewhere else
        ubyte i = math.randrange(MAX_STARS)
        video.put_tile(star_col[i], star_row[i], video.CH_BLANK, 0)
        new_star(i)
    }

    ; ---------------------------------------------------------------- wrap-around (Object::SetPos)

    sub wrap_x(word x) -> word {
        if x > PLAY_RIGHT
            return x - PLAY_RIGHT
        if x < 0
            return x + PLAY_RIGHT
        return x
    }

    sub wrap_y(word y) -> word {
        if y > PLAY_BOTTOM
            return y - PLAY_BOTTOM
        if y < 0
            return y + PLAY_BOTTOM
        return y
    }
}
