; MUNCH - EAT ALL THE DOTS IN THE MAZE,
; FOUR SPOOKS ARE AFTER YOU
; FOR THE VIDEO CHIP TMS9918A AND THE
; SOUND CHIP AY-3-8910

        ORG 0
        FCC "TX"
        FDB PEND,START,$0900
        INCLUDE VDP
        INCLUDE AY

; DIRECTIONS: 0 UP, 1 LEFT, 2 DOWN, 3 RIGHT
MAPP    EQU 16           ; ADDRESSES
SPRP    EQU 18
WALP    EQU 20
WANT    EQU 22           ; WHERE THE KEYS POINT
STEPS   EQU 23
LEFT    EQU 24           ; DOTS IN THE MAZE
EATEN   EQU 25
LIVES   EQU 26
STAGE   EQU 27
SCORE   EQU 28           ; DECIMAL FROM HERE
HIGH    EQU 31
LEVEL   EQU 34
EXTRA   EQU 35           ; THE NEW LIFE WAS GIVEN
FEAR    EQU 36           ; TIME THE SPOOKS ARE AFRAID
COMBO   EQU 38
PHASE   EQU 39
PHTIME  EQU 40
CHASE   EQU 42           ; 0: THEY GO TO THEIR CORNERS
FRUIT   EQU 43           ; TIME UNTIL IT DISAPPEARS
PSPEED  EQU 45           ; 1/128 PIXEL PER PICTURE
GSPEED  EQU 46
TX      EQU 47           ; TARGET OF A SPOOK
TY      EQU 48
BEST    EQU 49
PICK    EQU 51
TRY     EQU 52
PLACE   EQU 53
CNT     EQU 55
TILEN   EQU 56           ; DIFFERENT PIECES OF WALL
QUAD    EQU 57
FLAG    EQU 58           ; 1 CAUGHT, 2 MAZE EMPTY
PTIME   EQU 59           ; POINTS SHOWN ON THE SPOT
PSHAPE  EQU 60
PXY     EQU 61
ROT     EQU 63
FACE    EQU 64           ; SHAPE OF THE HERO, 255 NONE
HX      EQU 65           ; PLACE OF THE HERO IN TILES
HY      EQU 66
TURN    EQU 67           ; HOW FAR HE HAS TURNED
HERO    EQU $80
SPOOKS  EQU $90
SPEND   EQU $D0
MAP     EQU $0120        ; 22 ROWS OF 32
LIST    EQU $0400        ; SPRITES
WALLS   EQU $0420

; HERO AND SPOOKS
A_X     EQU 0
A_Y     EQU 1
A_DIR   EQU 2
A_MODE  EQU 3            ; 0 IN, 1 COMING OUT, 2 OUT, 3 EYES, 4 GOING IN
A_WAIT  EQU 4
A_COL   EQU 5
A_HX    EQU 6            ; ITS CORNER
A_HY    EQU 7
A_ACC   EQU 8
A_NUM   EQU 9
A_FEAR  EQU 10

START   LEAX MAP,U
        STX <MAPP
        LEAX LIST,U
        STX <SPRP
        LEAX WALLS,U
        STX <WALP
        LEAX INFO,PCR
        JSR PUTS
        LEAX SHADES,PCR
        LBSR VSTART
        LEAX PATS,PCR
        LDU #VPAT
        LDY #COLS-PATS
        LBSR TILES
        LEAX COLS,PCR
        LDU #VCOL
        LDY #COLS-PATS
        LBSR TILES
        LEAX SHAPES,PCR
        LDU #VSPAT
        LDY #SHEND-SHAPES
        JSR VWRITE

; ---- TITLE ----
TITLE   LBSR HUSH
        LDD #$8201       ; PICTURE OFF
        JSR VREG
        LBSR NOSPR
        LBSR CLEAR
        LEAX LOGO,PCR
        LDU #VNAM+34
        LDB #5
        STB <CNT
TI1     PSHS U
TI2     LDB ,X+
TI3     LDA #4
        LSLB
        BCS TI4
        LDA #32
TI4     LBSR PUTAT
        TSTB
        BNE TI3
        LDU ,S
        LEAU 32,U
        STU ,S
        LDB ,X
        CMPB #1          ; END OF A LETTER
        BNE TI2
        LEAX 1,X
        PULS U
        LEAU -154,U
        DEC <CNT
        BNE TI1
        LDU #VNAM+261
        LDD #$1609
        LBSR BOX
        LEAX NAMES,PCR
        LDU #VNAM+299
TI5     LBSR PRINT
TI6     TST ,X+
        BNE TI6
        LEAU 64,U
        TST ,X
        BNE TI5
        LEAX M_KEYS,PCR
        LDU #VNAM+642
        LBSR PRINT
        LEAX M_SPACE,PCR
        LDU #VNAM+710
        LBSR PRINT
        LBSR NEWLIF      ; THEY STAND BESIDE THEIR NAMES
        LDD #$4440
        LBSR SPOOKU
TI7     STD ,U
        LDA #3
        STA A_DIR,U
        DECA
        STA A_MODE,U
        LDA #$44
        ADDB #16
        LEAU 16,U
        CMPB #$80
        BNE TI7
        LDA #$FF
        STA <FACE
        LDD #$E201       ; PICTURE ON
        JSR VREG
TI8     LBSR SPRITE
        LBSR FRAME
        LBSR SHOWSP
        BSR QUIT
        LDA <HIT
        ANDA #16
        BEQ TI8
        BRA GAME

QUIT    LDA <LETTER
        CMPA #'Q
        BNE QU1
        CLRB
        JMP EXIT
QU1     RTS

; ---- PLAY ----
GAME    CLR <SCORE
        CLR <SCORE+1
        CLR <SCORE+2
        CLR <STAGE
        CLR <EXTRA
        LDA #1
        STA <LEVEL
        LDA #3
        STA <LIVES
GAME1   LBSR HUSH
        LDD #$8201
        JSR VREG
        LBSR NOSPR
        LBSR CLEAR
        LBSR BUILD
        LBSR PANEL
        LBSR NEWLIF
        LBSR SPRITE
        LBSR SHOWSP
        LDD #$E201
        JSR VREG
GAME2   LEAX M_READY,PCR
        LBSR SIGN
        LEAX T_START,PCR
        LDA <STAGE
        ORA <EATEN
        BEQ GA1
        LEAX T_AGAIN,PCR
