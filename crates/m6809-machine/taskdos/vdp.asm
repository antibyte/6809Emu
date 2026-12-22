; VDP - PICTURE, TEXT, KEYS AND SOUND FOR
; GAMES ON THE VIDEO CHIP. WRITE
;         INCLUDE VDP
; BEHIND THE FDB LINE OF THE PROGRAM.
; DP:0-15 BELONG TO IT.
;
; THE CHIP IS IN ITS MODE GRAPHICS 2:
; EVERY LINE OF A CHARACTER HAS TWO
; COLOURS, AND EACH THIRD OF THE SCREEN
; HAS ITS OWN CHARACTERS.

SEED    EQU 0
SNDP    EQU 2            ; NEXT NOTE
KEYNOW  EQU 4            ; KEYS THAT ARE DOWN
HIT     EQU 5            ; KEYS THAT WENT DOWN
LETTER  EQU 6            ; ANY OTHER KEY
FRAMES  EQU 7            ; COUNTS PICTURES
TMP     EQU 8

VPAT    EQU $0000        ; VIDEO MEMORY
VNAM    EQU $1800
VSPR    EQU $1B00
VCOL    EQU $2000
VSPAT   EQU $3800

VREGS   FCB $02,$82,$06,$FF,$03,$36,$07,$01

; TAKE THE CHIP AND LOAD THE CHARACTERS
; 32-103. X=COLOURS
; OF THE 8 LINES OF A LETTER, FOR EACH THIRD.
; THE PICTURE IS STILL OFF. ENDS THE PROGRAM
; IF THERE IS NO CHIP.
VSTART  PSHS X
        LEAX VREGS,PCR
        JSR VOPEN
        BCC VST1
        JSR PERROR
        JMP EXIT
VST1    JSR TICKS
        ORB #1
        STD <SEED
        LDA #$3C         ; SOUND ON
        STA $FF23
        LDX #VSPR        ; NO SPRITES
        LDY #1
        LDA #208
        JSR VFILL
        LEAX FONT,PCR
VST2    LDB ,X+          ; FIRST LETTER
        BEQ VST4
        LDA #8
        MUL
        TFR D,U
        LDA ,X+
        STA <TMP
VST3    LDY #7
        BSR TILES
        LEAX 7,X
        LEAU 8,U
        DEC <TMP
        BNE VST3
        BRA VST2
VST4    LEAX EDGE,PCR
        LDU #VPAT+$0300
        LDY #64
        LBSR TILES
        LEAX EDGEC,PCR
        LDU #VCOL+$0300
        LBSR TILES
        PULS X
        LDU #VCOL+$0100
VST5    LDY #8           ; CHARACTERS 32-95
        JSR VWRITE
        LEAU 8,U
        TFR U,D
        ANDA #7
        CMPA #3
        BNE VST5
        LEAX 8,X
        LEAU $0600,U
        CMPU #VCOL+$1900
        BNE VST5
        RTS

; Y BYTES FROM X TO U IN THE PATTERNS OR
; COLOURS OF ALL THREE THIRDS
TILES   PSHS U
        JSR VWRITE
        LEAU $0800,U
        JSR VWRITE
        LEAU $0800,U
        JSR VWRITE
        PULS U,PC

; TEXT X AT U
PRINT   PSHS D,X,Y
        LDY #0
PRI1    LDA ,X+
        BEQ PRI2
        LEAY 1,Y
        BRA PRI1
PRI2    LDX 2,S
        LEAY ,Y
        BEQ PRI3
        JSR VWRITE
PRI3    PULS D,X,Y,PC

; B BYTES WITH TWO DIGITS EACH FROM X AT U
NUMBER  PSHS D,X
NUM1    LDA ,X
        LSRA
        LSRA
        LSRA
        LSRA
        BSR NUM2
        LDA ,X+
        ANDA #15
        BSR NUM2
        DECB
        BNE NUM1
        PULS D,X,PC
NUM2    ADDA #'0

; CHARACTER A AT U, WHICH MOVES ON
PUTAT   PSHS X,Y
        TFR U,X
        LDY #1
        JSR VFILL
        LEAU 1,U
        PULS X,Y,PC

