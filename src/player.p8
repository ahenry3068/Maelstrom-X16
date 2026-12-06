; The player's ship, shots and shield. Mirrors netlogic/player.cpp.

player {
    %option ignore_unused

    ; sprite numbers: a lower number is drawn in front
    const ubyte SPR_SHIELD = 1
    const ubyte SPR_SHIP = 2
    const ubyte SPR_THRUST = 3
    const ubyte SPR_SHOT0 = 4
    const ubyte MAX_SHOTS = 18

    ; VRAM bank 0 slots for frames copied from hiram (double buffered)
    const uword SHIP_SLOT_A = $d400
    const uword SHIP_SLOT_B = $d800
    const uword THRUST_SLOT_A = $dc00
    const uword THRUST_SLOT_B = $dd00

    ; timings from netlogic.h, in 30 Hz frames
    const ubyte SAFE_TIME = 60
    const uword INITIAL_SHIELD = 90
    const uword MAX_SHIELD = 150
    const ubyte DEAD_DELAY = 90
    const ubyte BONUS_DELAY = 15
    const ubyte SHOT_DURATION = 30
    const ubyte SPR_ICON0 = 40           ; status-bar icons use sprites 40-45
    const word AIR_BRAKES_POWER = 5
    const ubyte LUCK_ODDS = 3

    ; special abilities from prizes (player.h)
    const ubyte SP_GUNS = $01            ; MACHINE_GUNS: fire while the key is held
    const ubyte SP_BRAKES = $02          ; AIR_BRAKES
    const ubyte SP_TRIPLE = $04          ; TRIPLE_FIRE
    const ubyte SP_LONG = $08            ; LONG_RANGE: shots last twice as long
    const ubyte SP_LUCK = $80            ; LUCKY_IRISH: 1 in 3 hits does nothing
    const word VEL_MAX = 8 * 16

    ; ship state
    word x, y, xvec, yvec
    ubyte phase
    bool playing
    bool exploding
    ubyte dead                       ; counts down while dead, 0 = alive (Alive())
    bool solid
    ubyte special
    ubyte bonus_mult = 1
    ubyte no_thrust                  ; NoThrust: thrusters cut out after a blast
    bool was_shooting
    word hit_xv                      ; velocity of the last shot that hit something
    word hit_yv
    ubyte lives
    uword shield_level
    ubyte auto_shield
    bool shielded                    ; shield showing this frame
    ubyte sphase
    bool thrusting
    bool was_thrusting
    bool was_shielded
    bool thrust_alt
    uword bonus
    ubyte cut_bonus
    ubyte expl_nextphase
    ubyte expl_ttl

    uword ship_slot = SHIP_SLOT_A    ; slot shown at the next push
    uword thrust_slot = THRUST_SLOT_A
    ubyte[64] span_buf               ; collision spans of the current ship frame

    ; shots
    word[MAX_SHOTS] shot_x
    word[MAX_SHOTS] shot_y
    word[MAX_SHOTS] shot_xv
    word[MAX_SHOTS] shot_yv
    ubyte[MAX_SHOTS] shot_ttl
    ubyte numshots
    ubyte shots_shown                ; shot sprites currently visible, for hiding

    sub init_sprites() {
        sprites.init(SPR_SHIELD, 0, assets.SHIELD_VRAM, sprites.SIZE_32, sprites.SIZE_32, sprites.COLORS_256, 0)
        sprites.init(SPR_SHIP, 0, SHIP_SLOT_A, sprites.SIZE_32, sprites.SIZE_32, sprites.COLORS_256, 0)
        sprites.init(SPR_THRUST, 0, THRUST_SLOT_A, sprites.SIZE_16, sprites.SIZE_16, sprites.COLORS_256, 0)
        video.sprite_hide(SPR_SHIELD)
        video.sprite_hide(SPR_SHIP)
        video.sprite_hide(SPR_THRUST)
        hide_shots(MAX_SHOTS)
    }

    sub hide_all() {
        video.sprite_hide(SPR_SHIP)
        video.sprite_hide(SPR_SHIELD)
        video.sprite_hide(SPR_THRUST)
        hide_shots(MAX_SHOTS)
        shots_shown = 0
        video.sprite_regs(SPR_ICON0)
        repeat 6
            video.sprite_off()
    }

    sub new_game() {
        playing = true
        lives = 3                    ; gStartLives
        special = 0
        void new_ship()
    }

    sub new_ship() -> bool {
        if lives == 0
            return false
        solid = true
        shield_level = INITIAL_SHIELD
        auto_shield = SAFE_TIME
        sphase = 0
        xvec = 0
        yvec = 0
        thrusting = false
        was_thrusting = false
        was_shielded = true
        phase = 0
        dead = 0
        exploding = false
        lives--
        show_ship_frame(assets.SHIP_FIRST)
        return true
    }

    sub new_wave() {
        if exploding or (dead != 0 and playing) {
            lives++
            void new_ship()
        }
        bonus = 2000                 ; INITIAL_BONUS
        bonus_mult = 1
        no_thrust = 0
        cut_bonus = BONUS_DELAY
        auto_shield = SAFE_TIME
        sphase = 0
        center()
        xvec = 0
        yvec = 0
        thrusting = false
        was_thrusting = false
        sound.halt_id(sound.THRUSTER)
        numshots = 0
    }

    sub center() {
        x = 320 * 16                 ; (SCREEN_WIDTH/2) * SCALE_FACTOR
        y = 240 * 16
    }

    sub show_ship_frame(uword gframe) {
        ; copy a 32x32 frame into the slot not on screen, then show that slot at the next push
        if ship_slot == SHIP_SLOT_A
            ship_slot = SHIP_SLOT_B
        else
            ship_slot = SHIP_SLOT_A
        video.copy_frame32(gframe, 0, ship_slot)
    }

    sub load_spans() {
        uword p = video.span_ptr(assets.SHIP_SPAN + phase)
        ubyte k
        for k in 0 to 63
            span_buf[k] = p[k]
    }

    ; ---------------------------------------------------------------- per frame

    sub update() {
        move_shots()

        ; bonus counts down while you play
        if bonus != 0 {
            if cut_bonus == 0 {
                bonus -= 10
                cut_bonus = BONUS_DELAY
            } else {
                cut_bonus--
            }
        }

        if no_thrust != 0
            no_thrust--

        if dead != 0 {
            dead--
            if dead == 0 {
                if not new_ship() {
                    dead = DEAD_DELAY
                    playing = false          ; game over
                }
            }
            return
        }

        if exploding {
            update_explosion()
            return
        }

        ; air brakes, if a prize gave them to us
        if input.down[input.K_BRAKE] and (special & SP_BRAKES) != 0 {
            xvec = brake(xvec)
            yvec = brake(yvec)
        }

        ; thrust: Accelerate(gVelocityTable[phase]) with the VEL_MAX clamp
        thrusting = input.down[input.K_THRUST]
        if thrusting and not was_thrusting
            sound.play_on(sound.THRUSTER, 1, 3, true)      ; loops on channel 3 while thrusting
        else if was_thrusting and not thrusting
            sound.halt_id(sound.THRUSTER)
        was_thrusting = thrusting
        if thrusting and no_thrust == 0 {
            xvec = clamp_vel(xvec + assets.vel_h[phase])
            yvec = clamp_vel(yvec + assets.vel_v[phase])
        }

        ; one shot per press of the fire key, or a stream of them with machine guns
        if input.down[input.K_FIRE] {
            if not was_shooting or (special & SP_GUNS) != 0 {
                make_shot(0)
                sound.play(sound.SHOT, 2)
                if (special & SP_TRIPLE) != 0 {
                    make_shot(1)
                    make_shot(-1)
                }
            }
            was_shooting = true
        } else {
            was_shooting = false
        }

        ; rotation
        ubyte old_phase = phase
        if input.down[input.K_RIGHT] {
            phase++
            if phase == assets.SHIP_FRAMES
                phase = 0
        }
        if input.down[input.K_LEFT] {
            if phase == 0
                phase = assets.SHIP_FRAMES - 1
            else
                phase--
        }
        if phase != old_phase
            show_ship_frame(assets.SHIP_FIRST + phase)

        ; shields: the automatic one after a new ship / wave, or the shield key while it has power
        shielded = false
        if auto_shield != 0 {
            auto_shield--
            shielded = true
            was_shielded = true
        } else if input.down[input.K_SHIELD] {
            if shield_level != 0 {
                if not was_shielded {
                    sound.play(sound.SHIELD_ON, 1)
                    was_shielded = true
                }
                shield_level--
                shielded = true
            } else if not sound.playing(sound.NO_SHIELD) {
                sound.play(sound.NO_SHIELD, 2)
            }
        } else {
            was_shielded = false
        }

        x = main.wrap_x(x + xvec)
        y = main.wrap_y(y + yvec)

        if thrusting {
            thrust_alt = not thrust_alt
            if thrust_slot == THRUST_SLOT_A
                thrust_slot = THRUST_SLOT_B
            else
                thrust_slot = THRUST_SLOT_A
            if thrust_alt
                video.copy_frame16(assets.THRUST2_FIRST + phase, thrust_slot)
            else
                video.copy_frame16(assets.THRUST1_FIRST + phase, thrust_slot)
        }
        load_spans()
    }

    sub brake(word v) -> word {
        if v >= AIR_BRAKES_POWER
            return v - AIR_BRAKES_POWER
        if v <= -AIR_BRAKES_POWER
            return v + AIR_BRAKES_POWER
        return 0
    }

    sub accelerate(word xa, word ya) {
        ; Object::Accelerate for the player (vortex pull, being pushed by what we hit)
        if exploding or dead != 0
            return
        xvec = clamp_vel(xvec + xa)
        yvec = clamp_vel(yvec + ya)
    }

    sub shake() {
        ; Object::Shake during a nova blast
        if dead != 0 or exploding
            return
        word s = math.rnd() as word
        if xvec < 0
            xvec = clamp_vel(xvec + s)
        else
            xvec = clamp_vel(xvec - s)
        if yvec < 0
            yvec = clamp_vel(yvec + s)
        else
            yvec = clamp_vel(yvec - s)
    }

    sub clamp_vel(word v) -> word {
        if v > VEL_MAX
            return VEL_MAX
        if v < -VEL_MAX
            return -VEL_MAX
        return v
    }

    sub update_explosion() {
        ; gShipExplosion with phasetime 2 and TTL numFrames*phasetime, then dead for DEAD_DELAY
        expl_nextphase++
        if expl_nextphase > 2 {
            expl_nextphase = 0
            phase++
            if phase >= assets.SHIPEXP_FRAMES
                phase = 0
            show_ship_frame(assets.SHIPEXP_FIRST + phase)
        }
        expl_ttl--
        if expl_ttl == 0 {
            ; BeenTimedOut()
            exploding = false
            center()
            dead = DEAD_DELAY
        }
    }

    sub damage() {
        ; BeenDamaged / BeenShot / BeenRunOver: unless shielded or lucky, the ship blows up
        if exploding or dead != 0 or shielded or auto_shield != 0
            return
        if (special & SP_LUCK) != 0 and math.randrange(LUCK_ODDS) == 0 {
            sound.play(sound.LUCKY, 4)
            return
        }
        explode()
    }

    sub explode() {
        ; Player::Explode(): two pieces of shrapnel, then the ship explosion
        obj.shrapnel_pair(x, y)
        ; we may keep the luck, but lose the other special abilities
        if (special & SP_LUCK) != 0 and math.randrange(LUCK_ODDS) == 0
            special &= ~SP_LUCK
        else
            special = 0

        sound.halt_id(sound.THRUSTER)
        sound.play(sound.SHIP_HIT, 3)
        exploding = true
        thrusting = false
        was_thrusting = false
        shielded = false
        solid = false
        phase = 0
        expl_nextphase = 0
        expl_ttl = assets.SHIPEXP_FRAMES * 2
        xvec = 0
        yvec = 0
        show_ship_frame(assets.SHIPEXP_FIRST)
    }

    ; ---------------------------------------------------------------- collisions

    sub overlaps(word l, word t, word r, word b) -> bool {
        ; does a rectangle (screen pixels) overlap the ship's hit rectangle?
        word sx = x >> 4
        word sy = y >> 4
        if r < sx + assets.SHIP_HIT_L or l > sx + assets.SHIP_HIT_R
            return false
        if b < sy + assets.SHIP_HIT_T or t > sy + assets.SHIP_HIT_B
            return false
        return true
    }

    sub span_collide(uword first, ubyte frame, word ox, word oy) -> bool {
        ; pixel-row test: for each row both sprites share, do their opaque spans overlap?
        if first == obj.NO_SPAN
            return true
        uword rec = first + frame
        word dx = ox - (x >> 4)
        word dy = oy - (y >> 4)
        uword p = video.span_ptr(rec)
        ubyte r
        for r in 0 to 31 {
            word orow = (r as word) - dy
            if orow < 0 or orow > 31
                continue
            ubyte sl = span_buf[r * 2]
            if sl == 255
                continue
            ubyte ol = p[lsb(orow) * 2]
            if ol == 255
                continue
            word oleft = (ol as word) + dx
            word oright = (p[lsb(orow) * 2 + 1] as word) + dx
            if oleft <= (span_buf[r * 2 + 1] as word) and oright >= (sl as word)
                return true
        }
        return false
    }

    ; ---------------------------------------------------------------- shots

    sub make_shot(byte offset) {
        if numshots == MAX_SHOTS
            return
        ubyte n = numshots
        ; the barrel: our phase, one either side for triple fire
        ubyte sp = phase
        if offset > 0 {
            sp++
            if sp == assets.SHIP_FRAMES
                sp = 0
        } else if offset < 0 {
            if sp == 0
                sp = assets.SHIP_FRAMES - 1
            else
                sp--
        }
        ; velocity: gVelocityTable << SHOT_SCALE_FACTOR, plus the ship's own
        shot_xv[n] = ((assets.vel_h[sp] as word) << 4) + xvec
        shot_yv[n] = ((assets.vel_v[sp] as word) << 4) + yvec
        ; start in the middle of the ship: ((SPRITES_WIDTH/2)-2) << SPRITE_PRECISION, minus one step
        shot_x[n] = x + 14 * 16 - xvec
        shot_y[n] = y + 14 * 16 - yvec
        shot_ttl[n] = SHOT_DURATION
        if (special & SP_LONG) != 0
            shot_ttl[n] = SHOT_DURATION * 2
        numshots++
    }

    sub kill_shot(ubyte n) {
        ; OBJ_KILL: move the last shot into this place
        numshots--
        shot_x[n] = shot_x[numshots]
        shot_y[n] = shot_y[numshots]
        shot_xv[n] = shot_xv[numshots]
        shot_yv[n] = shot_yv[numshots]
        shot_ttl[n] = shot_ttl[numshots]
    }

    sub move_shots() {
        ubyte n = 0
        while n < numshots {
            shot_ttl[n]--
            if shot_ttl[n] == 0 {
                kill_shot(n)
                continue
            }
            shot_x[n] = main.wrap_x(shot_x[n] + shot_xv[n])
            shot_y[n] = main.wrap_y(shot_y[n] + shot_yv[n])
            n++
        }
    }

    sub shot_hit(word l, word t, word r, word b) -> bool {
        ; ShotHit(): first shot whose 4x4 rectangle overlaps, removed when found
        if numshots == 0
            return false
        ubyte n
        for n in 0 to numshots-1 {
            word sx = shot_x[n] >> 4
            word sy = shot_y[n] >> 4
            if sx + 4 >= l and sx <= r and sy + 4 >= t and sy <= b {
                hit_xv = shot_xv[n]
                hit_yv = shot_yv[n]
                kill_shot(n)
                return true
            }
        }
        return false
    }

    ; ---------------------------------------------------------------- sprite registers

    sub hide_shots(ubyte count) {
        video.sprite_regs(SPR_SHOT0)
        repeat count
            video.sprite_off()
    }

    sub push_sprites() {
        word sx = x >> 4
        word sy = y >> 4
        bool visible = dead == 0 and playing

        if visible
            video.sprite_set(SPR_SHIP, ship_slot >> 5, sprites.COLORS_256, sx, sy, video.ATTR_32)
        else
            video.sprite_hide(SPR_SHIP)

        if visible and shielded {
            sphase ^= 1
            video.sprite_set(SPR_SHIELD, (assets.SHIELD_VRAM + (sphase as uword) * 1024) >> 5,
                             sprites.COLORS_256, sx, sy, video.ATTR_32)
        } else {
            video.sprite_hide(SPR_SHIELD)
        }

        if visible and thrusting and no_thrust == 0 {
            video.sprite_set(SPR_THRUST, thrust_slot >> 5, sprites.COLORS_256,
                             (x + assets.thrust_h[phase]) >> 4, (y + assets.thrust_v[phase]) >> 4, video.ATTR_16)
        } else {
            video.sprite_hide(SPR_THRUST)
        }

        ; shots, then hide any that went away since the last frame
        video.sprite_regs(SPR_SHOT0)
        ubyte n
        if numshots != 0 {
            for n in 0 to numshots-1
                video.sprite_write(assets.PSHOT_VRAM >> 5, sprites.COLORS_256, shot_x[n] >> 4, shot_y[n] >> 4, video.ATTR_8)
        }
        n = numshots
        while n < shots_shown {
            video.sprite_off()
            n++
        }
        shots_shown = numshots
    }

    ; ---------------------------------------------------------------- status-bar icons

    uword[4] mult_icons = [assets.ICON_MULT2_VRAM, assets.ICON_MULT3_VRAM, assets.ICON_MULT4_VRAM, assets.ICON_MULT5_VRAM]

    sub push_icons() {
        ; the bonus multiplier and the special abilities, right of the bonus (DrawStatus)
        video.sprite_regs(SPR_ICON0)
        uword m = 0
        if bonus_mult >= 2 and bonus_mult <= 5
            m = mult_icons[bonus_mult - 2]
        icon(m, 578)
        icon(when_special(SP_GUNS, assets.ICON_GUNS_VRAM), 590)
        icon(when_special(SP_BRAKES, assets.ICON_BRAKES_VRAM), 600)
        icon(when_special(SP_LUCK, assets.ICON_LUCK_VRAM), 610)
        icon(when_special(SP_TRIPLE, assets.ICON_TRIPLE_VRAM), 620)
        icon(when_special(SP_LONG, assets.ICON_LONG_VRAM), 630)
    }

    sub when_special(ubyte flag, uword vaddr) -> uword {
        if (special & flag) != 0
            return vaddr
        return 0
    }

    sub icon(uword vaddr, word ix) {
        ; one 8x8 icon sprite at the current attribute position, or hidden when vaddr is 0
        if vaddr == 0
            video.sprite_off()
        else
            video.sprite_write(vaddr >> 5, sprites.COLORS_256, ix, 472, video.ATTR_8)
    }
}
