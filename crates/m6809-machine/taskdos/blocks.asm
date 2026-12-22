; BLOCKS - FILL ROWS WITH FALLING PIECES
; FOR THE VIDEO CHIP TMS9918A AND THE
; SOUND CHIP AY-3-8910

        ORG 0
        FCC "TX"
        FDB PEND,START,$0400
        INCLUDE VDP
        INCLUDE AY

PX      EQU 16           ; COLUMN AND ROW OF THE PIECE
PY      EQU 17
PIECE   EQU 18
TURN    EQU 19
NEXT    EQU 20
BAG     EQU 21           ; PIECES DEALT ALREADY
FALL    EQU 22           ; PICTURES UNTIL IT FALLS
REST    EQU 23           ; HOW LONG IT HAS LAIN
SIDE    EQU 24           ; REPEAT OF LEFT AND RIGHT
LAND    EQU 25           ; ROW WHERE IT WOULD LAND
NEW     EQU 26           ; PICTURE HAS CHANGED
SPEED   EQU 27
TODO    EQU 28           ; ROWS TO THE NEXT LEVEL
FULLN   EQU 29
FULL    EQU 30           ; FULL ROWS, UP TO 4
SCORE   EQU 34           ; DECIMAL FROM HERE
HIGH    EQU 37
LINES   EQU 40
LEVEL   EQU 42
BRD     EQU 44           ; ADDRESSES
SHW     EQU 46
DST     EQU 48
CNT     EQU 50
CH      EQU 51
ROW     EQU 52
BOARD   EQU $0100        ; 20 ROWS OF 10
SHOWN   EQU $0200
WELL    EQU VNAM+75      ; ROW 2, COLUMN 11

START   LEAX BOARD,U
        STX <BRD
        LEAX SHOWN,U
        STX <SHW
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

TITLE   LBSR BACK
        LEAX LOGO,PCR
        LDU #VNAM+97
        LDB #6
        STB <CNT
TI1     PSHS U
TI2     LDA ,X+
        STA <CH
TI3     LSL <CH
        BCC TI4
        LDA <CNT         ; EACH LETTER HAS ITS TILE
        LBSR PUTAT
        BRA TI5
TI4     LEAU 1,U
TI5     TFR U,D          ; 4 COLUMNS
        SUBD ,S
        ANDB #31
        CMPB #4
        BNE TI3
        LEAU 28,U
        TFR U,D
        SUBD ,S
        CMPD #160
        BNE TI2
        PULS U
        LEAU 5,U
        DEC <CNT
        BNE TI1
        LDU #VNAM+357
        LDD #$160A
        LBSR BOX
        LEAX HELPT,PCR
        LDU #VNAM+391
TI6     LBSR PRINT
        LEAX 20,X
        LEAU 32,U
        TST ,X
        BNE TI6
        LDD #$E201       ; PICTURE ON
        JSR VREG
TI7     LBSR FRAME
        BSR QUIT
        LDA <HIT
        ANDA #16
        BEQ TI7
        BRA GAME

QUIT    LDA <LETTER
        CMPA #'Q
        BNE QU1
        CLRB
        JMP EXIT
QU1     RTS

; ---- PLAY ----
GAME    LDX <BRD
        LDB #200
GA1     CLR ,X+
        DECB
        BNE GA1
        CLR <SCORE
        CLR <SCORE+1
        CLR <SCORE+2
        CLR <LINES
        CLR <LINES+1
        CLR <SPEED
        CLR <BAG
        LDA #1
        STA <LEVEL
        LDA #10
        STA <TODO
        LBSR FIELD
        LBSR DEAL
        LBSR FRESH
        LEAX T_PLAY,PCR
        LBSR TUNE
LOOP    TST <NEW
        BEQ LO1
        CLR <NEW
        LBSR DRAW
LO1     LBSR FRAME
        BSR QUIT
        CMPA #'P
        LBEQ PAUSE
        LDA <HIT
        BITA #1
        BEQ LO2
        LBSR SPIN
LO2     LDA <HIT
        ANDA #12         ; LEFT, RIGHT
        BEQ LO3
        LDB #11
        STB <SIDE
        BRA LO4
LO3     LDA <KEYNOW      ; HELD: REPEAT
        ANDA #12
        BEQ LO5
        DEC <SIDE
        BNE LO5
        LDB #3
        STB <SIDE
