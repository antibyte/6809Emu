; BGRAPH - PICTURES ON THE VIDEO CHIP FOR
; BASIC.ASM
;
; THE PICTURE HAS 256*192 POINTS. EIGHT OF
; THEM SIDE BY SIDE SHARE A COLOUR, AND ONE
; FOR THE POINTS THAT ARE NOT SET.

VDATA   EQU $FF70
VCTRL   EQU $FF71

GON     EQU 160          ; THERE IS A PICTURE
GFG     EQU 161          ; COLOURS: POINTS, REST, FRAME
GBG     EQU 162
GBD     EQU 163
GMOD    EQU 164          ; SIZE OF THE SPRITES 0-3
GOP     EQU 165          ; 0 SET, 1 CLEAR
GX      EQU 166          ; THIS POINT
GY      EQU 168
GX2     EQU 170
GY2     EQU 172
GLX     EQU 174          ; LAST POINT
GLY     EQU 176
GAD     EQU 178
GMSK    EQU 180
GT      EQU 181
MAJ     EQU 182          ; LINE: THE LONG DIRECTION
MIN     EQU 184
SMAJ    EQU 186
SMIN    EQU 188
DMAJ    EQU 190
DMIN    EQU 192
GERR    EQU 194
GCNT    EQU 196
GCX     EQU 198          ; CIRCLE
GCY     EQU 200
GCA     EQU 202
GCD     EQU 204
GAS     EQU 206          ; ASPECT*256
GAF     EQU 208          ; 1 Y SMALLER, 2 X SMALLER
GCOL    EQU 209          ; COLOUR*16
GSP     EQU 210          ; TEXT OF DRAW
GSL     EQU 212
GSC     EQU 213          ; ITS SCALE
GBF     EQU 214          ; 1 DO NOT DRAW, 2 COME BACK
GPS     EQU 215          ; STACK OF PAINT
GXA     EQU 217
GXB     EQU 218
GSZ     EQU 219

GRINIT  LDD #$0F01
        STD <GFG
        LDA #1
        STA <GBD
        LDA #4
        STA <GSC
        RTS

; SCREEN 1[,SPRITES], SCREEN 0
S_SCREEN LBSR EVBYTE
        PSHS B
        LBSR COMMA
        BNE SCR1
        LBSR EVBYTE
        ANDB #3
        STB <GMOD
SCR1    PULS B
        TSTB
        BNE GSTART
GOFF    LDA <GON
        LBEQ GOF1
        CLR <GON
        JMP VCLOSE
; THE PICTURE STAYS UNTIL A KEY IS PRESSED
GEND    LDA <GON
        LBEQ GOF1
        LBSR FLUSHK
        LBSR PAU3
        BRA GOFF
; PICTURE ON IF IT IS NOT YET
GNEED   LDA <GON
        LBNE GOF1
GSTART  PSHS Y
        LDA <GBD
        PSHS A
        LDX #$3607
        PSHS X
        LDX #$FF03
        PSHS X
        LDX #$8206
        PSHS X
        LDA #$02
        PSHS A
        LEAX ,S
        JSR VOPEN
        LBCS E_DOS
        LEAS 8,S
        STA <GON
        LDD #$0058       ; NAMES: 0-255 THREE TIMES
        STA VCTRL
        STB VCTRL
        LDX #768
        CLRB
GST1    STB VDATA
        INCB
        LEAX -1,X
        BNE GST1
        LDD #$005B       ; SPRITES BELOW THE PICTURE
        STA VCTRL
        STB VCTRL
        CLRB
GST2    LDA #200
        STA VDATA
        CLRA
        PSHS B
        STA VDATA
        LDA <GMOD
        ANDA #2
        BEQ GST3
        ASLB
        ASLB
GST3    STB VDATA
        PULS B
        INCB
        LDA #15
        STA VDATA
        CMPB #32
        BNE GST2
        LDD #128
        STD <GLX
        LDD #96
        STD <GLY
        BSR GCLS
        LDA <GMOD
        ORA #$C0
        LDB #1
        JSR VREG
        PULS Y,PC
; EMPTY PICTURE IN THE COLOURS
GCLS    LDA <GON
        BEQ GOF1
        PSHS Y
        LDX #0
        LDY #$1800
        CLRA
        JSR VFILL
        LDX #$2000
        LDA <GFG
        ASLA
        ASLA
        ASLA
        ASLA
        ORA <GBG
        JSR VFILL
        PULS Y,PC
GOF1    RTS

; COLOR POINTS,REST,FRAME
S_COLOR LBSR ATEND
        BEQ GOF1
        CMPA #',
        BEQ COL1
        BSR COLARG
        STB <GFG
COL1    LBSR COMMA
        BNE GOF1
        LBSR SKIPB
        CMPA #',
        BEQ COL2
        BSR COLARG
        STB <GBG
COL2    LBSR COMMA
        BNE GOF1
        BSR COLARG
        STB <GBD
        LDA <GON
        BEQ GOF1
        TFR B,A
        LDB #7
        JMP VREG
COLARG  LBSR EVBYTE
        CMPB #15
        LBHI E_VALUE
        RTS

; ,COLOUR > GCOL, GOP; WITHOUT IT THAT OF
; COLOR
OPTCOL  LDB <GFG
        LBSR COMMA
        BNE OPC1
        LBSR SKIPB
        CMPA #',
        BEQ OPC1
        BSR COLARG
OPC1    EQU *
SETCOL  CLR <GOP
        CMPB <GBG        ; THE COLOUR OF THE REST: ERASE
        BNE SCL1
        INC <GOP
SCL1    ASLB
        ASLB
        ASLB
        ASLB
        STB <GCOL
        RTS

