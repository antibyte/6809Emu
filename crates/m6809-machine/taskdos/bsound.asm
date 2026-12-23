; BSOUND - MUSIC AND SPEECH FOR BASIC.ASM
;
; EACH OF THE THREE VOICES HAS A QUEUE OF
; NOTES, WHICH TASKDOS EMPTIES 60 TIMES PER
; SECOND BY CALLING HOOKER. A NOTE HAS FOUR
; BYTES: PERIOD, LENGTH, LOUDNESS WITH FLAGS.

AYREG   EQU $FF60
AYVAL   EQU $FF61
SPEECH  EQU $FF50

SNON    EQU 220          ; WE HAVE THE CHIP
SNHOLD  EQU 221          ; THE VOICES WAIT
SNTK    EQU 222          ; TICKS SINCE THE LAST TIME
SNCH    EQU 223          ; VOICE 0-2
SNR     EQU 224          ; TICKS OF THE NOTE BEFORE
SNMIX   EQU 225
SNM     EQU 226          ; ITS BITS THERE
SNP     EQU 227          ; NOTE THAT GOES INTO A QUEUE
SNL     EQU 229
SNV     EQU 230
SNC     EQU 231
SNQ     EQU 232          ; VOICE OF PLAY, ITS NUMBER
SNT     EQU 234
SNF     EQU 236
SNW     EQU 237

; A VOICE IN VOICES
V_H     EQU 0            ; NEXT NOTE
V_T     EQU 1            ; END OF THE NOTES
V_LEFT  EQU 2            ; TICKS LEFT
V_GATE  EQU 3            ; SILENT FROM HERE ON
V_VOL   EQU 4
V_FLAG  EQU 5
V_CNT   EQU 6
; FLAGS: 128 NOISE, 64 NO TONE, 32 SHORT END,
; 16 FADES
; WHAT PLAY REMEMBERS OF A VOICE IN MSTATE
M_O     EQU 0            ; OCTAVE
M_L     EQU 1            ; LENGTH
M_W     EQU 2            ; WHOLE NOTE IN 1/64 TICKS
M_V     EQU 4            ; LOUDNESS WITH FLAGS
M_F     EQU 5            ; PART OF A TICK
M_PTR   EQU 6            ; REST OF THE TEXT
M_N     EQU 8

SNINIT  LDX <BASE
        LEAX MSTATE,X
SNI1    LDD #$0404       ; O4 L4 T120 V12
        STD M_O,X
        LDD #7680
        STD M_W,X
        LDD #$3C00
        STD M_V,X
        STB M_N,X
        LEAX 9,X
        INC <SNC
        LDA <SNC
        CMPA #3
        BNE SNI1
        CLR <SNC
        LDA #$3F
        STA <SNMIX
SNI2    RTS

; SILENCE, NOTHING LEFT
SILENT  LDX <BASE
        LEAX VOICES,X
        PSHS CC
        ORCC #$50
        LDB #24
SIL1    CLR ,X+
        DECB
        BNE SIL1
        PULS CC
        CLR <SNHOLD
        LDA <SNON
        BEQ SNI2
        CLR <SNON
        JMP ACLOSE
; TAKE THE CHIP. WITHOUT IT ALL GOES ON BUT
; IS NOT HEARD
SNOPEN  LDA <SNON
        BNE SNI2
        JSR AOPEN
        BCS SNI2
        LDA #$3F
        STA <SNMIX
        STA <SNON
        RTS

; ---- 60 TIMES PER SECOND, A=TICKS ----
MUSIC   LDB <SNHOLD
        BNE SNI2
        STA <SNTK
        LDX <BASE
        LEAU QUEUE,X
        LEAY VOICES,X
        CLR <SNCH
        LDA #9
        STA <SNM
MU1     LDB V_LEFT,Y
        BEQ MU2
        SUBB <SNTK
        BHI MU6
MU2     STB <SNR         ; NEXT NOTE
        LDB V_H,Y
        CMPB V_T,Y
        BEQ MU5
        LEAX ,U
        ABX
        ADDB #4
        STB V_H,Y
        LDA 2,X
        LDB <SNR
        BEQ MU3
        ADDA <SNR        ; IT STARTED A BIT EARLIER
        TFR A,B
        BCC MU2
        BEQ MU2