LO4     LBSR SHIFT
LO5     LDA <HIT
        BITA #16
        LBNE DROP
        LDA <KEYNOW
        BITA #2          ; DOWN: FASTER
        BEQ LO6
        LDA <FALL
        CMPA #2
        BLO LO6
        LDA #2
        STA <FALL
LO6     DEC <FALL
        BNE LO8
        LBSR PACE
        INC <PY
        LBSR FITS
        BCS LO7
        CLR <REST
        INC <NEW
        LDA <KEYNOW
        BITA #2
        BEQ LOOP
        LDD #1
        LBSR POINTS
        BRA LOOP
LO7     DEC <PY
LO8     INC <PY          ; ON THE GROUND?
        LBSR FITS
        DEC <PY
        BCC LOOP
        INC <REST
        LDA <REST
        CMPA #28
        LBLO LOOP
        BRA LOCK

DROP    LDA <PY
        CMPA <LAND
        BEQ DR1
        INC <PY
        LDD #2
        LBSR POINTS
        BRA DROP
DR1     LEAX S_DROP,PCR
        STX <SNDP

; THE PIECE BECOMES PART OF THE BOARD
LOCK    LDX <BRD
        STX <DST
        LDA <PIECE
        INCA
        LDB <PY
        LBSR STAMP
        LBSR DRAW
        LBSR ROWS
        BSR FRESH
        LBRA LOOP

PAUSE   LEAX M_PAUSE,PCR
        LBSR SIGN
        INC <HOLD
PA1     LBSR FRAME
        BSR QUITL
        CMPA #'P
        BNE PA1
        CLR <HOLD
        INC <NEW
        LBRA LOOP
QUITL   LBRA QUIT

; THE NEXT PIECE COMES INTO THE WELL
FRESH   LDA <NEXT
        STA <PIECE
        LBSR DEAL
        LDD #$0300
        STD <PX
        CLR <TURN
        CLR <REST
        BSR PACE
        INC <NEW
        LBSR FITS
        BCS OVER
        RTS

PACE    LEAX SPEEDS,PCR
        LDB <SPEED
        LDA B,X
        STA <FALL
        RTS

OVER    LEAS 2,S
        LBSR DRAW
        LEAX T_OVER,PCR
        LBSR TUNE
        LDX #WELL+608    ; FILL THE WELL FROM BELOW
OV1     LBSR FRAME
        LBSR FRAME
        LDY #10
        LDA #8
        JSR VFILL
        LEAX -32,X
        CMPX #WELL
        BHS OV1
        LEAX M_OVER,PCR
        BSR SIGN
OV2     LBSR FRAME
        BSR QUITL
        LDA <HIT
        ANDA #16
        BEQ OV2
        LBRA GAME

; TEXT X, TEN LETTERS, ACROSS THE WELL
SIGN    PSHS X
        LDX #WELL+256
        LDA #32
        LDB #3
SI1     LDY #10
        JSR VFILL
        LEAX 32,X
        DECB
        BNE SI1
        PULS X
        LDU #WELL+288
        LBRA PRINT

; DRAW A NEW PIECE FROM THE BAG OF SEVEN
DEAL    LBSR RANDOM
        ANDA #7
        CMPA #7
        BEQ DEAL
        TFR A,B
        LDA #1
DE1     DECB
        BMI DE2
        LSLA
        BRA DE1
DE2     BITA <BAG
        BNE DEAL
        TFR A,B
        ORB <BAG
        CMPB #127
        BNE DE3
        CLRB
DE3     STB <BAG
        LDB #$FF
DE4     INCB
        LSRA
        BCC DE4
        STB <NEXT
        LDA <PIECE       ; SHOW IT
        LDB <TURN
        PSHS D
        LDA <NEXT
        STA <PIECE
        CLR <TURN
        LDX #VNAM+184
        LDA #32
        BSR DE6
        LDX #VNAM+216
        BSR DE6
        BSR CELLS
        LDB #4
        STB <CNT
DE5     LDA ,X+
        TFR A,B
        ANDB #15
        ANDA #$F0
        LSRA             ; ROW * 32 + COLUMN
        PSHS B
        TFR A,B
        LDA #4
        MUL
        ADDB ,S+
        ADDD #VNAM+185
        TFR D,U
        LDA <PIECE
        INCA
        LBSR PUTAT
        DEC <CNT
        BNE DE5
        PULS D
        STA <PIECE
        STB <TURN
        RTS
