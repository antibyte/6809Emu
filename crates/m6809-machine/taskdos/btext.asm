; BTEXT - TEXTS, INPUT, OUTPUT AND FILES FOR
; BASIC.ASM
;
; A TEXT IS A DESCRIPTOR: LENGTH AND ADDRESS.
; ITS CHARACTERS LIE IN THE PROGRAM OR AT THE
; END OF THE MEMORY; THERE THE LENGTH AND THE
; ADDRESS OF THE DESCRIPTOR FOLLOW THEM.

; ---- OUTPUT ----
; A TO THE SCREEN, THE FILE OR (OUTH=$FF) DST
OUTC    PSHS D
        STA <LASTC
        LDB <OUTH
        BNE OUT3
        JSR PUTC
        CMPA #32
        BLO OUT2
        INC <COLN
        LDA <COLN
        CMPA #32
        BLO OUT1
OUT4    CLR <COLN
OUT1    PULS D,PC
OUT2    CMPA #13
        BEQ OUT4
        CMPA #12
        BEQ OUT4
        CMPA #8
        BNE OUT1
        TST <COLN
        BEQ OUT1
        DEC <COLN
        BRA OUT1
OUT3    BMI OUT5
        JSR FPUTC
        LBCS E_DOS
        INC <COLN
        CMPA #13
        BEQ OUT4
        BRA OUT1
OUT5    PSHS X
        LDX <DST
        STA ,X+
        CLR ,X
        STX <DST
        PULS X
        BRA OUT1
OUTS    LDA ,X+
        BEQ OUT9
        BSR OUTC
        BRA OUTS
OUT9    RTS
OUTNL   LDA #13
        BRA OUTC
; B BLANKS
BLANKS  TSTB
        BEQ OUT9
        LDA #32
        BSR OUTC
        DECB
        BRA BLANKS

; ---- TEXTS ----
; IF X IS A TEMPORARY DESCRIPTOR, FREE IT AND
; ALL AFTER IT
POPT    TFR X,D
        SUBD <BASE
        SUBD #TDESC
        BCS OUT9
        CMPD #TDEND-TDESC
        BHS OUT9
        STX <TSP
        RTS

; DESCRIPTOR FOR B CHARACTERS AT X > SDP, VT
MKTEMP  PSHS B
        LDD <BASE
        ADDD #TDEND
        CMPD <TSP
        LBLS E_CPLX
        PULS B
        LDU <TSP
        STB ,U
        STX 1,U
        STU <SDP
        LEAU 3,U
        STU <TSP
        LDA #1
        STA <VT
        RTS

; A NEW TEXT OF B CHARACTERS > X=THEIR PLACE,
; SDP, VT. MOVES OTHER TEXTS
STRNEW  PSHS B,U
        LDX #0
        TSTB
        BEQ STN1
        BSR TAKE
        BCC STN1
        BSR GARBC
        LDB ,S
        BSR TAKE
        LBCS E_MEM
STN1    LDB ,S
        BSR MKTEMP
        LDX <SDP
        BSR OWN
        LDX <SDP
        LDX 1,X
        PULS B,U,PC

TAKE    CLRA
        ADDD #3
        STD <TD
        LDD <FRETOP
        SUBD <TD
        BCS TAK1
        CMPD <AEND
        BLO TAK1
        STD <FRETOP
        TFR D,X
TAK1    RTS

; THE CHARACTERS OF X BELONG TO IT
OWN     LDB ,X
        BEQ OWN1
        LDU 1,X
        CMPU <FRETOP
        BLO OWN1
        CLRA
        LEAU D,U
        STB ,U
        STX 1,U
OWN1    RTS

; THROW UNUSED TEXTS AWAY
GARBC   PSHS D,X,Y,U
        LDD <BASE
        ADDD #TDEND
        STD <TD
        LDX <TSP
GC0     CMPX <TD
        BHS GC1
        CLR ,X+
        BRA GC0
GC1     LDX <WEND
        LEAU ,X
GC2     CMPX <FRETOP
        BLS GC5
        LDY -2,X         ; WHOSE IS IT?
        LDB -3,X
        CLRA
        ADDD #3
        STD <TD
        TFR X,D
        SUBD <TD
        STD <GCB
        LDA ,Y
        CMPA -3,X
        BNE GC4
        LDD 1,Y
        CMPD <GCB
        BNE GC4
GC3     LDA ,-X
        STA ,-U
        CMPX <GCB
        BNE GC3
        STU 1,Y
        BRA GC2
GC4     LDX <GCB
        BRA GC2
GC5     STU <FRETOP
        PULS D,X,Y,U,PC

; B BYTES FROM U TO X
COPYB   TSTB
        BEQ OWN1
CPB1    LDA ,U+
        STA ,X+
        DECB
        BNE CPB1
        RTS

; NEW TEXT WITH THE B CHARACTERS AT U
COPYIN  LBSR STRNEW
        BRA COPYB

; THE NEW TEXT SDP TAKES THE PLACE OF X, IF
; THAT IS TEMPORARY; CARRY: IT IS NOT
REPL    LDU <TSP
        LBSR POPT
        CMPU <TSP
        BNE RPL1
        ORCC #1
        RTS
RPL1    LDU <SDP
        STX <SDP
        LDA ,U
        STA ,X
        LDD 1,U
        STD 1,X
        LEAU 3,X
        STU <TSP
        LBSR OWN
        ANDCC #$FE
RPL2    RTS

