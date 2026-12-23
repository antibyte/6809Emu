; BMATH - NUMBERS WITH NINE DIGITS FOR
; BASIC.ASM
;
; A NUMBER HAS 5 BYTES: THE EXPONENT (128
; FOR 1/2 TO 1, 0 FOR THE NUMBER 0) AND 32
; BITS, WITH THE SIGN IN PLACE OF THE FIRST
; ONE. FA AND FB HOLD NUMBERS UNPACKED.
; Y AND U STAY AS THEY ARE.

FAX     EQU 2            ; EXPONENT
FA1     EQU 3            ; 32 BITS
FA2     EQU 4
FA3     EQU 5
FA4     EQU 6
FAG     EQU 7            ; 8 MORE BITS
FAS     EQU 8            ; SIGN IN BIT 7
FBX     EQU 9
FB1     EQU 10
FB2     EQU 11
FB3     EQU 12
FB4     EQU 13
FBG     EQU 14
FBS     EQU 15
R0      EQU 16           ; RESULT OF FMUL, FDIV
R1      EQU 17
R2      EQU 18
R3      EQU 19
R4      EQU 20
R5      EQU 21
R6      EQU 22
MC      EQU 24
CY      EQU 25
T1      EQU 26           ; PACKED NUMBERS
T2      EQU 31
T3      EQU 36
TP      EQU 41
DEXP    EQU 43           ; POWER OF TEN
DPT     EQU 44           ; POINT SEEN
PP      EQU 45           ; PLACES BEFORE THE POINT
CNT     EQU 46
CNT2    EQU 47
SEED    EQU 48           ; 4 BYTES

; X > FA
FLDA    LDD ,X
        STA <FAX
        STB <FAS
        ORB #$80
        STB <FA1
        LDD 2,X
        STD <FA2
        LDA 4,X
        STA <FA4
        RTS
; X > FB
FLDB    LDD ,X
        STA <FBX
        STB <FBS
        ORB #$80
        STB <FB1
        LDD 2,X
        STD <FB2
        LDA 4,X
        STA <FB4
        RTS
; FA > X
FSTA    LDA <FA4
        STA 4,X
        LDD <FA2
        STD 2,X
        LDB <FA1
        LDA <FAS
        BMI FST1
        ANDB #$7F
FST1    LDA <FAX
        STD ,X
        RTS
; FA > FB
FATOB   LDD <FAX
        STD <FBX
        LDD <FA2
        STD <FB2
        LDA <FA4
        STA <FB4
        LDA <FAS
        STA <FBS
        RTS
; FB > FA
FBTOA   LDD <FBX
        STD <FAX
        LDD <FB2
        STD <FA2
        LDA <FB4
        STA <FA4
        LDA <FBS
        STA <FAS
        RTS
FSWAP   LDD <FAX
        LDX <FBX
        STX <FAX
        STD <FBX
        LDD <FA2
        LDX <FB2
        STX <FA2
        STD <FB2
        LDA <FA4
        LDB <FB4
        STB <FA4
        STA <FB4
        LDA <FAS
        LDB <FBS
        STB <FAS
        STA <FBS
FADX    RTS

FZERO   CLR <FAX
        CLR <FAS
        RTS

; FA = FB-X, FB-FA, X+FA, FB+FA
FSUBX   LBSR FLDA
FSUB    COM <FAS
        BRA FADD
FADDX   BSR FLDB
FADD    LDB <FBX
        BEQ FADX
        LDA <FAX
        BEQ FBTOA
        CMPA <FBX
        BHS FAD1
        BSR FSWAP        ; FA IS THE LARGER ONE
FAD1    CLR <FAG
        CLR <FBG
        LDB <FAX
        SUBB <FBX
        BEQ FAD5
        CMPB #40
        BHS FADX
FAD2    SUBB #8          ; MOVE FB TO THE SAME EXPONENT
        BCS FAD3
        LDX <FB3
        STX <FB4
        LDX <FB1
        STX <FB2
        CLR <FB1
        BRA FAD2
FAD3    ADDB #8
        BEQ FAD5
FAD4    LSR <FB1
        ROR <FB2
        ROR <FB3
        ROR <FB4
        ROR <FBG
        DECB
        BNE FAD4
FAD5    LDA <FAS
        EORA <FBS
        BMI FAD7
        LDA <FBG
        STA <FAG
        LDD <FA3
        ADDD <FB3
        STD <FA3
        LDD <FA1
        ADCB <FB2
        ADCA <FB1
        STD <FA1
        BCC FRND
FAD6    ROR <FA1
        ROR <FA2
        ROR <FA3
        ROR <FA4
        ROR <FAG
        INC <FAX
        BNE FRND
        LBRA E_OVER