DE6     LDY #6
        JMP VFILL

; > X=THE FOUR CELLS OF THE PIECE
CELLS   LDA <PIECE
        LDB #4
        MUL
        ADDB <TURN
        LSLB
        LSLB
        LEAX SHAPES,PCR
        ABX
        RTS

; ROOM FOR THE PIECE AT PX, PY? CARRY: NO
FITS    BSR CELLS
        LDB #4
        STB <CNT
FI1     BSR PLACE
        BCS FI3
        BMI FI2          ; STILL ABOVE THE WELL
        LDY <BRD
        TST D,Y
        BNE FI3
FI2     DEC <CNT
        BNE FI1
        ANDCC #$FE
        RTS
FI3     ORCC #1
        RTS

; NEXT CELL FROM X > D=PLACE ON THE BOARD
; CARRY: OUTSIDE, MINUS: ABOVE
PLACE   LDB ,X
        ANDB #15
        ADDB <PX
        CMPB #10
        BHS FI3
        LDA ,X+
        LSRA
        LSRA
        LSRA
        LSRA
        ADDA <PY
        BMI PL1
        CMPA #20
        BHS FI3
        PSHS B
        LDB #10
        MUL
        ADDB ,S+
        CLRA
        RTS
PL1     ANDCC #$FE
        RTS

; TILE A INTO THE BOARD OR PICTURE AT DST,
; WHERE THE PIECE IS IN ROW B
STAMP   STA <CH
        LDA <PY
        STA <ROW
        STB <PY
        BSR CELLS
        LDB #4
        STB <CNT
ST1     BSR PLACE
        BCS ST2
        BMI ST2
        LDY <DST
        LEAY D,Y
        LDA <CH
        STA ,Y
ST2     DEC <CNT
        BNE ST1
        LDA <ROW
        STA <PY
        RTS

; MOVE LEFT (A=4) OR RIGHT (A=8)
SHIFT   LDB #1
        BITA #4
        BEQ SF1
        NEGB
SF1     PSHS B
        ADDB <PX
        STB <PX
        BSR FITS
        PULS B
        BCC SF2
        NEGB             ; BACK
        ADDB <PX
        STB <PX
        RTS
SF2     LEAX S_MOVE,PCR
MOVED   STX <SNDP
        CLR <REST
        INC <NEW
        RTS

; TURN IT, NEXT TO THE WALL WITH A STEP ASIDE
SPIN    LDD <PIECE       ; B=TURN
        LDA <PX
        PSHS D
        INCB
        ANDB #3
        STB <TURN
        LEAU KICKS,PCR
SP1     LDA ,U+
        CMPA #9
        BEQ SP2
        ADDA ,S
        STA <PX
        LBSR FITS
        BCS SP1
        LEAS 2,S
        LEAX S_TURN,PCR
        BRA MOVED
SP2     PULS D
        STA <PX
        STB <TURN
        RTS

; ---- PICTURE ----
DRAW    LDA <PY          ; WHERE WOULD IT LAND?
        PSHS A
DW1     INC <PY
        LBSR FITS
        BCC DW1
        DEC <PY
        LDA <PY
        STA <LAND
        PULS A
        STA <PY
        LDX <BRD
        LDU <SHW
        STU <DST
        LDB #100
DW2     LDY ,X++
        STY ,U++
        DECB
        BNE DW2
        LDA #8
        LDB <LAND
        LBSR STAMP
        LDA <PIECE
        INCA
        LDB <PY
        LBSR STAMP
        LDX <SHW
        LDU #WELL
        LDB #20
DW3     LDY #10
        JSR VWRITE
        LEAX 10,X
        LEAU 32,U
        DECB
        BNE DW3
        RTS

; FULL ROWS FLASH, THEN THEY GO
ROWS    CLR <FULLN
        TFR DP,A
        LDB #FULL
        TFR D,U
        LDX <BRD
        CLR <ROW
RO1     LDB #10
        CLR <CNT
RO2     LDA ,X+
        BNE RO3
        INC <CNT
RO3     DECB
        BNE RO2
        TST <CNT
        BNE RO4
        LDA <ROW
        STA ,U+
        INC <FULLN
RO4     INC <ROW
        LDA <ROW
        CMPA #20
        BNE RO1
        TST <FULLN
        LBEQ RO12
        LEAX S_ROW,PCR
        LDA <FULLN
        CMPA #4
        BNE RO5
        LEAX S_FOUR,PCR