GA1     LBSR TUNE
GA2     LBSR FRAME
        LBSR SHOWSP
        LBSR SPRITE
        BSR QUIT
        LDX <VOICES      ; THE TUNE IS PLAYING
        BNE GA2
        LBSR UNSIGN
        LEAX T_HUNT,PCR
        LBSR TUNE

LOOP    LBSR FRAME
        LBSR SHOWSP
        BSR QUIT
        CMPA #'P
        BNE LO1
        LBSR PAUSE
LO1     LBSR STEER
        CLR <FLAG
        LBSR RUN         ; TWO HALF STEPS
        LBSR RUN
        LBSR TIMERS
        LBSR SPRITE
        LDA <FLAG
        BEQ LOOP
        CMPA #2
        BEQ DONE
        LBSR DIE
        LBSR PANEL
        LDA <LIVES
        BEQ OVER
        LBSR NEWLIF
        BRA GAME2

OVER    LEAX M_OVER,PCR
        LBSR SIGN
        LEAX T_OVER,PCR
        LBSR TUNE
        LDA #180
        STA <CNT
OV1     LBSR FRAME
        LBSR QUITL
        LDA <HIT
        ANDA #16
        BNE OV2
        DEC <CNT
        BNE OV1
OV2     LBRA TITLE
QUITL   LBRA QUIT

; ALL EATEN: THE WALLS FLASH
DONE    LBSR NOSPR
        LEAX T_DONE,PCR
        LBSR TUNE
        LDB #8
DO1     PSHS B
        LDA #$F1
        BITB #1
        BEQ DO2
        LBSR WCOLOR
DO2     LBSR PAINT
        LDB #12
DO3     LBSR FRAME
        DECB
        BNE DO3
        PULS B
        DECB
        BNE DO1
        INC <STAGE
        LDA <LEVEL
        ADDA #1
        DAA
        STA <LEVEL
        CLR <EATEN
        LBRA GAME1

PAUSE   LEAX M_PAUSE,PCR
        BSR SIGN
        INC <HOLD
PA1     LBSR FRAME
        BSR QUITL
        CMPA #'P
        BNE PA1
        CLR <HOLD

; WRITE BELOW THE HOUSE, AND CLEAR IT
UNSIGN  LEAX M_NONE,PCR
SIGN    LDU #VNAM+423
        LBRA PRINT

; THE HERO IS CAUGHT: HE TURNS AND BURSTS
DIE     LBSR HUSH
        LEAX S_DIE,PCR
        STX <SNDP
        CLR <FRUIT
        CLR <FRUIT+1
        CLR <PTIME
        LDB #25
        BSR WAITB
        LBSR SPOOKU      ; SPOOKS GO
DI1     LDA #200
        STA A_Y,U
        LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE DI1
        CLR <TURN
DI3     LDA <TURN
        ANDA #3
        ADDA #5
        STA <FACE
        LDB #4
        BSR WAITB
        INC <TURN
        LDA <TURN
        CMPA #14
        BNE DI3
        LDD #$1F08
        STA <FACE
        BSR WAITB
        LDD #$2008
        STA <FACE
        BSR WAITB
        LDD #$FF30
        STA <FACE
        DEC <LIVES
WAITB   LBSR SPRITE
        LBSR FRAME
        LBSR SHOWSP
        DECB
        BNE WAITB
        RTS

; KEYS: THE NEWEST ONE COUNTS
STEER   LEAX KBITS,PCR
        LDA <HIT
        ANDA #15
        BNE ST1
        LDB <WANT
        LDA B,X
        BITA <KEYNOW
        BNE ST3
        LDA <KEYNOW
        ANDA #15
        BEQ ST3
ST1     CLRB
ST2     BITA ,X+
        BNE ST4
        INCB
        BRA ST2
ST4     STB <WANT
ST3     RTS
KBITS   FCB 1,4,2,8

; > U=FIRST SPOOK
SPOOKU  PSHS D
        TFR DP,A
        LDB #SPOOKS
        TFR D,U
        PULS D,PC

; HALF A STEP FOR ALL
RUN     BSR HEROST
        LDA <HERO+A_X    ; HIS TILE
        ADDA #4
        LSRA
        LSRA
        LSRA
        STA <HX
        LDA <HERO+A_Y
        ADDA #4
        LSRA
        LSRA
        LSRA
        STA <HY
        BSR SPOOKU
RU1     LBSR SPSTEP
        LBSR TOUCH
        LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE RU1
        RTS

HEROST  TFR DP,A
        LDB #HERO
        TFR D,U
        LDA A_ACC,U
        ADDA <PSPEED
        STA A_ACC,U
        BCC HE9
        LDA <WANT        ; BACK IS ALWAYS POSSIBLE
        EORA A_DIR,U
        CMPA #2
        BNE HE1
        LDA <WANT
        STA A_DIR,U
HE1     LDA A_X,U
        ORA A_Y,U
        ANDA #7
        BNE HE5
        LBSR WHERE
        LDA ,X
        BEQ HE3
        CMPA #3
        BHS HE3
        BSR EAT
HE3     LDB <WANT
        BSR WAY
        BCS HE4
        STB A_DIR,U
HE4     LDB A_DIR,U
        BSR WAY
        BCS HE9
HE5     INC <STEPS

; ONE PIXEL ON. THE TUNNEL JOINS LEFT AND RIGHT.
MOVE    LDB #1
        LDA A_DIR,U
        BITA #2
        BNE MO1
        NEGB
MO1     BITA #1
        BNE MO2
        ADDB A_Y,U
        STB A_Y,U
        RTS
MO2     ADDB A_X,U
        CMPB #177
        BNE MO3
        CLRB
MO3     CMPB #255
        BNE MO4
        LDB #176
MO4     STB A_X,U
HE9     RTS

; > X=PLACE OF U ON THE MAP
WHERE   LDA A_Y,U
        LDB #4
        MUL
        ADDD <MAPP
        TFR D,X
        LDB A_X,U
        LSRB
        LSRB
        LSRB
        ABX
        RTS

; IS THERE A WAY FROM X IN DIRECTION B? CARRY: NO
WAY     LEAY OFFS,PCR
        LDA B,Y
        LDA A,X
        BMI OP1
        CMPA #3          ; THE DOOR IS FOR SPOOKS
        BEQ OP1
        ANDCC #$FE
        RTS
OP1     ORCC #1
        RTS
OFFS    FCB -32,-1,32,1