FAD7    CLRA             ; DIFFERENT SIGNS
        SUBA <FBG
        STA <FAG
        LDD <FA3
        SBCB <FB4
        SBCA <FB3
        STD <FA3
        LDD <FA1
        SBCB <FB2
        SBCA <FB1
        STD <FA1
        BCC FNORM
        COM <FAS         ; FB WAS LARGER (NO GUARD THEN)
        LDD #0
        SUBD <FA3
        STD <FA3
        LDD #0
        SBCB <FA2
        SBCA <FA1
        STD <FA1

; SHIFT FA LEFT UNTIL ITS FIRST BIT IS 1
FNORM   LDB <FAX
        LDA <FA1
        BMI FRND
        BNE FNO3
        LDX <FA1
        BNE FNO2
        LDX <FA3
        BNE FNO2
        LDA <FAG
        LBEQ FZERO
FNO2    SUBB #8
        LBLS FZERO
        LDX <FA2
        STX <FA1
        LDX <FA4
        STX <FA3
        CLR <FAG
        LDA <FA1
        BMI FNO5
        BEQ FNO2
FNO3    DECB
        LBEQ FZERO
        ASL <FAG
        ROL <FA4
        ROL <FA3
        ROL <FA2
        ROLA
        BPL FNO3
        STA <FA1
FNO5    STB <FAX
; ROUND BY THE GUARD BITS
FRND    LDA <FAG
        BPL FRN2
        LDD <FA3
        ADDD #1
        STD <FA3
        BNE FRN2
        LDD <FA1
        ADDD #1
        STD <FA1
        BNE FRN2
        LDA #$80
        STA <FA1
        INC <FAX
        LBEQ E_OVER
FRN2    RTS

; FA = FB*FA
FMULX   LBSR FLDB
FMUL    LDA <FAX
        BEQ FRN2
        LDB <FBX
        LBEQ FZERO
        ADDA <FBX
        BCS FMU1
        SUBA #128
        BLS FMU2         ; TOO SMALL
        BRA FMU3
FMU1    ADDA #128
        LBCS E_OVER
        BRA FMU3
FMU2    LBRA FZERO
FMU3    STA <FAX
        LDA <FAS
        EORA <FBS
        STA <FAS
        LDD #0
        STD <R0
        STD <R2
        STD <R4
        STD <R6
        LDX <BASE
        LEAX R3,X
        LDA <FA4
        BEQ FMU4
        BSR FMROW
FMU4    LEAX -1,X
        LDA <FA3
        BEQ FMU5
        BSR FMROW
FMU5    LEAX -1,X
        LDA <FA2
        BEQ FMU6
        BSR FMROW
FMU6    LEAX -1,X
        LDA <FA1
        BSR FMROW
        LDD <R0
        BMI FMU7
        ASL <R5
        ROL <R4
        ROL <R3
        ROL <R2
        ROLB
        ROLA
        DEC <FAX
        BEQ FMU2
FMU7    STD <FA1
        LDD <R2
        STD <FA3
        LDA <R4
        STA <FAG
        LBRA FRND

; A TIMES FB, ADDED TO THE 5 BYTES AT X
FMROW   STA <MC
        LDB <FB4
        MUL
        ADDB 4,X
        ADCA #0
        STB 4,X
        STA <CY
        LDA <MC
        LDB <FB3
        MUL
        ADDB 3,X
        ADCA #0
        ADDB <CY
        ADCA #0
        STB 3,X
        STA <CY
        LDA <MC
        LDB <FB2
        MUL
        ADDB 2,X
        ADCA #0
        ADDB <CY
        ADCA #0
        STB 2,X
        STA <CY
        LDA <MC
        LDB <FB1
        MUL
        ADDB 1,X
        ADCA #0
        ADDB <CY
        ADCA #0
        STD ,X
        RTS

; FA = FB/FA
FDIV    LDA <FAX
        LBEQ E_ZERO
        LDA <FBX
        LBEQ FZERO
        CLRB
        SUBA <FAX        ; EXPONENT
        SBCB #0
        ADDA #129
        ADCB #0
        TSTB
        LBMI FZERO
        LBNE E_OVER
        STA <FAX
        LBEQ FZERO
        LDA <FAS
        EORA <FBS
        STA <FAS
        LDX <BASE
        LEAX R0,X
        LDA #1           ; A 1 TELLS WHEN 8 BITS ARE DONE
        STA <CY
        LDA #34
        STA <CNT
FDI1    LDD <FB1
        CMPD <FA1
        BNE FDI2
        LDD <FB3
        CMPD <FA3
FDI2    BLO FDI4
FDI3    LDD <FB3
        SUBD <FA3
        STD <FB3
        LDD <FB1
        SBCB <FA2
        SBCA <FA1
        STD <FB1
        ORCC #1
        BRA FDI5