; ROUNDED NUMBER > D
EVRND   LBSR EVNUM
        LEAX K_HALF,PCR
        LBSR FADDX
        LBRA FTOI
; [STEP](X,Y) > GX, GY AND GLX, GLY
POINT   LBSR SKIPB
        CMPA #T_STEP
        PSHS CC
        BNE GPT1
        LEAY 1,Y
GPT1    LDB #'(
        LBSR NEED
        BSR EVRND
        PSHS D
        LBSR NEEDCM
        BSR EVRND
        PSHS D
        LBSR CLOSEP
        PULS D,X
        PULS CC
        BNE GPT2
        ADDD <GLY
        EXG D,X
        ADDD <GLX
        EXG D,X
GPT2    STD <GY
        STX <GX
        STD <GLY
        STX <GLX
        RTS

; PSET (X,Y)[,COLOUR], PRESET (X,Y)
S_PSET  LBSR GNEED
        BSR POINT
        BSR OPTCOL
        BRA PLOT
S_PRESET LBSR GNEED
        BSR POINT
        LDA #1
        STA <GOP
; SET OR CLEAR POINT GX, GY
PLOT    BSR GADDR
        BCS PLT9
; THE SAME FOR THE POINTS GMSK OF BYTE GAD
PBYTE   LDD <GAD
        STB VCTRL
        STA VCTRL
        ORA #$40
        TST <GOP
        BNE PLT4
        LDB <GMSK
        INCB
        BEQ PLT3         ; ALL EIGHT
        DECB
        ORB VDATA
        STB <GT
        LDB <GAD+1
        STB VCTRL
        STA VCTRL
        LDB <GT
        ORA #$20
        STB VDATA
        ANDA #$BF        ; COLOUR
        LDB <GAD+1
        STB VCTRL
        STA VCTRL
        ORA #$40
        NOP
        LDB VDATA
        STB <GT
        ANDB #$0F
        ORB <GCOL
        CMPB <GT
        BEQ PLT9
        STB <GT
PLT2    LDB <GAD+1
        STB VCTRL
        STA VCTRL
        LDB <GT
        NOP
        STB VDATA
PLT9    RTS
PLT3    LDB <GAD+1
        STB VCTRL
        STA VCTRL
        LDB #$FF
        ORA #$20
        STB VDATA
        LDB <GCOL
        ORB <GBG
        STB <GT
        BRA PLT2
PLT4    LDB <GMSK
        COMB
        ANDB VDATA
        STB <GT
        BRA PLT2

; GX, GY > GAD, GMSK; CARRY: OUTSIDE
GADDR   LDA <GX
        BNE GAD9
        LDD <GY
        CMPD #191
        BHI GAD9
        LDA <GY+1
        LSRA
        LSRA
        LSRA
        ANDB #7
        STB <GT
        LDB <GX+1
        ANDB #$F8
        ORB <GT
        STD <GAD
        LDB <GX+1
        ANDB #7
        LEAX GBITS,PCR
        LDB B,X
        STB <GMSK
        ANDCC #$FE
        RTS
GAD9    ORCC #1
        RTS
GBITS   FCB $80,$40,$20,$10,8,4,2,1

; POINTS GXA TO GXB OF LINE GY
HSPAN   LDA <GXA
        LDB <GXB
        STB <GT
        CMPA <GT
        BLS HSP1
        STA <GXB
        STB <GXA
HSP1    CLR <GX
        LDA <GXA
        STA <GX+1
        BSR GADDR
        BCS PLT9
        LDB <GXA
        ANDB #7
        LEAX GLEFT,PCR
        LDA B,X
        STA <GMSK
        LDB <GXA
        LSRB
        LSRB
        LSRB
        LDA <GXB
        LSRA
        LSRA
        LSRA
        STB <GT
        SUBA <GT         ; BYTES
HSP2    TSTA
        BNE HSP3
        LDB <GXB
        ANDB #7
        LEAX GRIGHT,PCR
        LDB B,X
        ANDB <GMSK
        STB <GMSK
HSP3    PSHS A
        LBSR PBYTE
        LDB #$FF
        STB <GMSK
        LDD <GAD
        ADDD #8
        STD <GAD
        PULS A
        DECA
        BPL HSP2
        RTS
GLEFT   FCB $FF,$7F,$3F,$1F,$0F,7,3,1
GRIGHT  FCB $80,$C0,$E0,$F0,$F8,$FC,$FE,$FF

; LINE [(X,Y)]-(X,Y)[,COLOUR][,B OR BF]
GLINE   LBSR GNEED
        LBSR SKIPB
        CMPA #'-
        BEQ GLI1
        LBSR POINT
GLI1    LDD <GLX
        PSHS D
        LDD <GLY
        PSHS D
        LDB #'-
        LBSR NEED
        LBSR POINT
        PULS D
        STD <GY2
        PULS D
        STD <GX2
        LBSR OPTCOL
        LBSR COMMA
        LBNE DLINE
        LBSR SKIPB
        CMPA #T_NUM
        LBNE E_SYN
        LBSR ENTRY
        LDD 6,X
        CMPA #'B+128
        BEQ GBOX
        CMPD #$42C6      ; BF
        LBNE E_SYN
; FILLED BOX
        LBSR SORTXY
        LDD <GX
        TSTA             ; CUT IT AT THE EDGES
        BPL GBF1
        CLRB
GBF1    BGT PLT8
        STB <GXA
        LDD <GX2
        TSTA
        BMI PLT8
        BEQ GBF2
        LDB #255
GBF2    STB <GXB
        LDD <GY
        BPL GBF3
        LDD #0
GBF3    STD <GY
        LDD <GY2
        CMPD #191
        BLE GBF4
        LDD #191