; A DOT AT X, A=2: A BIG ONE
EAT     CLR ,X
        PSHS A,X,U
        TFR X,D          ; ON THE SCREEN AS WELL
        SUBD <MAPP
        ADDD #VNAM+32
        TFR D,U
        CLRA
        LBSR PUTAT
        LEAX S_DOT1,PCR
        LDA <EATEN
        LSRA
        BCS EA1
        LEAX S_DOT2,PCR
EA1     LDD <SNDP
        BNE EA2          ; NOT DURING ANOTHER SOUND
        STX <SNDP
EA2     LDD #$0010
        LBSR POINTS
        LDA ,S
        CMPA #2
        BNE EA5
        LDD #$0040
        LBSR POINTS
        LEAX TIMES,PCR   ; NOW THEY ARE AFRAID
        LDB <STAGE
        CMPB #7
        BLS EA3
        LDB #7
EA3     LSLB
        LDD B,X
        STD <FEAR
        LEAX T_FEAR,PCR
        LBSR TUNE
        CLR <COMBO
        LBSR SPOOKU
EA4     LDA A_MODE,U
        CMPA #3
        BHS EA6
        LDA #1
        STA A_FEAR,U
        BSR BACK
EA6     LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE EA4
EA5     INC <EATEN
        LDA <EATEN
        CMPA #60
        BEQ EA7
        CMPA #130
        BNE EA8
EA7     LDD #560         ; A FRUIT FOR 9 SECONDS
        STD <FRUIT
EA8     DEC <LEFT
        BNE EA9
        LDA #2
        STA <FLAG
EA9     PULS A,X,U,PC

; A SPOOK OUTSIDE TURNS ROUND
BACK    LDA A_MODE,U
        CMPA #2
        BNE BA1
        LDA A_DIR,U
        EORA #2
        STA A_DIR,U
BA1     RTS

; ---- SPOOKS ----
SPSTEP  LDA #70
        LDB A_MODE,U
        CMPB #2
        BLO SS3
        BEQ SS1
        LDA #250         ; EYES ARE FAST
        BRA SS3
SS1     TST A_FEAR,U
        BNE SS3
        LDB A_Y,U        ; THE TUNNEL IS SLOW
        CMPB #80
        BNE SS2
        LDB A_X,U
        SUBB #40
        CMPB #96
        BHI SS3
SS2     LDA <GSPEED
        LDB A_NUM,U
        BNE SS3
        LDB <LEFT        ; THE FIRST GETS ANGRY
        CMPB #40
        BHI SS3
        ADDA #10
SS3     ADDA A_ACC,U
        STA A_ACC,U
        BCC SS9
        LDB A_MODE,U
        BEQ SS9
        DECB
        BEQ COMOUT
        DECB
        BEQ ROAM
        DECB
        BEQ EYES
        INC A_Y,U        ; EYES IN THE DOOR
        LDA A_Y,U
        CMPA #80
        BNE SS9
        LDA #1
        STA A_MODE,U
SS9     RTS

COMOUT  LDA A_X,U
        CMPA #88
        BEQ CO1
        LDB #3
        BLO CO2
        LDB #1
        BRA CO2
CO1     CLRB
CO2     STB A_DIR,U
        LBSR MOVE
        LDA A_Y,U
        CMPA #64
        BNE SS9
        LDA #2
        STA A_MODE,U
        LDA #1
        STA A_DIR,U
        RTS

EYES    LDD A_X,U
        CMPD #$5840      ; ABOVE THE DOOR
        BNE EY1
        LDA #4
        STA A_MODE,U
        LDA #2
        STA A_DIR,U
        RTS
EY1     LDD #$0B08
        STD <TX
        BRA RO1

ROAM    LDA A_X,U
        ORA A_Y,U
        ANDA #7
        BNE RO2
        BSR AIM
RO1     LDA A_X,U
        ORA A_Y,U
        ANDA #7
        BNE RO2
        BSR DECIDE
RO2     LBRA MOVE

; WHERE DOES IT WANT TO GO? > TX,TY
AIM     LDD A_HX,U
        STD <TX
        TST <CHASE
        BEQ AI9
        LDB A_NUM,U
        BEQ AI4          ; 0: TO THE HERO
        DECB
        BEQ AI1
        DECB
        BEQ AI2
        LDA A_X,U        ; 3: ONLY FROM FAR AWAY
        LSRA
        LSRA
        LSRA
        SUBA <HX
        BPL AI5
        NEGA
AI5     PSHS A
        LDA A_Y,U
        LSRA
        LSRA
        LSRA
        SUBA <HY
        BPL AI6
        NEGA
AI6     ADDA ,S+
        CMPA #9
        BLO AI9
AI4     LDD <HX
        STD <TX
AI9     RTS
AI1     LEAX DELTAS,PCR  ; 1: IN FRONT OF HIM
        LDB <HERO+A_DIR
        LSLB
        ABX
        LDD ,X
        LSLA
        LSLA
        ADDA <HX
        STA <TX
        LSLB
        LSLB
        ADDB <HY
        STB <TY
        RTS
AI2     LDA <SPOOKS+A_X  ; 2: OPPOSITE THE FIRST
        LSRA
        LSRA
        LSRA
        NEGA
        ADDA <HX
        ADDA <HX
        STA <TX
        LDA <SPOOKS+A_Y
        LSRA
        LSRA
        LSRA
        NEGA
        ADDA <HY
        ADDA <HY
        STA <TY
        RTS
DELTAS  FCB 0,-1,-1,0,0,1,1,0

; TAKE THE WAY THAT LEADS NEAREST TO THE TARGET,
; BUT NEVER BACK. IN FEAR ANY WAY WILL DO.
DECIDE  LBSR WHERE
        STX <PLACE
        LDA A_DIR,U
        EORA #2
        STA <PICK
        LDD #$FFFF
        STD <BEST
        CLR <TRY
DE1     LDB <TRY
        LDA A_DIR,U
        EORA #2
        CMPA <TRY
        BEQ DE8
        LDX <PLACE
        LBSR WAY
        BCS DE8
        TST A_FEAR,U
        BEQ DE2
        LBSR RANDOM
        CLRB
        BRA DE6
DE2     LEAY DELTAS,PCR
        LSLB
        LEAY B,Y
        LDA A_X,U
        LSRA
        LSRA
        LSRA
        ADDA ,Y
        SUBA <TX
        BPL DE3
        NEGA
DE3     TFR A,B
        MUL
        PSHS D
        LDA A_Y,U
        LSRA
        LSRA
        LSRA
        ADDA 1,Y
        SUBA <TY
        BPL DE4
        NEGA