FDI4    ANDCC #$FE
FDI5    ROL <CY
        BCC FDI6
        LDA <CY
        STA ,X+
        LDA #1
        STA <CY
FDI6    DEC <CNT
        BEQ FDI8
        ASL <FB4
        ROL <FB3
        ROL <FB2
        ROL <FB1
        BCC FDI1
        BRA FDI3
FDI8    LDA <CY          ; THE LAST TWO BITS
        LDB #64
        MUL
        STB <FAG
        LDD <R0
        BMI FDI9
        ASL <FAG
        ROL <R3
        ROL <R2
        ROLB
        ROLA
        DEC <FAX
        LBEQ FZERO
FDI9    STD <FA1
        LDD <R2
        STD <FA3
        LBRA FRND

; B = 1, 0, -1 FOR FB >, =, < FA; FLAGS SET
FCMPX   LBSR FLDB
FCMP    LDA <FBX
        BNE FCM1
        LDA <FAX
        BEQ FCM5
        LDA <FAS         ; 0 AND FA
        COMA
        BRA FCM4
FCM1    LDA <FAX
        BEQ FCM3
        LDA <FAS
        EORA <FBS
        BMI FCM3
        LDX <FBX
        CMPX <FAX
        BNE FCM2
        LDX <FB2
        CMPX <FA2
        BNE FCM2
        LDA <FB4
        CMPA <FA4
        BEQ FCM5
FCM2    LDA <FBS
        BCC FCM4
        COMA
        BRA FCM4
FCM3    LDA <FBS
FCM4    LDB #1
        TSTA
        BPL FCM6
        LDB #$FF
FCM6    TSTB
        RTS
FCM5    CLRB
        RTS

; TOWARDS 0
FFIX    LDA <FAS
        PSHS A
        CLR <FAS
        BSR FINT
        PULS A
        STA <FAS
        RTS
; THE NEXT WHOLE NUMBER DOWN
FINT    LDA <FAX
        CMPA #160
        BHS FIN9
        SUBA #128
        BHI FIN1
        LDA <FAX
        BEQ FIN9
        LDA <FAS
        LBPL FZERO
        LEAX K_MONE,PCR
        LBRA FLDA
FIN1    LDX <BASE
        LEAX FA1,X
        CLR <CY          ; BITS THAT GET LOST
FIN2    CMPA #8
        BLO FIN3
        SUBA #8
        LEAX 1,X
        BRA FIN2
FIN3    LDB #$FF         ; MASK FOR THE REST
        TSTA
        BEQ FIN5
FIN4    LSRB
        DECA
        BNE FIN4
FIN5    TFR B,A
        ANDA ,X
        STA <CY
        COMB
        ANDB ,X
        STB ,X+
FIN6    TFR X,D
        CMPB #FA4+1
        BHS FIN7
        LDA ,X
        ORA <CY
        STA <CY
        CLR ,X+
        BRA FIN6
FIN7    LDA <CY
        BEQ FIN9
        LDA <FAS
        BPL FIN9
        LEAX K_MONE,PCR
        LBRA FADDX
FIN9    RTS

; WHOLE NUMBERS: D WITH SIGN, D, B > FA
ITOF    STA <FAS
        BPL ITF1
        COMA
        COMB
        ADDD #1
        BRA ITF1
BTOF    CLRA
UTOF    CLR <FAS
ITF1    STD <FA1
        LDD #0
        STD <FA3
        STA <FAG
        LDA #144
        STA <FAX
        LBRA FNORM

; FA > D ROUNDED DOWN, -65535 TO 65535
FTOW    BSR FINT
        LDA <FAX
        BEQ FTW3
        NEGA
        ADDA #144
        LBCC E_VALUE     ; MORE THAN 16 BITS
        SUBA #8
        BCS FTW0
        STA <CNT
        LDB <FA1
        CLRA
        BRA FTW1
FTW0    ADDA #8
        STA <CNT
        LDD <FA1
FTW1    DEC <CNT
        BMI FTW2
        LSRA
        RORB
        BRA FTW1
FTW2    TST <FAS
        BPL FTW4
        COMA
        COMB
        ADDD #1
FTW4    RTS
FTW3    LDD #0
        RTS
; FA > D, -32768 TO 32767
FTOI    BSR FTOW
        PSHS D
        LDA <FAX
        CMPA #144
        BNE FTI1
        LDX ,S
        CMPX #$8000
        LBNE E_VALUE
        TST <FAS
        LBPL E_VALUE
FTI1    PULS D,PC