GBF4    SUBD <GY
        BLT PLT8
GBF5    PSHS B
        LBSR HSPAN
        LDD <GY
        ADDD #1
        STD <GY
        PULS B
        SUBB #1
        BCC GBF5
PLT8    RTS
; EMPTY BOX
GBOX    LDD <GX
        LDX <GY
        PSHS D,X
        LDD <GX2
        LDX <GY2
        PSHS D,X
        LDD 4,S          ; X1,Y1 - X2,Y1
        STD <GX
        LDD 6,S
        STD <GY
        STD <GY2
        BSR DLINE
        LDD 4,S          ; X1,Y2 - X2,Y2
        STD <GX
        LDD ,S
        STD <GX2
        LDD 2,S
        STD <GY
        STD <GY2
        BSR DLINE
        LDD 4,S          ; X1,Y1 - X1,Y2
        STD <GX
        STD <GX2
        LDD 6,S
        STD <GY
        LDD 2,S
        STD <GY2
        BSR DLINE
        LDD ,S           ; X2,Y1 - X2,Y2
        STD <GX
        STD <GX2
        LDD 6,S
        STD <GY
        LDD 2,S
        STD <GY2
        LEAS 8,S

; LINE FROM GX, GY TO GX2, GY2
DLINE   LDX <BASE
        LEAX GX,X
        STX <MAJ
        LEAX 2,X
        STX <MIN
        LDD <GX2
        SUBD <GX
        BSR SIGN
        STD <DMAJ
        STX <SMAJ
        LDD <GY2
        SUBD <GY
        BSR SIGN
        STD <DMIN
        STX <SMIN
        CMPD <DMAJ
        BLS DLN1
        LDX <DMAJ        ; IT IS STEEP
        STD <DMAJ
        STX <DMIN
        LDD <SMAJ
        LDX <SMIN
        STX <SMAJ
        STD <SMIN
        LDD <MAJ
        LDX <MIN
        STX <MAJ
        STD <MIN
DLN1    LDD <DMAJ
        STD <GCNT
        LSRA
        RORB
        STD <GERR
DLN2    LBSR PLOT
        LDD <GCNT
        LBEQ PLT8
        SUBD #1
        STD <GCNT
        LDX <MAJ
        LDD ,X
        ADDD <SMAJ
        STD ,X
        LDD <GERR
        SUBD <DMIN
        BPL DLN3
        ADDD <DMAJ
        STD <GERR
        LDX <MIN
        LDD ,X
        ADDD <SMIN
        STD ,X
        BRA DLN2
DLN3    STD <GERR
        BRA DLN2
; D > ITS SIZE, X=1 OR -1
SIGN    LDX #1
        TSTA
        BPL SIG1
        LDX #$FFFF
NEGD    COMA
        COMB
        ADDD #1
SIG1    RTS
; GX, GY BECOMES THE UPPER LEFT CORNER
SORTXY  LDD <GX
        CMPD <GX2
        BLE SRT1
        LDX <GX2
        STD <GX2
        STX <GX
SRT1    LDD <GY
        CMPD <GY2
        BLE SIG1
        LDX <GY2
        STD <GY2
        STX <GY
        RTS

; CIRCLE (X,Y),R[,COLOUR[,START,END[,ASPECT]]]
S_CIRCLE LBSR GNEED
        LBSR POINT
        LDD <GX
        STD <GCX
        LDD <GY
        STD <GCY
        LBSR NEEDCM
        LBSR EVRND
        TSTA
        LBMI E_VALUE
        PSHS D
        LBSR OPTCOL
        CLR <GAF
        CLR <GBF         ; AN ARC?
        LBSR COMMA
        BNE CIR4
        LBSR SKIPB
        CMPA #',
        BEQ CIR1
        LBSR EVNUM
        LDA #2           ; NEGATIVE: WITH A LINE
        BSR CIRSGN
        LDX #FSTART
        LBSR GFSTA
        LBSR NEEDCM
        LBSR EVNUM
        LDA #4
        BSR CIRSGN
        LDX #FEND
        LBSR GFSTA
        INC <GBF
        BRA CIR2
CIRSGN  TST <FAS
        BPL CIRS1
        CLR <FAS
        ORA <GBF
        STA <GBF
CIRS1   RTS
CIR1    LEAY 1,Y         ; ,,,ASPECT
        LBSR SKIPB
CIR2    LBSR COMMA
        BNE CIR4
        LBSR EVNUM
        LDA <FAX
        LBEQ E_VALUE
        CLR <FAS
        INC <GAF
        LEAX K_ONE,PCR
        LBSR FCMPX
        BEQ CIR3
        BGT CIR3A
        INC <GAF         ; HIGHER THAN WIDE
        LBSR FDIV        ; FB IS 1
CIR3A   LDA <FAX
        ADDA #8
        STA <FAX
        LBSR FTOI
        STD <GAS
        BRA CIR4
CIR3    CLR <GAF
CIR4    LDA <GBF
        LBNE GARC
        PULS X           ; RADIUS
        LDU #0
        TFR X,D
        LBSR NEGD
        ADDD #1
        STD <GERR
CIR5    STU <GCNT
        CMPX <GCNT
        LBLO SIG1
        TFR U,D
        BSR EIGHT
        EXG X,U
        TFR U,D
        BSR EIGHT
        EXG X,U
        LDA <BRKF
        LBNE SIG1
        LEAU 1,U
        LDD <GERR
        BMI CIR6
        LEAX -1,X
        PSHS X
        SUBD ,S
        SUBD ,S++
CIR6    PSHS U
        ADDD ,S
        ADDD ,S++
        ADDD #1
        STD <GERR
        BRA CIR5