; ADD THE FOUR DIGITS D TO THE SIX AT X
ADDBCD  PSHS D
        ADDB 2,X
        TFR B,A
        DAA
        STA 2,X
        LDA ,S
        ADCA 1,X
        DAA
        STA 1,X
        LDA #0
        ADCA ,X
        DAA
        STA ,X
        PULS D,PC

; > A
RANDOM  PSHS B
        LDD <SEED
        LSLB
        ROLA
        BCC RAN1
        EORB #$2D
RAN1    STD <SEED
        LSLB
        ROLA
        BCC RAN2
        EORB #$2D
RAN2    STD <SEED
        PSHS B
        ADDA ,S+
        ADDA <FRAMES
        PULS B,PC

; ONE NOTE OF THE SOUND, THEN WAIT FOR THE END
; OF THE PICTURE AND LOOK AT THE KEYS. SOUNDS
; ARE BYTES: PERIOD, 1 NOTHING, 0 THE END. HALF
; OF THE TIME AT MOST GOES INTO THEM, THE REST
; IS LEFT TO OTHER PROGRAMS. WHILE ANOTHER
; SCREEN IS IN FRONT, THE GAME WAITS UNSEEN.
FRAME   PSHS D,X,Y
        LDX <SNDP
        BEQ FRA5
        LDB ,X+
        BNE FRA1
        LDX #0
FRA1    STX <SNDP
        CMPB #2
        BLO FRA5
        PSHS B
        LDY #350
FRA2    LDA $FF20
        EORA #$60
        STA $FF20
        LDB ,S
FRA3    LEAY -1,Y        ; 21 CYCLES EACH
        BEQ FRA4
        LDA $FF71
        BMI FRA4
        DECB
        BNE FRA3
        BRA FRA2
FRA4    PULS B
        TSTA             ; THE PICTURE HAS ENDED
        BMI FRA6
FRA5    JSR VSYNC
FRA6    JSR HELD
        BCC FRA8
        LDD #$8201       ; PICTURE OFF
        JSR VREG
FRA0    JSR VSYNC
        JSR HELD
        BCS FRA0
        LDD #$E201       ; AND ON AGAIN
        JSR VREG
        CLRA
FRA8    TFR A,B
        EORA <KEYNOW
        STB <KEYNOW
        ANDA <KEYNOW
        STA <HIT
        INC <FRAMES
        CLR <LETTER
FRA7    JSR KEY
        TSTA
        BEQ FRA9
        CMPA #'A
        BLO FRA7
        ANDA #$5F
        STA <LETTER
        BRA FRA7
FRA9    PULS D,X,Y,PC

; FRAME AT U, A COLUMNS AND B ROWS, EMPTY
BOX     PSHS D,X,U
        LDA #96
        LDB #97
        BSR BX3
        DEC 1,S
BX1     LEAU 32,U
        DEC 1,S
        BEQ BX2
        LDA #99
        LDB #32
        BSR BX3
        BRA BX1
BX2     LDA #101
        LDB #102
        BSR BX3
        PULS D,X,U,PC
; ONE ROW: A, THEN B SEVERAL TIMES, THEN A+2
; (A+1 IS B AT TOP AND BOTTOM)
BX3     PSHS A,B,U
        LBSR PUTAT
        LDB 6,S          ; COLUMNS
        SUBB #2
        CLRA
        TFR D,Y
        LEAX ,U
        LEAU D,U
        LDA 1,S
        JSR VFILL
        LDA ,S
        CMPA #99
        BNE BX4
        DECA
BX4     ADDA #2
        LBSR PUTAT
        PULS A,B,U,PC

; ITS CORNERS AND SIDES: CHARACTERS 96-103
EDGE    FCB $3F,$40,$9F,$A0,$A0,$A0,$A0,$A0
        FCB $FF,0,$FF,0,0,0,0,0
        FCB $FC,$02,$F9,$05,$05,$05,$05,$05
        FCB $A0,$A0,$A0,$A0,$A0,$A0,$A0,$A0
        FCB $05,$05,$05,$05,$05,$05,$05,$05
        FCB $A0,$A0,$A0,$A0,$A0,$9F,$40,$3F
        FCB 0,0,0,0,0,$FF,0,$FF
        FCB $05,$05,$05,$05,$05,$F9,$02,$FC
