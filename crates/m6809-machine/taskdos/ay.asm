; AY - MUSIC AND SOUNDS FOR THE SOUND
; CHIP AY-3-8910. WRITE
;         INCLUDE AY
; BEHIND THE FDB LINE OF THE PROGRAM.
; DP:208-255 BELONG TO IT.
;
; CALL ASTART ONCE AND SOUND 60 TIMES PER
; SECOND; FRAME IN VDP.ASM DOES BOTH FOR
; GAMES. WITHOUT THE CHIP ALL IS SILENT,
; BUT TUNES TAKE THEIR TIME.
;
; A TUNE STARTS WITH THREE FDB: THE OFFSETS
; OF ITS VOICES, 0 = NONE. A VOICE IS MADE
; OF BYTES:
;   $10-$7B  NOTE: OCTAVE, THEN 0 FOR C TO
;            11 FOR B. $49 HAS 440 HZ
;   0        REST
;   12 13 14 HAT, SNARE, DRUM
;   $80+N    THE NEXT NOTES LAST N/60 S
;   $C0+N    THEIR SHAPE, 0-4 IN FORMS
;   $FE      THE END
;   $FF      AGAIN FROM THE START
;
; A SOUND TAKES THE THIRD VOICE MEANWHILE.
; IT IS MADE OF STEPS OF THREE BYTES AND A
; 0 AT THE END:
;   LOUDNESS 0-15, +16 NOISE, +32 NO TONE,
;     +64 2, +128 3, +192 4 PICTURES LONG
;   PERIOD, HIGH AND LOW BYTE: 62500/HZ.
;     THE LAST 5 BITS ARE THAT OF THE NOISE

VOICES  EQU $D0          ; 0: THE TUNE HAS ENDED
V_PTR   EQU 0            ; NEXT BYTE
V_TOP   EQU 2
V_LEN   EQU 4
V_WAIT  EQU 5
V_SHAPE EQU 6
V_POS   EQU 7            ; PLACE IN FORMS, 0 SILENT
V_PER   EQU 8
SNDP    EQU $EE          ; NEXT STEP OF THE SOUND OR 0
SNDL    EQU $F0          ; SNDP AS WE LEFT IT
SNDW    EQU $F2
SNDV    EQU $F3
SNDF    EQU $F4
AYON    EQU $F6          ; WE HAVE THE CHIP
HOLD    EQU $F7          ; NOT 0: EVERYTHING WAITS
MUTED   EQU $F8          ; NOT 0: SOUNDS, BUT NO MUSIC
CHAN    EQU $F9
MBIT    EQU $FA
MIX     EQU $FB
PER     EQU $FC
NOI     EQU $FE

ASTART  PSHS D
        JSR AOPEN
        BCS AST1
        INC <AYON
AST1    PULS D,PC

; NO MUSIC AND NO SOUND FROM NOW ON
HUSH    PSHS X
        LEAX NOTUNE,PCR
        BSR TUNE
        LDX #0
        STX <SNDP
        BSR SOUND
        PULS X,PC
NOTUNE  FDB 0,0,0

; START THE TUNE X
TUNE    PSHS D,X,Y
        TFR DP,A
        LDB #VOICES
        TFR D,Y
TU1     LDD ,X++
        BEQ TU2
        ADDD 2,S
TU2     STD V_PTR,Y
        STD V_TOP,Y
        LDD #$0801
        STD V_LEN,Y
        LDD #0
        STD V_SHAPE,Y
        LEAY 10,Y
        TFR Y,D
        CMPB #SNDP
        BNE TU1
        PULS D,X,Y,PC

; ONE PICTURE OF MUSIC AND SOUND
SOUND   PSHS D,X,Y
        LDA <HOLD
        BEQ SO2
        LDD #$0008       ; ALL VOICES SILENT
SO1     LBSR PUT
        INCB
        CMPB #11
        BNE SO1
        PULS D,X,Y,PC

SO2     LDX <SNDP        ; NEXT STEP OF THE SOUND
        CMPX <SNDL
        BNE SO3          ; IT IS A NEW ONE
        LEAX ,X
        BEQ SO6
        DEC <SNDW
        BNE SO6
SO3     LEAX ,X
        BEQ SO5
        LDA ,X+
        BNE SO4
        LDX #0
        BRA SO5
SO4     STA <SNDV
        CLRB
        LSLA
        ROLB
        LSLA
        ROLB
        INCB
        STB <SNDW
        LDD ,X++
        STD <SNDF
SO5     STX <SNDP
        STX <SNDL

SO6     LDD #$013F       ; NOW THE THREE VOICES
        STD <MBIT
        CLR <CHAN
        TFR DP,A
        LDB #VOICES
        TFR D,Y