MU3     STA V_LEFT,Y
        LDB 3,X
        STB V_FLAG,Y
        CLRA
        BITB #32
        BEQ MU4
        LDA 2,X
        LSRA
        LSRA
        LSRA
        INCA
MU4     STA V_GATE,Y
        LDA #5
        STA V_CNT,Y
        LDA 3,X
        ANDA #15
        STA V_VOL,Y
        BSR MUTONE
        BSR MUVOL
        BRA MU8
MU5     CLR V_LEFT,Y
        LDA V_VOL,Y
        BEQ MU8
        CLR V_VOL,Y
        BRA MU7
MU6     STB V_LEFT,Y
        CMPB V_GATE,Y
        BHI MU6A
        CLR V_VOL,Y
        BRA MU7
MU6A    LDA V_FLAG,Y
        BITA #16
        BEQ MU8
        DEC V_CNT,Y
        BNE MU8
        LDA #5
        STA V_CNT,Y
        LDA V_VOL,Y
        CMPA #3
        BLS MU8
        DEC V_VOL,Y
MU7     BSR MUVOL
MU8     LEAY 8,Y
        LEAU 256,U
        ASL <SNM
        INC <SNCH
        LDA <SNCH
        CMPA #3
        LBNE MU1
        RTS
; LOUDNESS OF VOICE Y
MUVOL   LDA V_VOL,Y
        LDB <SNCH
        ADDB #8
MUREG   TST <SNON
        BEQ MUR1
        STB AYREG
        STA AYVAL
MUR1    RTS
; PERIOD OF NOTE X AND TONE OR NOISE
MUTONE  LDA <SNMIX
        ORA <SNM
        LDB 3,X
        BPL MUT1
        EORA <SNM        ; NOISE: BITS 3-5
        PSHS A
        LDA <SNM
        ANDA #7
        ORA ,S+
        PSHS A
        LDA 1,X
        LDB #6
        BSR MUREG
        PULS A
        BRA MUT2
MUT1    BITB #64
        BNE MUT2
        PSHS A
        LDA <SNM
        ANDA #7
        EORA ,S+
MUT2    STA <SNMIX
        LDB #7
        BSR MUREG
        LDB 3,X
        BITB #192
        BNE MUR1
        LDB <SNCH
        ASLB
        LDA 1,X
        BSR MUREG
        INCB
        LDA ,X
        BRA MUREG

; ---- NOTES INTO THE QUEUES ----
; VOICE B > Y=VOICE, X=QUEUE
VOICEB  LDX <BASE
        LEAY VOICES,X
        LEAX QUEUE,X
        TFR B,A
        ASLB
        ASLB
        ASLB
        LEAY B,Y
        CLRB
        LEAX D,X
        RTS
; ROOM IN QUEUE Y > B, 255 IF IT IS EMPTY
SNROOM  LDB V_H,Y
        SUBB V_T,Y
        DECB
        RTS
; NOTE SNP, SNL, SNV TO VOICE Y, QUEUE X
PUTNT   LDB V_T,Y
        ABX
        LDD <SNP
        STD ,X
        LDA <SNL
        LDB <SNV
        STD 2,X
        LDB V_T,Y
        ADDB #4
        STB V_T,Y
        RTS

; SOUND HERTZ,TICKS[,LOUDNESS[,VOICE]]
S_SOUND LBSR EVNUM
        LDA <FAX
        BEQ SOU1
        LEAX K_CLK,PCR
        LBSR FLDB
        LBSR FDIV
        LEAX K_HALF,PCR
        LBSR FADDX
        LBSR FTOI
        CMPD #4095
        LBHI E_VALUE
        LDX #0
        BRA SOU2
SOU1    LDX #64          ; 0: REST
SOU2    PSHS D,X
        BRA SOU3
; NOISE 0-31,TICKS[,LOUDNESS[,VOICE]]
S_NOISE LBSR EVBYTE
        CMPB #31
        LBHI E_VALUE
        LDX #128
        PSHS D,X