RO5     STX <SNDP
        LDA #20
        STA <CNT
RO6     LBSR FRAME
        LDA <CNT
        BITA #3
        BNE RO8
        LDB #9           ; WHITE OR EMPTY
        BITA #4
        BEQ RO7
        CLRB
RO7     STB <CH
        TFR DP,A
        LDB #FULL
        TFR D,U
        LDB <FULLN
        PSHS B
RO7A    LDA ,U+
        LDB #32
        MUL
        ADDD #WELL
        TFR D,X
        LDY #10
        LDA <CH
        JSR VFILL
        DEC ,S
        BNE RO7A
        PULS B
RO8     DEC <CNT
        BNE RO6
        TFR DP,A
        LDB #FULL
        TFR D,U
        LDB <FULLN
        STB <CNT
RO9     LDA ,U+          ; WHAT IS ABOVE COMES DOWN
        LDB #10
        MUL
        ADDD <BRD
        TFR D,X
RO10    CMPX <BRD
        BEQ RO11
        LDA ,-X
        STA 10,X
        BRA RO10
RO11    LDD #10
RO11A   CLR ,X+
        DECB
        BNE RO11A
        DEC <CNT
        BNE RO9
        LDA <LINES+1     ; COUNT THEM
        ADDA <FULLN
        DAA
        STA <LINES+1
        LDA <LINES
        ADCA #0
        DAA
        STA <LINES
        LDB <SPEED       ; POINTS TIMES LEVEL
        INCB
        STB <CNT
        LEAX WORTH-2,PCR
        LDB <FULLN
        LSLB
        LDD B,X
RO13    BSR POINTS
        DEC <CNT
        BNE RO13
        LDA <TODO
        SUBA <FULLN
        STA <TODO
        BGT RO12
        ADDA #10
        STA <TODO
        LDA <LEVEL
        ADDA #1
        DAA
        STA <LEVEL
        LEAX S_LEVEL,PCR
        STX <SNDP
        LDA <SPEED
        CMPA #14
        BHS RO12
        INC <SPEED
RO12    BRA STATUS

POINTS  PSHS D,X
        TFR DP,A
        LDB #SCORE
        TFR D,X
        LDD ,S
        LBSR ADDBCD
        PULS D,X,PC

; NUMBERS AT THE LEFT
STATUS  LDD <SCORE       ; A NEW RECORD?
        CMPD <HIGH
        BLO SU2
        BHI SU1
        LDA <SCORE+2
        CMPA <HIGH+2
        BLO SU2
SU1     LDD <SCORE
        STD <HIGH
        LDA <SCORE+2
        STA <HIGH+2
SU2     TFR DP,A
        LDB #SCORE
        TFR D,X
        LDU #VNAM+130
        LDB #3
        LBSR NUMBER
        LEAX 3,X
        LDU #VNAM+290
        LBSR NUMBER
        LEAX 3,X
        LDU #VNAM+451
        LDB #2
        LBSR NUMBER
        LEAX 2,X
        LDU #VNAM+612
        LDB #1
        LBRA NUMBER

; THE SCREEN AROUND THE WELL
FIELD   BSR BACK
        LEAX BOXES,PCR
FL1     LDU ,X++
        BEQ FL2
        LDD ,X++
        LBSR BOX
        LEAU 33,U        ; TITLE
        LBSR PRINT
FL3     TST ,X+
        BNE FL3
        BRA FL1
FL2     LEAX KEYT,PCR
        LDU #VNAM+439
FL4     LBSR PRINT
        LEAX 9,X
        LEAU 32,U
        TST ,X
        BNE FL4
        BRA STATUS

BACK    LDX #VNAM
        LDY #768
        LDA #10
        JMP VFILL

INFO    FCC "THE GAME IS ON THE VIDEO SCREEN.",13,0
HELPT   FCC "LEFT RIGHT     MOVE",0
        FCC "UP             TURN",0
        FCC "DOWN         FASTER",0
        FCC "SPACE          DROP",0
        FCC "P PAUSE     M MUSIC",0
        FCC "Q               END",0
        FCC "                   ",0
        FCC "PRESS SPACE TO PLAY",0
        FCB 0
KEYT    FCC "P PAUSE ",0
        FCC "Q END   ",0
        FCB 0
M_PAUSE FCC "  PAUSE   ",0
M_OVER  FCC "GAME OVER!",0