; FA TO THE BYTES X OF THE DATA AREA AND BACK
GFSTA   TFR X,D
        ADDD <BASE
        TFR D,X
        LBRA FSTA
GFLDA   TFR X,D
        ADDD <BASE
        TFR D,X
        LBRA FLDA
GFLDB   TFR X,D
        ADDD <BASE
        TFR D,X
        LBRA FLDB

; THE FOUR POINTS CENTRE +-X, +-D
EIGHT   PSHS X,U
        PSHS X
        LDX #1
        BSR SCALE
        STD <GCD
        PULS D
        LDX #2
        BSR SCALE
        STD <GCA
        LDD <GCX
        ADDD <GCA
        STD <GX
        BSR EIG1
        LDD <GCX
        SUBD <GCA
        STD <GX
        BSR EIG1
        PULS X,U,PC
EIG1    LDD <GCY
        ADDD <GCD
        STD <GY
        LBSR PLOT
        LDD <GCY
        SUBD <GCD
        STD <GY
        LBRA PLOT
; D TIMES THE ASPECT, IF IT IS FOR DIRECTION X
SCALE   PSHS D
        TFR X,D
        CMPB <GAF
        BNE SCA1
        LDA 1,S          ; LOW BYTE
        LDB <GAS+1
        MUL
        ADDD #128
        TFR A,B
        PSHS B
        LDA 1,S          ; HIGH BYTE
        LDB <GAS+1
        MUL
        ADDB ,S+
        ADCA #0
        STD ,S
SCA1    PULS D,PC

; PART OF A CIRCLE; THE RADIUS IS ON THE STACK
FSTART  EQU GDATA        ; ANGLES
FEND    EQU GDATA+5
FPX     EQU GDATA+10     ; THE POINT ON THE CIRCLE
FPY     EQU GDATA+15
FCS     EQU GDATA+20     ; ONE STEP
FSN     EQU GDATA+25
GARC    LDX #FEND        ; HOW MANY STEPS OF 0.1?
        BSR GFLDA
        LDX #FSTART
        BSR GFLDB
        LBSR FSWAP
        LBSR FSUB
        LDA <FAX
        BEQ GRC0
        LDA <FAS
        BPL GRC1
GRC0    LEAX K_2PI,PCR
        LBSR FADDX
GRC1    LDX #FEND
        LBSR GFSTA
        LEAX K_TEN,PCR
        LBSR FMULX
        LBSR FTOI
        ADDD #1
        TSTA
        LBNE GRCE
        CMPB #64
        LBHI GRCE
        PSHS B
        LBSR UTOF
        LDX #FEND
        LBSR GFLDB
        LBSR FDIV
        LDX #FEND
        LBSR GFSTA
        LBSR FCOS
        LDX #FCS
        LBSR GFSTA
        LDX #FEND
        LBSR GFLDA
        LBSR FSIN
        LDX #FSN
        LBSR GFSTA
        LDX #FSTART
        LBSR GFLDA
        LBSR FCOS
        LDX #FPX
        BSR GRCR
        LDX #FSTART
        LBSR GFLDA
        LBSR FSIN
        LDX #FPY
        BSR GRCR
        LBSR GRCP
        LDB #2
        BSR GRCL
        PULS A
        LEAS 2,S
GRC2    PSHS A
        LDD <GX2
        STD <GX
        LDD <GY2
        STD <GY
        LDX #FPX         ; TURN THE POINT
        LDU #FPY
        BSR GRCM
        LBSR FSUB
        LEAS -5,S
        LEAX ,S
        LBSR FSTA
        LDX #FPY
        LDU #FPX
        BSR GRCM
        LBSR FADD
        LDX #FPY
        LBSR GFSTA
        LEAX ,S
        LBSR FLDA
        LEAS 5,S
        LDX #FPX
        LBSR GFSTA
        BSR GRCP
        LBSR DLINE
        PULS A
        DECA
        BNE GRC2
        LDB #4
GRCL    BITB <GBF        ; FROM THE CENTRE TO THE ARC
        BEQ GRCL1
        LDD <GCX
        STD <GX
        LDD <GCY
        STD <GY
        LBSR DLINE
GRCL1   RTS
GRCE    LBRA E_VALUE
; FA TIMES THE RADIUS > X
GRCR    PSHS X
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LDD 5,S
        LBSR UTOF
        LDX <BASE
        LEAX T1,X
        LBSR FMULX
        PULS X
        LBRA GFSTA
; FB = X TIMES COS, FA = U TIMES SIN
GRCM    PSHS U
        LBSR GFLDA
        LDX #FCS
        LBSR GFLDB
        LBSR FMUL
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        PULS X
        LBSR GFLDA
        LDX #FSN
        LBSR GFLDB
        LBSR FMUL
        LDX <BASE
        LEAX T1,X
        LBRA FLDB
; THE POINT > GX2, GY2
GRCP    LDX #FPX
        LDU #2
        BSR GRCQ
        ADDD <GCX
        STD <GX2
        LDX #FPY
        LDU #1
        BSR GRCQ
        PSHS D
        LDD <GCY
        SUBD ,S++
        STD <GY2
        RTS
GRCQ    LBSR GFLDA
        LEAX K_HALF,PCR
        LBSR FADDX
        LBSR FTOI
        LEAX ,U
        TSTA
        LBPL SCALE
        LBSR NEGD
        LBSR SCALE
        LBRA NEGD
K_2PI   FCB $83,$49,$0F,$DA,$A2