SOU3    LBSR NEEDCM
        LBSR EVINT
        TSTA
        LBMI E_VALUE
        PSHS D
        LDB #15
        LBSR COMMA
        BNE SOU4
        LBSR EVBYTE
        CMPB #15
        LBHI E_VALUE
SOU4    ORB 5,S
        STB 5,S
        CLRB
        LBSR COMMA
        BNE SOU5
        LBSR EVBYTE
        DECB
        CMPB #2
        LBHI E_VALUE
SOU5    BSR SNOPEN2
        PULS D,X,U
        STX <SNP
        PSHS Y
        PSHS D
        LDB <SNQ
        LBSR VOICEB
        TFR U,D
        STB <SNV
SOU6    LDD ,S
        BEQ SOU9
        CMPD #255
        BLS SOU7
        LDD #255
SOU7    STB <SNL
        NEGB
        LDA #$FF
        ADDD ,S
        STD ,S
SOU8    LBSR SNROOM
        CMPB #4
        BHS SOU8A
        BSR SNSLP
        BNE SOU9
        BRA SOU8
SOU8A   PSHS X
        LBSR PUTNT
        PULS X
        BRA SOU6
SOU9    PULS D
        PULS Y,PC
SNOPEN2 STB <SNQ
        LBRA SNOPEN
; WAIT A BIT; NOT ZERO: BREAK
SNSLP   LDD #2
        JSR SLEEP
        LDA <BRKF
        RTS
K_CLK   FCB $90,$74,$24,0,0 ; 62500

; PLAYS OR SPEAKS SOMETHING? NOT ZERO: YES
PLAYS   LDX <BASE
        LDA VOICES+V_H,X
        CMPA VOICES+V_T,X
        BNE PLS1
        LDA VOICES+8+V_H,X
        CMPA VOICES+8+V_T,X
        BNE PLS1
        LDA VOICES+16+V_H,X
        CMPA VOICES+16+V_T,X
        BNE PLS1
        LDA VOICES+V_LEFT,X
        ORA VOICES+8+V_LEFT,X
        ORA VOICES+16+V_LEFT,X
PLS1    RTS
PLAYW   BSR PLAYS
        BEQ PLS1
        BSR SNSLP
        BEQ PLAYW
        RTS
SPKW    JSR TALKS
        TSTA
        BEQ PLS1
        BSR SNSLP
        BEQ SPKW
        RTS
; UNTIL ALL IS SILENT
SNWAIT  BSR PLAYW
        BNE PLS1
        BRA SPKW
; PLAY(0)
F_PLAY  LBSR PARENS
        BSR PLAYS
FPL1    LBNE TRUE
        LBRA FALSE
F_SAY   LBSR PARENS
        JSR TALKS
        TSTA
        BRA FPL1

; PLAY "VOICE1"[,"VOICE2"[,"VOICE3"]]
S_PLAY  LBSR ATEND
        BEQ PLAYW
        LDX #0           ; THE TEXTS FIRST
        PSHS X
        PSHS X
        PSHS X
        LEAU ,S
PLY1    LBSR SKIPB
        CMPA #',
        BEQ PLY2
        PSHS U
        LBSR EVTEXT
        PULS U
        LDX <SDP
        STX ,U
PLY2    LEAU 2,U
        LBSR COMMA
        BNE PLY3
        LEAX 6,S
        PSHS X
        CMPU ,S++
        BNE PLY1
        LBRA E_SYN
PLY3    STY <ITP
        LDX <BASE
        LEAX MSTATE,X
        LEAU ,S
        LDB #3
PLY4    PSHS B
        LDY ,U++
        BEQ PLY5
        LDA ,Y
        LDY 1,Y
        STY M_PTR,X
PLY4A   STA M_N,X
        LEAX 9,X
        PULS B
        DECB
        BNE PLY4
        BRA PLY6
PLY5    CLRA
        BRA PLY4A
PLY6    LEAS 6,S
        LBSR SNOPEN
        LBSR PLAYS
        BNE PLY7
        INC <SNHOLD      ; ALL START TOGETHER
PLY7    CLR <SNT
        CLR <SNF