; ADDRESS, COLUMNS, ROWS, TITLE
BOXES   FDB VNAM+65,$0804
        FCC "SCORE",0
        FDB VNAM+225,$0804
        FCC "HIGH",0
        FDB VNAM+385,$0804
        FCC "LINES",0
        FDB VNAM+545,$0804
        FCC "LEVEL",0
        FDB VNAM+87,$0806
        FCC "NEXT",0
        FDB VNAM+406,$0A04
        FCB 0
        FDB VNAM+42,$0C16
        FCB 0
        FDB 0

SPEEDS  FCB 48,40,33,27,22,18,14,11,9,7,6,5,4,3,2
WORTH   FDB $0040,$0100,$0300,$1200
KICKS   FCB 0,1,-1,2,-2,9

; CELLS IN FOUR TURNS: ROW * 16 + COLUMN
SHAPES  FCB $10,$11,$12,$13,$02,$12,$22,$32
        FCB $20,$21,$22,$23,$01,$11,$21,$31
        FCB $01,$02,$11,$12,$01,$02,$11,$12
        FCB $01,$02,$11,$12,$01,$02,$11,$12
        FCB $01,$10,$11,$12,$01,$11,$12,$21
        FCB $10,$11,$12,$21,$01,$10,$11,$21
        FCB $01,$02,$10,$11,$01,$11,$12,$22
        FCB $11,$12,$20,$21,$00,$10,$11,$21
        FCB $00,$01,$11,$12,$02,$11,$12,$21
        FCB $10,$11,$21,$22,$01,$10,$11,$20
        FCB $00,$10,$11,$12,$01,$02,$11,$21
        FCB $10,$11,$12,$22,$01,$11,$20,$21
        FCB $02,$10,$11,$12,$01,$11,$21,$22
        FCB $10,$11,$12,$20,$00,$01,$11,$21

; LETTERS OF THE TITLE, 4 X 5
LOGO    FCB $E0,$90,$E0,$90,$E0
        FCB $80,$80,$80,$80,$F0
        FCB $60,$90,$90,$90,$60
        FCB $70,$80,$80,$80,$70
        FCB $90,$A0,$C0,$A0,$90
        FCB $70,$80,$60,$10,$E0

; MUSIC: MELODY, BASS, CHORDS WITH DRUMS
T_PLAY  FDB T_PLAY1-T_PLAY,T_PLAY2-T_PLAY,T_PLAY3-T_PLAY
T_PLAY1 FCB $C0,$A1,$49,$8B,$45,$96,$42,$8B,$44,$45
        FCB $A1,$47,$8B,$49,$96,$4A,$47,$A1,$47,$8B
        FCB $44,$96,$40,$8B,$42,$44,$A1,$45,$8B,$47
        FCB $96,$49,$45,$A1,$52,$8B,$50,$96,$4A,$8B
        FCB $49,$47,$A1,$4A,$8B,$49,$96,$47,$8B,$45
        FCB $44,$96,$44,$47,$51,$8B,$4A,$49,$96,$52
        FCB $49,$42,$00,$8B,$50,$49,$45,$49,$96,$50
        FCB $50,$8B,$4A,$47,$44,$47,$96,$4A,$4A,$8B
        FCB $49,$45,$42,$45,$96,$49,$49,$8B,$47,$44
        FCB $41,$44,$AC,$47,$96,$45,$8B,$47,$49,$96
        FCB $4A,$52,$50,$8B,$4A,$49,$96,$47,$44,$8B
        FCB $49,$47,$44,$41,$44,$47,$49,$51,$A1,$52
        FCB $8B,$49,$96,$42,$00,$FF
T_PLAY2 FCB $C2,$96,$22,$29,$22,$29,$27,$32,$27,$32
        FCB $20,$27,$20,$27,$25,$30,$25,$30,$2A,$25
        FCB $2A,$25,$27,$22,$27,$22,$29,$24,$29,$31
        FCB $32,$29,$22,$00,$25,$30,$25,$30,$20,$27
        FCB $20,$27,$22,$29,$22,$29,$29,$24,$8B,$29
        FCB $2B,$31,$29,$96,$2A,$25,$2A,$25,$20,$27
        FCB $20,$27,$29,$24,$29,$31,$32,$29,$22,$00
        FCB $FF