DE4     TFR A,B
        MUL
        ADDD ,S++
DE6     CMPD <BEST
        BHS DE8
        STD <BEST
        LDA <TRY
        STA <PICK
DE8     INC <TRY
        LDA <TRY
        CMPA #4
        BNE DE1
        LDA <PICK
        STA A_DIR,U
        RTS

; DOES SPOOK U MEET THE HERO?
TOUCH   LDA A_MODE,U
        CMPA #2
        BNE TO9
        LDA A_X,U
        SUBA <HERO+A_X
        ADDA #6
        CMPA #12
        BHI TO9
        LDA A_Y,U
        SUBA <HERO+A_Y
        ADDA #6
        CMPA #12
        BHI TO9
        TST A_FEAR,U
        BNE TO1
        LDA #1
        STA <FLAG
TO9     RTS
TO1     LDA #3           ; IT IS EATEN, ITS EYES GO HOME
        STA A_MODE,U
        CLR A_FEAR,U
        LDD A_X,U
        STD <PXY
        LDA #45
        STA <PTIME
        LDB <COMBO
        TFR B,A
        ADDA #27
        STA <PSHAPE
        INC <COMBO
        LSLB
        LEAX WORTH,PCR
        LDD B,X
        LBSR POINTS
        LEAX S_SPOOK,PCR
        STX <SNDP
        RTS

; ---- TIME ----
TIMERS  LDD <FEAR
        BEQ TM3
        SUBD #1
        STD <FEAR
        BNE TM5
        LBSR SPOOKU      ; BRAVE AGAIN
TM1     CLR A_FEAR,U
        LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE TM1
        LEAX T_HUNT,PCR
        LBSR TUNE
        BRA TM5
TM3     LDD <PHTIME      ; HUNT AND REST TAKE TURNS
        BEQ TM5
        SUBD #1
        STD <PHTIME
        BNE TM5
        INC <PHASE
        COM <CHASE
        LEAX PHASES,PCR
        LDB <PHASE
        LSLB
        LDD B,X
        STD <PHTIME
        LBSR SPOOKU
TM4     LBSR BACK
        LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE TM4
TM5     LDA <FRAMES
        ANDA #3
        BNE TM8
        LBSR SPOOKU      ; WHO MAY COME OUT?
TM6     LDA A_MODE,U
        BNE TM7
        DEC A_WAIT,U
        BNE TM7
        INC A_MODE,U
TM7     LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE TM6
TM8     LDA <PTIME
        BEQ TM9
        DEC <PTIME
TM9     LDD <FRUIT
        BEQ TM11
        SUBD #1
        STD <FRUIT
        LDA <HERO+A_Y
        CMPA #96
        BNE TM11
        LDA <HERO+A_X
        SUBA #82
        CMPA #12
        BHI TM11
        LDD #0
        STD <FRUIT
        BSR KIND
        LEAX PRICES,PCR
        LSLB
        LDD B,X
        LBSR POINTS
        LEAX S_FRUIT,PCR
        STX <SNDP
TM11    LDA <FRAMES      ; THE BIG DOTS BLINK
        ANDA #15
        BNE TM13
        LDA <FRAMES
        ANDA #16
        BEQ TM12
        LDA #$B1
        BRA TM14
TM12    LDA #$11
TM14    LDX #VCOL+16
        LDY #8
        JSR VFILL
        LDX #VCOL+$1010
        JSR VFILL
TM13    RTS

; > B=FRUIT OF THIS LEVEL, 0-3
KIND    LDB <STAGE
        CMPB #3
        BLS KI1
        LDB #3
KI1     RTS

; ADD D TO THE SCORE
POINTS  PSHS D,X,U
        TFR DP,A
        LDB #SCORE
        TFR D,X
        LDD ,S
        LBSR ADDBCD
        LDD <SCORE
        CMPD <HIGH
        BLO PO2
        BHI PO1
        LDA <SCORE+2
        CMPA <HIGH+2
        BLO PO2
PO1     LDD <SCORE
        STD <HIGH
        LDA <SCORE+2
        STA <HIGH+2
PO2     LDA <SCORE       ; A LIFE FOR 10000
        BEQ PO3
        LDA <EXTRA
        BNE PO3
        INC <EXTRA
        INC <LIVES
        LEAX S_LIFE,PCR
        STX <SNDP
        BSR PANEL
PO3     BSR NUMS
        PULS D,X,U,PC

NUMS    TFR DP,A
        LDB #SCORE
        TFR D,X
        LDB #3
        LDU #VNAM+89
        LBSR NUMBER
        LEAX 3,X
        LDU #VNAM+217
        LBRA NUMBER

; ---- PICTURE ----
PANEL   LEAX BOXES,PCR
PN1     LDU ,X++
        BEQ PN2
        LDD #$0904
        LBSR BOX
        LEAU 34,U
        LBSR PRINT
PN3     TST ,X+
        BNE PN3
        BRA PN1
PN2     BSR NUMS
        LEAX 3,X
        LDU #VNAM+347
        LDB #1
        LBSR NUMBER
        LDB <LIVES       ; ONE OF THEM IS PLAYING
        LDU #VNAM+473
PN4     DECB
        BLE PN5
        LDA #5
        LBSR PUTAT
        BRA PN4
PN5     RTS

CLEAR   LDX #VNAM
        LDY #768
        LDA #32
        JMP VFILL

NOSPR   LDX #VSPR
        LDY #1
        LDA #208
        JMP VFILL

; HERO AND SPOOKS TO THEIR PLACES
NEWLIF  TFR DP,A
        LDB #HERO
        TFR D,U
        LEAX CAST,PCR
NL1     LDB #8
NL2     LDA ,X+
        STA ,U+
        DECB
        BNE NL2
        CLR ,U+
        LDA ,X+
        STA ,U+
        CLR ,U
        LEAU 6,U
        TFR U,D
        CMPB #SPEND
        BNE NL1
        LDD #0
        STD <FEAR
        STD <FRUIT
        STA <PHASE
        STA <CHASE
        STA <PTIME
        STA <COMBO
        STA <STEPS
        STA <FACE
        LDA #1
        STA <WANT
        LDD #420
        STD <PHTIME
        LDA <STAGE       ; FASTER EACH TIME
        CMPA #9
        BLS NL3
        LDA #9
NL3     PSHS A
        LSLA
        ADDA ,S
        ADDA #122
        STA <PSPEED
        PULS A
        LSLA
        LSLA
        ADDA #106
        STA <GSPEED
        RTS