PLY8    LDB <SNT         ; FILL ALL QUEUES
        LDA #9
        MUL
        LDX <BASE
        LEAX MSTATE,X
        ABX
        LEAU ,X
        LDB <SNT
        BSR MML
        LDA M_N,U
        ORA <SNF
        STA <SNF
        INC <SNT
        LDA <SNT
        CMPA #3
        BNE PLY8
        CLR <SNHOLD
        LDA <SNF
        BEQ PLY9
        BSR SNSLP2
        BEQ PLY7
PLY9    LDY <ITP
        RTS
SNSLP2  LBRA SNSLP

; READ TEXT OF VOICE U, NUMBER B, UNTIL ITS END
; OR UNTIL THE QUEUE IS FULL
MML     LBSR VOICEB
        STX <SNQ
        LDB M_N,U
        STB <GSL
        LDX M_PTR,U
        STX <GSP
MML1    LBSR SNROOM
        CMPB #16
        BLO MML2
        LBSR GETCH
        BEQ MML2
        LEAX MMLC,PCR
MML3    CMPA ,X
        BEQ MML4
        LEAX 3,X
        TST ,X
        BNE MML3
        SUBA #'A
        CMPA #6
        LBHI E_VALUE
        LEAX SEMIS,PCR
        LDA A,X
        LBSR NOTE
        BRA MML1
MML4    LDD 1,X
        LEAX MMLC,PCR
        JSR D,X
        BRA MML1
MML2    LDX <GSP
        STX M_PTR,U
        LDB <GSL
        STB M_N,U
        RTS
MMLC    FCB 'O
        FDB MMO-MMLC
        FCB '<
        FDB MMDN-MMLC
        FCB '>
        FDB MMUP-MMLC
        FCB 'L
        FDB MML_-MMLC
        FCB 'T
        FDB MMT-MMLC
        FCB 'V
        FDB MMV-MMLC
        FCB 'R
        FDB MMR-MMLC
        FCB 'P
        FDB MMR-MMLC
        FCB 'S
        FDB MMS-MMLC
        FCB 0
SEMIS   FCB 9,11,0,2,4,5,7
MMO     LBSR GETNUM
        BCS MMERR
        TSTB
        BEQ MMERR
MMO1    CMPB #8
        BHI MMERR
        STB M_O,U
        RTS
MMDN    LDB M_O,U
        DECB
        BEQ MMERR
        BRA MMO1
MMUP    LDB M_O,U
        INCB
        BRA MMO1
MML_    LBSR GETNUM
        BCS MMERR
        TSTB
        BEQ MMERR
        CMPB #64
        BHI MMERR
        STB M_L,U
        RTS
MMV     LBSR GETNUM
        BCS MMERR
        CMPB #15
        BHI MMERR
        LDA M_V,U
        ANDA #$F0
        PSHS A
        ORB ,S+
        STB M_V,U
        RTS
; S0 EVEN, S1 SHORT END, S2 FADES, S3 BOTH
MMS     LBSR GETNUM
        BCS MMERR
        CMPB #3
        BHI MMERR
        LDA #32
        LSRB
        BCS MMS1
        CLRA
MMS1    LSRB
        BCC MMS2
        ORA #16
MMS2    LDB M_V,U
        ANDB #15
        PSHS B
        ORA ,S+
        STA M_V,U
        RTS
MMERR   LBRA E_VALUE
; TEMPO: QUARTERS PER MINUTE
MMT     LBSR GETNUM
        BCS MMERR
        CMPB #32
        BLO MMERR
        STB <TB
        LDD #57600
        BSR DIVD
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        STD M_W,U
        LDB <SNW         ; THE REST
        LDA #16
        MUL
        BSR DIVD
        ADDD M_W,U
        STD M_W,U
        RTS
; D/TB > D, REST SNW
DIVD    PSHS X
        CLR <SNW
        LDX #16
DIV1    ASLB
        ROLA
        ROL <SNW
        BCS DIV2
        PSHS A
        LDA <SNW
        CMPA <TB
        PULS A
        BLO DIV3
DIV2    PSHS A
        LDA <SNW
        SUBA <TB
        STA <SNW
        PULS A
        INCB
DIV3    LEAX -1,X
        BNE DIV1
        PULS X,PC