T_PLAY3 FCB $C1,$8B,$0E,$39,$0D,$35,$0E,$39,$0D,$35
        FCB $0E,$3A,$0D,$37,$0E,$3A,$0D,$37,$0E,$37
        FCB $0D,$34,$0E,$37,$0D,$34,$0E,$39,$0D,$35
        FCB $0E,$39,$0C,$35,$0E,$3A,$0D,$35,$0E,$3A
        FCB $0D,$35,$0E,$3A,$0D,$37,$0E,$3A,$0D,$37
        FCB $0E,$41,$0D,$37,$0E,$41,$0D,$37,$0E,$39
        FCB $0D,$35,$0E,$39,$0C,$35,$0E,$39,$0D,$35
        FCB $0E,$39,$0D,$35,$0E,$37,$0D,$34,$0E,$37
        FCB $0D,$34,$0E,$39,$0D,$35,$0E,$39,$0D,$35
        FCB $0E,$41,$0D,$37,$0E,$41,$0C,$37,$0E,$3A
        FCB $0D,$35,$0E,$3A,$0D,$35,$0E,$37,$0D,$34
        FCB $0E,$37,$0D,$34,$0E,$41,$0D,$37,$0E,$41
        FCB $0D,$37,$0E,$39,$0D,$35,$0E,$39,$0C,$35
        FCB $FF
; GAME OVER
T_OVER  FDB T_OVER1-T_OVER,T_OVER2-T_OVER,T_OVER3-T_OVER
T_OVER1 FCB $C4,$89,$52,$49,$45,$42,$4A,$47,$44,$41
        FCB $A4,$42,$00,$FE
T_OVER2 FCB $C2,$92,$32,$29,$27,$29,$A4,$22,$00,$FE
T_OVER3 FCB $C1,$92,$45,$42,$47,$44,$A4,$35,$00,$FE

; SOUNDS
S_MOVE  FCB 11,0,176,8,0,176,0
S_TURN  FCB 12,0,132,12,0,100,8,0,100,0
S_DROP  FCB 31,1,48,30,1,172,28,2,92,26,3,63
        FCB 23,3,255,0
S_ROW   FCB 14,0,176,10,0,176,14,0,141,10,0,141
        FCB 14,0,117,10,0,117,14,0,88,76,0,88
        FCB 74,0,88,71,0,88,0
S_FOUR  FCB 14,0,176,14,0,141,14,0,117,14,0,88
        FCB 14,0,176,14,0,141,14,0,117,14,0,88
        FCB 14,0,70,14,0,70,14,0,59,14,0,59
        FCB 78,0,44,76,0,44,74,0,44,72,0,44
        FCB 0
S_LEVEL FCB 78,0,117,32,0,0,78,0,117,32,0,0
        FCB 142,0,88,75,0,88,72,0,88,0

; COLOURS OF THE LETTERS IN THE THREE THIRDS
SHADES  FCB $F1,$F1,$F1,$E1,$E1,$E1,$E1,$11
        FCB $B1,$B1,$B1,$A1,$A1,$A1,$A1,$11
        FCB $71,$71,$71,$51,$51,$51,$51,$11

; CHARACTERS 0-10: EMPTY, SEVEN BLOCKS, LANDING
; PLACE, FLASH, BACKGROUND
PATS    FCB 0,0,0,0,0,0,0,1
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $FF,$80,$80,$80,$80,$80,$80,$FF
        FCB $AA,$01,$80,$01,$80,$01,$80,$55
        FCB $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        FCB $11,$22,$44,$88,$11,$22,$44,$88
COLS    FCB $41,$41,$41,$41,$41,$41,$41,$41
        FCB $F1,$F7,$F7,$F7,$F7,$F7,$F7,$51
        FCB $B1,$BA,$BA,$BA,$BA,$BA,$BA,$61
        FCB $F1,$FD,$FD,$FD,$FD,$FD,$FD,$41
        FCB $31,$32,$32,$32,$32,$32,$32,$C1
        FCB $91,$98,$98,$98,$98,$98,$98,$61
        FCB $71,$75,$75,$75,$75,$75,$75,$41
        FCB $F1,$FE,$FE,$FE,$FE,$FE,$FE,$51
        FCB $E1,$E1,$E1,$E1,$E1,$E1,$E1,$E1
        FCB $F1,$F1,$F1,$F1,$F1,$F1,$F1,$F1
        FCB $41,$41,$41,$41,$41,$41,$41,$41
PEND