; THE SPRITES IN MEMORY > VIDEO CHIP
SHOWSP  LDX <SPRP
        LDU #VSPR
        LDY #25
        JMP VWRITE

; LIST OF THE SPRITES. ONLY FOUR FIT INTO A LINE,
; SO ALL BUT THE HERO CHANGE THEIR ORDER.
SPRITE  PSHS D,X
        LDY <SPRP
        LDA #208         ; END
        STA 24,Y
        LDA <FACE
        BMI SP2          ; NOT THERE
        BNE SP1
        LDA <STEPS       ; MOUTH: 0, 24, 50, 24 DEGREES
        LSRA
        ANDA #3
        BEQ SP1
        CMPA #2
        BEQ SP1A
        LDA #1
        BRA SP1B
SP1A    LDA #5
SP1B    ADDA <HERO+A_DIR
SP1     LDB #11
        LDX <HERO
        LBSR ENTRY
        BRA SP3
SP2     LDA #200
        STA ,Y
SP3     LDA <ROT
        INCA
        CMPA #5
        BLO SP4
        CLRA
SP4     STA <ROT
        STA <CNT
        LBSR SPOOKU
SP5     BSR SLOT
        LDA A_MODE,U
        CMPA #3
        BLO SP6
        LDA #19          ; EYES
        ADDA A_DIR,U
        LDB #15
        BRA SP9
SP6     TST A_FEAR,U
        BEQ SP7
        LDB #5
        LDX <FEAR
        CMPX #120
        BHI SP6A
        LDA <FRAMES      ; SOON IT IS OVER
        BITA #8
        BEQ SP6A
        LDB #15
SP6A    LDA <FRAMES
        LSRA
        LSRA
        LSRA
        ANDA #1
        ADDA #17
        BRA SP9
SP7     LDA <FRAMES
        LSRA
        LSRA
        LSRA
        ANDA #1
        ADDA A_DIR,U
        ADDA A_DIR,U
        ADDA #9
        LDB A_COL,U
SP9     LDX ,U
        BSR ENTRY
        LEAU 16,U
        TFR U,D
        CMPB #SPEND
        BNE SP5
        BSR SLOT         ; POINTS OR FRUIT
        LDA #200
        STA ,Y
        LDA <PTIME
        BEQ SP10
        LDA <PSHAPE
        LDB #15
        LDX <PXY
        BSR ENTRY
        BRA SP11
SP10    LDX <FRUIT
        BEQ SP11
        LBSR KIND
        LEAX TINTS,PCR
        LDA B,X
        PSHS A
        TFR B,A
        ADDA #23
        PULS B
        LDX #$5860
        BSR ENTRY
SP11    PULS D,X,PC

; > Y=NEXT PLACE IN THE LIST
SLOT    LDA <CNT
        INCA
        LSLA
        LSLA
        LDY <SPRP
        LEAY A,Y
        LDA <CNT
        INCA
        CMPA #5
        BLO SL1
        CLRA
SL1     STA <CNT
        RTS

; SPRITE AT Y: SHAPE A, COLOUR B, X=PLACE IN THE MAZE
ENTRY   LSLA
        LSLA
        STA 2,Y
        PSHS B
        TFR X,D
        ADDB #3
        STB ,Y
        LDB ,S+
        SUBA #4
        BCC EN1
        ADDA #32         ; LEFT OF THE SCREEN
        ORB #$80
EN1     STA 1,Y
        STB 3,Y
        RTS

; ---- MAZE ----
; THE RIGHT HALF MIRRORS THE LEFT ONE
BUILD   LDX <MAPP
        LEAX -32,X
        LDY #768
        LDA #32
BU1     STA ,X+
        LEAY -1,Y
        BNE BU1
        CLR <LEFT
        CLR <EATEN
        LEAX HALF,PCR
        LDU <MAPP
        LDB #22
        STB <CNT
BU2     CLRB
BU3     LDA ,X+
        CMPA #'#
        BNE BU4
        LDA #128
        BRA BU7
BU4     CMPA #'-
        BNE BU5
        LDA #3
        BRA BU7
BU5     ANDA #15         ; SPACE 32 > 0
        BEQ BU7
        CMPA #14         ; DOT 46, STAR 42
        BEQ BU6
        LDA #1
BU6     EORA #15
        ANDA #3
        INC <LEFT
        CMPB #11         ; THE MIDDLE COUNTS ONCE
        BEQ BU7
        INC <LEFT
BU7     STA B,U
        NEGB
        ADDB #22
        STA B,U
        NEGB
        ADDB #23
        CMPB #12
        BNE BU3
        LEAU 32,U
        DEC <CNT
        BNE BU2
        CLR <TILEN
        LDU <MAPP
BU8     LDA ,U
        BPL BU9
        BSR WALL
        STA ,U
BU9     LEAU 1,U
        TFR U,D
        SUBD <MAPP
        CMPD #704
        BNE BU8
        LDX <WALP        ; THEIR PATTERNS AND COLOUR
        LDU #VPAT+$0400
        LDA <TILEN
        LDB #8
        MUL
        TFR D,Y
        LBSR TILES
        LBSR WCOLOR
        BSR PAINT
        LDX <MAPP
        LDU #VNAM+32
        LDB #22
BU10    LDY #23
        JSR VWRITE
        LEAX 32,X
        LEAU 32,U
        DECB
        BNE BU10
        RTS

; > A=COLOUR OF THE WALLS
WCOLOR  LDA <STAGE
        ANDA #3
        LEAX WTINTS,PCR
        LDA A,X
        RTS

; WALLS IN COLOUR A
PAINT   PSHS A
        LDX #VCOL+$0400
PT1     LDY #512
        LDA ,S
        JSR VFILL
        LEAX $0800,X
        CMPX #VCOL+$1C00
        BNE PT1
        PULS A,PC

; PIECE OF WALL FOR PLACE U > A
; EVERY QUARTER DEPENDS ON THE THREE NEIGHBOURS THERE
WALL    LDA <TILEN
        LDB #8
        MUL
        ADDD <WALP
        TFR D,Y
        PSHS Y
        LDD #0
        STD ,Y
        STD 2,Y
        STD 4,Y
        STD 6,Y
        CLR <QUAD
WA1     LEAX QUADS,PCR
        LDA <QUAD
        LSLA
        LSLA
        LEAX A,X
        CLRB
        LDA ,X+
        TST A,U
        BPL WA2
        INCB
WA2     LDA ,X+
        TST A,U
        BPL WA3
        ADDB #2