; PAINT (X,Y)[,COLOUR[,BORDER]] FILLS AN AREA
; OF ONE COLOUR, WITH BORDER ALL UP TO THAT ONE.
; PLACES TO GO ON ARE KEPT BEHIND THE ARRAYS
PKB     EQU 182          ; COLOUR TO LOOK FOR, *16
PKB4    EQU 183
PKF     EQU 184          ; THE NEW ONE, *16
PKF4    EQU 185
PKM     EQU 186          ; THERE IS A BORDER
PKC     EQU 187          ; THE LAST BYTES AND WHAT
PKP     EQU 188          ; CAME OUT
PKR     EQU 189
PKN     EQU 190
PKT     EQU 191          ; ROWS THAT ARE IN LBUF
S_PAINT LBSR GNEED
        LBSR POINT
        LBSR OPTCOL
        CLR <GOP
        LDA <GCOL
        STA <PKF4
        LSRA
        LSRA
        LSRA
        LSRA
        STA <PKF
        CLR <PKM
        LBSR COMMA
        BNE PNT0
        LBSR COLARG
        INC <PKM
        BRA PNT0A
PNT0    LBSR PNTCOL      ; COLOUR OF THE FIRST POINT
        LBCS PNT9
        CMPB <PKF
        LBEQ PNT9
PNT0A   STB <PKB
        ASLB
        ASLB
        ASLB
        ASLB
        STB <PKB4
        LBSR GADDR
        LBCS PNT9
        LDD #$FFFF
        STD <PKT
        STD <PKT+2
        LBSR GARBC
        LDX <AEND
        LDA <GX+1
        LDB <GY+1
        STD ,X++
        STX <GPS
        PSHS Y
PNT1    LDX <GPS         ; NEXT PLACE
        CMPX <AEND
        BEQ PNT8
        LDA <BRKF
        BNE PNT8
        LDD ,--X
        STX <GPS
        STA <GXA
        CLRA
        STD <GY
        LBSR GETROW
        LDA <GXA
        LBSR TESTPT
        BNE PNT1         ; ALREADY DONE
PNT2    LDA <GXA         ; TO THE LEFT
        BEQ PNT4
        DECA
        LBSR TESTPT
        BNE PNT4
        TFR A,B          ; EIGHT AT ONCE
        ANDB #7
        CMPB #7
        BNE PNT3
        LDB ,X
        BNE PNT3
        SUBA #7
PNT3    STA <GXA
        BRA PNT2
PNT4    LDA <GXA
PNT5    STA <GXB         ; TO THE RIGHT
        INCA
        BEQ PNT6
        LBSR TESTPT
        BNE PNT6
        BITA #7
        BNE PNT5
        LDB ,X
        BNE PNT5
        ADDA #7
        BRA PNT5
PNT6    LBSR HSPAN
        BSR PNTMRK
        LDD <GY
        BEQ PNT7
        SUBD #1
        BSR PNTROW
        LDD <GY
        ADDD #1
        STD <GY
PNT7    LDD <GY
        CMPD #191
        BEQ PNT1
        ADDD #1
        BSR PNTROW
        BRA PNT1
PNT8    PULS Y
PNT9    RTS

; POINTS GXA TO GXB OF ROW U ARE DONE
PNTMRK  LDB <GXA
        TFR B,A
        ANDA #7
        LEAX GLEFT,PCR
        LDA A,X
        LSRB
        LSRB
        LSRB
        LEAX B,U
        LDB <GXB
        LSRB
        LSRB
        LSRB
        LEAY B,U
        STY <PKC         ; ITS LAST BYTE
PMK1    CMPX <PKC
        BEQ PMK2
        ORA ,X
        STA ,X+
        LDA #$FF
        BRA PMK1
PMK2    LDB <GXB
        ANDB #7
        LEAY GRIGHT,PCR
        ANDA B,Y
        ORA ,X
        STA ,X
        RTS

; NOTE EMPTY PARTS OF ROW D FROM GXA TO GXB
PNTROW  STD <GY
        BSR GETROW
        LDA <GXA
PRW1    BSR TESTPT       ; LOOK FOR AN EMPTY POINT
        BEQ PRW3
        LDB ,X
        INCB
        BNE PRW2
        ORA #7           ; EIGHT ARE SET
PRW2    CMPA <GXB
        BHS PNT9
        INCA
        BRA PRW1
PRW3    LDX <GPS
        LEAX 40,X
        CMPX <FRETOP
        LBHS E_MEM
        LDB <GY+1
        STD -40,X
        LEAX -38,X
        STX <GPS
PRW4    CMPA <GXB        ; AND FOR ITS END
        BHS PNT9
        INCA
        BSR TESTPT
        BNE PRW1
        BITA #7
        BNE PRW4
        LDB ,X
        BNE PRW4
        ADDA #7
        BRA PRW4

; POINT A OF ROW U > NOT 0: SET, X=ITS BYTE
TESTPT  PSHS A
        TFR A,B
        LSRB
        LSRB
        LSRB
        LEAX ,U
        ABX
        ANDA #7
        PSHS X
        LEAX GBITS,PCR
        LDB A,X
        PULS X
        PULS A
        ANDB ,X
        RTS

; ROW GY > U, A BIT IS 1 WHERE PAINT STOPS. THE
; LAST FOUR ROWS ARE KEPT
GETROW  TFR DP,A
        LDB #PKT
        TFR D,X
        LDB <GY+1
        ANDB #3
        ABX
        LDA #32
        MUL
        LDU <BASE
        LEAU LBUF,U
        LEAU D,U
        LDA <GY+1
        CMPA ,X
        BNE GTR0
        RTS
GTR0    STA ,X
        PSHS U
        LDD <GY
        TFR B,A
        LSRA
        LSRA
        LSRA
        ANDB #7
        PSHS D