; TEXT SDP TO THE VARIABLE X
ASSTR   LDU <SDP
        CMPX <SDP
        BEQ RPL2
        LDB ,U
        BEQ ASS1
        LDD 1,U
        CMPD <WBEG       ; IN THE PROGRAM?
        BLO ASS2
        CMPD <VBASE
        BLO ASS1
        CMPD <FRETOP
        BLO ASS2
        TFR U,D          ; ONLY TEMPORARY?
        SUBD <BASE
        CMPD #TDEND
        BHS ASS2
ASS1    LDA ,U
        STA ,X
        LDD 1,U
        STD 1,X
        LBRA OWN
ASS2    PSHS X,U
        LDB ,U
        LBSR STRNEW
        LDU 2,S
        LDU 1,U
        BSR COPYB
        PULS X,U
        BRA ASSTR

; TEXTS U AND SDP > ONE
CONCAT  LDX <SDP
        PSHS X,U
        LDB ,U
        ADDB ,X
        LBCS E_LEN
        LBSR STRNEW
        LDU 2,S
        LDB ,U
        LDU 1,U
        LBSR COPYB
        LDU ,S
        LDB ,U
        LDU 1,U
        LBSR COPYB
        PULS X
        PULS U
        PSHS X
        LEAX ,U
        LBSR REPL
        PULS X
        LBCS REPL
        RTS

; TEXTS U AND SDP > B=1, 0, -1 LIKE FCMP
CMPTXT  LDX <SDP
        PSHS X,Y,U
        LDA ,U
        LDB ,X
        PSHS D
        LDX 1,X
        LDU 1,U
CTX1    LDB #$FF
        LDA ,S
        BEQ CTX3
        LDB #1
        LDA 1,S
        BEQ CTX4
        LDA ,U+
        CMPA ,X+
        BHI CTX4
        BLO CTX2
        DEC ,S
        DEC 1,S
        BRA CTX1
CTX2    LDB #$FF
        BRA CTX4
CTX3    TST 1,S
        BNE CTX4
        CLRB
CTX4    LEAS 2,S
        STB <TB
        PULS X
        LBSR POPT
        LDX 2,S
        LBSR POPT
        LDB <TB
        PULS Y,U,PC

; SDP > B CHARACTERS AT X, IT IS FREE THEN
UNTEXT  LDX <SDP
        LBSR POPT
        LDB ,X
        LDX 1,X
        TSTB
        RTS
; SDP > WBUF WITH A 0 AT THE END
TOWBUF  BSR UNTEXT
        CMPB #40
        LBHI E_LEN
        LEAU ,X
        LDX <BASE
        LEAX WBUF,X
        PSHS X
        LBSR COPYB
        CLR ,X
        PULS X,PC

; ---- FUNCTIONS WITH TEXTS ----
F_LEN   BSR UNTEXT
        LBRA P_BYTE
F_ASC   BSR UNTEXT
        LBEQ E_VALUE
        LDB ,X
        LBRA P_BYTE
F_VAL   BSR TOWBUF
        PSHS Y
        LEAY ,X
        CLR <VT
        LDD ,Y
        ANDB #$DF
        CMPD #$2648      ; &H
        BEQ VAL1
        LBSR FINS
        BCC VAL2
        LBSR FZERO
        BRA VAL2
VAL1    LEAY 2,Y
        LBSR GETHEX
        LBSR UTOF
VAL2    PULS Y,PC
F_STRS  LBSR FOUT
; TEXT X WITH A 0 AT THE END
ZTEXT   CLRB
        LEAU ,X
ZTX1    LDA ,X+
        BEQ ZTX2
        INCB
        BRA ZTX1
ZTX2    LBRA COPYIN
F_HEXS  LBSR FTOW
        LBSR HEXTXT
        BRA ZTEXT
F_CHRS  BSR ARGB
CHRTXT  LDX <BASE
        LEAX WBUF,X
        STB ,X
        LEAU ,X
        LDB #1
        LBRA COPYIN
F_INKEYS JSR KEY
        TFR A,B
        TSTB
        BNE CHRTXT
        LDX #0
        LBRA MKTEMP
; NUMBER FA > B
ARGB    LBSR FTOI
        TSTA
        LBNE E_VALUE
        TSTB
        RTS
F_SPACES BSR ARGB
        LDA #32
; B TIMES CHARACTER A
FILLTX  PSHS A
        LBSR STRNEW
        PULS A
        TSTB
        BEQ FTX2
FTX1    STA ,X+
        DECB
        BNE FTX1
FTX2    RTS
; STRING$(5,"X") OR (5,65)
F_STRNGS LDB #'(
        LBSR NEED
        LBSR EVBYTE
        PSHS B
        LBSR NEEDCM
        LBSR EVAL
        LDA <VT
        BEQ STG1
        LBSR F_ASC
STG1    BSR ARGB
        TFR B,A
        PULS B
        BSR FILLTX
        LBRA CLOSEP
F_TIMES LDX <BASE
        LEAX NBUF,X
        LEAU 4,X
        PSHS X
        LEAX ,U
        JSR GETTIM
        LDX ,S
        LDB #3
TIM1    LDA ,U+
        PSHS B
        LDB #'0-1
TIM2    INCB
        SUBA #10
        BCC TIM2
        ADDA #'0+10
        EXG A,B
        STD ,X++
        LDA #':
        STA ,X+
        PULS B
        DECB
        BNE TIM1
        PULS U
        LDB #8
        LBRA COPYIN