WA3     LDA ,X+
        CMPB #3
        BNE WA4
        TST A,U
        BPL WA4
        INCB
WA4     LDA ,X           ; LEFT OR RIGHT HALF
        STA <TRY
        LDA #8
        MUL
        LEAX EDGES,PCR
        ABX
        LDY ,S
        LDB <QUAD
        ANDB #2
        LSLB
        ABX
        LEAY B,Y
        LDB #4
WA5     LDA ,X+
        ANDA <TRY
        ORA ,Y
        STA ,Y+
        DECB
        BNE WA5
        INC <QUAD
        LDA <QUAD
        CMPA #4
        BNE WA1
        PULS Y           ; IS IT A NEW ONE?
        LDX <WALP
        LDB #$FF
WA6     INCB
        CMPB <TILEN
        BEQ WA7
        PSHS B
        LDD ,X
        SUBD ,Y
        BNE WA8
        LDD 2,X
        SUBD 2,Y
        BNE WA8
        LDD 4,X
        SUBD 4,Y
        BNE WA8
        LDD 6,X
        SUBD 6,Y
WA8     PULS B
        BEQ WA9
        LEAX 8,X
        BRA WA6
WA7     INC <TILEN
WA9     TFR B,A
        ORA #$80
        RTS

; NEIGHBOURS: SIDE, ABOVE OR BELOW, CORNER, MASK
QUADS   FCB -1,-32,-33,$F0
        FCB 1,-32,-31,$0F
        FCB -1,32,31,$F0
        FCB 1,32,33,$0F
; NONE, SIDE, ABOVE OR BELOW, BOTH, ALL THREE
EDGES   FCB 0,0,0,$18,$18,0,0,0
        FCB 0,0,0,$FF,$FF,0,0,0
        FCB $18,$18,$18,$18,$18,$18,$18,$18
        FCB $18,$18,$18,$E7,$E7,$18,$18,$18
        FCB 0,0,0,0,0,0,0,0

HALF    FCC "############"
        FCC "#..........."
        FCC "#.###.####.#"
        FCC "#*###.####.#"
        FCC "#..........."
        FCC "#.###.#.####"
        FCC "#.....#....#"
        FCC "#####.####.#"
        FCC "#####.#     "
        FCC "#####.# ###-"
        FCC "     .  #   "
        FCC "#####.# ####"
        FCC "#####.#     "
        FCC "#####.# ####"
        FCC "#..........#"
        FCC "#.###.####.#"
        FCC "#*..#...... "
        FCC "###.#.#.####"
        FCC "#.....#....#"
        FCC "#.########.#"
        FCC "#..........."
        FCC "############"

; X, Y, DIRECTION, MODE, WAIT, COLOUR, CORNER, NUMBER
CAST    FCB 88,128,1,2,0,11,0,0,0
        FCB 88,64,1,2,0,8,21,1,0
        FCB 88,80,0,0,20,13,1,1,1
        FCB 72,80,3,0,75,7,21,20,2
        FCB 104,80,1,0,150,3,1,20,3

PHASES  FDB 420,1200,420,1200,300,1200,300,0
TIMES   FDB 380,330,280,240,200,160,130,100
WORTH   FDB $0200,$0400,$0800,$1600
PRICES  FDB $0100,$0300,$0500,$1000
TINTS   FCB 9,3,8,11     ; FRUITS
WTINTS  FCB $51,$31,$D1,$A1

BOXES   FDB VNAM+23
        FCC "SCORE",0
        FDB VNAM+151
        FCC "HIGH",0
        FDB VNAM+279
        FCC "LEVEL",0
        FDB VNAM+407
        FCC "LIVES",0
        FDB 0

INFO    FCC "THE GAME IS ON THE VIDEO SCREEN.",13,0
M_READY FCC " READY!  ",0
M_PAUSE FCC "  PAUSE  ",0
M_OVER  FCC "GAME OVER",0
M_NONE  FCC "         ",0
M_SPACE FCC "PRESS SPACE TO PLAY",0
M_KEYS  FCC "ARROWS P PAUSE M MUSIC Q END",0
NAMES   FCC "GRUMP HUNTS",0
        FCC "ZIPPY AMBUSHES",0
        FCC "WOBBLE FLANKS",0
        FCC "DOZY WANDERS",0
        FCB 0

; LETTERS OF THE TITLE; 1 ENDS A LETTER
LOGO    FCB $88,$D8,$A8,$88,$88,1
        FCB $88,$88,$88,$88,$70,1
        FCB $88,$C8,$A8,$98,$88,1
        FCB $78,$80,$80,$80,$78,1
        FCB $88,$88,$F8,$88,$88,1

; A NEW GAME
T_START FDB T_START1-T_START,T_START2-T_START,T_START3-T_START
T_START1 FCB $C0,$87,$50,$54,$57,$54,$8E,$59,$57,$87
        FCB $55,$52,$4B,$52,$8E,$57,$55,$87,$54,$50
        FCB $54,$57,$8E,$60,$87,$5B,$59,$57,$55,$52
        FCB $4B,$9C,$50,$FE
T_START2 FCB $C2,$8E,$30,$37,$35,$30,$27,$32,$27,$2B
        FCB $30,$37,$29,$35,$27,$37,$9C,$30,$FE
T_START3 FCB $C1,$87,$0E,$44,$0D,$47,$0E,$49,$0D,$44
        FCB $0E,$42,$0D,$45,$0E,$3B,$0D,$42,$0E,$44
        FCB $0D,$47,$0E,$44,$0D,$49,$0E,$45,$0D,$42
        FCB $9C,$44,$FE
; AFTER A LOST LIFE
T_AGAIN FDB T_AGAIN1-T_AGAIN,T_AGAIN2-T_AGAIN,0
T_AGAIN1 FCB $C0,$87,$47,$50,$54,$95,$57,$8E,$00,$FE
T_AGAIN2 FCB $C2,$8E,$27,$87,$34,$95,$30,$8E,$00,$FE
; THEY ARE BEHIND YOU
T_HUNT  FDB T_HUNT1-T_HUNT,T_HUNT2-T_HUNT,0
T_HUNT1 FCB $C1,$A4,$00,$00,$89,$00,$00,$00,$00,$54
        FCB $00,$50,$00,$A4,$00,$00,$89,$00,$00,$00
        FCB $00,$52,$00,$4B,$00,$A4,$00,$00,$89,$00
        FCB $00,$00,$00,$59,$00,$55,$00,$54,$00,$48
        FCB $00,$4B,$00,$52,$00,$50,$00,$4B,$00,$48
        FCB $00,$44,$00,$FF