GTR1    STB VCTRL
        STA VCTRL
        PSHS A
        LDA #0
        ADDB #8
        LDA VDATA
        STA ,U+
        PULS A
        CMPB #8
        BHS GTR1
        PULS D           ; NOW THE COLOURS
        LEAU -32,U
        ORA #$20
        STA <PKN
        LDA #$FF         ; COLOURS 15 AND 15,
        STA <PKC         ; NOTHING SET
        CLR <PKP
        CLRA
        BSR GTRM
        STA <PKR
GTR2    LDA <PKN
        STB VCTRL
        STA VCTRL
        ADDB #8
        PSHS B
        LDB ,U
        NOP
        LDA VDATA
        CMPD <PKC        ; LIKE THE LAST ONE?
        BNE GTR3
        LDA <PKR
        BRA GTR4
GTR3    STD <PKC
        BSR GTRM
        STA <PKR
GTR4    STA ,U+
        PULS B
        CMPB #8
        BHS GTR2
        PULS U,PC
; POINTS OF PKP, PKC WHERE WE STOP > A. KEEPS B
GTRM    PSHS B
        LDX #PKB
        BSR GTRC
        TST <PKM
        BNE GTR5
        COMA             ; ALL BUT THIS COLOUR
        PULS B,PC
GTR5    PSHS A           ; THIS ONE AND THE NEW ONE
        LDX #PKF
        BSR GTRC
        ORA ,S+
        PULS B,PC
; POINTS WITH THE COLOUR AT DP:X > A
GTRC    TFR DP,A
        CLRB
        LEAX D,X
        CLRA
        LDB <PKC
        ANDB #$F0
        CMPB 1,X
        BNE GTR6
        LDA <PKP
GTR6    LDB <PKC
        ANDB #15
        CMPB ,X
        BNE GTR7
        LDB <PKP
        COMB
        PSHS B
        ORA ,S+
GTR7    RTS

; DRAW "U10R20..."
S_DRAW  LBSR GNEED
        LBSR EVTEXT
        LDB <GFG
        LBSR SETCOL
        CLR <GBF
        LBSR UNTEXT
        STX <GSP
        STB <GSL
DRW1    LBSR GETCH
        LBEQ PNT9
        CMPA #'B
        LBEQ DRB
        CMPA #'N
        LBEQ DRN
        CMPA #'M
        LBEQ DRM
        CMPA #'C
        LBEQ DRC
        CMPA #'S
        LBEQ DRS
        LEAX DDIRS,PCR
DRW2    CMPA ,X
        BEQ DRW3
        LEAX 3,X
        TST ,X
        BNE DRW2
        LBRA E_VALUE
DRW3    PSHS X
        LBSR GETNUM
        BCC DRW4
        LDB #1
DRW4    LDA <GSC         ; SCALE 4 IS 1:1
        MUL
        LSRA
        RORB
        LSRA
        RORB
        PSHS D
        LDX 2,S
        LDA 1,X
        BSR DRWMUL
        ADDD <GLX
        STD <GX2
        LDX 2,S
        LDA 2,X
        BSR DRWMUL
        ADDD <GLY
        STD <GY2
        LEAS 4,S
DRWTO   LDD <GLX
        STD <GX
        LDD <GLY
        STD <GY
        LDA <GBF
        BITA #2
        BNE DRW5
        LDD <GX2         ; FROM HERE NOW
        STD <GLX
        LDD <GY2
        STD <GLY
DRW5    LDA <GBF
        CLR <GBF
        LSRA
        BCS DRW1
        LBSR DLINE
        BRA DRW1
; D ON THE STACK TIMES A=1, 0, -1
DRWMUL  TSTA
        BEQ DRX1
        BMI DRX2
        LDD 2,S
        RTS
DRX1    CLRB
        RTS
DRX2    LDD 2,S
        LBRA NEGD
DDIRS   FCB 'U,0,-1,'D,0,1,'L,-1,0,'R,1,0
        FCB 'E,1,-1,'F,1,1,'G,-1,1,'H,-1,-1
        FCB 0
DRB     LDA <GBF
        ORA #1
        BRA DRN1
DRN     LDA <GBF
        ORA #2
DRN1    STA <GBF
        LBRA DRW1
DRC     BSR GETNUM
        BCS DRWE
        CMPB #15
        BHI DRWE
        LBSR SETCOL
        LBRA DRW1
DRS     BSR GETNUM
        BCS DRWE
        STB <GSC
        LBRA DRW1
DRM     BSR DRCOOR       ; M100,50 OR M+10,-5
        PSHS CC
        BNE DRM1
        ADDD <GLX
DRM1    STD <GX2
        BSR GETCH
        CMPA #',
        BNE DRWE
        BSR DRCOOR
        BEQ DRM3
        PULS CC          ; M+10,5 IS THE SAME AS M+10,+5
        BEQ DRM4
        BRA DRM2
DRM3    LEAS 1,S
DRM4    ADDD <GLY
DRM2    STD <GY2
        LBRA DRWTO
DRWE    LBRA E_VALUE
; NUMBER > D; ZERO FLAG: IT HAS A SIGN
DRCOOR  BSR GETCH
        CMPA #'+
        BEQ DRO1
        CMPA #'-
        BEQ DRO2
        BSR UNGET
        BSR DRO1
        ANDCC #$FB
        RTS
DRO1    BSR GETNUM
        BCS DRWE
        CLRA
        ORCC #4
        RTS
DRO2    BSR DRO1
        LBSR NEGD
        ORCC #4
        RTS

; FOR DRAW AND PLAY: NEXT CHARACTER THAT IS NOT
; BLANK > A, 0 AT THE END
GETCH   LDA <GSL
        BEQ GTC2
        DEC <GSL
        LDX <GSP
        LDA ,X+
        STX <GSP
        CMPA #32
        BEQ GETCH
        CMPA #'a
        BLO GTC1
        SUBA #32