; SQUARE ROOT, BIT BY BIT
FSQR    LDA <FAX
        BEQ FIN9
        LDA <FAS
        LBMI E_VALUE
        LDA <FAX         ; HALF THE EXPONENT
        ADDA #128
        LDB #1           ; BITS TO SHIFT
        BITA #1
        BEQ FSQ1
        INCB
        INCA
FSQ1    ASRA
        SUBA #128
        STA <FAX
FSQ2    LSR <FA1
        ROR <FA2
        ROR <FA3
        ROR <FA4
        DECB
        BNE FSQ2
        LDD <FA1
        STD <FB1
        LDD <FA3
        STD <FB3
        LDD #0
        STD <R0
        STD <R2
        LDX <BASE
        LEAX R0,X
        LDA #$40
        STA <MC
        LDA #31
        STA <CNT
FSQ3    ASL <FB4         ; REST
        ROL <FB3
        ROL <FB2
        ROL <FB1
        ROL <CY          ; 33RD BIT
        LDA ,X           ; TRY THIS BIT
        ORA <MC
        STA ,X
        LDA <CY
        LSRA
        BCS FSQ5
        LDD <FB1
        CMPD <R0
        BNE FSQ4
        LDD <FB3
        CMPD <R2
FSQ4    BLO FSQ6
FSQ5    LDD <FB3
        SUBD <R2
        STD <FB3
        LDD <FB1
        SBCB <R1
        SBCA <R0
        STD <FB1
        LDA ,X
        ADDA <MC
        STA ,X
        BCC FSQ7
        INC -1,X
        BRA FSQ7
FSQ6    LDA ,X
        EORA <MC
        STA ,X
FSQ7    LSR <MC
        BCC FSQ8
        ROR <MC
        LEAX 1,X
FSQ8    DEC <CNT
        BNE FSQ3
        ASL <FB4         ; ONE MORE BIT
        ROL <FB3
        ROL <FB2
        ROL <FB1
        BCS FSQ9
        LDD <FB1
        CMPD <R0
        BNE FSQ10
        LDD <FB3
        CMPD <R2
        BEQ FSQ11
FSQ10   BLO FSQ11
FSQ9    INC <R3
FSQ11   LDD <R0
        STD <FA1
        LDD <R2
        STD <FA3
        CLR <FAG
        LBRA FNORM

; ---- POLYNOMIALS ----
; FA = P(FA); X=NUMBER OF COEFFICIENTS, THEN
; THEY FOLLOW FROM THE HIGHEST POWER DOWN
FPOLY   LDA ,X+
        STA <CNT2
        STX <TP
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LDX <TP
        LBSR FLDA
FPO1    DEC <CNT2
        BEQ FPO2
        LDX <BASE
        LEAX T1,X
        LBSR FMULX
        LDX <TP
        LEAX 5,X
        STX <TP
        LBSR FADDX
        BRA FPO1
FPO2    RTS
; FA = FA*P(FA*FA)
FPOLYO  STX <TP
        LDX <BASE
        LEAX T2,X
        LBSR FSTA
        LBSR FATOB
        LBSR FMUL
        LDX <TP
        BSR FPOLY
        LDX <BASE
        LEAX T2,X
        LBRA FMULX

FCOS    LEAX K_PI2,PCR
        LBSR FADDX
FSIN    LEAX K_INV2P,PCR ; IN TURNS
        LBSR FMULX
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LBSR FINT
        LDX <BASE
        LEAX T1,X
        LBSR FLDB
        LBSR FSUB        ; 0 TO 1
        LEAX K_QRT,PCR
        LBSR FCMPX
        BGE FSI2
        LEAX K_HALF,PCR  ; 1/2-F
        LBSR FLDB
        LBSR FSUB
        LEAX K_MQRT,PCR
        LBSR FCMPX
        BLE FSI2
        LEAX K_HALF,PCR  ; MORE THAN 3/4: F-1
        LBSR FADDX
        COM <FAS
FSI2    LEAX K_SIN,PCR
        BRA FPOLYO

FTAN    LDX <BASE
        LEAX T3,X
        LBSR FSTA
        BSR FSIN
        LDX <BASE
        LEAX T3,X
        LBSR FLDB
        LDD <FBX         ; SIN TO T3, THE ANGLE TO FA
        PSHS D
        LDD <FB2
        PSHS D
        LDA <FB4
        LDB <FBS
        PSHS D
        LBSR FSTA
        PULS D
        STA <FA4
        STB <FAS
        PULS D
        STD <FA2
        PULS D
        STD <FAX
        LBSR FCOS
        LDX <BASE
        LEAX T3,X
        LBSR FLDB
        LBRA FDIV

FATN    LDA <FAS
        PSHS A
        CLR <FAS
        CLRA
        LDB <FAX
        CMPB #129
        BLO FAT1
        LEAX K_ONE,PCR   ; 1/X
        LBSR FLDB
        LBSR FDIV
        LDA #1