T_HUNT2 FCB $C2,$89,$29,$00,$29,$30,$00,$32,$00,$34
        FCB $37,$00,$34,$32,$00,$30,$00,$2B,$29,$00
        FCB $29,$30,$00,$32,$00,$34,$35,$00,$34,$32
        FCB $00,$2B,$00,$28,$32,$00,$32,$35,$00,$37
        FCB $00,$39,$40,$00,$39,$37,$00,$35,$00,$34
        FCB $34,$00,$34,$38,$00,$3B,$00,$42,$40,$00
        FCB $3B,$38,$00,$34,$00,$28,$FF
; THEY ARE AFRAID
T_FEAR  FDB T_FEAR1-T_FEAR,T_FEAR2-T_FEAR,0
T_FEAR1 FCB $C3,$85,$50,$46,$4B,$45,$4A,$44,$49,$43
        FCB $FF
T_FEAR2 FCB $C2,$8A,$30,$26,$30,$26,$FF
; THE MAZE IS EMPTY
T_DONE  FDB T_DONE1-T_DONE,T_DONE2-T_DONE,T_DONE3-T_DONE
T_DONE1 FCB $C0,$86,$47,$50,$54,$57,$54,$57,$98,$60
        FCB $00,$FE
T_DONE2 FCB $C2,$8C,$30,$27,$30,$98,$30,$00,$FE
T_DONE3 FCB $C1,$86,$44,$47,$50,$54,$50,$54,$98,$57
        FCB $00,$FE
; GAME OVER
T_OVER  FDB T_OVER1-T_OVER,T_OVER2-T_OVER,T_OVER3-T_OVER
T_OVER1 FCB $C4,$94,$54,$53,$52,$51,$A8,$50,$FE
T_OVER2 FCB $C2,$94,$29,$28,$27,$26,$A8,$29,$FE
T_OVER3 FCB $C1,$94,$50,$4B,$4A,$49,$A8,$44,$FE

; SOUNDS
S_DOT1  FCB 12,0,176,12,0,132,0
S_DOT2  FCB 12,0,132,12,0,176,0
S_SPOOK FCB 14,1,8,14,0,235,14,0,205,14,0,182
        FCB 14,0,158,14,0,141,14,0,123,14,0,109
        FCB 14,0,94,14,0,82,14,0,70,14,0,62
        FCB 14,0,53,14,0,47,14,0,41,0
S_FRUIT FCB 78,0,88,78,0,70,78,0,88,78,0,70
        FCB 14,0,53,78,0,53,74,0,53,70,0,53
        FCB 0
S_LIFE  FCB 78,0,59,74,0,59,78,0,59,74,0,59
        FCB 78,0,59,74,0,59,78,0,59,74,0,59
        FCB 78,0,59,74,0,59,71,0,59,0
S_DIE   FCB 224,0,0,224,0,0,224,0,0,224,0,0
        FCB 224,0,0,224,0,0,14,0,76,14,0,85
        FCB 14,0,94,14,0,103,14,0,88,14,0,97
        FCB 14,0,106,14,0,114,14,0,100,14,0,109
        FCB 14,0,117,14,0,129,14,0,111,14,0,123
        FCB 14,0,135,14,0,147,14,0,129,14,0,141
        FCB 14,0,153,14,0,167,14,0,147,14,0,161
        FCB 14,0,176,14,0,194,14,0,170,14,0,188
        FCB 14,0,205,14,0,226,14,0,199,14,0,217
        FCB 14,0,238,14,1,5,14,0,235,14,1,2
        FCB 14,1,26,14,1,52,14,1,20,14,1,49
        FCB 14,1,78,14,1,111,14,1,73,14,1,108
        FCB 14,1,143,14,1,184,30,1,10,28,1,142
        FCB 26,2,22,24,2,156,30,1,10,28,1,142
        FCB 26,2,22,24,2,156,22,3,159,0

; COLOURS OF THE LETTERS IN THE THREE THIRDS
SHADES  FCB $F1,$F1,$F1,$E1,$E1,$E1,$E1,$11
        FCB $B1,$B1,$B1,$A1,$A1,$A1,$A1,$11
        FCB $71,$71,$71,$51,$51,$51,$51,$11

; CHARACTERS 0-5: NOTHING, DOT, BIG DOT, DOOR, LOGO, LIFE
PATS    FCB 0,0,0,0,0,0,0,0
        FCB 0,0,0,$18,$18,0,0,0
        FCB 0,$3C,$7E,$7E,$7E,$7E,$3C,0
        FCB 0,0,0,$FF,$FF,0,0,0
        FCB $FE,$FE,$FE,$FE,$FE,$FE,$FE,0
        FCB $3C,$78,$F0,$E0,$F0,$78,$3C,0
COLS    FCB $11,$11,$11,$11,$11,$11,$11,$11
        FCB $F1,$F1,$F1,$F1,$F1,$F1,$F1,$F1
        FCB $B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1
        FCB $D1,$D1,$D1,$D1,$D1,$D1,$D1,$D1
        FCB $F1,$B1,$B1,$A1,$A1,$91,$81,$11
        FCB $B1,$B1,$B1,$B1,$B1,$B1,$B1,$B1