GTC1    TSTA
GTC2    RTS
UNGET   LDX <GSP
        LEAX -1,X
        STX <GSP
        INC <GSL
        RTS
; NUMBER > B; CARRY: THERE IS NONE
GETNUM  BSR GETCH
        BEQ GTN9
        SUBA #'0
        CMPA #9
        BHI GTN8
        TFR A,B
GTN1    PSHS B
        BSR GETCH
        BEQ GTN3
        SUBA #'0
        CMPA #9
        BHI GTN2
        LDB ,S+
        PSHS A
        LDA #10
        MUL
        TSTA
        BNE DRWE
        ADDB ,S+
        BCC GTN1
        BRA DRWE
GTN2    BSR UNGET
GTN3    PULS B
        ANDCC #$FE
        RTS
GTN8    BSR UNGET
GTN9    ORCC #1
        RTS

; GPRINT (X,Y),"TEXT"[,COLOUR[,SIZE]]
S_GPRINT LBSR GNEED
        LBSR POINT
        LBSR NEEDCM
        LBSR EVAL
        LDA <VT
        BNE GPR1
        LBSR F_STRS
GPR1    LDX <SDP
        PSHS X
        LBSR OPTCOL
        LDB #1
        LBSR COMMA
        BNE GPR2
        LBSR EVBYTE
        TSTB
        LBEQ E_VALUE
        CMPB #16
        LBHI E_VALUE
GPR2    STB <GSZ
        PULS X
        PSHS Y
        LDB ,X
        LDY 1,X
        LDX <GLX
        STX <GX2         ; COLUMN
GPR3    TSTB
        BEQ GPR9
        LDA <BRKF
        BNE GPR9
        PSHS B
        LDA ,Y+
        LBSR ALNUM
        CMPA #'_
        BHI GPR4
        SUBA #32
        BHS GPR5
GPR4    LDA #31          ; UNKNOWN: ?
GPR5    LDB #5
        MUL
        LEAX FONT,PCR
        LEAX D,X
        LDB #5
GPR6    PSHS B
        LDA ,X+
        PSHS X
        BSR GCOLMN
        PULS X
        PULS B
        DECB
        BNE GPR6
        CLRA
        BSR GCOLMN
        PULS B
        DECB
        BRA GPR3
GPR9    CLR <GOP
        LDD <GX2         ; THE NEXT TEXT MAY FOLLOW
        STD <GLX
        PULS Y,PC
; COLUMN A OF A LETTER, 8 POINTS HIGH
GCOLMN  LDB <GSZ
GCM1    PSHS D
        LDD <GX2
        STD <GX
        LDD <GLY
        STD <GY
        LDB #8
        LDA ,S
GCM2    CLR <GOP
        LSRA
        BCS GCM3
        INC <GOP
GCM3    PSHS D
        LDB <GSZ
GCM4    PSHS B
        LBSR PLOT
        LDD <GY
        ADDD #1
        STD <GY
        PULS B
        DECB
        BNE GCM4
        PULS D
        DECB
        BNE GCM2
        LDD <GX2
        ADDD #1
        STD <GX2
        PULS D
        DECB
        BNE GCM1
        RTS

; PUT SPRITE N,(X,Y)[,COLOUR[,PATTERN]]
S_PUT   LDB #T_SPRITE
        LBSR NEED
        LBSR GNEED
        LBSR EVBYTE
        CMPB #31
        LBHI E_VALUE
        ASLB
        ASLB
        LDA #$1B
        PSHS D
        LBSR NEEDCM
        LBSR POINT
        LDU ,S
        LDX <BASE
        LEAX GDATA,X
        PSHS Y
        LDY #4
        JSR VREAD
        PULS Y
        LDA <GY          ; FAR OUTSIDE: HIDE IT
        BEQ PUT1
        INCA
        BEQ PUT1
PUT0    LDD #201
        STD <GY
        CLRB
        STD <GX
PUT1    LDD <GX
        CMPD #255
        BGT PUT0
        CMPD #-32
        BLT PUT0
        LDB 3,X
        ANDB #15
        TSTA
        BEQ PUT2
        ORB #$80         ; LEFT OF THE EDGE
        LDA <GX+1
        ADDA #32
        STA <GX+1
PUT2    STB 3,X
        LDA <GX+1
        STA 1,X
        LDA <GY+1
        DECA
        CMPA #208        ; WOULD HIDE ALL OTHERS
        BNE PUT3
        INCA
PUT3    STA ,X
        LBSR COMMA
        BNE PUT5
        LBSR SKIPB
        CMPA #',
        BEQ PUT4
        LBSR COLARG
        LDX <BASE
        LDA GDATA+3,X
        ANDA #$80
        PSHS A
        ORB ,S+
        STB GDATA+3,X
PUT4    LBSR COMMA
        BNE PUT5
        LBSR EVBYTE
        BSR PATNO
        LDX <BASE
        STB GDATA+2,X
PUT5    PULS U
        LDX <BASE
        LEAX GDATA,X
        PSHS Y
        LDY #4
        JSR VWRITE
        PULS Y,PC
; PATTERN B > ITS FIRST CHARACTER
PATNO   LDA <GMOD
        BITA #2
        BEQ PTN1
        CMPB #63
        LBHI E_VALUE
        ASLB
        ASLB
PTN1    RTS

; SPRITE$(N)="8 OR 32 CHARACTERS"
S_SPRPAT LBSR GNEED
        LBSR PARENS
        LBSR ARGB
        BSR PATNO
        LDA #8
        MUL
        ADDD #$3800
        PSHS D
        LDB #'=
        LBSR NEED
        LBSR EVTEXT
        LBSR UNTEXT
        BEQ SPP1
        CMPB #32
        LBHI E_LEN
        CLRA
        LDU ,S
        PSHS Y
        TFR D,Y
        JSR VWRITE
        PULS Y