FAT1    PSHS A
        CLR ,-S
        LEAX K_TAN15,PCR
        LBSR FCMPX
        BGE FAT2
        INC ,S           ; (X*R-1)/(X+R), R=SQR(3)
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LEAX K_RT3,PCR
        LBSR FMULX
        LEAX K_MONE,PCR
        LBSR FADDX
        LDX <BASE
        LEAX T2,X
        LBSR FSTA
        LDX <BASE
        LEAX T1,X
        LBSR FLDA
        LEAX K_RT3,PCR
        LBSR FADDX
        LDX <BASE
        LEAX T2,X
        LBSR FLDB
        LBSR FDIV
FAT2    LEAX K_ATN,PCR
        LBSR FPOLYO
        LDA ,S+
        BEQ FAT3
        LEAX K_PI6,PCR
        LBSR FADDX
FAT3    LDA ,S+
        BEQ FAT4
        LEAX K_PI2,PCR
        LBSR FLDB
        LBSR FSUB
FAT4    PULS A
        EORA <FAS
        STA <FAS
        RTS

FEXP    LEAX K_L2E,PCR   ; 2^Y
        LBSR FMULX
FEXP2   LDA <FAX
        CMPA #136
        BHS FEX3
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LBSR FTOI
        PSHS B
        LBSR ITOF
        LDX <BASE
        LEAX T1,X
        LBSR FLDB
        LBSR FSUB        ; THE PART BEHIND THE POINT
        LEAX K_EXP,PCR
        LBSR FPOLY
        PULS A
        TSTA
        BMI FEX1
        ADDA <FAX
        BCS FEX4
        BRA FEX2
FEX1    ADDA <FAX
        BCC FEX5
FEX2    STA <FAX
        RTS
FEX3    LDA <FAS
        BPL FEX4
FEX5    LBRA FZERO
FEX4    LBRA E_OVER

FLOG    LDA <FAX
        LBEQ E_VALUE
        LDA <FAS
        LBMI E_VALUE
        LDA <FAX
        SUBA #128
        PSHS A
        LDA #128
        STA <FAX
        LEAX K_RTH,PCR
        LBSR FCMPX
        BLE FLO1
        INC <FAX         ; 0.7 TO 1.4
        DEC ,S
FLO1    LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LEAX K_ONE,PCR
        LBSR FADDX
        LDX <BASE
        LEAX T2,X
        LBSR FSTA
        LDX <BASE
        LEAX T1,X
        LBSR FLDA
        LEAX K_MONE,PCR
        LBSR FADDX
        LBSR FATOB
        LDX <BASE
        LEAX T2,X
        LBSR FLDA
        LBSR FDIV        ; (M-1)/(M+1)
        LEAX K_LOG,PCR
        LBSR FPOLYO
        LDX <BASE
        LEAX T1,X
        LBSR FSTA
        LDB ,S+
        SEX
        LBSR ITOF
        LEAX K_LN2,PCR
        LBSR FMULX
        LDX <BASE
        LEAX T1,X
        LBRA FADDX

; FA = FB^FA
FPOW    LDA <FAX
        BNE FPW1
        LEAX K_ONE,PCR   ; X^0
        LBRA FLDA
FPW1    LDA <FBX
        BNE FPW2
        LDA <FAS         ; 0^X
        LBMI E_ZERO
        LBRA FZERO
FPW2    LDX <BASE        ; T2=EXPONENT, T3=BASE
        LEAX T2,X
        LBSR FSTA
        LBSR FBTOA
        LDX <BASE
        LEAX T3,X
        LBSR FSTA
        LDX <BASE
        LEAX T2,X
        LBSR FLDA
        LBSR FINT
        LDX <BASE
        LEAX T2,X
        LBSR FCMPX
        BNE FPW5
        LDA <FAX
        CMPA #137
        BHS FPW5
        LBSR FTOI        ; WHOLE: MULTIPLY
        LDA <FAS
        PSHS A
        BPL FPW3
        NEGB
FPW3    PSHS B
        LEAX K_ONE,PCR
        LBSR FLDA
FPW6    LSR ,S
        BCC FPW7
        LDX <BASE
        LEAX T3,X
        LBSR FMULX
FPW7    LDA ,S
        BEQ FPW8
        LDX <BASE        ; NEXT SQUARE
        LEAX T1,X
        LBSR FSTA
        LDX <BASE
        LEAX T3,X
        LBSR FLDA
        LBSR FATOB
        LBSR FMUL
        LDX <BASE
        LEAX T3,X
        LBSR FSTA
        LDX <BASE
        LEAX T1,X
        LBSR FLDA
        BRA FPW6
