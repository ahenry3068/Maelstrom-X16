; Moving objects other than the player: rocks, explosions, shrapnel.
; Mirrors Object / LargeRock / MediumRock / SmallRock / Shrapnel from netlogic/.

obj {
    %option ignore_unused

    const ubyte MAX = 100                ; MAX_SPRITES
    const ubyte SPR_FIRST = 24           ; VERA sprite number of object 0

    const ubyte T_NONE = 0
    const ubyte T_ROCK1 = 1
    const ubyte T_ROCK2 = 2
    const ubyte T_ROCK3 = 3
    const ubyte T_EXPLO = 4
    const ubyte T_SHRAP1 = 5
    const ubyte T_SHRAP2 = 6
    const ubyte NUM_TYPES = 7

    const ubyte NO_PHASE = 255           ; NO_PHASE_CHANGE
    const ubyte NO_SLOT = 255
    const ubyte NO_SPAN = 255

    ; ---- per-type data, indexed by type
    ubyte[NUM_TYPES] t_frames = [0, assets.ROCK1_FRAMES, assets.ROCK2_FRAMES, assets.ROCK3_FRAMES,
                                 assets.EXPLO_FRAMES4, assets.SHRAP1_FRAMES, assets.SHRAP2_FRAMES]
    bool[NUM_TYPES] t_resident = [false, true, true, true, true, false, false]
    ; resident: sprite address code (VRAM address >> 5) of frame 0, and step per frame
    uword[NUM_TYPES] t_acode = [0, assets.ROCK1_VRAM >> 5, assets.ROCK2_VRAM >> 5, assets.ROCK3_VRAM >> 5,
                                assets.EXPLO_VRAM >> 5, 0, 0]
    ubyte[NUM_TYPES] t_step = [0, 16, 16, 4, 16, 0, 0]
    ; dynamic (8bpp in hiram): global frame number of frame 0
    uword[NUM_TYPES] t_first = [0, 0, 0, 0, 0, assets.SHRAP1_FIRST, assets.SHRAP2_FIRST]
    ubyte[NUM_TYPES] t_mode = [0, 0, 0, 0, 0, sprites.COLORS_256, sprites.COLORS_256]
    ubyte[NUM_TYPES] t_attr7 = [0, video.ATTR_32 | assets.ROCK_PAL_BANK, video.ATTR_32 | assets.ROCK_PAL_BANK,
                                video.ATTR_16 | assets.ROCK_PAL_BANK, video.ATTR_32 | assets.EXPLO_PAL_BANK,
                                video.ATTR_32, video.ATTR_32]
    ubyte[NUM_TYPES] t_hl = [0, assets.ROCK1_HIT_L, assets.ROCK2_HIT_L, assets.ROCK3_HIT_L, 0, 0, 0]
    ubyte[NUM_TYPES] t_ht = [0, assets.ROCK1_HIT_T, assets.ROCK2_HIT_T, assets.ROCK3_HIT_T, 0, 0, 0]
    ubyte[NUM_TYPES] t_hr = [0, assets.ROCK1_HIT_R, assets.ROCK2_HIT_R, assets.ROCK3_HIT_R, 0, 0, 0]
    ubyte[NUM_TYPES] t_hb = [0, assets.ROCK1_HIT_B, assets.ROCK2_HIT_B, assets.ROCK3_HIT_B, 0, 0, 0]
    uword[NUM_TYPES] t_points = [0, 50, 100, 300, 0, 0, 0]       ; BIG/MEDIUM/SMALL_ROID_PTS
    bool[NUM_TYPES] t_solid = [false, true, true, true, false, false, false]
    bool[NUM_TYPES] t_rock = [false, true, true, true, false, false, false]
    ubyte[NUM_TYPES] t_span = [NO_SPAN, assets.ROCK1_SPAN, assets.ROCK2_SPAN, assets.ROCK3_SPAN,
                               NO_SPAN, NO_SPAN, NO_SPAN]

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

    ubyte num_rocks
    ubyte hi_used                        ; objects above this index are known to be empty/hidden

    sub clear_all() {
        ubyte i
        for i in 0 to MAX-1 {
            o_type[i] = T_NONE
            o_slot[i] = NO_SLOT
        }
        video.free_all_slots()
        num_rocks = 0
        hi_used = 0
        video.sprite_regs(SPR_FIRST)
        repeat MAX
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
                o_rev[i] = t_rock[t] and xv <= 0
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
        return 255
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

    sub delete(ubyte i) {
        if t_rock[o_type[i]]
            num_rocks--
        video.free_slot(o_slot[i])
        o_slot[i] = NO_SLOT
        o_type[i] = T_NONE
        video.sprite_hide(SPR_FIRST + i)
    }

    sub explode(ubyte i) {
        ; Object::Explode(): turn into an explosion that times out
        if t_rock[o_type[i]]
            num_rocks--
        video.free_slot(o_slot[i])
        o_slot[i] = NO_SLOT
        o_type[i] = T_EXPLO
        o_rev[i] = false
        o_phase[i] = 0
        o_nextphase[i] = 0
        o_phasetime[i] = 2
        o_xvec[i] = 0
        o_yvec[i] = 0
        o_ttl[i] = assets.EXPLO_FRAMES4 * 2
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

    sub make_large_rock(word x, word y) {
        uword rx = rock_rx()
        word xv = random_vel(rx, 0)
        word yv = random_vel(rx, 0)
        void create(T_ROCK1, x, y, xv, yv, math.randrange(3) + 2)
    }

    sub split_rock(ubyte i) {
        ; LargeRock/MediumRock::Explode(): 1-3 smaller rocks, then explode
        ubyte t = o_type[i]
        ; speed up the background boom (gBoomDelay) and play the explosion
        if main.boom_delay > main.BOOM_MIN
            main.boom_delay--
        sound.play(sound.EXPLOSION, 3)
        if t == T_ROCK1 or t == T_ROCK2 {
            uword rx = rock_rx()
            ubyte newrocks = math.randrange(3) + 1
            repeat newrocks {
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
        explode(i)
    }

    sub make_shrapnel(ubyte t, word x, word y, word xv, word yv) {
        ; Shrapnel: not solid, not shootable, plays its frames once
        ubyte i = create(t, x, y, xv, yv, 2)
        if i != 255 {
            o_phase[i] = 0
            copy_frame(i)
            o_ttl[i] = (t_frames[t] as uword) * 2
        }
    }

    ; ---------------------------------------------------------------- per frame

    sub update_all() {
        if hi_used == 0
            return
        ubyte i
        for i in 0 to hi_used-1 {
            ubyte t = o_type[i]
            if t == T_NONE
                continue

            ; ---- hit detection (HitBy), only while the player is alive
            if player.dead == 0 and t_solid[t] {
                word sx = o_x[i] >> 4
                word sy = o_y[i] >> 4
                word l = sx + t_hl[t]
                word tp = sy + t_ht[t]
                word r = sx + t_hr[t]
                word b = sy + t_hb[t]
                if player.shot_hit(l, tp, r, b) {
                    ; BeenShot(): rocks have 1 hit point
                    main.add_score(t_points[t])
                    split_rock(i)
                    continue
                }
                if player.solid and player.overlaps(l, tp, r, b) and player.span_collide(t_span[t] + frame_of(i), sx, sy) {
                    ; BeenRunOver(): the ship takes PLAYER_HITS, the rock loses 1 hit point
                    player.damage()
                    main.add_score(t_points[t])
                    split_rock(i)
                    continue
                }
            }

            ; ---- Object::Move()
            o_x[i] = main.wrap_x(o_x[i] + o_xvec[i])
            o_y[i] = main.wrap_y(o_y[i] + o_yvec[i])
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
                if o_ttl[i] == 0
                    delete(i)
            }
        }
    }

    sub push_sprites() {
        ; write the attributes of every object sprite in one sequential pass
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
                if t_resident[t]
                    acode = t_acode[t] + (frame_of(i) as uword) * t_step[t]
                else
                    acode = video.slot_acode(o_slot[i])
                video.sprite_write(acode, t_mode[t], o_x[i] >> 4, o_y[i] >> 4, t_attr7[t])
            }
        }
    }
}