; SPRITES: 0 HERO, 1-4 AND 5-8 WITH OPEN MOUTH,
; 9-16 SPOOKS, 17-18 AFRAID, 19-22 EYES,
; 23-26 FRUITS, 27-30 POINTS, 31-32 BURST
SHAPES  FCB 0,0,$07,$0F,$1F,$3F,$3F,$3F,$3F,$3F,$3F,$1F,$0F,$07,0,0
        FCB 0,0,$E0,$F0,$F8,$FC,$FC,$FC,$FC,$FC,$FC,$F8,$F0,$E0,0,0
        FCB 0,0,0,$08,$1C,$3C,$3E,$26,$3F,$3F,$3F,$1F,$0F,$07,0,0
        FCB 0,0,0,$10,$38,$3C,$7C,$7C,$FC,$FC,$FC,$F8,$F0,$E0,0,0
        FCB 0,0,$07,$0F,$1F,$0F,$03,0,0,$03,$0F,$1F,$0F,$07,0,0
        FCB 0,0,$E0,$70,$78,$FC,$FC,$FC,$FC,$FC,$FC,$F8,$F0,$E0,0,0
        FCB 0,0,$07,$0F,$1F,$3F,$3F,$3F,$3E,$3E,$3C,$1C,$08,0,0,0
        FCB 0,0,$E0,$F0,$F8,$FC,$FC,$FC,$64,$7C,$3C,$38,$10,0,0,0
        FCB 0,0,$07,$0E,$1E,$3F,$3F,$3F,$3F,$3F,$3F,$1F,$0F,$07,0,0
        FCB 0,0,$E0,$F0,$F8,$F0,$C0,0,0,$C0,$F0,$F8,$F0,$E0,0,0
        FCB 0,0,0,0,0,$20,$30,$24,$3E,$3F,$3F,$1F,$0F,$07,0,0
        FCB 0,0,0,0,0,$04,$0C,$3C,$7C,$FC,$FC,$F8,$F0,$E0,0,0
        FCB 0,0,$07,$03,$01,$01,0,0,0,0,$01,$01,$03,$07,0,0
        FCB 0,0,$E0,$70,$78,$FC,$FC,$7C,$7C,$FC,$FC,$F8,$F0,$E0,0,0
        FCB 0,0,$07,$0F,$1F,$3F,$3F,$3E,$3C,$30,$20,0,0,0,0,0
        FCB 0,0,$E0,$F0,$F8,$FC,$FC,$7C,$24,$0C,$04,0,0,0,0,0
        FCB 0,0,$07,$0E,$1E,$3F,$3F,$3E,$3E,$3F,$3F,$1F,$0F,$07,0,0
        FCB 0,0,$E0,$C0,$80,$80,0,0,0,0,$80,$80,$C0,$E0,0,0
        FCB 0,0,$20,$10,$0F,$1F,$35,$31,$31,$3F,$3F,$3F,$36,$22,0,0
        FCB 0,0,$04,$08,$F0,$F8,$AC,$8C,$8C,$FC,$FC,$FC,$6C,$44,0,0
        FCB 0,0,$20,$10,$0F,$1F,$35,$31,$31,$3F,$3F,$3F,$1D,$08,0,0
        FCB 0,0,$04,$08,$F0,$F8,$AC,$8C,$8C,$FC,$FC,$FC,$B8,$90,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$39,$31,$3F,$3F,$3F,$36,$22,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$CC,$8C,$FC,$FC,$FC,$6C,$44,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$39,$31,$3F,$3F,$3F,$1D,$08,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$CC,$8C,$FC,$FC,$FC,$B8,$90,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$31,$35,$3F,$3F,$3F,$36,$22,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$8C,$AC,$FC,$FC,$FC,$6C,$44,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$31,$35,$3F,$3F,$3F,$1D,$08,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$8C,$AC,$FC,$FC,$FC,$B8,$90,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$33,$31,$3F,$3F,$3F,$36,$22,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$9C,$8C,$FC,$FC,$FC,$6C,$44,0,0
        FCB 0,0,$20,$10,$0F,$1F,$31,$33,$31,$3F,$3F,$3F,$1D,$08,0,0
        FCB 0,0,$04,$08,$F0,$F8,$8C,$9C,$8C,$FC,$FC,$FC,$B8,$90,0,0
        FCB 0,0,$20,$10,$0F,$1F,$39,$39,$3F,$3F,$26,$39,$36,$22,0,0
        FCB 0,0,$04,$08,$F0,$F8,$9C,$9C,$FC,$FC,$64,$9C,$6C,$44,0,0
        FCB 0,0,$20,$10,$0F,$1F,$39,$39,$3F,$3F,$39,$26,$1D,$08,0,0
        FCB 0,0,$04,$08,$F0,$F8,$9C,$9C,$FC,$FC,$9C,$64,$B8,$90,0,0
        FCB 0,0,0,0,0,0,$0A,$0E,$0E,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$50,$70,$70,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$0E,$06,$0E,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$70,$30,$70,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$0E,$0E,$0A,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$70,$70,$50,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$0E,$0C,$0E,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,0,$70,$60,$70,0,0,0,0,0,0,0
        FCB 0,0,0,0,0,$01,$02,$04,$1C,$3E,$2E,$3E,$1C,0,0,0
        FCB 0,0,0,$60,$A0,$20,$20,$20,$70,$F8,$B8,$F8,$70,0,0,0
        FCB 0,0,0,0,$01,$03,$03,$07,$0F,$1D,$1B,$1F,$0F,0,0,0
        FCB 0,0,0,$80,0,$80,$80,$C0,$E0,$F0,$F0,$F0,$E0,0,0,0
        FCB 0,0,0,$02,0,$0F,$1B,$1F,$1E,$0D,$0F,$07,$03,$01,0,0
        FCB 0,0,0,$D0,$C0,$F0,$D8,$F8,$F8,$D0,$F0,$E0,$C0,$80,0,0
        FCB 0,0,0,$01,$01,$03,$3F,$1F,$0F,$07,$0F,$0E,$18,0,0,0
        FCB 0,0,0,$80,$80,$C0,$FC,$F8,$F0,$E0,$F0,$70,$18,0,0,0
        FCB 0,0,0,0,0,$3B,$0A,$3A,$22,$3B,0,0,0,0,0,0
        FCB 0,0,0,0,0,$B8,$A8,$A8,$A8,$B8,0,0,0,0,0,0
        FCB 0,0,0,0,0,$2B,$2A,$3A,$0A,$0B,0,0,0,0,0,0
        FCB 0,0,0,0,0,$B8,$A8,$A8,$A8,$B8,0,0,0,0,0,0
        FCB 0,0,0,0,0,$3B,$2A,$3A,$2A,$3B,0,0,0,0,0,0
        FCB 0,0,0,0,0,$B8,$A8,$A8,$A8,$B8,0,0,0,0,0,0
        FCB 0,0,0,0,0,$4E,$C8,$4E,$4A,$EE,0,0,0,0,0,0
        FCB 0,0,0,0,0,$EE,$AA,$AA,$AA,$EE,0,0,0,0,0,0
        FCB 0,0,0,$02,$02,$03,$1D,$06,$06,$1D,$03,$02,$02,0,0,0
        FCB 0,0,0,$40,$40,$C0,$B8,$60,$60,$B8,$C0,$40,$40,0,0,0
        FCB 0,$0E,$0E,$06,$60,$70,$70,0,0,$70,$70,$60,$06,$0E,$0E,0
        FCB 0,$70,$70,$60,$06,$0E,$0E,0,0,$0E,$0E,$06,$60,$70,$70,0
SHEND
PEND