FPW8    LEAS 1,S
        LDA ,S+
        BPL FPW9
        LEAX K_ONE,PCR
        LBSR FLDB
        LBRA FDIV
FPW5    LDX <BASE        ; EXP(LOG(X)*Y)
        LEAX T2,X
        LBSR FLDA
        LDD <FAX
        PSHS D
        LDD <FA2
        PSHS D
        LDA <FA4
        LDB <FAS
        PSHS D
        LDX <BASE
        LEAX T3,X
        LBSR FLDA
        LBSR FLOG
        PULS D
        STA <FB4
        STB <FBS
        PULS D
        STD <FB2
        PULS D
        STD <FBX
        LBSR FMUL
        LBRA FEXP
FPW9    RTS

; FA = 0 TO 1 BY CHANCE (XORSHIFT)
FRAND   BSR FRA5         ; S=S EOR S*2^13
        LDA <SEED
        EORA <R1
        STA <SEED
        LDD <SEED+1
        EORA <R2
        EORB <R3
        STD <SEED+1
        LDD <SEED        ; S=S EOR S/2^17
        LSRA
        RORB
        EORA <SEED+2
        EORB <SEED+3
        STD <SEED+2
        BSR FRA5         ; S=S EOR S*32
        LDD <SEED
        EORA <R0
        EORB <R1
        STD <SEED
        STD <FA1
        LDD <SEED+2
        EORA <R2
        EORB <R3
        STD <SEED+2
        STD <FA3
        CLR <FAG
        CLR <FAS
        LDA #128
        STA <FAX
        LBRA FNORM
FRA5    LDD <SEED
        STD <R0
        LDD <SEED+2
        STD <R2
        LDB #5
FRA6    ASL <R3
        ROL <R2
        ROL <R1
        ROL <R0
        DECB
        BNE FRA6
        RTS

; ---- TEXT TO NUMBER ----
; WITH SIGN AND BLANKS; CARRY: NO NUMBER
FINS    LDA ,Y+
        CMPA #32
        BEQ FINS
        CMPA #'+
        BEQ FINS
        CMPA #'-
        BNE FNS1
        BSR FINS
        BCS FNS2
        COM <FAS
        ANDCC #$FE
FNS2    RTS
FNS1    LEAY -1,Y
; DIGITS AT Y, WHICH MOVES ON
FINP    LDD #0
        STD <FA1
        STD <FA3
        STD <DEXP        ; AND DPT
        CLR <CNT2        ; DIGITS
FNP1    LDB ,Y+
        CMPB #'.
        BNE FNP2
        LDA <DPT
        BNE FNP5
        INC <DPT
        BRA FNP1
FNP2    SUBB #'0
        CMPB #9
        BHI FNP5
        INC <CNT2
        LDA <FA1
        CMPA #25
        BHS FNP4         ; ENOUGH DIGITS
        STB <CY
        LDD <FA1         ; TIMES 10
        STD <R0
        LDD <FA3
        STD <R2
        BSR FNP9
        BSR FNP9
        LDD <FA3
        ADDD <R2
        STD <FA3
        LDD <FA1
        ADCB <R1
        ADCA <R0
        STD <FA1
        BSR FNP9
        LDD <FA3
        ADDB <CY
        ADCA #0
        STD <FA3
        BCC FNP3
        LDD <FA1
        ADDD #1
        STD <FA1
FNP3    LDA <DPT
        BEQ FNP1
        DEC <DEXP
        BRA FNP1
FNP4    LDA <DPT
        BNE FNP1
        INC <DEXP
        BRA FNP1
FNP9    ASL <FA4
        ROL <FA3
        ROL <FA2
        ROL <FA1
        RTS
FNP5    LEAY -1,Y
        LDA <CNT2
        BNE FNP6
        LDA <DPT         ; ONLY A POINT
        BEQ FNP0
        LEAY -1,Y
FNP0    ORCC #1
        RTS
FNP6    LDA ,Y           ; E+12
        ANDA #$DF
        CMPA #'E
        BNE FNP8
        LEAX 1,Y
        CLR <CNT2
        LDA ,X+
        CMPA #'+
        BEQ FNP7
        CMPA #'-
        BNE FNPA
        COM <CNT2
FNP7    LDA ,X+
FNPA    SUBA #'0
        CMPA #9
        BHI FNP8         ; IT IS NOT AN EXPONENT
        LDB ,X
        SUBB #'0
        CMPB #9
        BHI FNPB
        LEAX 1,X
        PSHS B
        LDB #10
        MUL
        ADDB ,S+
        TFR B,A
FNPB    LEAY ,X
        TST <CNT2
        BPL FNPC
        NEGA
FNPC    ADDA <DEXP
        STA <DEXP