SO7     LBSR NOTE
        LDX <SNDP
        BEQ SO8
        LDB <CHAN
        CMPB #2
        BNE SO8
        LDD <SNDF
        STD <PER
        STB <NOI
        LDA <SNDV
SO8     PSHS A
        LDB <CHAN
        ADDB #8
        ANDA #15
        BSR PUT          ; LOUDNESS
        TSTA
        BEQ SO11
        LDA ,S
        LDB <MBIT
        BITA #32
        BNE SO9
        EORB <MIX        ; TONE ON
        STB <MIX
SO9     BITA #16
        BEQ SO10
        LDB <MBIT
        LSLB
        LSLB
        LSLB
        EORB <MIX        ; NOISE ON
        STB <MIX
        LDA <NOI
        LDB #6
        BSR PUT
SO10    LDB <CHAN
        LSLB
        LDA <PER+1
        BSR PUT
        INCB
        LDA <PER
        BSR PUT
SO11    LEAS 1,S
        LEAY 10,Y
        LSL <MBIT
        INC <CHAN
        LDA <CHAN
        CMPA #3
        BNE SO7
        LDA <MIX
        LDB #7
        BSR PUT
        PULS D,X,Y,PC

; A=VALUE FOR REGISTER B, IF IT IS OUR CHIP
PUT     TST <AYON
        BEQ PUT1
        JSR AREG
PUT1    RTS

; NEXT PICTURE OF VOICE Y
; > A=LOUDNESS AS IN A SOUND, PER, NOI
NOTE    LDX V_PTR,Y
        BEQ NO7
        DEC V_WAIT,Y
        BNE NO7
NO1     LDB ,X+
        BPL NO4
        CMPB #$FE
        BHI NO3
        BEQ NO2
        TFR B,A
        ANDA #63
        BITB #64
        BNE NO1A
        STA V_LEN,Y
        BRA NO1
NO1A    STA V_SHAPE,Y
        BRA NO1
NO2     LDX #0           ; THE END
        STX V_PTR,Y
        CLR V_POS,Y
        BRA NO7
NO3     LDX V_TOP,Y      ; AGAIN
        BRA NO1
NO4     STX V_PTR,Y
        LDA V_LEN,Y
        STA V_WAIT,Y
        CLR V_POS,Y
        TSTB
        BEQ NO7
        CMPB #16
        BHS NO5
        SUBB #7          ; DRUMS: SHAPES 5-7
        LDX #833
        STX V_PER,Y
        TFR B,A
        BRA NO6A
NO5     PSHS B
        ANDB #15
        LSLB
        LEAX TUNING,PCR
        LDD B,X
        LSR ,S
        LSR ,S
        LSR ,S
        LSR ,S
NO6     LSRA             ; HALF OF IT FOR EACH OCTAVE
        RORB
        DEC ,S
        BNE NO6
        LEAS 1,S
        ADCB #0
        ADCA #0
        STD V_PER,Y
        LDA V_SHAPE,Y
NO6A    LDB #16
        MUL
        INCB
        STB V_POS,Y
NO7     LDD V_PER,Y
        STD <PER
        LDB V_POS,Y
        BEQ NO9
        LEAX FORMS,PCR
        LDA B,X
        INCB
        BITB #15
        BEQ NO8          ; THE LAST LOUDNESS STAYS
        STB V_POS,Y
NO8     DECB
        ANDB #$F0
        LDB B,X
        STB <NOI
        TST <MUTED
        BEQ NO10
NO9     CLRA
NO10    RTS

; PERIODS OF C TO B IN OCTAVE 0
TUNING  FDB 3822,3608,3405,3214,3034,2863
        FDB 2703,2551,2408,2273,2145,2025

; SHAPES: PERIOD OF THE NOISE, THEN THE
; LOUDNESS IN THE FIRST 15 PICTURES. 0 LEAD,
; 1 PLUCK, 2 BASS, 3 SOFT, 4 BELL, 5 HAT,
; 6 SNARE, 7 DRUM
FORMS   FCB 0,13,13,12,12,11,11,10,10,10,9,9,9,8,8,8
        FCB 0,11,10,9,8,7,6,5,4,3,2,1,0,0,0,0
        FCB 0,13,13,12,11,10,10,9,9,8,8,7,6,5,3,0
        FCB 0,5,6,7,8,8,8,8,8,8,8,8,8,8,8,7
        FCB 0,14,13,12,11,10,9,9,8,8,7,7,6,6,5,5
        FCB 3,56,53,50,0,0,0,0,0,0,0,0,0,0,0,0
        FCB 12,60,58,56,54,52,50,49,0,0,0,0,0,0,0,0
        FCB 31,30,13,11,8,5,2,0,0,0,0,0,0,0,0,0
