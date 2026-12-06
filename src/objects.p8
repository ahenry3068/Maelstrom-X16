; Every moving object other than the player: rocks, steel rocks, explosions, shrapnel, prizes,
; multipliers, bonuses, vortexes, homing mines, novas, damaged ships and the enemy ship.
; Mirrors Object and the classes in netlogic/objects.h, objects.cpp, make.cpp and shinobi.h.

obj {
    %option ignore_unused

    const ubyte MAX = 82                 ; sprites 46-127
    const ubyte SPR_FIRST = 46           ; VERA sprite number of object 0
    const ubyte SPR_ESHOT0 = 22          ; enemy shots use sprites 22-39
    const ubyte MAX_ESHOTS = 18

    const ubyte T_NONE = 0
    const ubyte T_ROCK1 = 1
    const ubyte T_ROCK2 = 2
    const ubyte T_ROCK3 = 3
    const ubyte T_EXPLO = 4
    const ubyte T_SHRAP1 = 5
    const ubyte T_SHRAP2 = 6
    const ubyte T_STEEL = 7
    const ubyte T_PRIZE = 8
    const ubyte T_MULT = 9
    const ubyte T_BONUS = 10
    const ubyte T_POINT = 11
    const ubyte T_VORTEX = 12
    const ubyte T_MINE = 13
    const ubyte T_NOVA = 14
    const ubyte T_DAMAGED = 15
    const ubyte T_SHIPEXP = 16
    const ubyte T_ENEMY1 = 17            ; BigShinobi
    const ubyte T_ENEMY2 = 18            ; LittleShinobi
    const ubyte NUM_TYPES = 19

    const ubyte NO_PHASE = 255           ; NO_PHASE_CHANGE
    const ubyte NO_SLOT = 255
    const uword NO_SPAN = $ffff
    const ubyte NONE = 255

    const word VEL_MAX = 8 * 16
    const ubyte HOMING_MOVE = 6
    const ubyte GRAVITY_MOVE = 3
    const ubyte STEEL_SPECIAL = 10
    const ubyte PLAYER_HITS = 3
    const ubyte ENEMY_SHOT_DELAY = 5
    const uword PRIZE_DURATION = 300
    const uword MULT_DURATION = 180
    const uword BONUS_DURATION = 300
    const uword POINT_DURATION = 60
    const uword DAMAGED_DURATION = 300
    const uword FREEZE_DURATION = 300
    const ubyte SHAKE_DURATION = 150
    const ubyte MIN_BAD_DISTANCE = 64

    ; ---- per-type data, indexed by type
    ubyte[NUM_TYPES] t_frames = [0, assets.ROCK1_FRAMES, assets.ROCK2_FRAMES, assets.ROCK3_FRAMES,
        assets.EXPLO_FRAMES4, assets.SHRAP1_FRAMES, assets.SHRAP2_FRAMES, assets.STEEL_FRAMES,
        assets.PRIZE_FRAMES, 4, assets.BONUS_FRAMES, assets.POINT_FRAMES, assets.VORTEX_FRAMES,
        assets.MINE_FRAMES, assets.NOVA_FRAMES, assets.DAMAGED_FRAMES, assets.SHIPEXP_FRAMES,
        assets.ENEMY1_FRAMES, assets.ENEMY2_FRAMES]
    ; resident 4bpp sets: sprite address code (VRAM address >> 5) of frame 0, and step per frame
    bool[NUM_TYPES] t_resident = [false, true, true, true, true, false, false, false, false, false,
        false, false, false, false, false, false, false, false, false]
    uword[NUM_TYPES] t_acode = [0, assets.ROCK1_VRAM >> 5, assets.ROCK2_VRAM >> 5, assets.ROCK3_VRAM >> 5,
        assets.EXPLO_VRAM >> 5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    ubyte[NUM_TYPES] t_step = [0, 16, 16, 4, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    ; 8bpp sets in hiram: global frame number of frame 0 (multipliers: the four MULT sets in a row)
    uword[NUM_TYPES] t_first = [0, 0, 0, 0, 0, assets.SHRAP1_FIRST, assets.SHRAP2_FIRST, assets.STEEL_FIRST,
        assets.PRIZE_FIRST, assets.MULT2_FIRST, assets.BONUS_FIRST, assets.POINT_FIRST, assets.VORTEX_FIRST,
        assets.MINE_FIRST, assets.NOVA_FIRST, assets.DAMAGED_FIRST, assets.SHIPEXP_FIRST,
        assets.ENEMY1_FIRST, assets.ENEMY2_FIRST]
    ubyte[NUM_TYPES] t_attr7 = [0, video.ATTR_32 | assets.ROCK_PAL_BANK, video.ATTR_32 | assets.ROCK_PAL_BANK,
        video.ATTR_16 | assets.ROCK_PAL_BANK, video.ATTR_32 | assets.EXPLO_PAL_BANK, video.ATTR_32,
        video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32,
        video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32, video.ATTR_32]
    ubyte[NUM_TYPES] t_hl = [0, assets.ROCK1_HIT_L, assets.ROCK2_HIT_L, assets.ROCK3_HIT_L, 0, 0, 0,
        assets.STEEL_HIT_L, assets.PRIZE_HIT_L, assets.MULT2_HIT_L, assets.BONUS_HIT_L, 0, assets.VORTEX_HIT_L,
        assets.MINE_HIT_L, assets.NOVA_HIT_L, assets.DAMAGED_HIT_L, 0, assets.ENEMY1_HIT_L, assets.ENEMY2_HIT_L]
    ubyte[NUM_TYPES] t_ht = [0, assets.ROCK1_HIT_T, assets.ROCK2_HIT_T, assets.ROCK3_HIT_T, 0, 0, 0,
        assets.STEEL_HIT_T, assets.PRIZE_HIT_T, assets.MULT2_HIT_T, assets.BONUS_HIT_T, 0, assets.VORTEX_HIT_T,
        assets.MINE_HIT_T, assets.NOVA_HIT_T, assets.DAMAGED_HIT_T, 0, assets.ENEMY1_HIT_T, assets.ENEMY2_HIT_T]
    ubyte[NUM_TYPES] t_hr = [0, assets.ROCK1_HIT_R, assets.ROCK2_HIT_R, assets.ROCK3_HIT_R, 0, 0, 0,
        assets.STEEL_HIT_R, assets.PRIZE_HIT_R, assets.MULT2_HIT_R, assets.BONUS_HIT_R, 0, assets.VORTEX_HIT_R,
        assets.MINE_HIT_R, assets.NOVA_HIT_R, assets.DAMAGED_HIT_R, 0, assets.ENEMY1_HIT_R, assets.ENEMY2_HIT_R]
    ubyte[NUM_TYPES] t_hb = [0, assets.ROCK1_HIT_B, assets.ROCK2_HIT_B, assets.ROCK3_HIT_B, 0, 0, 0,
        assets.STEEL_HIT_B, assets.PRIZE_HIT_B, assets.MULT2_HIT_B, assets.BONUS_HIT_B, 0, assets.VORTEX_HIT_B,
        assets.MINE_HIT_B, assets.NOVA_HIT_B, assets.DAMAGED_HIT_B, 0, assets.ENEMY1_HIT_B, assets.ENEMY2_HIT_B]
    ; points (BIG/MEDIUM/SMALL_ROID, STEEL, GRAVITY, HOMING, NOVA, ENEMY _PTS)
    uword[NUM_TYPES] t_points = [0, 50, 100, 300, 0, 0, 0, 100, 0, 0, 0, 0, 500, 700, 1000, 0, 0, 1000, 1000]
    ubyte[NUM_TYPES] t_hits = [0, 1, 1, 1, 0, 0, 0, STEEL_SPECIAL, 1, 1, 1, 0, 1, 9, 1, 1, 0, 3, 3]
    bool[NUM_TYPES] t_solid = [false, true, true, true, false, false, false, true, true, false, false, false,
        true, true, true, true, false, true, true]
    bool[NUM_TYPES] t_shootable = [false, true, true, true, false, false, false, true, true, true, true, false,
        true, true, true, true, false, true, true]
    ; explosions, shrapnel and point displays: no longer part of the action (Exploding)
    bool[NUM_TYPES] t_inert = [true, false, false, false, true, true, true, false, false, false, false, true,
        false, false, false, false, true, false, false]
    ; objects whose Shake() is a no-op: multiplier, bonus, vortex, nova
    bool[NUM_TYPES] t_steady = [true, false, false, false, true, true, true, false, false, true, true, true,
        true, false, true, false, true, false, false]
    bool[NUM_TYPES] t_rock = [false, true, true, true, false, false, false, false, false, false, false, false,
        false, false, false, false, false, false, false]
    uword[NUM_TYPES] t_span = [NO_SPAN, assets.ROCK1_SPAN, assets.ROCK2_SPAN, assets.ROCK3_SPAN, NO_SPAN,
        NO_SPAN, NO_SPAN, assets.STEEL_SPAN, NO_SPAN, NO_SPAN, NO_SPAN, NO_SPAN, assets.VORTEX_SPAN,
        assets.MINE_SPAN, assets.NOVA_SPAN, NO_SPAN, NO_SPAN, assets.ENEMY1_SPAN, assets.ENEMY2_SPAN]

    ; ---- per-object state
    ubyte[MAX] o_type
    word[MAX] o_x
    word[MAX] o_y
    word[MAX] o_xvec
    word[MAX] o_yvec
    ubyte[MAX] o_phase
    ubyte[MAX] o_phasetime
    ubyte[MAX] o_nextphase
    uword[MAX] o_ttl                     ; 0 = lives forever
    bool[MAX] o_rev                      ; the "L" blits: frames played backwards
    ubyte[MAX] o_slot
    ubyte[MAX] o_hp                      ; hit points
    ubyte[MAX] o_extra                   ; multiplier value, or bonus value in 1000s (0 = 500)

    ubyte num_rocks
    ubyte hi_used                        ; objects above this index are known to be empty/hidden
    uword freeze_time                    ; gFreezeTime
    ubyte shake_time                     ; gShakeTime

    ; ---- the enemy ship (only one at a time, like gEnemySprite)
    ubyte enemy = NONE
    ubyte e_barrel
    ubyte e_nextshot
    ubyte e_odds
    word[MAX_ESHOTS] es_x
    word[MAX_ESHOTS] es_y
    word[MAX_ESHOTS] es_xv
    word[MAX_ESHOTS] es_yv
    ubyte[MAX_ESHOTS] es_ttl
    ubyte e_numshots
    ubyte eshots_shown

    sub clear_all() {
        ubyte i
        for i in 0 to MAX-1 {
            o_type[i] = T_NONE
            o_slot[i] = NO_SLOT
        }
        video.free_all_slots()
        num_rocks = 0
        hi_used = 0
        freeze_time = 0
        shake_time = 0
        enemy = NONE
        e_numshots = 0
        eshots_shown = 0
        video.sprite_regs(SPR_FIRST)
        repeat MAX
            video.sprite_off()
        video.sprite_regs(SPR_ESHOT0)
        repeat MAX_ESHOTS
            video.sprite_off()
    }

    sub create(ubyte t, word x, word y, word xv, word yv, ubyte phasetime) -> ubyte {
        ubyte i
        for i in 0 to MAX-1 {
            if o_type[i] == T_NONE {
                o_type[i] = t
                o_x[i] = main.wrap_x(x)
                o_y[i] = main.wrap_y(y)
                o_xvec[i] = xv
                o_yvec[i] = yv
                o_phasetime[i] = phasetime
                o_nextphase[i] = 0
                if phasetime != NO_PHASE
                    o_phase[i] = math.randrange(t_frames[t])
                else
                    o_phase[i] = 0
                o_ttl[i] = 0
                o_hp[i] = t_hits[t]
                o_extra[i] = 0
                o_rev[i] = (t_rock[t] or t == T_STEEL or t == T_MINE) and xv <= 0
                o_slot[i] = NO_SLOT
                if t_rock[t]
                    num_rocks++
                if not t_resident[t]
                    give_slot(i)
                if i >= hi_used
                    hi_used = i + 1
                return i
            }
        }
        return NONE
    }

    sub give_slot(ubyte i) {
        o_slot[i] = video.alloc_slot()
        copy_frame(i)
    }

    sub frame_of(ubyte i) -> ubyte {
        if o_rev[i]
            return t_frames[o_type[i]] - 1 - o_phase[i]
        return o_phase[i]
    }

    sub copy_frame(ubyte i) {
        ubyte s = o_slot[i]
        if s != NO_SLOT
            video.copy_frame32(t_first[o_type[i]] + frame_of(i), 1, video.slot_addr(s))
    }

    sub set_type(ubyte i, ubyte t) {
        ; change what an object is, keeping its place; moves it between resident and slot frames
        if t_rock[o_type[i]]
            num_rocks--
        if t_resident[t] {
            video.free_slot(o_slot[i])
            o_slot[i] = NO_SLOT
        } else if o_slot[i] == NO_SLOT {
            o_slot[i] = video.alloc_slot()
        }
        o_type[i] = t
        o_rev[i] = false
        if t_rock[t]
            num_rocks++
    }

    sub delete(ubyte i) {
        if t_rock[o_type[i]]
            num_rocks--
        if i == enemy {
            enemy = NONE
            e_numshots = 0
        }
        video.free_slot(o_slot[i])
        o_slot[i] = NO_SLOT
        o_type[i] = T_NONE
        video.sprite_hide(SPR_FIRST + i)
    }

    sub accelerate(ubyte i, word xa, word ya) {
        ; Object::Accelerate: nothing while exploding, VEL_MAX clamp
        if t_inert[o_type[i]]
            return
        o_xvec[i] = clamp_vel(o_xvec[i] + xa)
        o_yvec[i] = clamp_vel(o_yvec[i] + ya)
    }

    sub clamp_vel(word v) -> word {
        if v > VEL_MAX
            return VEL_MAX
        if v < -VEL_MAX
            return -VEL_MAX
        return v
    }

    sub random_vel(uword rx, word extra) -> word {
        ; FastRandom(rx) - rx/2, never 0, then pushed 'extra' further away from 0
        word v = 0
        while v == 0
            v = (math.randrangew(rx) as word) - ((rx >> 1) as word)
        if v > 0
            return v + extra
        return v - extra
    }

    sub rock_rx() -> uword {
        ; (VEL_FACTOR + (gWave / 6)) * SCALE_FACTOR
        return ((4 + main.wave / 6) as uword) * 16
    }

    sub top_x() -> word {
        ; FastRandom(SCREEN_WIDTH - SPRITES_WIDTH) + SPRITES_WIDTH, scaled
        return ((math.randrangew(640 - 32) + 32) as word) * 16
    }

    sub inside_x() -> word {
        return ((math.randrangew(640 - 32) + 32) as word) * 16
    }

    sub inside_y() -> word {
        ; FastRandom(height - SPRITES_WIDTH - STATUS_HEIGHT) + SPRITES_WIDTH
        return ((math.randrangew(480 - 32 - 14) + 32) as word) * 16
    }

    sub blue_moon_count() -> ubyte {
        ; once in a blue moon (1 in 50) several appear at once
        if math.randrange(50) == 0
            return (math.randrange(4) + 2) * 2
        return 1
    }

    ; ---------------------------------------------------------------- making things (make.cpp)

    sub make_large_rock(word x, word y) {
        uword rx = rock_rx()
        word xv = random_vel(rx, 0)
        word yv = random_vel(rx, 0)
        void create(T_ROCK1, x, y, xv, yv, math.randrange(3) + 2)
    }

    sub make_steel_rock(word x, word y) {
        uword rx = rock_rx()
        word xv = random_vel(rx, 16)
        word yv = random_vel(rx, 32)
        void create(T_STEEL, x, y, xv, yv, 3)
    }

    sub make_enemy() {
        word y = ((math.randrangew(480 - 14 - 32) + 32) as word) * 16
        ubyte t = T_ENEMY1
        e_odds = 30
        if math.randrange(5 + main.wave) > 10 {
            t = T_ENEMY2
            e_odds = 15
        }
        ubyte i = create(t, 0, y, 0, 0, 1)
        if i != NONE {
            enemy = i
            e_nextshot = 0
            e_numshots = 0
            e_barrel = o_phase[i]
            sound.play(sound.ENEMY_APPEARS, 4)
        }
    }

    sub make_prize() {
        uword rx = rock_rx()
        repeat blue_moon_count() {
            word xv = random_vel(rx, 16)
            word yv = random_vel(rx, 16)
            ubyte i = create(T_PRIZE, top_x(), 0, xv, yv, 2)
            if i != NONE {
                o_ttl[i] = PRIZE_DURATION
                sound.play(sound.PRIZE_APPEARS, 4)
            }
        }
    }

    sub make_multiplier() {
        ubyte i = create(T_MULT, inside_x(), inside_y(), 0, 0, NO_PHASE)
        if i != NONE {
            o_extra[i] = math.randrange(4) + 2
            o_phase[i] = o_extra[i] - 2
            copy_frame(i)
            o_ttl[i] = MULT_DURATION
            sound.play(sound.MULTIPLIER, 4)
        }
    }

    sub make_bonus() {
        uword rx = rock_rx()
        repeat blue_moon_count() {
            ; 500, 1000 ... 5000 points
            word v = 0
            while v == 0
                v = math.randrangew(rx >> 1) as word
            v += 48
            ubyte i = create(T_BONUS, top_x(), 0, v, v, 2)
            if i != NONE {
                o_extra[i] = math.randrange(6)
                o_ttl[i] = BONUS_DURATION
                sound.play(sound.BONUS_APPEARS, 4)
            }
        }
    }

    sub make_damaged_ship() {
        word xv = random_vel(64, 0)
        word yv = random_vel(64, 16)
        ubyte i = create(T_DAMAGED, top_x(), 0, xv, yv, 1)
        if i != NONE {
            o_ttl[i] = DAMAGED_DURATION * 1
            sound.play(sound.DAMAGED_APPEARS, 4)
        }
    }

    sub make_gravity() {
        repeat blue_moon_count() {
            word x
            word y
            safe_spot(&x, &y)
            if create(T_VORTEX, x, y, 0, 0, 2) != NONE
                sound.play(sound.GRAV_APPEARS, 4)
        }
    }

    sub make_homing() {
        uword rx = rock_rx()
        repeat blue_moon_count() {
            word xv = random_vel(rx, 0)
            word yv = random_vel(rx, 0)
            if create(T_MINE, top_x(), 0, xv, yv, 2) != NONE
                sound.play(sound.HOMING_APPEARS, 4)
        }
    }

    sub make_nova() {
        word x
        word y
        safe_spot(&x, &y)
        ubyte i = create(T_NOVA, x, y, 0, 0, 4)
        if i != NONE {
            o_phase[i] = 0
            copy_frame(i)
            o_ttl[i] = (assets.NOVA_FRAMES as uword) * 4
            sound.play(sound.NOVA_APPEARS, 4)
        }
    }

    sub safe_spot(uword xp, uword yp) {
        ; somewhere not right next to the ship (the min_bad_distance loop in MakeNova/MakeGravity)
        ubyte bad = MIN_BAD_DISTANCE
        repeat {
            if bad != 0
                bad--
            word x = inside_x()
            word y = inside_y()
            uword need = (bad as uword) * 16
            uword xd = abs(x - player.x) as uword
            uword yd = abs(y - player.y) as uword
            if player.dead != 0 or not player.playing or (xd >= need and yd >= need) {
                pokew(xp, x as uword)
                pokew(yp, y as uword)
                return
            }
        }
    }

    sub make_shrapnel(ubyte t, word x, word y, word xv, word yv) {
        ; Shrapnel: not solid, not shootable, plays its frames once
        ubyte i = create(t, x, y, xv, yv, 2)
        if i != NONE {
            o_phase[i] = 0
            copy_frame(i)
            o_ttl[i] = (t_frames[t] as uword) * 2
        }
    }

    sub shrapnel_pair(word x, word y) {
        ; the two pieces from Player::Explode / DamagedShip::Explode
        word xv1 = (math.randrange(8) as word) + 16
        make_shrapnel(T_SHRAP1, x, y, xv1, shrapnel_yvel())
        word xv2 = -((math.randrange(8) as word) + 16)
        make_shrapnel(T_SHRAP2, x, y, xv2, shrapnel_yvel())
    }

    sub shrapnel_yvel() -> word {
        word v = 0
        while v == 0
            v = (math.randrange(16) as word) - 8
        if v > 0
            return v + 16
        return v - 16
    }

    ; ---------------------------------------------------------------- what happens to things

    sub explode(ubyte i) {
        ; Object::Explode() and the overrides; may delete or replace the object
        ubyte t = o_type[i]
        if t_inert[t]
            return
        when t {
            T_ROCK1, T_ROCK2, T_ROCK3 -> {
                if main.boom_delay > main.BOOM_MIN
                    main.boom_delay--
                if t != T_ROCK3 {
                    uword rx = rock_rx()
                    repeat math.randrange(3) + 1 {
                        if t == T_ROCK1 {
                            word xv1 = random_vel(rx, 16)
                            word yv1 = random_vel(rx, 16)
                            void create(T_ROCK2, o_x[i], o_y[i], xv1, yv1, math.randrange(3) + 2)
                        } else {
                            word xv2 = random_vel(rx, 32)
                            word yv2 = random_vel(rx, 32)
                            void create(T_ROCK3, o_x[i], o_y[i], xv2, yv2, math.randrange(3) + 1)
                        }
                    }
                }
                sound.play(sound.EXPLOSION, 3)
                become_explosion(i)
            }
            T_STEEL -> {
                o_hp[i] = STEEL_SPECIAL
                when math.randrange(10) {
                    0 -> {
                        ; turns into an ordinary big rock
                        sound.play(sound.FUNK, 4)
                        word sx = o_x[i]
                        word sy = o_y[i]
                        word svx = o_xvec[i]
                        word svy = o_yvec[i]
                        ubyte spt = o_phasetime[i]
                        delete(i)
                        void create(T_ROCK1, sx, sy, svx, svy, spt)
                    }
                    1 -> {
                        sound.play(sound.EXPLOSION, 3)
                        become_explosion(i)
                    }
                    2 -> {
                        ; turns into a homing mine
                        sound.play(sound.HOMING_APPEARS, 4)
                        word mx = o_x[i]
                        word my = o_y[i]
                        word mvx = o_xvec[i]
                        word mvy = o_yvec[i]
                        delete(i)
                        void create(T_MINE, mx, my, mvx, mvy, 2)
                    }
                }
            }
            T_DAMAGED -> {
                shrapnel_pair(o_x[i], o_y[i])
                sound.play(sound.SHIP_HIT, 5)
                set_type(i, T_SHIPEXP)
                start_explosion(i, assets.SHIPEXP_FRAMES)
                copy_frame(i)
            }
            T_PRIZE -> {
                sound.play(sound.IDIOT, 4)
                become_explosion(i)
            }
            else -> {
                sound.play(sound.EXPLOSION, 3)
                become_explosion(i)
            }
        }
    }

    sub become_explosion(ubyte i) {
        set_type(i, T_EXPLO)
        start_explosion(i, assets.EXPLO_FRAMES4)
    }

    sub start_explosion(ubyte i, ubyte frames) {
        o_phase[i] = 0
        o_nextphase[i] = 0
        o_phasetime[i] = 2
        o_xvec[i] = 0
        o_yvec[i] = 0
        o_ttl[i] = (frames as uword) * 2
    }

    sub hit_sound(ubyte t) {
        if t == T_ENEMY1 or t == T_ENEMY2
            sound.play(sound.BONK, 3)
        else
            sound.play(sound.STEEL_HIT, 3)
    }

    sub been_shot(ubyte i, bool by_player, ubyte damage, word sxv, word syv) {
        ; BeenShot(): rewards only go to the player, the enemy's shots just do damage
        ubyte t = o_type[i]
        when t {
            T_MULT -> {
                if by_player {
                    player.bonus_mult = o_extra[i]
                    sound.play(sound.MULT_SHOT, 4)
                }
                delete(i)
            }
            T_BONUS -> {
                if by_player {
                    if o_extra[i] == 0
                        player.bonus += 500
                    else
                        player.bonus += (o_extra[i] as uword) * 1000
                    sound.play(sound.BONUS_SHOT, 4)
                }
                ; show the points where it was
                o_type[i] = T_POINT
                o_phase[i] = o_extra[i]
                o_phasetime[i] = NO_PHASE
                o_ttl[i] = POINT_DURATION
                o_xvec[i] = 0
                o_yvec[i] = 0
                copy_frame(i)
            }
            else -> {
                if o_hp[i] <= damage {
                    o_hp[i] = 0
                    if by_player
                        main.add_score(t_points[t])
                    explode(i)
                } else {
                    o_hp[i] -= damage
                    hit_sound(t)
                    accelerate(i, sxv / 2, syv / 2)
                }
            }
        }
    }

    sub been_damaged(ubyte i, ubyte damage) {
        ; BeenDamaged(): from a nova blast
        ubyte t = o_type[i]
        if t_inert[t] or t == T_MULT or t == T_BONUS
            return
        if o_hp[i] <= damage {
            o_hp[i] = 0
            explode(i)
        } else {
            o_hp[i] -= damage
            hit_sound(t)
        }
    }

    sub been_run_over(ubyte i) {
        ; the player flew into it
        ubyte t = o_type[i]
        when t {
            T_PRIZE -> {
                give_prize(i)
                sound.play(sound.GOT_PRIZE, 4)
                delete(i)
            }
            T_DAMAGED -> {
                player.lives++
                sound.play(sound.SAVED_SHIP, 4)
                delete(i)
            }
            else -> {
                player.damage()
                if o_hp[i] <= 1 {
                    o_hp[i] = 0
                    main.add_score(t_points[t])
                    explode(i)
                } else {
                    o_hp[i]--
                    hit_sound(t)
                    player.accelerate(o_xvec[i] / 2, o_yvec[i] / 2)
                }
            }
        }
    }

    sub give_prize(ubyte i) {
        ; Prize::BeenRunOver
        when math.randrange(8) {
            0 -> player.special |= player.SP_GUNS
            1 -> player.special |= player.SP_BRAKES
            2 -> player.special |= player.SP_LUCK
            3 -> player.special |= player.SP_TRIPLE
            4 -> player.special |= player.SP_LONG
            5 -> {
                player.shield_level += player.MAX_SHIELD / 5 + math.randrangew(player.MAX_SHIELD / 2)
                if player.shield_level > player.MAX_SHIELD
                    player.shield_level = player.MAX_SHIELD
            }
            6 -> {
                sound.play(sound.FREEZE, 4)
                freeze_time = FREEZE_DURATION
            }
            7 -> blast(i)
        }
    }

    sub blast(ubyte source) {
        ; nova boom: everything else takes a hit, the screen shakes, the thrusters cut out
        sound.play(sound.NOVA_BOOM, 5)
        ubyte top = hi_used
        ubyte j
        for j in 0 to top-1 {
            if j != source and o_type[j] != T_NONE
                been_damaged(j, 1)
        }
        player.no_thrust = SHAKE_DURATION
        shake_time = SHAKE_DURATION
    }

    sub timed_out(ubyte i) {
        ; BeenTimedOut()
        ubyte t = o_type[i]
        when t {
            T_PRIZE, T_DAMAGED -> explode(i)
            T_MULT, T_BONUS -> {
                sound.play(sound.MULT_GONE, 4)
                delete(i)
            }
            T_NOVA -> {
                blast(i)
                delete(i)
            }
            else -> delete(i)
        }
    }

    ; ---------------------------------------------------------------- the enemy ship

    sub enemy_think(ubyte i) {
        ; Shinobi::Move(): turn towards the player, wobble, maybe fire
        if player.dead != 0 or not player.playing
            return
        word dx = player.x - o_x[i]
        word dy = player.y - o_y[i]
        word adx = abs(dx) as word
        word ady = abs(dy) as word
        word slope = adx - ady
        ubyte newphase
        if dy < 0 {
            if dx < 0 {
                newphase = 6
                if slope < 0
                    newphase++
            } else {
                newphase = 0
                if slope > 0
                    newphase++
            }
        } else {
            if dx < 0 {
                newphase = 4
                if slope > 0
                    newphase++
            } else {
                newphase = 2
                if slope < 0
                    newphase++
            }
        }
        newphase = newphase * 6 + math.randrange(6)
        o_xvec[i] = 30
        ubyte coin = math.randrange(100)
        if coin == 0
            o_yvec[i] = 30
        else if coin == 1
            o_yvec[i] = -30
        else if coin < 7
            o_yvec[i] = 0
        e_barrel = lsb(((e_barrel as uword) + newphase) / 2)
        if e_nextshot < 255
            e_nextshot++
        if math.randrange(e_odds) == 0 and e_nextshot >= ENEMY_SHOT_DELAY
            enemy_shot(i)
    }

    sub enemy_shot(ubyte i) {
        if e_numshots == MAX_ESHOTS
            return
        ubyte sp = e_barrel
        if sp == t_frames[o_type[i]]
            sp = 0
        ubyte n = e_numshots
        es_xv[n] = ((assets.vel_h[sp] as word) << 4) + o_xvec[i]
        es_yv[n] = ((assets.vel_v[sp] as word) << 4) + o_yvec[i]
        es_x[n] = o_x[i] + 14 * 16 - o_xvec[i]
        es_y[n] = o_y[i] + 14 * 16 - o_yvec[i]
        es_ttl[n] = player.SHOT_DURATION
        e_numshots++
    }

    sub kill_eshot(ubyte n) {
        e_numshots--
        es_x[n] = es_x[e_numshots]
        es_y[n] = es_y[e_numshots]
        es_xv[n] = es_xv[e_numshots]
        es_yv[n] = es_yv[e_numshots]
        es_ttl[n] = es_ttl[e_numshots]
    }

    sub move_eshots() {
        ubyte n = 0
        while n < e_numshots {
            es_ttl[n]--
            if es_ttl[n] == 0 {
                kill_eshot(n)
                continue
            }
            es_x[n] = main.wrap_x(es_x[n] + es_xv[n])
            es_y[n] = main.wrap_y(es_y[n] + es_yv[n])
            n++
        }
    }

    sub enemy_armed() -> bool {
        ; shots are painless while the enemy is exploding
        if enemy == NONE or e_numshots == 0
            return false
        return o_type[enemy] == T_ENEMY1 or o_type[enemy] == T_ENEMY2
    }

    sub eshot_hit(word l, word t, word r, word b) -> bool {
        ; first enemy shot whose 4x4 rectangle overlaps, removed when found
        ubyte n
        for n in 0 to e_numshots-1 {
            word sx = es_x[n] >> 4
            word sy = es_y[n] >> 4
            if sx + 4 >= l and sx <= r and sy + 4 >= t and sy <= b {
                kill_eshot(n)
                return true
            }
        }
        return false
    }

    ; ---------------------------------------------------------------- per frame (RunFrame)

    sub update_all() {
        move_eshots()

        ; the player against the enemy's shots
        if enemy_armed() and player.dead == 0 and player.solid {
            word px = player.x >> 4
            word py = player.y >> 4
            if eshot_hit(px + assets.SHIP_HIT_L, py + assets.SHIP_HIT_T, px + assets.SHIP_HIT_R, py + assets.SHIP_HIT_B)
                player.damage()
        }

        if hi_used == 0
            return
        bool shaking = shake_time != 0
        if shaking {
            shake_time--
            player.shake()
        }
        ubyte i
        for i in 0 to hi_used-1 {
            ubyte t = o_type[i]
            if t == T_NONE
                continue

            word sx = o_x[i] >> 4
            word sy = o_y[i] >> 4
            word l = sx + t_hl[t]
            word tp = sy + t_ht[t]
            word r = sx + t_hr[t]
            word b = sy + t_hb[t]

            ; ---- HitBy(player)
            if player.dead == 0 and t_shootable[t] {
                while t_shootable[o_type[i]] and player.shot_hit(l, tp, r, b) {
                    been_shot(i, true, 1, player.hit_xv, player.hit_yv)
                    if o_type[i] != t
                        break
                }
                if o_type[i] != t
                    continue
            }
            if player.dead == 0 and t_solid[t] and player.solid and player.overlaps(l, tp, r, b) {
                if player.span_collide(t_span[t], frame_of(i), sx, sy) {
                    been_run_over(i)
                    if o_type[i] != t
                        continue
                }
            }

            ; ---- HitBy(enemy)
            if t_shootable[t] and i != enemy and enemy_armed() {
                if eshot_hit(l, tp, r, b) {
                    been_shot(i, false, PLAYER_HITS, 0, 0)
                    if o_type[i] != t
                        continue
                }
            }

            ; ---- Shake
            if shaking and not t_steady[t] {
                ubyte shk = math.rnd()
                word sh = shk as word
                if o_xvec[i] < 0
                    o_xvec[i] = clamp_vel(o_xvec[i] + sh)
                else
                    o_xvec[i] = clamp_vel(o_xvec[i] - sh)
                if o_yvec[i] < 0
                    o_yvec[i] = clamp_vel(o_yvec[i] + sh)
                else
                    o_yvec[i] = clamp_vel(o_yvec[i] - sh)
            }

            ; ---- the special movers
            when t {
                T_MINE -> {
                    if player.dead == 0 and player.playing {
                        word ma = HOMING_MOVE as word
                        word mxa = ma
                        word mya = ma
                        if (player.x >> 4) <= sx
                            mxa = -ma
                        if (player.y >> 4) <= sy
                            mya = -ma
                        accelerate(i, mxa, mya)
                    }
                }
                T_VORTEX -> {
                    if player.dead == 0 and player.playing {
                        word ga = GRAVITY_MOVE as word
                        word gxa = -ga
                        word gya = -ga
                        if (player.x >> 4) <= sx
                            gxa = ga
                        if (player.y >> 4) <= sy
                            gya = ga
                        player.accelerate(gxa, gya)
                    }
                }
                T_ENEMY1, T_ENEMY2 -> enemy_think(i)
            }

            ; ---- Object::Move()
            if freeze_time == 0 {
                o_x[i] = main.wrap_x(o_x[i] + o_xvec[i])
                o_y[i] = main.wrap_y(o_y[i] + o_yvec[i])
            }
            if o_phasetime[i] != NO_PHASE {
                o_nextphase[i]++
                if o_nextphase[i] > o_phasetime[i] {
                    o_nextphase[i] = 0
                    o_phase[i]++
                    if o_phase[i] >= t_frames[t]
                        o_phase[i] = 0
                    if not t_resident[t]
                        copy_frame(i)
                }
            }
            if o_ttl[i] != 0 {
                o_ttl[i]--
                if o_ttl[i] == 0 {
                    timed_out(i)
                    continue
                }
            }
            ; the enemy leaves at the right edge
            if (t == T_ENEMY1 or t == T_ENEMY2) and o_x[i] >= (640 - 2) * 16
                delete(i)
        }
        if freeze_time != 0
            freeze_time--
    }

    sub push_sprites() {
        ; enemy shots, then every object sprite in one sequential pass
        video.sprite_regs(SPR_ESHOT0)
        ubyte n
        if e_numshots != 0 {
            for n in 0 to e_numshots-1
                video.sprite_write(assets.ESHOT_VRAM >> 5, sprites.COLORS_256, es_x[n] >> 4, es_y[n] >> 4, video.ATTR_8)
        }
        n = e_numshots
        while n < eshots_shown {
            video.sprite_off()
            n++
        }
        eshots_shown = e_numshots

        if hi_used == 0
            return
        video.sprite_regs(SPR_FIRST)
        ubyte i
        for i in 0 to hi_used-1 {
            ubyte t = o_type[i]
            if t == T_NONE or (not t_resident[t] and o_slot[i] == NO_SLOT) {
                video.sprite_off()
            } else {
                uword acode
                ubyte mode = sprites.COLORS_256
                if t_resident[t] {
                    acode = t_acode[t] + (frame_of(i) as uword) * t_step[t]
                    mode = 0
                } else {
                    acode = video.slot_acode(o_slot[i])
                }
                video.sprite_write(acode, mode, o_x[i] >> 4, o_y[i] >> 4, t_attr7[t])
            }
        }
    }
}