F_LEFTS BSR TXTARG
        CLRA
        BRA SUBTXT
F_RIGHTS BSR TXTARG
        LDA ,U
        STB <TB
        SUBA <TB
        BCC SUBTXT
        CLRA
        BRA SUBTXT
; ("TEXT",5 > U, B
TXTARG  LDB #'(
        LBSR NEED
        LBSR EVTEXT
        LDU <SDP
        PSHS U
        LBSR NEEDCM
        LBSR EVBYTE
        PULS U,PC
F_MIDS  BSR TXTARG
        DECB
        CMPB #255
        LBEQ E_VALUE
        PSHS B,U
        LBSR COMMA
        BEQ MID2
        LDB #255
        BRA MID1
MID2    LBSR EVBYTE
MID1    PULS A,U
; B CHARACTERS OF U BEHIND THE FIRST A
SUBTXT  STB <TD
        STA <TB
        LDB ,U
        SUBB <TB
        BCC SUB1
        CLRB
SUB1    CMPB <TD
        BLS SUB2
        LDB <TD
SUB2    PSHS A,U
        LBSR STRNEW
        PULS A,U
        PSHS U
        LDU 1,U
        PSHS B
        TFR A,B
        CLRA
        LEAU D,U
        PULS B
        LBSR COPYB
        PULS X
        LBSR REPL
        LBRA CLOSEP

; INSTR([START,]"WHERE","WHAT")
F_INSTR LDB #'(
        LBSR NEED
        LBSR EVAL
        LDB #1
        LDA <VT
        BNE INS1
        LBSR ARGB
        LBEQ E_VALUE
        PSHS B
        LBSR NEEDCM
        LBSR EVTEXT
        PULS B
INS1    PSHS B
        LDX <SDP
        PSHS X
        LBSR NEEDCM
        LBSR EVTEXT
        LBSR CLOSEP
        PULS U
        PULS B
        PSHS Y
        LDX <SDP
        LDA ,U           ; PLACES LEFT
        SUBA ,X
        BCS INS8
        INCA
        STA <TD
        STB <TB          ; THIS PLACE
        LDU 1,U
        DECB
        CLRA
        LEAU D,U
INS2    LDA <TB
        CMPA <TD
        BHI INS8
        PSHS U
        LDX <SDP
        LDB ,X
        LDY 1,X
INS3    TSTB
        BEQ INS9
        DECB
        LDA ,Y+
        CMPA ,U+
        BEQ INS3
        PULS U
        LEAU 1,U
        INC <TB
        BNE INS2
INS8    CLRB
        BRA INS10
INS9    PULS U
        LDB <TB
INS10   PULS Y
        LBRA P_BYTE

F_EOF   LBSR ARGB
        LBSR FILE
        CLR <VT
        LDA 1,U
        CMPA #1
        BNE EOF1
        LDA 3,U
        LBNE TRUE
EOF1    LBRA FALSE

; ---- PRINT ----
S_PRINT LDA <COLN
        PSHS A
        LBSR SKIPB
        CMPA #'#
        BNE PRT0
        LBSR FILENO      ; TO A FILE
        LDB 1,U
        CMPB #2
        LBNE E_FILE
        LDB ,U
        STB <OUTH
        CLR <COLN
        LBSR COMMA
PRT0    CLR <NONL
PRT1    LDX <BASE
        LEAX TDESC,X
        STX <TSP
        LBSR ATEND
        BEQ PRT9
        CLR <NONL
        LEAY 1,Y
        CMPA #';
        BEQ PRT2
        CMPA #',
        BEQ PRT3
        CMPA #'@
        BEQ PRT4
        CMPA #T_TAB
        BEQ PRT5
        CMPA #T_SPC
        BEQ PRT6
        CMPA #T_USING
        LBEQ USING
        LEAY -1,Y
        LBSR EVAL
        LDA <VT
        BNE PRT8
        LBSR FOUT        ; NUMBER WITH A BLANK
        LBSR OUTS
        LDA #32
        LBSR OUTC
        BRA PRT1
PRT8    BSR OUTTXT
        BRA PRT1
PRT3    LDB <COLN        ; NEXT ZONE
        ANDB #15
        NEGB
        ADDB #16
        LBSR BLANKS
PRT2    INC <NONL
        BRA PRT1
PRT4    LBSR EVINT       ; PLACE ON THE SCREEN
        BSR ATPOS
        LBSR COMMA
        BRA PRT1
PRT5    LBSR PARENS      ; TAB(10)
        LBSR ARGB
        TST <OUTH
        BNE PRT5A
        ANDB #31
PRT5A   CMPB <COLN
        BHS PRT5B
        LBSR OUTNL
PRT5B   SUBB <COLN
        BRA PRT7
PRT6    LBSR PARENS
        LBSR ARGB
PRT7    LBSR BLANKS
        BRA PRT2
PRT9    LDA <NONL
        BNE PRT10
        LBSR OUTNL
PRT10   PULS A
        TST <OUTH
        BEQ PRT11
        STA <COLN
        CLR <OUTH
PRT11   RTS

; TEXT SDP
OUTTXT  LBSR UNTEXT
OTX1    BEQ PRT11
        LDA ,X+
        LBSR OUTC
        DECB
        BRA OTX1

; #1 > U=ITS ENTRY
FILENO  LBSR SKIPB
        CMPA #'#
        BNE FNO1
        LEAY 1,Y
FNO1    LBSR EVBYTE
; NUMBER B
FILE    DECB
        CMPB #3
        LBHI E_VALUE
        ASLB
        ASLB
        LDX <BASE
        LEAX FTAB,X
        ABX
        LEAU ,X
        RTS

; CURSOR TO PLACE D
ATPOS   CMPD #511
        LBHI E_VALUE
        STB <COLN
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        LDB <COLN
        ANDB #31
        STB <COLN
        JMP SETCUR
S_LOCATE LBSR EVBYTE
        CMPB #15
        LBHI E_VALUE
        PSHS B
        LBSR NEEDCM
        LBSR EVBYTE
        CMPB #31
        LBHI E_VALUE
        STB <COLN
        PULS A
        JMP SETCUR

; PRINT USING "##.##";A;B
USING   LBSR EVTEXT
        LDX <SDP
        PSHS X
        CLR ,-S          ; PLACE IN THE FORMAT
USG1    LBSR ATEND
        BEQ USG9
        LEAY 1,Y
        CMPA #';
        BEQ USG2
        CMPA #',
        LBNE E_SYN
USG2    LBSR ATEND
        BEQ USG9A
        LDX <TSP
        PSHS X
        LBSR EVAL
        BSR FIELD
        PULS X
        STX <TSP
        BRA USG1
USG9A   INC <NONL
USG9    LEAS 3,S
        LBRA PRT9

; NEXT CHARACTER OF THE FORMAT > A, 0 AT ITS
; END. ON THE STACK 2 RETURNS, X, THEN PLACE
UCHAR   LDX 7,S
        LDB 6,S
        CMPB ,X
        BHS UCH1
        INC 6,S
        LDX 1,X
        ABX
        LDA ,X
        RTS
UCH1    CLRA
        RTS
; VALUE AS THE FORMAT WANTS IT
FIELD   CLR <TB          ; TWICE WITHOUT A FIELD?
FLD1    BSR UCHAR
        TSTA
        BNE FLD2
        CLR 4,S          ; FROM THE START
        INC <TB
        LDA <TB
        CMPA #2
        LBEQ E_VALUE
        BRA FLD1
FLD2    CMPA #'&
        BEQ FLD3
        CMPA #'!
        BEQ FLD4
        CMPA #'#
        BEQ FLD5
        CMPA #'+
        BNE FLD2A
        BSR UCHAR        ; + BEFORE # SHOWS THE SIGN
        TSTA
        BEQ FLD2B
        CMPA #'#
        BEQ FLD2C
        DEC 4,S
        BRA FLD2B
FLD2C   LDA #'+
        BRA FLD5A
FLD2B   LDA #'+
FLD2A   LBSR OUTC
        BRA FLD1
FLD3    LBSR CHKTXT
        LBSR OUTTXT
        BRA FLDEND
FLD4    LBSR CHKTXT
        LBSR UNTEXT
        LDA #32
        TSTB
        BEQ FLD4A
        LDA ,X
FLD4A   LBSR OUTC
        BRA FLDEND
FLD5    CLRA
FLD5A   STA <M1          ; SIGN
        LBSR CHKNUM
        LDA #1
        STA <M1+1        ; PLACES
        CLR <M2          ; BEHIND THE POINT + 1
        CLR <M2+1        ; COMMAS?
FLD6    BSR UCHAR
        TSTA
        BEQ FLD9
        CMPA #'#
        BEQ FLD7
        CMPA #',
        BEQ FLD8
        CMPA #'.
        BNE FLD6A
        LDA <M2
        BNE FLD6A
        INC <M2
        BRA FLD6
FLD6A   DEC 4,S
        BRA FLD9
FLD7    LDA <M2
        BEQ FLD7A
        INC <M2
        BRA FLD6
FLD7A   INC <M1+1
        BRA FLD6
FLD8    LDA <M2
        BNE FLD6A
        INC <M2+1
        INC <M1+1
        BRA FLD6
FLD9    BSR USNUM
; THE TEXT BEHIND THE FIELD
FLDEND  LBSR UCHAR
        TSTA
        BEQ FLE1
        CMPA #'#
        BEQ FLE2
        CMPA #'&
        BEQ FLE2
        CMPA #'!
        BEQ FLE2
        CMPA #'+
        BEQ FLE2
        LBSR OUTC
        BRA FLDEND
FLE2    DEC 4,S
FLE1    RTS

; NUMBER FA: SIGN M1, M1+1 PLACES, M2, M2+1
USNUM   LDA <M1
        BEQ USN0
        INC <M1+1        ; + HAS ITS OWN PLACE
USN0    LDA <FAS
        BPL USN1
        LDB #'-
        STB <M1
        CLR <FAS
USN1    LDA <M2
        BEQ USN2
        DECA
        CMPA #8
        LBHI E_VALUE
USN2    STA <DEXP
        LBSR FSC10
        LEAX K_HALF,PCR
        LBSR FADDX
        LEAX K_1E9,PCR
        LBSR FCMPX
        BLE USN9         ; TOO LARGE
        LBSR FWHOLE
        LDX <BASE
        LEAU NBUF,X
        LBSR FDIG
        LEAU -1,U        ; LAST DIGIT
        LDX <BASE
        LEAX WBUF+40,X
        CLR ,X
        LDB #9           ; DIGITS LEFT
        LDA <M2
        BEQ USN4
USN3    DEC <M2
        BEQ USN3A
        LDA ,U
        LEAU -1,U
        STA ,-X
        DECB
        BRA USN3
USN3A   LDA #'.
        STA ,-X
USN4    CLR <TB          ; WHOLE PART
USN5    LDA <TB          ; A COMMA AFTER THREE DIGITS
        CMPA #3
        BNE USN6
        CLR <TB
        LDA <M2+1
        BEQ USN6
        LDA #',
        STA ,-X
        DEC <M1+1
USN6    INC <TB
        LDA #'0
        TSTB
        BEQ USN6A
        LDA ,U
        LEAU -1,U
        DECB
USN6A   STA ,-X
        DEC <M1+1
        PSHS B,U         ; ONLY ZEROS LEFT?
USN7    TSTB
        BEQ USN8
        DECB
        LDA ,U
        LEAU -1,U
        CMPA #'0
        BEQ USN7
        PULS B,U
        BRA USN5
USN8    PULS B,U
        LDA <M1
        BEQ USN8A
        STA ,-X
        DEC <M1+1
USN8A   LDB <M1+1
        BMI USN10
        LBSR BLANKS
        LBRA OUTS
USN10   LDA #'%          ; IT DOES NOT FIT
        LBSR OUTC
        LBRA OUTS
USN9    LDA #'%
        LBSR OUTC
        LDA <DEXP
        NEGA
        STA <DEXP
        LBSR FSC10
        LDA <M1
        CMPA #'-
        BNE USN11
        COM <FAS
USN11   LBSR FOUT
        LBRA OUTS

; ---- INPUT ----
S_INPUT LBSR SKIPB
        CMPA #'#
        LBEQ INFILE
        BSR PROMPT
INP1    PSHS Y           ; FOR ONCE MORE
        BSR INLINE
        LDX <BASE
        LEAX LBUF,X
        STX <ITP
        ABX
        STX <ITE
INP2    LBSR VARREF
        LDA <VINT
        LDB <VT
        BSR ITEM
        BCS INP5
        LBSR COMMA
        BNE INP4
        LDX <ITP
        CMPX <ITE
        BHS INP3
        LEAX 1,X
        STX <ITP
        BRA INP2
INP3    LDA #'?          ; THERE ARE MORE VARIABLES
        LBSR OUTC
        BSR QUEST
        LEAS 2,S
        BRA INP1
INP4    PULS X,PC
INP5    LEAX M_REDO,PCR
        LBSR OUTS
        PULS Y
        BSR QUEST
        BRA INP1
; "TEXT"; OR "TEXT",
PROMPT  LBSR SKIPB
        CMPA #T_LIT
        BNE QUEST
        LEAY 1,Y
        LBSR P_LIT
        LBSR OUTTXT
        LBSR COMMA
        BEQ QST1
        LDB #';
        LBSR NEED
QUEST   LDA #'?
        LBSR OUTC
        LDA #32
        LBRA OUTC
; A LINE INTO LBUF > B
INLINE  LDX <BASE
        LEAX LBUF,X
        CLR ,X
        LDB #250
        JSR GETLIN
        LBCS BREAKS
        CLR <COLN
QST1    RTS

; ITEM AT ITP TO THE VARIABLE X, A=VINT, B=VT
; CARRY: IT IS NO NUMBER
ITEM    PSHS D,X,Y
        LDY <ITP
ITM1    CMPY <ITE
        BHS ITM2
        LDA ,Y+
        CMPA #32
        BEQ ITM1
        LEAY -1,Y
ITM2    TST 1,S
        BNE ITM5
        CMPY <ITE
        BLO ITM3
        LBSR FZERO
        BRA ITM4
ITM3    LBSR FINS
        BCS ITM9
ITM4    BSR ITEND
        BCS ITM9
        CLR <VT
ITM4A   PULS D,X
        STY <ITP
        LBSR STORE
        LDX <BASE
        LEAX TDESC,X
        STX <TSP
        ANDCC #$FE
        PULS Y,PC
ITM9    ORCC #1
        PULS D,X,Y,PC
ITM5    CLRB             ; TEXT
        LDA ,Y
        CMPA #'"
        BNE ITM7
        LEAY 1,Y
        LEAX ,Y
ITM6    CMPY <ITE
        BHS ITM8
        LDA ,Y+
        CMPA #'"
        BEQ ITM8
        INCB
        BRA ITM6
ITM7    LEAX ,Y
ITM7A   CMPY <ITE
        BHS ITM7B
        LDA ,Y+
        INCB
        CMPA #',
        BNE ITM7A
        LEAY -1,Y
        DECB
ITM7B   TSTB             ; WITHOUT BLANKS AT ITS END
        BEQ ITM8
        LEAU ,Y
ITM7C   LDA ,-U
        CMPA #32
        BNE ITM8
        DECB
        BNE ITM7C
ITM8    LBSR MKTEMP
        BSR ITEND
        BCS ITM9
        BRA ITM4A
; NOTHING ELSE BEFORE THE COMMA?
ITEND   CMPY <ITE
        BHS ITD1
        LDA ,Y
        CMPA #',
        BEQ ITD1
        LEAY 1,Y
        CMPA #32
        BEQ ITEND
        ORCC #1
        RTS
ITD1    ANDCC #$FE
        RTS

; INPUT #1,A,B$
INFILE  BSR INFNO
INF1    LBSR COMMA
        LBNE QST1
        LBSR VARREF
        LDA <VINT
        LDB <VT
        PSHS D,X
        LDB #',
        BSR FITEM
        PULS D,X
        LBSR ITEM
        LBCS E_TYPE
        BRA INF1
; FILE FOR INPUT > FNUM=ITS ENTRY
INFNO   LBSR FILENO
        LDA 1,U
        CMPA #1
        LBNE E_FILE
        STU <FNUM
        RTS
; ITEM OF THE FILE UP TO B OR THE END OF THE
; LINE INTO LBUF
FITEM   LDX <BASE
        LEAX LBUF,X
        STX <ITP
        CLRA
        PSHS D           ; IN QUOTES? END
        LDU <FNUM
        LDA 3,U
        BEQ FIT1
        LDB #1           ; END OF FILE
        LBRA E_DOS
FIT1    LDA 2,U
        BSR RDCHAR
        CMPA #13
        BEQ FIT4
        CMPA #'"
        BNE FIT2
        COM ,S
FIT2    CMPA 1,S
        BNE FIT3
        TST ,S
        BEQ FIT4
FIT3    CMPX <ITP
        BNE FIT3A
        CMPA #10
        BEQ FIT5
FIT3A   STA ,X+
        TFR X,D
        CMPB #250
        LBHS E_LEN
FIT5    LDA 3,U
        BEQ FIT1
FIT4    STX <ITE
        CLR ,X
        PULS D,PC
; NEXT CHARACTER OF FILE U INTO ITS ENTRY
RDCHAR  PSHS D
        LDB ,U
        JSR FGETC
        BCS RDC1
        STA 2,U
        PULS D,PC
RDC1    CMPB #1
        LBNE E_DOS
        STB 3,U
        PULS D,PC

; LINE INPUT ["TEXT";] A$ OR LINE INPUT #1,A$
LINEIN  LEAY 1,Y
        LBSR SKIPB
        CMPA #'#
        BNE LIN1
        BSR INFNO
        LBSR NEEDCM
        LDB #13
        BSR FITEM
        BRA LIN3
LIN1    CMPA #T_LIT
        BNE LIN2
        LEAY 1,Y
        LBSR P_LIT
        LBSR OUTTXT
        LEAY 1,Y         ; ; OR ,
LIN2    LBSR INLINE
        LDX <BASE
        LEAX LBUF,X
        STX <ITP
        ABX
        STX <ITE
LIN3    LBSR VARREF
        LDA <VT
        LBEQ E_TYPE
        PSHS X
        LDX <ITP
        LDD <ITE
        SUBD <ITP
        LBSR MKTEMP
        PULS X
        LBRA ASSTR

; ---- FILES ----
; A TEXT AS A NAME > X
GETNAME LBSR EVTEXT
        LBRA TOWBUF
; OPEN "I",#1,"NAME"
S_OPEN  LBSR EVTEXT
        LBSR UNTEXT
        LBEQ E_VALUE
        LDA ,X
        ANDA #$DF
        LDB #0
        CMPA #'I
        BEQ OPN1
        INCB
        CMPA #'O
        BEQ OPN1
        INCB
        CMPA #'A
        LBNE E_VALUE
OPN1    PSHS B
        LBSR NEEDCM
        LBSR FILENO
        LDB 1,U
        BEQ OPN2
        LDB #4           ; IN USE
        LBRA E_DOS
OPN2    PSHS U
        LBSR NEEDCM
        BSR GETNAME
        PULS U
        LDA ,S
        JSR OPEN
        LBCS E_DOS
        STA ,U
        PULS A
        CLRB
        STB 3,U
        INCB
        TSTA
        BEQ OPN3
        INCB
        STB 1,U
        RTS
OPN3    STB 1,U
        LBRA RDCHAR
S_CLOSE LBSR ATEND
        BEQ CLOSAL
CLO1    LBSR FILENO
        BSR CLOSEU
        LBCS E_DOS
        LBSR COMMA
        BEQ CLO1
        RTS
CLOSEU  LDA 1,U
        BEQ CLO2
        CLR 1,U
        LDA ,U
        JMP CLOSE
CLO2    ANDCC #$FE
        RTS
; CLOSE ALL FILES
CLOSAL  LDX <BASE
        LEAU FTAB,X
        LDA #4
CLO3    PSHS A
        BSR CLOSEU
        LEAU 4,U
        PULS A
        DECA
        BNE CLO3
        RTS
S_KILL  LBSR GETNAME
        JSR DELETE
        LBCS E_DOS
        RTS
; FILES ["1:*.BAS"]
S_FILES LDX <BASE
        LEAX WBUF,X
        CLR ,X
        LBSR ATEND
        BEQ FLS1
        LBSR GETNAME
FLS1    LEAS -48,S       ; DIR IS A COMMAND OF TASKDOS
        LDD #$4449
        STD ,S
        LDD #$5220
        STD 2,S
        LEAU 4,S
FLS2    LDA ,X+
        STA ,U+
        BNE FLS2
        LEAX ,S
        BSR RUNCMD
        LEAS 48,S
        RTS
S_SHELL LBSR GETNAME
RUNCMD  LBSR FRESH
        CLRA
        JSR SPAWN
        LBCS E_DOS
        TSTB
        BNE RCM1
        TSTA
        BEQ RCM1
        JSR WAIT
RCM1    JSR GETCUR
        STB <COLN
        RTS

; NAME X > PNAME, .BAS IF IT HAS NO TYPE
SETPN   PSHS Y
        LDY <BASE
        LEAY PNAME,Y
        LDB #26
SPN1    LDA ,X+
        CMPA #'!
        BLO SPN2
        STA ,Y+
        DECB
        BEQ SPN2
        BRA SPN1
SPN2    CLR ,Y
        LEAX ,Y
SPN3    LDA ,-X
        CMPA #'.
        BEQ SPN4
        INCB
        CMPB #26
        BLO SPN3
        LEAX M_BAS,PCR
SPN5    LDA ,X+
        STA ,Y+
        BNE SPN5
SPN4    PULS Y,PC
M_BAS   FCC ".BAS",0

S_LOAD  LBSR GETNAME
        BSR SETPN
        CLRA
        BSR LOADP
        LBRA READY
S_MERGE LBSR GETNAME
        BSR SETPN
        LDA #1
        BSR LOADP
        LBRA READY
; PNAME INTO THE MEMORY, A=1: TO THE OLD LINES
LOADP   PSHS A
        LBSR CLOSAL
        LBSR SILENT      ; THE BLOCK GOES THERE
        LDX <BASE
        LEAX TBUF,X      ; NO LINE NUMBER FOR ERRORS
        STX <CURL
        LDD #$FFFF
        STD 2,X
        LDX <BASE
        LEAX PNAME,X
        CLRA
        JSR OPEN
        LBCS E_DOS
        STA <LDH
        PULS A
        TSTA
        BEQ LDP1
        LBSR CLRVAR
        BRA LDP2
LDP1    LBSR NEWPRG
LDP2    LDD #0
        STD <M2          ; BYTES IN THE BLOCK
LDP3    LDX <BASE        ; NEXT LINE
        LEAX LBUF,X
LDP4    BSR RDBYTE
        BCS LDP6
        CMPA #13
        BEQ LDP5
        CMPA #32
        BLO LDP4
        STA ,X+
        TFR X,D
        CMPB #250
        BLO LDP4
        LBRA E_LONG
LDP5    BSR LDLINE
        BRA LDP3
LDP6    BSR LDLINE       ; THE END
        LDA <LDH
        CLR <LDH
        JSR CLOSE
        RTS
LDLINE  CLR ,X
        LDY <BASE
        LEAY LBUF,Y
        LBSR SKIPB
        BEQ LDL1
        SUBA #'0
        CMPA #9
        LBHI E_NUM
        LBSR ONELIN
LDL1    RTS
RDBYTE  LDD <M2
        BNE RDB1
        PSHS X,Y
        LDX <BASE
        LEAX QUEUE+512,X
        STX <M1
        LDY #256
        LDB <LDH
        JSR FREAD
        STY <M2
        PULS X,Y
        LDD <M2
        BNE RDB1
        ORCC #1
        RTS
RDB1    SUBD #1
        STD <M2
        PSHS X
        LDX <M1
        LDA ,X+
        STX <M1
        ANDCC #$FE
        PULS X,PC

S_SAVE  LBSR ATEND
        BEQ SAV1
        LBSR GETNAME
        LBSR SETPN
SAV1    LDX <BASE
        LEAX PNAME,X
        LDA ,X
        LBEQ E_VALUE
        LDA #1
        JSR OPEN
        LBCS E_DOS
        STA <LDH
        STA <OUTH
        LBSR UNPAT
        LDX <WBEG
SAV2    LDD ,X
        BEQ SAV3
        PSHS X,Y
        LBSR LISTLN
        LBSR OUTNL
        PULS X,Y
        LDD ,X
        LEAX D,X
        BRA SAV2
SAV3    CLR <OUTH
        LDA <LDH
        CLR <LDH
        JSR CLOSE
        LBCS E_DOS
        RTS

; ---- THE PROGRAM ----
; RUN [100 OR "NAME"]
S_RUN   LBSR ATEND
        LBEQ RUNPRG
        CMPA #T_LNO
        BEQ RUN1
        CMPA #T_LAD
        BEQ RUN1
        LBSR GETNAME
        LBSR SETPN
        CLRA
        LBSR LOADP
        LBRA RUNPRG
RUN1    LBSR LINREF
        PSHS X
        LBSR CLOSAL
        LBSR CLRVAR
        PULS X
        LBRA JUMPTO
S_NEW   LBSR NEWPRG
        LDX <BASE
        CLR PNAME,X
        LBRA READY
S_CLEAR LBSR ATEND
        BEQ CLA1
        LBSR EVNUM
CLA1    LBRA CLRVAR
S_BYE   LBSR QUIET
        LBSR CLOSAL
        CLRB
        JMP EXIT

; 10-20 > RL1, RL2
RANGE   LDD #0
        STD <RL1
        LDD #$FFFF
        STD <RL2
        LBSR ATEND
        BEQ RNG2
        CMPA #'-
        BEQ RNG1
        BSR LINENO
        STD <RL1
        STD <RL2
        LBSR SKIPB
        CMPA #'-
        BNE RNG2
        LDD #$FFFF
        STD <RL2
RNG1    LEAY 1,Y
        LBSR ATEND
        BEQ RNG2
        BSR LINENO
        STD <RL2
RNG2    RTS
; LINE NUMBER AT Y > D
LINENO  LBSR SKIPB
        LEAY 3,Y
        CMPA #T_LNO
        BEQ LNO1
        CMPA #T_LAD
        LBNE E_SYN
        LDX -2,Y
        LDD 2,X
        RTS
LNO1    LDD -2,Y
        RTS

S_LIST  BSR RANGE
        LDA #1
        JSR MORE
        LDD <RL1
        LBSR FINDLN
LST1    LDD ,X
        BEQ LST9
        LDD 2,X
        CMPD <RL2
        BHI LST9
        LDA <BRKF
        BNE LST9
        PSHS X,Y
        LBSR LISTLN
        LBSR OUTNL
        PULS X,Y
        LDD ,X
        LEAX D,X
        BRA LST1
LST9    CLRA
        JMP MORE

S_DEL   LBSR ATEND
        LBEQ E_SYN
        BSR RANGE
        LBSR CLRVAR
        LBSR UNPAT
DEL1    LDD <RL1
        LBSR FINDLN
        LDD ,X
        BEQ DEL9
        LDD 2,X
        CMPD <RL2
        BHI DEL9
        LBSR DELLN
        BRA DEL1
DEL9    LBRA READY

; TWO NUMBERS, BOTH 10 IF THEY ARE MISSING
TWONUM  LDD #10
        STD <RL1
        STD <RL2
        LBSR ATEND
        BEQ RNG2
        BSR LINENO
        STD <RL1
        LBSR COMMA
        LBNE RNG2
        LBSR LINENO
        STD <RL2
        RTS
S_AUTO  BSR TWONUM
        LDD <RL1
        STD <AUTON
        LDD <RL2
        STD <AUTOS
        LBRA RDY1
; RENUM [100[,10]]
S_RENUM BSR TWONUM
        LDX <WBEG        ; DOES IT FIT?
        LDD <RL1
REN1    LDU ,X
        BEQ REN2
        STD <TD
        EXG D,U
        LEAX D,X
        LDD <TD
        ADDD <RL2
        BCS REN8
        CMPD #64000
        BLO REN1
REN8    LBRA E_VALUE
REN2    LDY <WBEG        ; ALL REFERENCES TO ADDRESSES
        LDX <WBEG
        STX <HINT
REN3    LDD ,Y
        BEQ REN6
        LEAY 4,Y
REN4    LBSR NEXTT
        TSTA
        BEQ REN5
        CMPA #T_LNO
        BNE REN4
        LDD -2,Y
        LBSR FINDLN
        BCS REN4
        STX -2,Y
        LDA #T_LAD
        STA -3,Y
        STA <PATCHF
        BRA REN4
REN5    LEAY 1,Y
        BRA REN3
REN6    LDX <WBEG
        LDD <RL1
        STD <TD
REN7    LDD ,X
        BEQ REN9
        LEAU D,X
        LDD <TD
        STD 2,X
        ADDD <RL2
        STD <TD
        LEAX ,U
        BRA REN7
REN9    LBSR UNPAT
        LDD #0
        STD <CONTL
        LBRA READY

; EDIT 100: THE LINE COMES AS IF IT WERE TYPED
S_EDIT  LBSR LINREF
        PSHS X
        LBSR CLRVAR
        PULS X
        LDD <BASE
        ADDD #LBUF
        STD <DST
        LDA #$FF
        STA <OUTH
        LBSR LISTLN
        CLR <OUTH
        LDX <CONP        ; KEY UP BRINGS IT BACK
        PSHS CC
        ORCC #$50
        LDB 10,X
        LEAU 12,X
        LDA #11
        STA B,U
        INCB
        ANDB #15
        STB 10,X
        PULS CC
        LDX <BASE
        LEAX LBUF,X
        LDS <STKSV
        LBRA RDY3

; ---- OTHER STATEMENTS ----
S_LINE  LBSR SKIPB
        CMPA #T_INPUT
        LBEQ LINEIN
        LBRA GLINE
S_CLS   LDA #12
        LBSR OUTC
        LBRA GCLS
S_POKE  LBSR EVWORD
        PSHS D
        LBSR NEEDCM
        LBSR EVBYTE
        PULS X
        STB ,X
        RTS
S_TRON  LDA #1
        STA <TRACE
        RTS
S_TROFF CLR <TRACE
        RTS
; PAUSE 60: 1 SECOND. PAUSE: UNTIL A KEY
S_PAUSE LBSR ATEND
        BEQ PAU3
        LBSR EVINT
        TSTA
        BMI PAU9
PAU1    TST <BRKF
        BNE PAU9
        PSHS D
        SUBD #6
        BLS PAU2
        STD ,S
        LDD #6
        JSR SLEEP
        PULS D
        BRA PAU1
PAU2    PULS D
        CMPD #0
        BLE PAU9
        JMP SLEEP
PAU3    JSR KEY
        TSTA
        BNE PAU4
        TST <BRKF
        BNE PAU9
        LDD #2
        JSR SLEEP
        BRA PAU3
PAU4    CMPA #3
        LBEQ BREAKS
PAU9    RTS
S_SWAP  LBSR VARREF
        LDA <VINT
        LDB <VT
        PSHS D,X
        LBSR NEEDCM
        LBSR VARREF
        LDA <VINT
        LDB <VT
        PULS U
        PSHS U
        CMPD ,S++
        LBNE E_TYPE
        PULS U
        LDA #5
        TSTB
        BEQ SWA1
        LDA #3
SWA1    STA <TB
        PSHS X,U
SWA2    LDA ,X
        LDB ,U
        STA ,U+
        STB ,X+
        DEC <TB
        BNE SWA2
        PULS X,U
        LDA <VT
        BEQ PAU9
        PSHS U
        LBSR OWN
        PULS X
        LBRA OWN