SPP1    LEAS 2,S
        RTS
; SPRITE(0): DID TWO SPRITES TOUCH?
F_SPRITE LBSR PARENS
        LDA <GON
        LBEQ FALSE
        LDA VCTRL
        BITA #$20
        LBNE TRUE
        LBRA FALSE

F_VPEEK LBSR GNEED
        LBSR FTOI
        TFR D,U
        LDX <BASE
        LEAX GDATA,X
        PSHS Y
        LDY #1
        JSR VREAD
        PULS Y
        LDB ,X
        LBRA BTOF
S_VPOKE LBSR GNEED
        LBSR EVINT
        PSHS D
        LBSR NEEDCM
        LBSR EVBYTE
        PULS X
        TFR B,A
        PSHS Y
        LDY #1
        JSR VFILL
        PULS Y,PC
; POINT(X,Y) > COLOUR, -1 OUTSIDE
F_POINT LBSR GNEED
        LDD <GLX
        PSHS D
        LDD <GLY
        PSHS D
        LBSR POINT
        PULS D
        STD <GLY
        PULS D
        STD <GLX
        CLR <VT
        BSR PNTCOL
        LBCS TRUE
        LBRA BTOF
; COLOUR OF GX, GY > B; CARRY: OUTSIDE
PNTCOL  LBSR GADDR
        BCS PNC2
        LDD <GAD
        STB VCTRL
        STA VCTRL
        ORA #$20
        TST <GT
        LDB VDATA
        ANDB <GMSK
        PSHS B
        LDB <GAD+1
        STB VCTRL
        STA VCTRL
        TST <GT
        TST <GT
        LDB VDATA
        TST ,S+
        BEQ PNC1
        LSRB
        LSRB
        LSRB
        LSRB
PNC1    ANDB #15
        ANDCC #$FE
PNC2    RTS

; STICK(0) > 0, 1 UP, 2 UP AND RIGHT ... 8
F_STICK JSR HELD
        BCC STI1
        CLRA
STI1    ANDA #15
        LEAX STICKS,PCR
        LDB A,X
        LBRA BTOF
STICKS  FCB 0,1,5,0,7,8,6,7,3,2,4,3,0,1,5,0
; STRIG(0) > -1 IF THE SPACE KEY IS DOWN
F_STRIG JSR HELD
        LBCS FALSE
        BITA #16
        LBNE TRUE
        LBRA FALSE

; LETTERS OF GPRINT: 5 COLUMNS EACH, THE UPPER
; POINT IN BIT 0
FONT    FCB 0,0,0,0,0
        FCB 0,0,$5F,0,0
        FCB 0,3,0,3,0
        FCB $22,$7F,$22,$7F,$22
        FCB $24,$2A,$6B,$2A,$12
        FCB $43,$33,8,$66,$61
        FCB $36,$49,$55,$22,$50
        FCB 0,0,3,0,0
        FCB 0,$1C,$22,$41,0
        FCB 0,$41,$22,$1C,0
        FCB $2A,$1C,$3E,$1C,$2A
        FCB 8,8,$3E,8,8
        FCB 0,$40,$30,$10,0
        FCB 8,8,8,8,8
        FCB 0,$60,$60,0,0
        FCB $60,$10,8,4,3
        FCB $3E,$61,$5D,$43,$3E
        FCB 0,$42,$7F,$40,0
        FCB $62,$51,$49,$49,$46
        FCB $21,$41,$45,$4B,$31
        FCB $18,$14,$12,$7F,$10
        FCB $27,$45,$45,$45,$39
        FCB $3C,$4A,$49,$49,$30
        FCB 1,1,$79,5,3
        FCB $36,$49,$49,$49,$36
        FCB 6,$49,$49,$29,$1E
        FCB 0,$36,$36,0,0
        FCB 0,$56,$36,0,0
        FCB 8,$14,$22,$41,0
        FCB $14,$14,$14,$14,$14
        FCB 0,$41,$22,$14,8
        FCB 2,1,$51,9,6
        FCB $3E,$41,$5D,$55,$4E
        FCB $7C,$12,$11,$12,$7C
        FCB $7F,$49,$49,$49,$36
        FCB $3E,$41,$41,$41,$22
        FCB $7F,$41,$41,$22,$1C
        FCB $7F,$49,$49,$49,$41
        FCB $7F,9,9,9,1
        FCB $3E,$41,$49,$49,$7A
        FCB $7F,8,8,8,$7F
        FCB 0,$41,$7F,$41,0
        FCB $20,$40,$41,$3F,1
        FCB $7F,8,$14,$22,$41
        FCB $7F,$40,$40,$40,$40
        FCB $7F,2,$0C,2,$7F
        FCB $7F,4,8,$10,$7F
        FCB $3E,$41,$41,$41,$3E
        FCB $7F,9,9,9,6
        FCB $3E,$41,$51,$21,$5E
        FCB $7F,9,$19,$29,$46
        FCB $46,$49,$49,$49,$31
        FCB 1,1,$7F,1,1
        FCB $3F,$40,$40,$40,$3F
        FCB $1F,$20,$40,$20,$1F
        FCB $3F,$40,$38,$40,$3F
        FCB $63,$14,8,$14,$63
        FCB 3,4,$78,4,3
        FCB $61,$51,$49,$45,$43
        FCB 0,$7F,$41,$41,0
        FCB 3,4,8,$10,$60
        FCB 0,$41,$41,$7F,0
        FCB 4,2,1,2,4
        FCB $40,$40,$40,$40,$40
