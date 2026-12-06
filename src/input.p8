; Keyboard input through the KERNAL key handler, with a remappable key table
; (the original's eight controls, in the same order as its Controls struct).
;
; Modes:
;   MODE_GAME  game keys tracked as held/pressed and eaten; other keys pass through
;   MODE_MENU  every key-down is recorded in menu_key and eaten (menus, controls screen)
;   MODE_TEXT  everything passes through to the KERNAL keyboard buffer (name entry)

input {
    %option ignore_unused

    const ubyte K_PAUSE = 0
    const ubyte K_SHIELD = 1
    const ubyte K_THRUST = 2
    const ubyte K_BRAKE = 3
    const ubyte K_RIGHT = 4
    const ubyte K_LEFT = 5
    const ubyte K_FIRE = 6
    const ubyte K_QUIT = 7
    const ubyte NUM_KEYS = 8

    const ubyte MODE_GAME = 0
    const ubyte MODE_MENU = 1
    const ubyte MODE_TEXT = 2

    ; X16 keynum codes (x16-rom inc/keycode.inc)
    const ubyte KEY_1 = 2
    const ubyte KEY_8 = 9
    const ubyte KEY_0 = 11
    const ubyte KEY_Q = 17
    const ubyte KEY_Y = 22
    const ubyte KEY_P = 26
    const ubyte KEY_A = 31
    const ubyte KEY_D = 33
    const ubyte KEY_ENTER = 43
    const ubyte KEY_Z = 46
    const ubyte KEY_C = 48
    const ubyte KEY_N = 51
    const ubyte KEY_ESC = 110
    const ubyte KEY_KP0 = 99
    const ubyte KEY_KP8 = 96
    const ubyte KEY_KP_ENTER = 108

    ; keypad 1-8 keynums, in order
    ubyte[8] keypad_digits = [93, 98, 103, 92, 97, 102, 91, 96]

    sub level_of(ubyte k) -> ubyte {
        ; 0-8 from the top row or the keypad, 255 if the key is not one of those
        if k == KEY_0 or k == KEY_KP0
            return 0
        ubyte d = digit_of(k)
        if d != 0
            return d
        return 255
    }

    sub digit_of(ubyte k) -> ubyte {
        ; 1-8 from either the top row or the keypad, 0 if neither
        if k >= KEY_1 and k <= KEY_8
            return k - KEY_1 + 1
        ubyte d
        for d in 0 to 7 {
            if keypad_digits[d] == k
                return d + 1
        }
        return 0
    }

    ; defaults: P, Space, Up, Down, Right, Left, Tab, Esc
    ubyte[NUM_KEYS] default_keys = [26, 61, 83, 84, 89, 79, 16, 110]
    ubyte[NUM_KEYS] keymap = [26, 61, 83, 84, 89, 79, 16, 110]
    bool[NUM_KEYS] down
    bool[NUM_KEYS] joy_down     ; the same controls from SNES-style pads 1-4
    bool joy_start              ; Start was down at the last poll (menus)
    bool joy_button             ; a face button was down at the last poll (menus)
    bool[NUM_KEYS] pressed      ; set on key-down, cleared by the game when it consumes the press
    bool enter_pressed
    ubyte mode
    ubyte menu_key              ; last key-down in MODE_MENU, 0 = none

    uword old_handler
    ubyte keytmp                ; scratch for the assembly key handler

    ; settings file: 'M','C', the 8 keys, sound volume
    ubyte[11] cfg

    sub install() {
        clear()
        mode = MODE_GAME
        sys.set_irqd()
        old_handler = cx16.KEYHDL
        cx16.KEYHDL = &handler
        sys.clear_irqd()
    }

    sub remove() {
        sys.set_irqd()
        cx16.KEYHDL = old_handler
        sys.clear_irqd()
    }

    sub set_mode(ubyte m) {
        sys.set_irqd()
        mode = m
        menu_key = 0
        sys.clear_irqd()
        clear()
        if m == MODE_TEXT {
            ; drop anything already queued
            repeat {
                if cbm.GETIN2() == 0
                    break
            }
        }
    }

    sub clear() {
        ubyte k
        for k in 0 to NUM_KEYS-1 {
            down[k] = false
            pressed[k] = false
            joy_down[k] = false
        }
        enter_pressed = false
        menu_key = 0
    }

    sub held(ubyte k) -> bool {
        ; a control held on the keyboard or on a gamepad
        return down[k] or joy_down[k]
    }

    ; ---------------------------------------------------------------- gamepads

    sub read_pads() -> uword {
        ; buttons of pads 1-4 together, 1 = pressed (not the keyboard joystick, pad 0)
        ; low byte: B Y Select Start Up Down Left Right, high byte: A X L R
        uword all = $ffff
        ubyte n
        for n in 1 to 4
            all &= pad_state(n)
        return ~all
    }

    asmsub pad_state(ubyte pad @A) -> uword @AY {
        ; KERNAL joystick_get: buttons 0 = pressed, $ffff when no pad is plugged in
        %asm {{
            jsr  cx16.joystick_get
            cpy  #0
            beq  +
            lda  #$ff
            ldx  #$ff
+           phx
            ply
            rts
        }}
    }

    sub poll_joystick() {
        ; once per game frame: the pads drive the same controls as the keys (controls.cpp:
        ; stick turns and thrusts, button 1 fires, button 2 shields)
        uword j = read_pads()
        ubyte lo = lsb(j)
        ubyte hi = msb(j)
        joy_set(K_RIGHT, (lo & %00000001) != 0)
        joy_set(K_LEFT, (lo & %00000010) != 0)
        joy_set(K_BRAKE, (lo & %00000100) != 0)
        joy_set(K_THRUST, (lo & %00001000) != 0)
        joy_set(K_PAUSE, (lo & %00010000) != 0)
        joy_set(K_FIRE, (lo & %11000000) != 0)            ; B or Y
        joy_set(K_SHIELD, (hi & %11000000) != 0)          ; A or X
    }

    sub joy_set(ubyte k, bool now) {
        if now and not joy_down[k]
            pressed[k] = true
        joy_down[k] = now
    }

    sub menu_pad_key() -> ubyte {
        ; in menus Start, B or A act as Enter (play, next About page); 0 = nothing new
        uword j = read_pads()
        bool start = (lsb(j) & %00010000) != 0
        bool button = (lsb(j) & %10000000) != 0 or (msb(j) & %10000000) != 0
        ubyte k = 0
        if (start and not joy_start) or (button and not joy_button)
            k = KEY_ENTER
        joy_start = start
        joy_button = button
        return k
    }

    sub take(ubyte k) -> bool {
        ; true once per key press
        if pressed[k] {
            pressed[k] = false
            return true
        }
        return false
    }

    sub take_menu_key() -> ubyte {
        ubyte k = menu_key
        menu_key = 0
        return k
    }

    ; ---------------------------------------------------------------- settings file

    sub load_config() {
        if diskio.load_raw("maelstrom.cfg", &cfg) == 0
            return
        if cfg[0] != $4d or cfg[1] != $43
            return
        ubyte k
        for k in 0 to NUM_KEYS-1 {
            if cfg[2 + k] != 0 and cfg[2 + k] < 128
                keymap[k] = cfg[2 + k]
        }
        if cfg[10] <= 8
            sound.volume = cfg[10]
    }

    sub save_config() {
        cfg[0] = $4d
        cfg[1] = $43
        ubyte k
        for k in 0 to NUM_KEYS-1
            cfg[2 + k] = keymap[k]
        cfg[10] = sound.volume
        diskio.delete("maelstrom.cfg")
        void diskio.save_raw("maelstrom.cfg", &cfg, 11)
    }

    ; ---------------------------------------------------------------- the handler

    asmsub handler(ubyte keynum @A) -> ubyte @A {
        ; called from the KERNAL keyboard interrupt with the keynum in A (bit 7 set = released).
        ; Written in assembly so it can't disturb the compiler's zero-page scratch registers
        ; while the main program is running. Returns 0 to eat a key, else the keynum.
        %asm {{
            phx
            sta  p8v_keytmp
            lda  p8v_mode
            beq  _game
            cmp  #1
            bne  _pass              ; MODE_TEXT: everything goes to the keyboard buffer
            lda  p8v_keytmp         ; MODE_MENU: remember key-downs, eat everything
            bmi  _eat
            sta  p8v_menu_key
_eat        plx
            lda  #0
            rts
_pass       plx
            lda  p8v_keytmp
            rts

_game       lda  p8v_keytmp
            and  #$7f
            cmp  #43                ; Enter
            bne  +
            lda  p8v_keytmp
            bmi  +
            lda  #1
            sta  p8v_enter_pressed
+           lda  p8v_keytmp
            and  #$7f
            ldx  #7
-           cmp  p8v_keymap,x
            beq  _found
            dex
            bpl  -
            plx
            lda  p8v_keytmp         ; not a game key: pass it on
            rts
_found      lda  p8v_keytmp
            bmi  _up
            lda  p8v_down,x
            bne  +
            lda  #1
            sta  p8v_pressed,x      ; new press
+           lda  #1
            sta  p8v_down,x
            plx
            lda  #0
            rts
_up         stz  p8v_down,x
            plx
            lda  #0
            rts
        }}
    }
}