EDGEC   FCB $71,$71,$51,$51,$51,$51,$51,$51
        FCB $71,$71,$51,$51,$51,$51,$51,$51
        FCB $71,$71,$51,$51,$51,$51,$51,$51
        FCB $51,$51,$51,$51,$51,$51,$51,$51
        FCB $51,$51,$51,$51,$51,$51,$51,$51
        FCB $51,$51,$51,$51,$51,$51,$41,$41
        FCB $51,$51,$51,$51,$51,$51,$41,$41
        FCB $51,$51,$51,$51,$51,$51,$41,$41

; CHARACTERS: FIRST ONE, COUNT, 7 LINES EACH
FONT    FCB 45,14
        FCB 0,0,0,$7C,0,0,0
        FCB 0,0,0,0,0,$30,$30
        FCB $06,$06,$0C,$18,$30,$60,$60
        FCB $7C,$CE,$D6,$EE,$E6,$C6,$7C
        FCB $30,$70,$30,$30,$30,$30,$FC
        FCB $7C,$C6,$0E,$3C,$70,$E0,$FE
        FCB $7C,$C6,$06,$3C,$06,$C6,$7C
        FCB $18,$38,$58,$D8,$FE,$18,$18
        FCB $FC,$C0,$FC,$06,$06,$C6,$7C
        FCB $78,$C0,$FC,$C6,$C6,$C6,$7C
        FCB $FE,$06,$0C,$18,$30,$30,$30
        FCB $7C,$C6,$C6,$7C,$C6,$C6,$7C
        FCB $7C,$C6,$C6,$7E,$06,$0C,$78
        FCB 0,$30,$30,0,$30,$30,0
        FCB 65,26
        FCB $38,$6C,$C6,$C6,$FE,$C6,$C6
        FCB $FC,$C6,$C6,$FC,$C6,$C6,$FC
        FCB $7C,$C6,$C0,$C0,$C0,$C6,$7C
        FCB $F8,$CC,$C6,$C6,$C6,$CC,$F8
        FCB $FE,$C0,$C0,$F8,$C0,$C0,$FE
        FCB $FE,$C0,$C0,$F8,$C0,$C0,$C0
        FCB $7C,$C6,$C0,$DE,$C6,$C6,$7E
        FCB $C6,$C6,$C6,$FE,$C6,$C6,$C6
        FCB $FC,$30,$30,$30,$30,$30,$FC
        FCB $1E,$06,$06,$06,$06,$C6,$7C
        FCB $C6,$CC,$D8,$F0,$D8,$CC,$C6
        FCB $C0,$C0,$C0,$C0,$C0,$C0,$FE
        FCB $C6,$EE,$FE,$D6,$C6,$C6,$C6
        FCB $C6,$E6,$F6,$DE,$CE,$C6,$C6
        FCB $7C,$C6,$C6,$C6,$C6,$C6,$7C
        FCB $FC,$C6,$C6,$FC,$C0,$C0,$C0
        FCB $7C,$C6,$C6,$D6,$CE,$CC,$76
        FCB $FC,$C6,$C6,$FC,$D8,$CC,$C6
        FCB $7C,$C6,$C0,$7C,$06,$C6,$7C
        FCB $FC,$30,$30,$30,$30,$30,$30
        FCB $C6,$C6,$C6,$C6,$C6,$C6,$7C
        FCB $C6,$C6,$C6,$C6,$6C,$38,$10
        FCB $C6,$C6,$C6,$D6,$FE,$EE,$C6
        FCB $C6,$EE,$7C,$38,$7C,$EE,$C6
        FCB $CC,$CC,$CC,$78,$30,$30,$30
        FCB $FE,$0E,$1C,$38,$70,$E0,$FE
        FCB 33,1
        FCB $30,$30,$30,$30,0,$30,$30
        FCB 0