MMR     LDA #64
        STA <SNV
        LDD #0
        STD <SNP
        BRA NOT4
; NOTE A (0 IS C) WITH # + OR -
NOTE    PSHS A
        LBSR GETCH
        BEQ NOT2
        CMPA #'#
        BEQ NOT1
        CMPA #'+
        BEQ NOT1
        CMPA #'-
        BEQ NOT0
        LBSR UNGET
        BRA NOT2
NOT0    DEC ,S
        BRA NOT2
NOT1    INC ,S
NOT2    LDB M_O,U        ; HALF TONES FROM O1 C ON
        DECB
        LDA #12
        MUL
        ADDB ,S+
        BPL NOT2A
        CLRB
NOT2A   CLRA
NOT3    SUBB #12
        BCS NOT3A
        INCA
        BRA NOT3
NOT3A   ADDB #12
        PSHS A
        ASLB
        LEAX PERIOD,PCR
        LDD B,X
NOT3B   DEC ,S
        BMI NOT3C
        LSRA
        RORB
        BRA NOT3B
NOT3C   LEAS 1,S
        ADCB #0
        ADCA #0
        STD <SNP
        LDA M_V,U
        STA <SNV
NOT4    LBSR GETNUM      ; LENGTH
        BCS NOT5
        TSTB
        LBEQ MMERR
        BRA NOT6
NOT5    LDB M_L,U
NOT6    STB <TB
        LDD M_W,U
        LBSR DIVD
        TFR D,X
        PSHS D           ; WITH POINTS
NOT7    PSHS X
        LBSR GETCH
        PULS X
        BEQ NOT9
        CMPA #'.
        BNE NOT8
        LDD ,S
        LSRA
        RORB
        STD ,S
        LEAX D,X
        BRA NOT7
NOT8    PSHS X
        LBSR UNGET
        PULS X
NOT9    LEAS 2,S
        TFR X,D
        ADDB M_F,U
        ADCA #0
        PSHS B
        ANDB #63
        STB M_F,U
        PULS B
        ASLB             ; /64
        ROLA
        ROL ,-S
        ASLB
        ROLA
        ROL ,S
        TFR A,B
        LDA ,S+
        ANDA #3
NOT10   CMPD #255        ; ONE NOTE IN PARTS
        BLS NOT11
        PSHS D
        LDB #255
        STB <SNL
        LDB <SNV
        PSHS B
        ANDB #$DF
        STB <SNV
        LDX <SNQ
        LBSR PUTNT
        PULS B
        STB <SNV
        PULS D
        SUBD #255
        BRA NOT10
NOT11   TSTB
        BEQ NOT12
        STB <SNL
        LDX <SNQ
        LBRA PUTNT
NOT12   RTS
; PERIODS OF C TO B IN OCTAVE 1
PERIOD  FDB 1911,1804,1703,1607,1517,1432
        FDB 1351,1276,1204,1136,1073,1012

; ---- SPEECH ----
; SAY "TEXT", SAY 27,7,45: SINGLE SOUNDS,
; SAY: WAIT UNTIL IT IS DONE
S_SAY   LBSR ATEND
        LBEQ SPKW
        CLR <SNF
SAY1    LBSR EVAL
        LDA <VT
        BEQ SAY4
        LBSR UNTEXT
        LEAU ,X
        LDX <BASE
        LEAX LBUF,X
        PSHS X
        LBSR COPYB
        CLR ,X
        PULS X
        JSR SAY
        LBCS E_DOS
        CLR <SNF
        BRA SAY7
SAY4    LBSR ARGB        ; ONE SOUND
        CMPB #63
        LBHI E_VALUE
        PSHS B
        LDA <SNF
        BNE SAY5
        INC <SNF
        LDA SPEECH+3
        ANDA #$FC
        BEQ SAY4A
        LDB #19
        LBRA E_DOS
SAY4A   LBSR SPKW
SAY5    LDA SPEECH
        LSRA
        BCS SAY6
        LDD #1
        JSR SLEEP
        LDA <BRKF
        BEQ SAY5
SAY6    PULS B
        STB SPEECH
SAY7    LBSR COMMA
        BEQ SAY1
        RTS