FNP8    CLR <FAS
        CLR <FAG
        LDA #160
        STA <FAX
        LBSR FNORM
        BSR FSC10
        ANDCC #$FE
        RTS

; FA = FA*10^DEXP
FSC10   LDA <DEXP
        BEQ FSC4
        BPL FSC1
        NEGA
FSC1    CMPA #64
        BHS FSC5
        STA <CNT2
        LEAX K_P10,PCR
FSC2    LSR <CNT2
        BCC FSC3
        STX <TP
        LBSR FLDB
        LDA <DEXP
        BMI FSC6
        LBSR FMUL
        BRA FSC7
FSC6    LBSR FSWAP
        LBSR FDIV
FSC7    LDX <TP
FSC3    LEAX 5,X
        LDA <CNT2
        BNE FSC2
FSC4    RTS
FSC5    LDA <DEXP
        LBPL E_OVER
        LBRA FZERO

; ---- NUMBER TO TEXT ----
; FA AS A WHOLE NUMBER OF 32 BITS IN FA1-FA4
FWHOLE  LDB #160
        SUBB <FAX
FWH1    SUBB #8
        BCS FWH2
        LDX <FA2
        LDA <FA1
        STX <FA3
        STA <FA2
        CLR <FA1
        BRA FWH1
FWH2    ADDB #8
        BEQ FWH4
FWH3    LSR <FA1
        ROR <FA2
        ROR <FA3
        ROR <FA4
        DECB
        BNE FWH3
FWH4    RTS

; FA1-FA4 AS 9 DIGITS TO U
FDIG    LEAX K_DEC,PCR
FDG1    LDA #'0-1
        STA ,U
FDG2    INC ,U
        LDD <FA3
        SUBD 2,X
        STD <FA3
        LDD <FA1
        SBCB 1,X
        SBCA ,X
        STD <FA1
        BCC FDG2
        LDD <FA3
        ADDD 2,X
        STD <FA3
        LDD <FA1
        ADCB 1,X
        ADCA ,X
        STD <FA1
        LEAU 1,U
        LEAX 4,X
        LDA -1,X
        CMPA #1
        BNE FDG1
        RTS

; FA > TEXT X, A BLANK OR - COMES FIRST AND A
; ZERO BYTE LAST. FA IS LOST
FOUT    PSHS Y,U
        LDY <BASE
        LEAY NBUF,Y
        LDA #32
        LDB <FAX
        BEQ FOU1
        LDB <FAS
        BPL FOU1
        LDA #'-
        CLR <FAS
FOU1    STA ,Y+
        LDA <FAX
        BNE FOU2
        LDA #'0
        STA ,Y+
        LBRA FOU20
FOU2    LEAU 24,Y        ; DIGITS GO THERE FIRST
        CMPA #129
        BLO FOU5
        CMPA #157
        BHI FOU5
        LDX <BASE        ; WHOLE NUMBERS ARE EASY
        LEAX T1,X
        LBSR FSTA
        LBSR FINT
        LDX <BASE
        LEAX T1,X
        LBSR FCMPX
        BEQ FOU3
        LDX <BASE
        LEAX T1,X
        LBSR FLDA
        BRA FOU5
FOU3    LBSR FWHOLE
        LBSR FDIG
        LEAX -9,U
        LDB #9
FOU4    LDA ,X+
        DECB
        CMPA #'0
        BEQ FOU4
FOU4A   STA ,Y+
        TSTB
        LBEQ FOU20
        LDA ,X+
        DECB
        BRA FOU4A
FOU5    LDA <FAX         ; ABOUT HOW MANY PLACES?
        LDB #77
        SUBA #128
        BPL FOU6
        NEGA
        MUL
        NEGA
        BRA FOU7
FOU6    MUL
FOU7    STA <PP
        NEGA
        ADDA #9
        STA <DEXP
        LBSR FSC10
FOU8    LEAX K_1E9,PCR   ; NOW 100000000 TO 999999999
        LBSR FCMPX
        BGT FOU9
        LEAX K_TEN,PCR
        LBSR FLDB
        LBSR FSWAP
        LBSR FDIV
        INC <PP
        BRA FOU8
FOU9    LEAX K_1E8,PCR
        LBSR FCMPX
        BLE FOU10
        LEAX K_TEN,PCR
        LBSR FMULX
        DEC <PP
        BRA FOU9
FOU10   LEAX K_HALF,PCR
        LBSR FADDX
        LBSR FWHOLE
        LBSR FDIG
        LEAX -9,U
        LDB #10          ; WITHOUT ZEROS AT THE END
FOU11   DECB
        LDA ,-U
        CMPA #'0
        BEQ FOU11
        LDA <PP
        CMPA #9
        BGT FOU15
        CMPA #-1
        BLT FOU15
        TSTA
        BGT FOU13
        LDA #'.          ; .0123
        STA ,Y+
FOU12   LDA <PP
        BEQ FOU14
        INC <PP
        LDA #'0
        STA ,Y+
        BRA FOU12
FOU13   LDA #'0          ; 123.4 OR 12000
        DECB
        BMI FOU13A
        LDA ,X+
FOU13A  STA ,Y+
        DEC <PP
        BNE FOU13
        TSTB
        BLE FOU20
        LDA #'.
        STA ,Y+
FOU14   LDA ,X+
        STA ,Y+
        DECB
        BNE FOU14
        BRA FOU20
FOU15   LDA ,X+          ; 1.23E+20
        STA ,Y+
        DECB
        BEQ FOU17
        LDA #'.
        STA ,Y+
FOU16   LDA ,X+
        STA ,Y+
        DECB
        BNE FOU16
FOU17   LDD #$452B       ; E+
        DEC <PP
        BPL FOU18
        NEG <PP
        LDB #'-
FOU18   STD ,Y++
        LDB <PP
        LDA #'0-1
FOU19   INCA
        SUBB #10
        BCC FOU19
        ADDB #'0+10
        STD ,Y++
FOU20   CLR ,Y
        LDX <BASE
        LEAX NBUF,X
        PULS Y,U,PC

; ---- NUMBERS ----
K_SIN   FCB 6
        FCB $84,$E6,$4D,$AF,$9A
        FCB $86,$28,$0A,$03,$96
        FCB $87,$99,$68,$97,$5F
        FCB $87,$23,$35,$E0,$35
        FCB $86,$A5,$5D,$E7,$29
        FCB $83,$49,$0F,$DA,$A2
K_ATN   FCB 6
        FCB $7D,$A0,$89,$75,$AD
        FCB $7D,$61,$FE,$BE,$0B
        FCB $7E,$92,$44,$18,$0E
        FCB $7E,$4C,$CC,$C1,$46
        FCB $7F,$AA,$AA,$AA,$A9
        FCB $81,$00,$00,$00,$00
K_EXP   FCB 9
        FCB $6D,$72,$29,$48,$03
        FCB $70,$72,$06,$0D,$83
        FCB $74,$22,$45,$39,$F1
        FCB $77,$2E,$B8,$8A,$CB
        FCB $7A,$1D,$95,$B9,$9E
        FCB $7C,$63,$58,$43,$C3
        FCB $7E,$75,$FD,$F0,$05
        FCB $80,$31,$72,$17,$F8
        FCB $81,$00,$00,$00,$00
K_LOG   FCB 5
        FCB $7E,$6E,$ED,$D4,$B9
        FCB $7F,$12,$2E,$03,$91
        FCB $7F,$4C,$CC,$F5,$F3
        FCB $80,$2A,$AA,$AA,$A6
        FCB $82,$00,$00,$00,$00
K_INV2P FCB $7E,$22,$F9,$83,$6E
K_PI    FCB $82,$49,$0F,$DA,$A2
K_PI2   FCB $81,$49,$0F,$DA,$A2
K_PI6   FCB $80,$06,$0A,$91,$C1
K_RT3   FCB $81,$5D,$B3,$D7,$43
K_TAN15 FCB $7F,$09,$30,$A2,$F5
K_L2E   FCB $81,$38,$AA,$3B,$29
K_LN2   FCB $80,$31,$72,$17,$F8
K_HALF  FCB $80,$00,$00,$00,$00
K_QRT   FCB $7F,$00,$00,$00,$00
K_MQRT  FCB $7F,$80,$00,$00,$00
K_ONE   FCB $81,$00,$00,$00,$00
K_MONE  FCB $81,$80,$00,$00,$00
K_RTH   FCB $80,$35,$04,$F3,$34
K_1E9   FCB $9E,$6E,$6B,$27,$FE
K_1E8   FCB $9B,$3E,$BC,$1F,$FE
K_P10                    ; 10^1, 2, 4, 8, 16, 32
K_TEN   FCB $84,$20,$00,$00,$00
        FCB $87,$48,$00,$00,$00
        FCB $8E,$1C,$40,$00,$00
        FCB $9B,$3E,$BC,$20,$00
        FCB $B6,$0E,$1B,$C9,$BF
        FCB $EB,$1D,$C5,$AD,$A8
K_DEC   FCB $05,$F5,$E1,$00
        FCB $00,$98,$96,$80
        FCB $00,$0F,$42,$40
        FCB $00,$01,$86,$A0
        FCB $00,$00,$27,$10
        FCB $00,$00,$03,$E8
        FCB $00,$00,$00,$64
        FCB $00,$00,$00,$0A
        FCB $00,$00,$00,$01
