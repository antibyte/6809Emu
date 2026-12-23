; BASIC [NAME] - THE CLASSIC ONE, WITH LINE
; NUMBERS, PICTURES, MUSIC AND SPEECH
;
; BASIC NAME RUNS NAME.BAS AND ENDS. THE
; FILES ARE PLAIN TEXT. BASIC.TXT ON THE
; DISK WITH THE EXAMPLES IS THE MANUAL.
;
; BMATH.ASM HOLDS THE ARITHMETIC, BTEXT.ASM
; TEXTS AND FILES, BGRAPH.ASM THE PICTURES
; AND BSOUND.ASM MUSIC AND SPEECH.
;
; PROGRAM LINES: LENGTH, NUMBER, TOKENS, 0.
; TOKENS FROM $80 ON ARE KEYWORDS, 1 TO 12
; SEE TSIZE. A LENGTH OF 0 ENDS THE PROGRAM.
; BEHIND IT ARE THE NAMES WITH THE VALUES OF
; THE VARIABLES, THEN THE ARRAYS. TEXTS GROW
; FROM THE END OF THE MEMORY DOWN.
;
; Y IS THE PLACE IN THE PROGRAM. THE STACK S
; IS EMPTY BETWEEN TWO STATEMENTS; LOOPS AND
; GOSUBS HAVE THEIR OWN ONE AT CSTK.

        ORG 0
        FCC "TX"
        FDB PEND,START,$0F00

BASE    EQU 0            ; START OF THE DATA AREA
; 2-51 BELONG TO BMATH
BRKF    EQU 52           ; BREAK WAS PRESSED
VT      EQU 53           ; VALUE IS 0 A NUMBER, 1 A TEXT
SDP     EQU 54           ; DESCRIPTOR OF THE TEXT
TSP     EQU 56           ; NEXT FREE TEMPORARY ONE
WBEG    EQU 58           ; PROGRAM
VBASE   EQU 60           ; VARIABLES
VEND    EQU 62
ABEG    EQU 64           ; ARRAYS
AEND    EQU 66
FRETOP  EQU 68           ; TEXTS
WEND    EQU 70
CURL    EQU 72           ; LINE THAT RUNS
CSP     EQU 74           ; NEXT FREE BYTE IN CSTK
DATL    EQU 76           ; WHERE TO LOOK FOR DATA
DATP    EQU 78           ; NEXT ITEM
DATE    EQU 80           ; END OF THE ITEMS
STKSV   EQU 82
CONTY   EQU 84           ; WHERE CONT GOES ON
CONTL   EQU 86
ONERR   EQU 88           ; LINE FOR ERRORS
ERRNO   EQU 90
ERRLN   EQU 91
RESY    EQU 93           ; STATEMENT WITH THE ERROR
RESL    EQU 95
INERR   EQU 97
STMTY   EQU 98           ; THIS STATEMENT
TRACE   EQU 100
OUTH    EQU 101          ; OUTPUT FILE, 0 SCREEN
COLN    EQU 102          ; COLUMN
LNF     EQU 103          ; LINE NUMBERS FOLLOW
PATCHF  EQU 104          ; SOME ARE ADDRESSES NOW
HINT    EQU 105          ; LINE FOUND LAST
AUTOX   EQU 107          ; END WITH THE PROGRAM
ERRCEL  EQU 108          ; THE EDITOR WANTS THE LINE
CONP    EQU 110          ; OUR SCREEN
PID     EQU 112
LNUM    EQU 113
TLEN    EQU 115
TD      EQU 117          ; SHORT LIVED
TB      EQU 119
OPE     EQU 120          ; ENTRY IN OPTAB
NTYPE   EQU 122
WSTART  EQU 123
VINT    EQU 125          ; VARIABLE FOR WHOLE NUMBERS
DST     EQU 126
GCB     EQU 128
M1      EQU 130
M2      EQU 132
ITP     EQU 134          ; ITEM OF INPUT OR DATA
ITE     EQU 136
NONL    EQU 138          ; PRINT ENDS WITHOUT A NEW LINE
RL1     EQU 139          ; RANGE OF LINES
RL2     EQU 141
AUTON   EQU 143          ; AUTO: NEXT LINE, STEP
AUTOS   EQU 145
TOFF    EQU 147          ; TIMER = 0
LDH     EQU 149          ; FILE OF LOAD AND SAVE
SLIM    EQU 150
NEST    EQU 152
CBASE   EQU 153          ; START OF CSTK
FNUM    EQU 155
LASTC   EQU 156          ; LAST LETTER WRITTEN
; 160-219 BELONG TO BGRAPH, FROM 220 BSOUND

LBUF    EQU $0100        ; TEXT OF A LINE
TBUF    EQU $0200        ; TOKENS OF A LINE
NBUF    EQU $0400        ; A NUMBER AS TEXT
WBUF    EQU $0430        ; A WORD
TDESC   EQU $0460        ; 16 TEMPORARY DESCRIPTORS
TDEND   EQU $0490
FTAB    EQU $0490        ; FILES 1-4: HANDLE, MODE, NEXT
PNAME   EQU $04A0        ; NAME OF THE PROGRAM
GDATA   EQU $04C0        ; FOR BGRAPH
CSTK    EQU $0500        ; LOOPS AND GOSUBS
CSEND   EQU $07A0
MSTATE  EQU $07B8        ; FOR BSOUND
VOICES  EQU $07E0        ; FOR BSOUND
QUEUE   EQU $0800        ; NOTES, 3 PAGES
STKLOW  EQU $0B80

SLACK   EQU 128          ; ROOM FOR NEW NAMES
TOKENS  EQU 500          ; LONGEST LINE

; TOKENS WITH DATA
T_NUM   EQU 1            ; VARIABLES: PLACE BEHIND VBASE
T_STR   EQU 2
T_NARR  EQU 3
T_SARR  EQU 4
T_I8    EQU 5
T_I16   EQU 6
T_FLT   EQU 7
T_LNO   EQU 8            ; LINE NUMBER
T_LAD   EQU 9            ; ADDRESS OF THE LINE
T_HEX   EQU 10
T_LIT   EQU 11           ; TEXT WITH LENGTH
T_FN    EQU 12

START   STU <BASE
        STS <STKSV
        PSHS X
        LDA #1
        JSR BREAK
        LEAX TDESC,U
        STX <TSP
        LEAX STKLOW,U
        STX <SLIM
        LEAX CSTK,U
        STX <CBASE
        STX <CSP
        JSR TICKS
        STD <TOFF
        STD <SEED+2
        LDD #$1234
        STD <SEED
        JSR SYSTAB       ; WHO ARE WE AND WHERE?
        LDU 8,X
        PSHS X
        LEAX ,U
        TFR DP,B
        ABX
        LDB ,X           ; OWNER OF OUR MEMORY
        PULS X
        ANDB #$7F
        STB <PID
        LDU 4,X
        DECB
        LDA #32
        MUL
        LEAU D,U
        LDB 6,U          ; ITS SCREEN
        LDA #32
        MUL
        LDU 6,X
        LEAU D,U
        STU <CONP
        LDD #$7000       ; ALL THE MEMORY
ST1     PSHS D
        JSR ALLOC
        PULS D
        BCC ST2
        SUBD #$0400
        BNE ST1
        LDB #10
        JSR PERROR
        LDB #1
        JMP EXIT
ST2     CMPD #$2800      ; LEAVE 6K FOR OTHERS
        BLO ST3
        SUBD #$1800
        JSR RESIZE
ST3     CLR ,X+          ; LIKE THE END OF A LINE
        STX <WBEG
        LEAX D,X
        LEAX -1,X
        STX <WEND
        LBSR NEWPRG
        LBSR GRINIT
        LBSR SNINIT
        LEAX HOOKER,PCR
        JSR HOOK
        PULS X
        LDA ,X
        CMPA #'/         ; THE EDITOR GIVES AN ADDRESS
        BNE ST5
        LEAX 1,X         ; AS FOUR LETTERS
        BSR NIBS
        STA <ERRCEL
        BSR NIBS
        STA <ERRCEL+1
ST4     LDA ,X+
        CMPA #32
        BEQ ST4
        LEAX -1,X
ST5     TST ,X
        BEQ ST9
        INC <AUTOX       ; BASIC NAME
        LBSR SETPN
        CLRA
        LBSR LOADP
        LBRA RUNPRG
ST9     LEAX M_HELLO,PCR
        JSR PUTS
        LBRA READY

NIBS    LDA ,X+
        SUBA #'A
        ASLA
        ASLA
        ASLA
        ASLA
        ADDA ,X+
        SUBA #'A
        RTS

M_HELLO FCC "BASIC 1.0 FOR TASKDOS",13,0
M_READY FCC "READY",13,0
M_BREAK FCC "BREAK",0
M_IN    FCC " IN ",0
M_ERROR FCC " ERROR",0
M_REDO  FCC "?ONCE MORE",13,0
M_KEY   FCC "-PRESS A KEY-",0

; ---- ERRORS ----
E_SYN   LDB #1
        FCB $8C          ; CMPX #: SKIP TWO BYTES
E_NEXT  LDB #2
        FCB $8C
E_RET   LDB #3
        FCB $8C
E_DATA  LDB #4
        FCB $8C
E_VALUE LDB #5
        FCB $8C
E_OVER  LDB #6
        FCB $8C
E_MEM   LDB #7
        FCB $8C
E_LINE  LDB #8
        FCB $8C
E_SUB   LDB #9
        FCB $8C
E_DIM   LDB #10
        FCB $8C
E_ZERO  LDB #11
        FCB $8C
E_DIR   LDB #12
        FCB $8C
E_TYPE  LDB #13
        FCB $8C
E_LEN   LDB #14
        FCB $8C
E_CPLX  LDB #15
        FCB $8C
E_CONT  LDB #16
        FCB $8C
E_FN    LDB #17
        FCB $8C
E_LOOP  LDB #18
        FCB $8C
E_LONG  LDB #19
        FCB $8C
E_FILE  LDB #20
        FCB $8C
E_NUM   LDB #21
        FCB $8C
E_DOS   ADDB #100        ; B=ERROR OF TASKDOS
ERROR   LDS <STKSV
        STB <ERRNO
        CLR <OUTH
        LDX <CURL
        LDD 2,X
        STD <ERRLN
        CMPD #$FFFF
        BEQ ERR1
        LDX <ONERR
        BEQ ERR1
        LDA <INERR
        BNE ERR1
        INC <INERR
        LDD <STMTY
        STD <RESY
        LDD <CURL
        STD <RESL
        LEAY ,X
        LBRA NEWLN
ERR1    BSR QUIET
        LBSR CLOSAL
        LBSR FLUSHK
        BSR FRESH
        LDB <ERRNO
        CMPB #100
        BLO ERR2
        SUBB #100
        JSR PERROR
        CLR <COLN
        LDX <ERRLN
        CMPX #$FFFF
        BEQ ERR5
        LEAX M_IN+1,PCR
        BRA ERR4
ERR2    CMPB #21
        BLS ERR9
        LDB #22
ERR9    LEAX M_ERRS,PCR
ERR3    DECB
        BEQ ERR6
ERR7    LDA ,X+
        BNE ERR7
        BRA ERR3
ERR6    LDA #'?
        JSR PUTC
        JSR PUTS
        LEAX M_ERROR,PCR
        JSR PUTS
        LEAX M_IN,PCR
ERR4    LDD <ERRLN
        CMPD #$FFFF
        BEQ ERR8
        JSR PUTS
        JSR PUTDEC
        LDX <ERRCEL      ; TELL THE EDITOR
        BEQ ERR8
        STD ,X
ERR8    JSR PUTNL
ERR5    LDB #1
        TST <AUTOX
        LBEQ READY
        JMP EXIT

; START OF A LINE ON THE SCREEN
FRESH   TST <COLN
        BEQ FRE1
        JSR PUTNL
        CLR <COLN
FRE1    RTS

; NO PICTURE AND MUSIC ANY MORE
QUIET   LBSR GOFF
        LBSR SILENT
        LDA <LDH
        BEQ QUI1
        JSR ABORT
        CLR <LDH
QUI1    RTS

M_ERRS  FCC "SYNTAX",0
        FCC "NEXT WITHOUT FOR",0
        FCC "RETURN WITHOUT GOSUB",0
        FCC "OUT OF DATA",0
        FCC "BAD VALUE",0
        FCC "OVERFLOW",0
        FCC "OUT OF MEMORY",0
        FCC "NO SUCH LINE",0
        FCC "BAD SUBSCRIPT",0
        FCC "ARRAY EXISTS",0
        FCC "DIVISION BY ZERO",0
        FCC "NOT ALLOWED HERE",0
        FCC "TYPE MISMATCH",0
        FCC "TEXT TOO LONG",0
        FCC "TOO COMPLEX",0
        FCC "CANNOT CONTINUE",0
        FCC "NO SUCH FUNCTION",0
        FCC "LOOP WITHOUT END",0
        FCC "LINE TOO LONG",0
        FCC "FILE NOT OPEN",0
        FCC "LINE WITHOUT NUMBER",0
        FCC "UNKNOWN",0

; BREAK WAS PRESSED
BREAKS  LDX <CURL
        LDD 2,X
        CMPD #$FFFF
        BEQ BRK1
        LDD <STMTY
        STD <CONTY
        STX <CONTL
BRK1    LBSR QUIET
        LBSR FLUSHK
        LBSR FRESH
        LEAX M_BREAK,PCR
; TEXT X IN LINE ...
STOPPD  JSR PUTS
        LDX <CURL
        LDD 2,X
        CMPD #$FFFF
        BEQ BRK2
        LEAX M_IN,PCR
        JSR PUTS
        JSR PUTDEC
BRK2    JSR PUTNL
        LDB #1
        TST <AUTOX
        BEQ READY
        JMP EXIT

; ---- COMMANDS TYPED BY THE USER ----
READY   LDS <STKSV
        LBSR FRESH
        LEAX M_READY,PCR
        JSR PUTS
RDY1    LDS <STKSV
        CLR <OUTH
        CLR <COLN
        CLR <BRKF
        LDX <BASE
        LEAX TBUF,X      ; ERRORS HAVE NO LINE NUMBER
        STX <CURL
        LDD #$FFFF
        STD 2,X
        LDX <BASE
        LEAX LBUF,X
        LDD <AUTOS
        BEQ RDY3
        LDD <AUTON       ; AUTO WRITES THE NUMBER
        BSR DECTXT
        LDX <BASE
        LEAX LBUF,X
        JSR PUTS
RDY2    TST ,X+
        BNE RDY2
        LEAX -1,X
        LDB #200
        JSR GETLIN
        BCS RDY5
        LDA ,X
        BEQ RDY5
        LDD <AUTON
        ADDD <AUTOS
        STD <AUTON
        BRA RDY4
RDY5    LDD #0
        STD <AUTOS
        BRA RDY1
RDY3    LDB #250
        JSR GETLIN
        BCS RDY1
RDY4    LDY <BASE
        LEAY LBUF,Y
        LBSR SKIPB
        BEQ RDY1
        CMPA #'9
        BHI RDY6
        CMPA #'0
        BLO RDY6
        LDD #0           ; WITH A NUMBER: STORE IT
        STD <CONTL
        LBSR CLRVAR
        LBSR ONELIN
        BRA RDY1
RDY6    LBSR CRUNCH      ; WITHOUT: DO IT AT ONCE
        LDD #0
        STD <AUTOS
        LDY <BASE
        LEAY TBUF+4,Y
        LBRA STMT

FLUSHK  JSR KEY
        TSTA
        BNE FLUSHK
        CLR <BRKF
        RTS

; D AS TEXT WITH A BLANK AT X
DECTXT  PSHS X
        LBSR UTOF
        LBSR FOUT
        LEAX 1,X
        PULS U
DCT1    LDA ,X+
        STA ,U+
        BNE DCT1
        LDD #$2000
        STD -1,U
        RTS

; CALLED BY TASKDOS, A TIMES 1/60 SECOND
HOOKER  LDX <CONP
        LDB 4,X
        CMPB <PID
        BNE HKR1
        LDB 10,X         ; IS THE LAST KEY BREAK?
        SUBB 9,X
        ANDB #15
        BEQ HKR1
        CMPB #12         ; KEEP ROOM FOR IT
        BLO HKR2
        LDB 9,X
        INCB
        ANDB #15
        STB 9,X
HKR2    LDB 10,X
        DECB
        ANDB #15
        ADDB #12
        LDB B,X
        CMPB #3
        BNE HKR1
        STB <BRKF
HKR1    LBRA MUSIC

; ---- LINES ----
; LINE NUMBER AT Y > D
GETLNO  LDD #0
        STD <TD
GLN1    LDB ,Y
        SUBB #'0
        CMPB #9
        BHI GLN2
        LEAY 1,Y
        STB <TB
        LDD <TD
        CMPD #6500
        LBHS E_VALUE
        ASLB
        ROLA
        ASLB
        ROLA
        ADDD <TD
        ASLB
        ROLA
        ADDB <TB
        ADCA #0
        STD <TD
        BRA GLN1
GLN2    LDD <TD
        RTS

; TEXT Y WITH A LINE NUMBER INTO THE PROGRAM
ONELIN  BSR GETLNO
        STD <LNUM
        LDA ,Y
        CMPA #32
        BNE ONE1
        LEAY 1,Y
ONE1    LBSR CRUNCH
        LBSR UNPAT
        LDD <LNUM
        LBSR FINDLN
        BCS ONE3
        BSR DELLN
ONE3    LDD <TLEN
        CMPD #5
        BEQ ONE9         ; ONLY THE NUMBER
        ADDD <VEND
        BCS ONE8
        ADDD #300
        BCS ONE8
        CMPD <WEND
        BHS ONE8
        PSHS X
        LDX <VEND
        LDD <TLEN
        LEAU D,X
ONE4    LDA ,-X
        STA ,-U
        CMPX ,S
        BNE ONE4
        LDD <TLEN
        BSR MOVEND
        LDU <BASE
        LEAU TBUF,U
        LDD <LNUM
        STD 2,U
        LDY <TLEN
ONE5    LDA ,U+
        STA ,X+
        LEAY -1,Y
        BNE ONE5
        LDD #$FFFF       ; STILL NO LINE FOR ERRORS
        LDU <BASE
        STD TBUF+2,U
        PULS X
        STX <HINT
ONE9    RTS
ONE8    LBSR CLRVAR
        LBRA E_MEM

; REMOVE LINE X
DELLN   LDD ,X
        LEAU D,X
        NEGA
        NEGB
        SBCA #0
        BSR MOVEND
        PSHS X
ONE2    LDA ,U+
        STA ,X+
        CMPX <VEND
        BNE ONE2
        PULS X,PC

; VARIABLES MOVE BY D
MOVEND  PSHS D
        ADDD <VBASE
        STD <VBASE
        LDD ,S
        ADDD <VEND
        STD <VEND
        ADDD #SLACK
        STD <ABEG
        STD <AEND
        LDD <WBEG
        STD <HINT
        PULS D,PC

; LINE D > X; CARRY: NO SUCH LINE, X = NEXT ONE
FINDLN  LDX <HINT
        CMPD 2,X
        BHS FNL1
        LDX <WBEG
FNL1    STD <TD
FNL2    LDD ,X
        BEQ FNL4
        LDU 2,X
        CMPU <TD
        BHS FNL3
        LEAX D,X
        BRA FNL2
FNL3    BNE FNL4
        STX <HINT
        ANDCC #$FE
        RTS
FNL4    ORCC #1
        RTS

; TURN ADDRESSES OF LINES INTO NUMBERS AGAIN
UNPAT   LDA <PATCHF
        BEQ UNP9
        PSHS X,Y,U
        CLR <PATCHF
        LDY <WBEG
UNP1    LDD ,Y
        BEQ UNP8
        LEAY 4,Y
UNP2    LBSR NEXTT
        TSTA
        BEQ UNP3
        CMPA #T_LAD
        BNE UNP2
        LDX -2,Y
        LDD 2,X
        STD -2,Y
        LDA #T_LNO
        STA -3,Y
        BRA UNP2
UNP3    LEAY 1,Y
        BRA UNP1
UNP8    PULS X,Y,U
UNP9    RTS

; NO PROGRAM
NEWPRG  LDX <WBEG
        STX <HINT
        LDD #0
        STD ,X++
        STX <VBASE
        STX <VEND
        CLR <PATCHF
        STD <CONTL
; FORGET ALL VALUES
CLRVAR  LDX <VBASE
CLV1    CMPX <VEND
        BEQ CLV3
        LDD #0
        STD ,X++
        STD ,X++
        STB ,X+          ; THE TYPE STAYS
CLV2    LDA ,X+
        BPL CLV2
        BRA CLV1
CLV3    LEAX SLACK,X
        STX <ABEG
        STX <AEND
        LDX <WEND
        STX <FRETOP
        LDX <CBASE
        STX <CSP
        LDX <WBEG
        LEAX -1,X
        STX <DATL
        LDD #0
        STD <DATP
        STD <ONERR
        STD <CONTL
        STA <INERR
        LDX <BASE
        LEAX TDESC,X
        STX <TSP
        RTS

; ---- TEXT TO TOKENS ----
; LINE Y > TBUF WITH HEADER, TLEN
CRUNCH  LDU <BASE
        LEAU TBUF+4,U
        CLR <LNF
CR1     TFR U,D
        SUBD <BASE
        CMPD #TBUF+TOKENS
        LBHS E_LONG
        LDA ,Y+
        BEQ CR9
        CMPA #'0
        BLO CR2
        CMPA #'9
        BLS CR5
        CMPA #'<
        BLO CR4
        CMPA #'>
        LBLS CR6
        CMPA #'?
        BEQ CR3
        LBSR ALNUM
        LBCC CRW
CR4     STA ,U+          ; ANY OTHER CHARACTER
        CLR <LNF
        BRA CR1
CR2     CMPA #32
        BEQ CR4A
        CMPA #',
        BEQ CR4A
        CMPA #'-
        BEQ CR4A
        CMPA #'.
        BEQ CR5
        CMPA #'"
        LBEQ CR7
        CMPA #'&
        LBEQ CR8
        CMPA #''
        BNE CR4
        LDA #T_TICK
        LBRA CWT
CR3     LDA #T_PRINT
        LBRA CWT
CR4A    STA ,U+
        BRA CR1
CR9     CLR ,U+
        LDD #0           ; THE END IF IT RUNS AT ONCE
        STD ,U
        TFR U,D
        SUBD <BASE
        SUBD #TBUF
        STD <TLEN
        LDX <BASE
        STD TBUF,X
        RTS

CR5     LEAY -1,Y        ; NUMBER
        CMPA #'.
        BEQ CR5A
        LDA <LNF
        BEQ CR5A
        LBSR GETLNO
        PSHS D
        LDA #T_LNO
        BRA CR5D
CR5A    PSHS U
        LBSR FINP
        LDX <BASE
        LEAX T1,X
        LBCS E_SYN
        LBSR FSTA
        CLRB
        LDA <FAX
        BEQ CR5B
        CMPA #144
        BHI CR5C
        LBSR FINT
        LDX <BASE
        LEAX T1,X
        LBSR FCMPX
        BNE CR5C
        LBSR FTOW
        TSTA
        BNE CR5E
CR5B    PULS U
        LDA #T_I8
        BRA CR5F
CR5E    PULS U
        PSHS D
        LDA #T_I16
CR5D    STA ,U+
        PULS D
CR5F    STD ,U++
CR1J    LBRA CR1
CR5C    PULS U
        LDA #T_FLT
        STA ,U+
        LDX <BASE
        LDD T1,X
        STD ,U++
        LDD T1+2,X
        STD ,U++
        LDA T1+4,X
        STA ,U+
        BRA CR1J

CR6     LDB ,Y           ; < = >
        CMPB #'<
        BLO CR6A
        CMPB #'>
        BHI CR6A
        STB <TB
        CMPA <TB
        BEQ CR6A
        LEAY 1,Y
        ADDA <TB         ; <= $79, <> $7A, >= $7B
        ADDA #T_LE-$79
CR6A    LBRA CR4

CR7     LDA #T_LIT       ; "TEXT"
        STA ,U+
        LEAX ,U+
        CLRB
CR7A    LDA ,Y
        BEQ CR7B
        LEAY 1,Y
        CMPA #'"
        BEQ CR7B
        STA ,U+
        INCB
        BRA CR7A
CR7B    STB ,X
        CLR <LNF
        BRA CR1J

CR8     LDB ,Y           ; &HFF
        ANDB #$DF
        CMPB #'H
        LBNE CR4
        LEAY 1,Y
        BSR GETHEX
        PSHS D
        LDA #T_HEX
        BRA CR5D

; HEX NUMBER AT Y > D
GETHEX  LDD #0
        STD <TD
GHX1    LDA ,Y
        BSR ALNUM
        BCC GHX2
        SUBA #'0
        BLO GHX9
        CMPA #9
        BHI GHX9
        BRA GHX3
GHX2    SUBA #'A-10
        BMI GHX4
        CMPA #15
        BHI GHX9
        BRA GHX3
GHX4    ADDA #'A-10-'0
GHX3    LEAY 1,Y
        LDB #4
GHX5    ASL <TD+1
        ROL <TD
        DECB
        BNE GHX5
        ORA <TD+1
        STA <TD+1
        BRA GHX1
GHX9    LDD <TD
        RTS

; LETTER A > CAPITAL; CARRY: IT IS NONE
ALNUM   CMPA #'A
        BLO ALN2
        CMPA #'Z
        BLS ALN3
        CMPA #'a
        BLO ALN1
        CMPA #'z
        BHI ALN1
        SUBA #32
        ANDCC #$FE
ALN2    RTS
ALN1    ORCC #1
        RTS
ALN3    ANDCC #$FE
        RTS

CRW     LEAY -1,Y        ; A WORD
        STY <WSTART
        LDX <BASE
        LEAX WBUF,X
        LBSR WORD
        LBSR KEYWRD
        BCC CWT
        LEAX -1,X        ; A NUMBER BEHIND A KEYWORD?
        PSHS X
        LDX <BASE
        LEAX WBUF,X
CRW1    LDA ,X+
        BEQ CRW3
        CMPA #'9
        BHI CRW1
        CMPA #'0
        BLO CRW1
        LEAX -1,X
        LDB ,X           ; TRY WITHOUT IT
        CLR ,X
        PSHS B,X
        LBSR KEYWRD
        PULS B,X
        BCS CRW4
        CMPA #T_STEP
        BLO CRW4
        CMPA #T_RUN
        BHI CRW4
        LEAS 2,S
        PSHS A
        TFR X,D          ; GO ON WITH THE NUMBER
        SUBD <BASE
        SUBD #WBUF
        ADDD <WSTART
        TFR D,Y
        PULS A
        BRA CWT
CRW4    STB ,X
CRW3    PULS X
        LBRA CRNAME

; KEYWORD A
CWT     STA ,U+
        CLR <LNF
        CMPA #T_THEN
        BLO CWT1
        CMPA #T_EDIT
        BHI CWT1
        INC <LNF
CWT1    CMPA #T_REM      ; THE REST STAYS TEXT
        BEQ CWT2
        CMPA #T_TICK
        BEQ CWT2
        CMPA #T_DATA
        LBNE CR1
CWT2    PSHS A
        LEAX ,U+
        CLR <TB          ; IN QUOTES?
        CLRB
CWT3    LDA ,Y
        BEQ CWT6
        CMPA #'"
        BNE CWT4
        COM <TB
CWT4    CMPA #':
        BNE CWT5
        LDA ,S
        CMPA #T_DATA
        BNE CWT5
        LDA <TB
        BEQ CWT6
CWT5    LDA ,Y+
        STA ,U+
        INCB
        BRA CWT3
CWT6    STB ,X
        LEAS 1,S
        LBRA CR1

; WORD AT Y > X, ENDS WITH 0
WORD    LDA ,Y
        LBSR ALNUM
        BCC WRD1
        CMPA #'0
        BLO WRD3
        CMPA #'9
        BHI WRD3
WRD1    LEAY 1,Y
        STA ,X+
        TFR X,D
        CMPB #WBUF-$0400+40
        BLO WORD
        LBRA E_LONG
WRD3    CMPA #'$
        BEQ WRD4
        CMPA #'%
        BNE WRD5
WRD4    LEAY 1,Y
        STA ,X+
WRD5    CLR ,X+
        RTS

; WORD IN WBUF > A=TOKEN; CARRY: NO KEYWORD
KEYWRD  PSHS X,U
        LDU <BASE
        LEAU WBUF,U
        LDB ,U
        SUBB #'A
        ASLB
        LEAX KINDEX,PCR
        LDD B,X
        LEAX D,X
KW1     LDA ,X
        CMPA ,U
        BNE KW9
        PSHS U
KW2     LDA ,X+
        BMI KW4
        CMPA ,U+
        BEQ KW2
KW3     LDA ,X+
        BPL KW3
KW5     PULS U
        BRA KW1
KW4     TST ,U
        BNE KW5
        LEAS 2,S
        ANDCC #$FE
        PULS X,U,PC
KW9     ORCC #1
        PULS X,U,PC

; NAME IN WBUF: VARIABLE OR FN
CRNAME  PSHS U
        LDX <BASE
        LEAX WBUF,X
        LDD ,X
        CMPD #$464E      ; FN
        BNE CRN2
        LDA 2,X
        BNE CRN1
CRN0    LDA ,Y+          ; FN A
        CMPA #32
        BEQ CRN0
        LEAY -1,Y
        LEAX 2,X
        LBSR WORD
CRN1    LDA #8
        STA <NTYPE
        LDA #T_FN
        BRA CRN6
CRN2    CLRB             ; ITS LAST CHARACTER
CRN3    LDA ,X+
        BNE CRN3
        LDA -2,X
        CMPA #'$
        BNE CRN4
        INCB
CRN4    CMPA #'%
        BNE CRN5
        LDB #2
CRN5    LEAX ,Y          ; ARRAY?
CRN7    LDA ,X+
        CMPA #32
        BEQ CRN7
        CMPA #'(
        BNE CRN8
        ORB #4
CRN8    STB <NTYPE
        TFR B,A
        ANDA #1
        INCA
        BITB #4
        BEQ CRN6
        ADDA #2
CRN6    LDU ,S
        STA ,U+
        STU ,S
        BSR GETNAM
        PULS U
        STD ,U++
        CLR <LNF
        LBRA CR1

; NAME IN WBUF WITH NTYPE > D=PLACE; NEW ONES
; ARE ADDED
GETNAM  LDX <VBASE
GNM1    CMPX <VEND
        BEQ GNM5
        PSHS X
        LDA 5,X
        LEAX 6,X
        CMPA <NTYPE
        BNE GNM4
        LDU <BASE
        LEAU WBUF,U
GNM2    LDB ,X+
        BMI GNM3
        CMPB ,U+
        BEQ GNM2
        BRA GNM4
GNM3    ANDB #$7F
        CMPB ,U+
        BNE GNM4A
        TST ,U
        BNE GNM4A
        PULS D
        SUBD <VBASE
        RTS
GNM4    LDB ,X+
        BPL GNM4
GNM4A   LEAS 2,S
        BRA GNM1
GNM5    CLRB             ; LENGTH
        LDU <BASE
        LEAU WBUF,U
GNM6    INCB
        TST ,U+
        BNE GNM6
        CLRA
        ADDD #5
        LEAX D,X         ; NEW END
        CMPX <ABEG
        BLS GNM7
        LDU <ABEG        ; THERE ARE NO ARRAYS: MOVE IT
        CMPU <AEND
        LBNE E_MEM
        LEAU SLACK,X
        CMPU <FRETOP
        LBHS E_MEM
        STU <ABEG
        STU <AEND
GNM7    LDU <VEND
        PSHS U
        STX <VEND
        LDD #0
        STD ,U
        STD 2,U
        STA 4,U
        LDA <NTYPE
        STA 5,U
        LEAU 6,U
        LDX <BASE
        LEAX WBUF,X
GNM8    LDA ,X+
        STA ,U+
        TST ,X
        BNE GNM8
        ORA #$80
        STA -1,U
        PULS D
        SUBD <VBASE
        RTS

; ---- TOKENS TO TEXT ----
; LINE X TO THE SCREEN OR FILE
LISTLN  LEAY 4,X
        LDD 2,X
        LBSR UTOF
        LBSR FOUT
        LEAX 1,X
        LBSR OUTS
        LDA #32
        LBSR OUTC
LI1     LDA ,Y+
        BEQ LI9
        BMI LI5
        CMPA #13
        BHS LI3
        ASLA
        LEAX LITAB,PCR
        LDD A,X
        JSR D,X
        BRA LI1
LI3     LBSR OUTC
        BRA LI1
LI9     RTS
LI5     LEAX KTAB,PCR    ; FIND THE KEYWORD
        STA <TB
LI6     LEAU ,X
LI7     LDB ,X+
        BPL LI7
        CMPB <TB
        BNE LI6
        LDA ,U
        BSR LIGAP
LI8     LDA ,U+
        BMI LI8A
        LBSR OUTC
        BRA LI8
LI8A    CMPA #T_REM
        BEQ LI8B
        CMPA #T_TICK
        BEQ LI8B
        CMPA #T_DATA
        BNE LI1
LI8B    LBSR LITXT
        BRA LI1

LITAB   FDB LI9-LITAB,LIVAR-LITAB,LIVAR-LITAB
        FDB LIVAR-LITAB,LIVAR-LITAB,LII8-LITAB
        FDB LII16-LITAB,LIFLT-LITAB,LII16-LITAB
        FDB LILAD-LITAB,LIHEX-LITAB,LILIT-LITAB
        FDB LIVAR-LITAB
LIVAR   LDD ,Y++
        ADDD <VBASE
        TFR D,X
        LEAX 6,X
        LDA ,X
        ANDA #$7F
        BSR LIGAP
LIV1    LDA ,X+
        BMI LIV2
        LBSR OUTC
        BRA LIV1
LIV2    ANDA #$7F
        LBRA OUTC
LII8    LDB ,Y+
        LBSR BTOF
        BRA LINUM
LII16   LDD ,Y++
LIU16   LBSR UTOF
        BRA LINUM
LILAD   LDX ,Y++
        LDD 2,X
        BRA LIU16
LIFLT   LEAX ,Y
        LEAY 5,Y
        LBSR FLDA
LINUM   LBSR FOUT
        LEAX 1,X
        LDA ,X
        BSR LIGAP
        LBRA OUTS
; A BLANK BETWEEN TWO WORDS. A=NEXT LETTER
LIGAP   BSR ISWRD
        BCS LIG9
        LDA <LASTC
        BSR ISWRD
        BCS LIG9
        LDA #32
        LBSR OUTC
LIG9    RTS
; CARRY: A IS NO LETTER AND NO DIGIT
ISWRD   CMPA #'0
        BLO LIG9
        CMPA #'9
        BLS ISW1
        LBRA ALNUM
ISW1    ANDCC #$FE
        RTS
LIHEX   LDD #$2648       ; &H
        BSR LIH2
        LDD ,Y++
        BSR HEXTXT
        LBRA OUTS
LIH2    LBSR OUTC
        TFR B,A
        LBRA OUTC
LILIT   LDA #'A          ; PRINT "
        BSR LIGAP
        LDA #'"
        LBSR OUTC
        BSR LITXT
        LDA #'"
        LBRA OUTC
LITXT   LDB ,Y+
LIT1    LBEQ LI9
        LDA ,Y+
        LBSR OUTC
        DECB
        BRA LIT1

; D AS HEX TEXT > X=NBUF
HEXTXT  LDX <BASE
        LEAX NBUF,X
        PSHS X
        STD <TD
        LDB #4
HXT1    LDA <TD
        ASL <TD+1
        ROL <TD
        ASL <TD+1
        ROL <TD
        ASL <TD+1
        ROL <TD
        ASL <TD+1
        ROL <TD
        LSRA
        LSRA
        LSRA
        LSRA
        BNE HXT2
        CMPX ,S          ; NO ZEROS AT THE START
        BNE HXT2
        CMPB #1
        BNE HXT4
HXT2    ADDA #'0
        CMPA #'9
        BLS HXT3
        ADDA #7
HXT3    STA ,X+
HXT4    DECB
        BNE HXT1
        CLR ,X
        PULS X,PC

; Y BEHIND THE TOKEN THERE > A=IT. STAYS AT A 0
NEXTT   LDA ,Y+
        BEQ NXT0
        BMI NXT2
        CMPA #13
        BHS NXT9
        LEAX TSIZE,PCR
        LDB A,X
        BMI NXT3
        LEAY B,Y
NXT9    RTS
NXT0    LEAY -1,Y
        RTS
NXT2    CMPA #T_REM
        BEQ NXT3
        CMPA #T_TICK
        BEQ NXT3
        CMPA #T_DATA
        BNE NXT9
NXT3    PSHS A
        LDB ,Y+
        CLRA
        LEAY D,Y
        PULS A,PC
; BYTES BEHIND THE TOKENS 0-12
TSIZE   FCB 0,2,2,2,2,1,2,5,2,2,2,$FF,2

; ---- RUNNING ----
RUNPRG  LDS <STKSV
        LBSR SILENT      ; AS AT THE START OF BASIC
        LBSR SNINIT
        LBSR GRINIT
        LBSR CLOSAL
        LBSR CLRVAR
        LDY <WBEG
; LINE Y
NEWLN   LDD ,Y
        LBEQ S_END
        STY <CURL
        LEAY 4,Y
        LDA <TRACE
        BEQ STMT
        BSR SHOWNO
STMT    STY <STMTY
        LDX <BASE
        LEAX TDESC,X
        STX <TSP
        LDA <BRKF
        LBNE BREAKS
STM1    LDB ,Y+
        BMI STM3
        BEQ NEWLN
        CMPB #32
        BEQ STM1
        CMPB #':
        BEQ STM1
        LEAY -1,Y
        LBSR S_LET
        BRA STMTE
STM3    CMPB #T_SGN      ; A FUNCTION IS NOT ONE
        LBHS E_SYN
        ASLB
        LEAX JUMPS,PCR
        ABX
        LDD ,X
        LEAX JUMPS,PCR
        JSR D,X
; BEHIND A STATEMENT
STMTE   LDB ,Y+
        BEQ NEWLN
        CMPB #32
        BEQ STMTE
        CMPB #':
        BEQ STMT
        CMPB #T_ELSE
        BEQ NEXTLN
        CMPB #T_TICK
        LBNE E_SYN
; THE REST OF THE LINE DOES NOT COUNT
S_REM
S_ELSE
NEXTLN  LDS <STKSV
        LDX <CURL
        LDD ,X
        LEAY D,X
        BRA NEWLN

SHOWNO  LDA #'[
        LBSR OUTC
        LDX <CURL
        LDD 2,X
        LBSR UTOF
        LBSR FOUT
        LEAX 1,X
        LBSR OUTS
        LDA #']
        LBRA OUTC

; NEXT CHARACTER THAT IS NOT BLANK > A, Y AT IT
SKIPB   LDA ,Y+
        CMPA #32
        BEQ SKIPB
        LEAY -1,Y
        TSTA
        RTS
; IT MUST BE B, SKIP IT
NEEDCM  LDB #',
NEED    BSR SKIPB
        PSHS B
        CMPA ,S+
        LBNE E_SYN
        LEAY 1,Y
        RTS
; IS IT A COMMA? THEN SKIP IT, ZERO FLAG SET
COMMA   BSR SKIPB
        CMPA #',
        BNE CMM1
        LEAY 1,Y
        ORCC #4
CMM1    RTS
; ZERO FLAG: END OF THE STATEMENT
ATEND   BSR SKIPB
        BEQ CMM1
        CMPA #':
        BEQ CMM1
        CMPA #T_ELSE
        BEQ CMM1
        CMPA #T_TICK
        RTS

S_END   LDX <CURL        ; END OF THE PROGRAM
        LDD 2,X
        CMPD #$FFFF
        LBEQ READY
        LBSR CLOSAL
        LBSR GEND        ; A PICTURE STAYS UNTIL A KEY
        LBSR FLUSHK
        LBSR FRESH
        LDA <AUTOX
        LBEQ READY
        LBSR SNWAIT
        CLRB
        JMP EXIT
S_STOP  LDX <CURL
        LDD 2,X
        CMPD #$FFFF
        LBEQ E_DIR
        STX <CONTL
        STY <CONTY
        LBSR GOFF
        LBSR FRESH
        LEAX M_BREAK,PCR
        LBRA STOPPD
S_CONT  LDX <CONTL
        LBEQ E_CONT
        LDY <CONTY
        STX <CURL
        LDS <STKSV
        LBRA STMT

; LINE NUMBER AT Y > X=ITS LINE
LINREF  LBSR SKIPB
        CMPA #T_LAD
        BEQ LRF1
        CMPA #T_LNO
        LBNE E_SYN
        LDD 1,Y
        LBSR FINDLN
        LBCS E_LINE
        STX 1,Y          ; NEXT TIME IT IS FASTER
        LDA #T_LAD
        STA ,Y
        STA <PATCHF
LRF1    LDX 1,Y
        LEAY 3,Y
        RTS

S_GOTO  BSR LINREF
JUMPTO  LEAY ,X
        LDS <STKSV
        LBRA NEWLN

S_GOSUB BSR LINREF
GOSUBX  LDA #1
        BSR PUSH5
        BRA JUMPTO

; Y, CURL AND THE TAG A ONTO CSTK
PUSH5   LDU <CSP
        STY ,U++
        LDY <CURL
        STY ,U++
        STA ,U+
PUSHCK  STU <CSP
        LDD <BASE
        ADDD #CSEND
        PSHS D
        CMPU ,S++
        LBHS E_MEM
        RTS

S_RETURN LDU <CSP
RET1    CMPU <CBASE
        LBEQ E_RET
        LDA ,-U
        LEAU -4,U
        CMPA #1
        BEQ RET2
        CMPA #2
        BNE RET1
        LEAU -12,U
        BRA RET1
RET2    STU <CSP
        LDY ,U
        LDX 2,U
        STX <CURL
        RTS

S_ON    LBSR SKIPB
        CMPA #T_ERROR
        BEQ ONE_
        LBSR EVBYTE
        PSHS B
        LBSR SKIPB
        LEAY 1,Y
        PSHS A
        CMPA #T_GOTO
        BEQ ON1
        CMPA #T_GOSUB
        LBNE E_SYN
ON1     DEC 1,S
        BEQ ON3
ON2     LBSR SKIPB
        LEAY 3,Y         ; NOT THIS ONE
        CMPA #T_LNO
        BEQ ON2A
        CMPA #T_LAD
        LBNE E_SYN
ON2A    LBSR COMMA
        BEQ ON1
        LEAS 2,S         ; THERE ARE FEWER
        RTS
ON3     LBSR LINREF
        LDA ,S
        CMPA #T_GOTO
        LBEQ JUMPTO
        PSHS X
ON4     LBSR COMMA       ; RETURN BEHIND ALL
        BNE ON5
        LBSR SKIPB
        LEAY 3,Y
        BRA ON4
ON5     PULS X
        LBRA GOSUBX
; ON ERROR GOTO
ONE_    LEAY 1,Y
        LDB #T_GOTO
        LBSR NEED
        LBSR SKIPB
        LDD #0
        LDX 1,Y
        BNE ONE_1
        LEAY 3,Y         ; 0 TURNS IT OFF
        BRA ONE_2
ONE_1   LBSR LINREF
        TFR X,D
ONE_2   STD <ONERR
        RTS
S_RESUME LDA <INERR
        LBEQ E_CONT
        CLR <INERR
        LDX <RESY
        LDU <RESL
        LBSR ATEND
        BEQ RSM1         ; ONCE MORE
        CMPA #T_NEXT
        BEQ RSM2
        LBSR LINREF
        LBRA JUMPTO
RSM1    LEAY ,X
        STU <CURL
        LDS <STKSV
        LBRA STMT
RSM2    LEAY ,X          ; THE STATEMENT AFTER IT
        STU <CURL
        LDS <STKSV
RSM3    LBSR NEXTT
        TSTA
        LBEQ STMTE
        CMPA #':
        BNE RSM3
        LBRA STMT
S_ERROR LBSR EVBYTE
        LBRA ERROR

S_IF    LBSR EVNUM
        LDA <FAX
        BEQ IF3
        LBSR SKIPB
        CMPA #T_THEN
        BNE IF2
IF1     LEAY 1,Y
        LBSR SKIPB
        CMPA #T_LNO
        LBEQ S_GOTO
        CMPA #T_LAD
        LBEQ S_GOTO
IF2     LDS <STKSV
        LBRA STMT
IF3     CLR <NEST        ; LOOK FOR ELSE
IF4     LBSR NEXTT
        TSTA
        LBEQ NEXTLN
        CMPA #T_IF
        BNE IF5
        INC <NEST
IF5     CMPA #T_ELSE
        BNE IF4
        DEC <NEST
        BPL IF4
        LEAY -1,Y
        BRA IF1

S_LET   LBSR VARREF
        LDA <VINT
        LDB <VT
        PSHS D,X
        LDB #'=
        LBSR NEED
        LBSR EVAL
        PULS D,X
; VALUE TO VARIABLE X WITH VT B, VINT A
STORE   CMPB <VT
        LBNE E_TYPE
        TSTB
        LBNE ASSTR
        TSTA
        LBEQ FSTA
        PSHS X
        LBSR FFIX
        PULS X
        LBRA FSTA

S_FOR   LBSR NUMVAR
        PSHS X
        LDB #'=
        LBSR NEED
        LBSR EVNUM
        LDX ,S
        LBSR FSTA
        LDB #T_TO
        LBSR NEED
        LBSR EVNUM
        LEAS -10,S       ; LIMIT AND STEP
        LEAX ,S
        LBSR FSTA
        LEAX K_ONE,PCR
        LBSR FLDA
        LBSR SKIPB
        CMPA #T_STEP
        BNE FR1
        LEAY 1,Y
        LBSR EVNUM
FR1     LEAX 5,S
        LBSR FSTA
        LDU <CSP         ; THE SAME VARIABLE AGAIN?
FR2     CMPU <CBASE
        BEQ FR4
        LDA ,-U
        CMPA #1
        BEQ FR4
        LEAU -4,U
        CMPA #2
        BNE FR2
        LEAU -12,U
        LDX ,U
        CMPX 10,S
        BNE FR2
        STU <CSP
FR4     LDU <CSP
        LDX 10,S
        STX ,U++
        LEAX ,S
        LDB #10
FR5     LDA ,X+
        STA ,U+
        DECB
        BNE FR5
        STU <CSP
        PSHS Y
        LDA #2
        LBSR PUSH5
        PULS Y
        LEAS 12,S
        LEAU -17,U
        LDX ,U
        LBSR FLDA
        BSR LOOPS
        BLE FR9
        STU <CSP         ; NOT EVEN ONCE
        CLR <NEST
FR6     BSR SCAN
        CMPA #T_FOR
        BNE FR7
        INC <NEST
FR7     CMPA #T_NEXT
        BNE FR6
FR8     LBSR SKIPB       ; WITH A NAME?
        CMPA #T_NUM
        BNE FR8A
        LEAY 3,Y
FR8A    DEC <NEST
        BMI NX5
        LBSR COMMA
        BEQ FR8
        BRA FR6
FR9     RTS

; NEXT TOKEN, ALSO OF THE NEXT LINES
SCAN    LBSR NEXTT
        TSTA
        BNE FR9
        LEAY 1,Y
        LDD ,Y
        LBEQ E_LOOP
        STY <CURL
        LEAY 4,Y
        BRA SCAN

; FA AGAINST THE LIMIT OF LOOP U > B AND FLAGS:
; 1 = IT IS BEYOND
LOOPS   LEAX 2,U
        LBSR FCMPX
        LDA 8,U          ; SIGN OF THE STEP
        BMI LOO1
        NEGB
LOO1    TSTB
        RTS

S_NEXT  LBSR SKIPB
        LDX #0
        CMPA #T_NUM
        BNE NX1
NX0     LBSR NUMVAR
NX1     LDU <CSP
NX2     CMPU <CBASE
        LBEQ E_NEXT
        LDA ,-U
        CMPA #1
        LBEQ E_NEXT
        LEAU -4,U
        CMPA #2
        BNE NX2
        LEAU -12,U
        LEAX ,X
        BEQ NX3
        CMPX ,U
        BNE NX2
NX3     LEAX 7,U
        LBSR FLDB
        LDX ,U
        LBSR FLDA
        LBSR FADD
        LDX ,U
        LBSR FSTA
        BSR LOOPS
        BGT NX4
        LDY 12,U
        LDX 14,U
        STX <CURL
        LEAU 17,U
        STU <CSP
        RTS
NX4     STU <CSP
NX5     LBSR COMMA       ; NEXT J,I
        BNE NX6
        LBSR SKIPB
        CMPA #T_NUM
        LBNE E_SYN
        BRA NX0
NX6     RTS

S_WHILE PSHS Y
        LBSR EVNUM
        LDA <FAX
        BEQ WH1
        TFR Y,X
        PULS Y
        PSHS X
        LDA #3
        LBSR PUSH5
        PULS Y,PC
WH1     LEAS 2,S
        CLR <NEST
WH2     LBSR SCAN
        CMPA #T_WHILE
        BNE WH3
        INC <NEST
WH3     CMPA #T_WEND
        BNE WH2
        DEC <NEST
        BPL WH2
        RTS
S_WEND  LDU <CSP
WN1     CMPU <CBASE
        LBEQ E_LOOP
        LDA ,-U
        LEAU -4,U
        CMPA #1
        LBEQ E_LOOP
        CMPA #3
        BEQ WN2
        LEAU -12,U
        BRA WN1
WN2     STU <CSP
        LDD <CURL
        PSHS D,Y,U
        LDY ,U
        LDX 2,U
        STX <CURL
        LBSR EVNUM
        LDA <FAX
        BEQ WN3
        LDU 4,S
        LEAU 5,U
        STU <CSP
        LEAS 6,S
        RTS
WN3     PULS D,Y,U
        STD <CURL
        RTS

; ---- DATA ----
S_DATA  LDB ,Y+
        CLRA
        LEAY D,Y
        RTS
S_RESTOR LBSR ATEND
        BNE RST1
        LDX <WBEG
        BRA RST2
RST1    LBSR LINREF
RST2    LEAX -1,X
        STX <DATL
        LDX #0
        STX <DATP
        RTS
S_READ  BSR VARREF
        LDA <VINT
        LDB <VT
        PSHS D,X,Y
        LDX <DATP
        BNE RD3
        LDY <DATL        ; LOOK FOR THE NEXT DATA
RD1     STY <TD
        LBSR NEXTT
        TSTA
        BNE RD2
        LEAY 1,Y
        LDD ,Y
        LBEQ E_DATA
        LEAY 4,Y
        BRA RD1
RD2     CMPA #T_DATA
        BNE RD1
        STY <DATE        ; ITS END
        STY <DATL
        LDX <TD
        LEAX 2,X
        STX <DATP
RD3     LDX <DATP
        STX <ITP
        LDX <DATE
        STX <ITE
        PULS D,X
        LBSR ITEM
        LBCS E_SYN
        LDX <ITP
        CMPX <ITE
        BNE RD4
        LDX #0           ; THIS DATA IS DONE
        BRA RD5
RD4     LEAX 1,X         ; BEHIND THE COMMA
RD5     STX <DATP
        PULS Y
        LBSR COMMA
        BEQ S_READ
        RTS

; ---- VARIABLES ----
; VARIABLE AT Y > X=ITS VALUE, VT, VINT
VARREF  LBSR SKIPB
        BEQ VRF9
        CMPA #T_SARR
        BHI VRF9
        BSR ENTRY
        LDB 5,X          ; TYPE
        CLRA
        BITB #2
        BEQ VRF1
        INCA
VRF1    STA <VINT
        TFR B,A
        ANDA #1
        STA <VT
        BITB #4
        BNE ARRAY
        RTS
VRF9    LBRA E_SYN
; THE SAME FOR A SIMPLE NUMBER
NUMVAR  LBSR SKIPB
        CMPA #T_NUM
        BEQ VARREF
        BRA VRF9
; TOKEN WITH A NAME AT Y > X=ITS ENTRY
ENTRY   LDD 1,Y
        LEAY 3,Y
        ADDD <VBASE
        TFR D,X
        RTS

; ELEMENT OF THE ARRAY WITH THE ENTRY X
ARRAY   LDA <VINT
        LDB <VT
        PSHS D,X
        LDX #0           ; AN INDEX MAY BE 0
        BSR INDEX
        LDB <TB
        ASLB
        LEAU B,S         ; THE FOUR BYTES FROM ABOVE
        STU <DST         ; THE FIRST INDEX IS BELOW
        LDX [2,U]
        BNE ARR2
        LDB <TB          ; NO DIM: 10 EACH
        LDX #11
ARR1    PSHS X
        DECB
        BNE ARR1
        LDB <TB
        ASLB
        LEAX B,S
        PSHS X
        LBSR MKARR
        LDS ,S
        LDX [2,U]
ARR2    LDA ,X+
        CMPA <TB
        LBNE E_SUB
        LDD #0
ARR3    STD <M1          ; PLACE = PLACE*SIZE+INDEX
        LDD ,X++
        STD <M2
        LDD ,--U
        CMPD <M2
        LBHS E_SUB
        PSHS D
        LDD <M1
        BEQ ARR4
        BSR MUL16
ARR4    ADDD ,S++
        DEC <TB
        BNE ARR3
        LDS <DST
        STD <M1
        ASLB             ; 3 OR 5 BYTES EACH
        ROLA
        TST 1,S
        BNE ARR5
        ASLB
        ROLA
ARR5    ADDD <M1
        LEAX D,X
        PULS D,U
        STA <VINT
        STB <VT
        RTS

; (1,2,3): EACH PLUS X TO THE STACK, TB=COUNT
INDEX   STX <M1
        LDB #'(
        LBSR NEED
        CLRA
IND1    LDX <M1          ; THE INDEX MAY USE ARRAYS, TOO
        PSHS A,X
        LBSR EVINT
        TSTA
        LBMI E_SUB
        ADDD 1,S
        TFR D,U
        PULS A,X
        STX <M1
        PULS X           ; UNDER THE RETURN ADDRESS
        PSHS U
        PSHS X
        INCA
        PSHS A
        LBSR COMMA
        PULS A
        BEQ IND1
        STA <TB
        LDB #')
        LBRA NEED

; D=M1*M2
MUL16   LDA <M1
        BEQ MUL1
        LDA <M2
        BNE MUL9
        LDA <M1
MUL1    LDB <M2+1
        MUL
        TSTA
        BNE MUL9
        STB <TD
        LDA <M1+1
        LDB <M2
        MUL
        TSTA
        BNE MUL9
        ADDB <TD
        BCS MUL9
        STB <TD
        LDA <M1+1
        LDB <M2+1
        MUL
        ADDA <TD
        BCS MUL9
        RTS
MUL9    LBRA E_MEM

S_DIM   LBSR SKIPB
        CMPA #T_NARR
        BEQ DIM1
        CMPA #T_SARR
        LBNE E_SYN
DIM1    LBSR ENTRY
        LDD ,X
        LBNE E_DIM
        LDB 5,X
        ANDB #1
        PSHS D,X
        LDX #1           ; SIZE = HIGHEST INDEX + 1
        LBSR INDEX
        LDB <TB
        ASLB
        LEAX B,S
        LEAU ,X
        BSR MKARR
        LEAS 4,U
        LBSR COMMA
        BEQ S_DIM
        RTS

; MAKE THE ARRAY WITH TB SIZES BELOW X
; 1,U=TEXT? 2,U=ENTRY. U STAYS
MKARR   PSHS X,Y
        LDD #5
        TST 1,U
        BEQ MKA1
        LDB #3
MKA1    STD <M1
        LDB <TB
MKA2    PSHS B
        LDD ,--X
        STD <M2
        BSR MUL16
        STD <M1
        PULS B
        DECB
        BNE MKA2
        LDB <TB          ; COUNT AND SIZES COME FIRST
        ASLB
        INCB
        CLRA
        ADDD <M1
        BCS MUL9
        STD <M2
        BSR ROOM
        LDX <AEND
        STX [2,U]
        LDY ,S
        LDB <TB
        STB ,X+
MKA3    PSHS B
        LDD ,--Y
        STD ,X++
        PULS B
        DECB
        BNE MKA3
        LDD <AEND
        ADDD <M2
        STD <AEND
MKA4    CLR ,X+
        CMPX <AEND
        BNE MKA4
        PULS X,Y,PC

; ARE THERE D BYTES BEHIND THE ARRAYS?
ROOM    ADDD <AEND
        LBCS MUL9
        ADDD #64
        LBCS MUL9
        CMPD <FRETOP
        BLO ROO1
        LBSR GARBC
        CMPD <FRETOP
        LBHS MUL9
ROO1    RTS

; ---- EXPRESSIONS ----
EVNUM   BSR EVAL
CHKNUM  TST <VT
        BNE EVTERR
        RTS
EVTEXT  BSR EVAL
CHKTXT  TST <VT
        BNE ROO1
EVTERR  LBRA E_TYPE
EVINT   BSR EVNUM
        LBRA FTOI
EVWORD  BSR EVNUM
        LBRA FTOW
EVBYTE  BSR EVINT        ; > B
        TSTA
        LBNE E_VALUE
        RTS

; EXPRESSION AT Y > VT, FA OR SDP
EVAL    CLRB
; UP TO THE FIRST OPERATOR WITH RANK B
EVALP   PSHS B
        CMPS <SLIM
        LBLO E_CPLX
        LBSR PRIM
EVA1    LDA ,Y
        BEQ EVA9
        CMPA #32
        BNE EVA2
        LEAY 1,Y
        BRA EVA1
EVA2    CMPA #')
        BEQ EVA9
        CMPA #',
        BEQ EVA9
        CMPA #':
        BEQ EVA9
        TSTA
        BMI EVT1
        LEAX OPTAB,PCR
EVA3    CMPA ,X
        BEQ EVA4
        LEAX 5,X
        TST ,X
        BNE EVA3
EVA9    PULS B,PC
EVT1    SUBA #T_AND      ; AND ... >=
        BLO EVA9
        CMPA #T_GE-T_AND
        BHI EVA9
        LDB #5
        MUL
        LEAX OPTOK,PCR
        ABX
EVA4    LDB 1,X
        CMPB ,S
        BLS EVA9
        LEAY 1,Y
        PSHS X
        LDA <VT
        BNE EVA5
        LEAS -5,S
        LEAX ,S
        STB <TB
        LBSR FSTA
        LDB <TB
        BSR EVALP
        LBSR CHKNUM
        LEAU ,S
        LEAX ,S
        LBSR FLDB
        LDX 5,U
        STX <OPE
        LDD 3,X
        LEAX OPTAB,PCR
        JSR D,X          ; FB AND U: LEFT VALUE
        LEAS 7,S
        BRA EVA1
EVA5    LDU <SDP
        PSHS U
        LBSR EVALP
        LBSR CHKTXT
        PULS U
        PULS X
        STX <OPE
        LDA 2,X
        BEQ EVA6
        LBSR CMPTXT
        BSR RELAT
        LBRA EVA1
EVA6    LDA ,X
        CMPA #'+
        LBNE EVTERR
        LBSR CONCAT
        LBRA EVA1

; OPERATORS: TOKEN, RANK, MASK (1 <, 2 =, 4 >)
OPTAB   FCB '+,5,0
        FDB FADD-OPTAB
        FCB '-,5,0
        FDB FSUB-OPTAB
        FCB '*,8,0
        FDB FMUL-OPTAB
        FCB '/,8,0
        FDB FDIV-OPTAB
        FCB '=,4,2
        FDB O_REL-OPTAB
        FCB '<,4,1
        FDB O_REL-OPTAB
        FCB '>,4,4
        FDB O_REL-OPTAB
        FCB '^,10,0
        FDB FPOW-OPTAB
        FCB $5C,7,0      ; BACKSLASH
        FDB O_IDIV-OPTAB
        FCB 0
OPTOK   FCB T_AND,2,0
        FDB O_AND-OPTAB
        FCB T_OR,1,0
        FDB O_OR-OPTAB
        FCB T_XOR,1,0
        FDB O_XOR-OPTAB
        FCB T_MOD,6,0
        FDB O_MOD-OPTAB
        FCB T_LE,4,3
        FDB O_REL-OPTAB
        FCB T_NE,4,5
        FDB O_REL-OPTAB
        FCB T_GE,4,6
        FDB O_REL-OPTAB

O_REL   LBSR FCMP
RELAT   LDA #2
        TSTB
        BEQ REL1
        LDA #4
        TSTB
        BPL REL1
        LDA #1
REL1    LDX <OPE
        ANDA 2,X
        BEQ FALSE
TRUE    CLR <VT
        LEAX K_MONE,PCR
        LBRA FLDA
FALSE   CLR <VT
        LBRA FZERO

O_AND   BSR BOTH
        ANDA <M1
        ANDB <M1+1
        LBRA ITOF
O_OR    BSR BOTH
        ORA <M1
        ORB <M1+1
        LBRA ITOF
O_XOR   BSR BOTH
        EORA <M1
        EORB <M1+1
        LBRA ITOF
; D=LEFT, M1=RIGHT VALUE
BOTH    LBSR FTOI
        PSHS D
        LEAX ,U
        LBSR FLDA
        LBSR FTOI
        PULS X
        STX <M1
        RTS
O_IDIV  BSR BOTH
        LBSR ITOF
        LBSR FATOB
        LDD <M1
        LBSR ITOF
        LBSR FDIV
        LBRA FFIX
O_MOD   LDX <BASE        ; A-B*FIX(A/B)
        LEAX T3,X
        LBSR FSTA
        LBSR FDIV
        LBSR FFIX
        LDX <BASE
        LEAX T3,X
        LBSR FMULX
        LEAX ,U
        LBSR FLDB
        LBRA FSUB

; ONE VALUE
PRIM    LDA ,Y+
        LBMI PRM5
        CMPA #32
        BEQ PRIM
        CMPA #13
        BLO PRM2
        CMPA #'(
        BEQ P_PAR
        CMPA #'-
        BEQ P_NEG
        CMPA #'+
        BEQ PRIM
P_NONE  LBRA E_SYN
PRM2    ASLA
        LEAX PRTAB,PCR
        LDD A,X
        JMP D,X
PRTAB   FDB P_NONE-PRTAB,P_NUM-PRTAB,P_STR-PRTAB
        FDB P_ARR-PRTAB,P_ARR-PRTAB,P_I8-PRTAB
        FDB P_I16-PRTAB,P_FLT-PRTAB,P_NONE-PRTAB
        FDB P_NONE-PRTAB,P_I16-PRTAB,P_LIT-PRTAB
        FDB P_FN-PRTAB
P_PAR   LBSR EVAL
CLOSEP  LDB #')
        LBRA NEED
P_NEG   LDB #9
        LBSR EVALP
        LBSR CHKNUM
        LDA <FAX
        BEQ PNG1
        COM <FAS
PNG1    RTS
P_NOT   LDB #3
        LBSR EVALP
        LBSR CHKNUM
        LBSR FTOI
        COMA
        COMB
        LBRA ITOF
P_NUM   LDD ,Y++
        ADDD <VBASE
        TFR D,X
P_FA    CLR <VT
        LBRA FLDA
P_STR   LDD ,Y++
        ADDD <VBASE
        STD <SDP
        LDA #1
        STA <VT
        RTS
P_ARR   LEAY -1,Y
        LBSR VARREF
        LDA <VT
        BEQ P_FA
        STX <SDP
        RTS
P_I8    LDB ,Y+
P_BYTE  CLR <VT
        LBRA BTOF
P_I16   LDD ,Y++
P_WORD  CLR <VT
        LBRA UTOF
P_FLT   LEAX ,Y
        LEAY 5,Y
        BRA P_FA
P_LIT   LDB ,Y+
        LEAX ,Y
        CLRA
        LEAY D,Y
        LBRA MKTEMP

; FNA(1)
P_FN    LEAY -1,Y
        LBSR ENTRY
        LDX ,X
        LBEQ E_FN
        PSHS X
        LDA ,X
        CMPA #'(
        BNE PFN2
        BSR PARENS
        LBSR CHKNUM
        PULS X
        PSHS Y
        LEAY 1,X
        LBSR NUMVAR
        LBSR CLOSEP
        LDA 4,X          ; KEEP THE VARIABLE
        PSHS A
        LDD 2,X
        PSHS D
        LDD ,X
        PSHS D
        PSHS X
        LBSR FSTA
        BSR PFN3
        PULS X
        PULS D
        STD ,X
        PULS D
        STD 2,X
        PULS A
        STA 4,X
        PULS Y,PC
PFN2    PULS X
        PSHS Y
        LEAY ,X
        BSR PFN3
        PULS Y,PC
PFN3    LDB #'=
        LBSR NEED
        LBRA EVAL
; DEF FNA(X)=...
S_DEF   LDX <CURL
        LDD 2,X
        CMPD #$FFFF
        LBEQ E_DIR
        LBSR SKIPB
        CMPA #T_FN
        LBNE E_SYN
        LBSR ENTRY
        LBSR SKIPB
        STY ,X
DEF1    LBSR NEXTT
        TSTA
        BEQ DEF2
        CMPA #':
        BNE DEF1
        LEAY -1,Y
DEF2    RTS

PARENS  LDB #'(
        LBSR NEED
        LBRA P_PAR

; A FUNCTION, OR ONE OF THE STATEMENTS THAT
; ARE FUNCTIONS, TOO
PRM5    SUBA #T_SGN
        BHS PRM6
        CMPA #T_NOT-T_SGN
        LBEQ P_NOT
        CMPA #T_TIMER-T_SGN
        BEQ F_TIMER
        CMPA #T_PLAY-T_SGN
        LBEQ F_PLAY
        CMPA #T_SAY-T_SGN
        LBEQ F_SAY
        CMPA #T_SPRITE-T_SGN
        LBEQ F_SPRITE
        LBRA E_SYN
PRM6    PSHS A
        CMPA #T_RND-T_SGN
        BHS PRM8
        BSR PARENS
        LDA ,S
        CMPA #T_LEN-T_SGN
        BLO PRM7
        LBSR CHKTXT
        BRA PRM8
PRM7    LBSR CHKNUM
PRM8    PULS B
        ASLB
        LEAX FUNCS,PCR
        ABX
        LDD ,X
        LEAX FUNCS,PCR
        JMP D,X

F_SGN   LDA <FAX
        BEQ SGN9
        LDA <FAS
        LEAX K_ONE,PCR
        TSTA
        LBPL FLDA
        LBRA TRUE
F_ABS   CLR <FAS
SGN9    RTS
F_PEEK  LBSR FTOW
        TFR D,X
        LDB ,X
        LBRA BTOF
F_POS   LDB <COLN
        LBRA BTOF
F_ERR   LDB <ERRNO
        LBRA P_BYTE
F_ERL   LDD <ERRLN
        LBRA P_WORD
F_PI    LEAX K_PI,PCR
        LBRA P_FA
F_MEM   LBSR GARBC
        LDD <FRETOP
        SUBD <AEND
        LBRA P_WORD
F_TIMER JSR TICKS
        SUBD <TOFF
        LBRA P_WORD
S_TIMER LDB #'=
        LBSR NEED
        LBSR EVWORD
        STD <TD
        JSR TICKS
        SUBD <TD
        STD <TOFF
        RTS
; RND, RND(1): 0 TO 1. RND(6): 1 TO 6
F_RND   CLR <VT
        LBSR SKIPB
        CMPA #'(
        LBNE FRAND
        LBSR PARENS
        LBSR CHKNUM
        LDA <FAS
        BPL RND1
        LDA <FAX         ; NEGATIVE: START AGAIN THERE
        BEQ RND1
        LDD <FA1
        STD <SEED
        LDD <FA3
        ADDD <FAX
        STD <SEED+2
        BRA RND2
RND1    LDA <FAX
        CMPA #130
        BHS RND3
RND2    LBRA FRAND
RND3    LBSR FINT
        LEAS -5,S
        LEAX ,S
        LBSR FSTA
        LBSR FRAND
        LEAX ,S
        LBSR FMULX
        LEAS 5,S
        LBSR FINT
        LEAX K_ONE,PCR
        LBRA FADDX
S_RANDOM LBSR ATEND
        BNE RND4
        JSR TICKS
        ADDD <SEED
        BRA RND5
RND4    LBSR EVNUM
        LDD <FA1
        ADDD <FAX
RND5    ORB #1
        STD <SEED
        STD <SEED+2
        LBRA FRAND

; ---- KEYWORDS ----
; THE ORDER MATTERS: NUMBERS BEHIND STEP TO
; RUN NEED NO BLANK, LINE NUMBERS FOLLOW THEN
; TO EDIT, FUNCTIONS OF A NUMBER ARE SGN TO
; SPACE$, OF A TEXT LEN TO ASC.
T_END   EQU 128
T_FOR   EQU 129
T_NEXT  EQU 130
T_DATA  EQU 131
T_INPUT EQU 132
T_DIM   EQU 133
T_READ  EQU 134
T_LET   EQU 135
T_IF    EQU 136
T_RETURN EQU 137
T_REM   EQU 138
T_STOP  EQU 139
T_PRINT EQU 140
T_NEW   EQU 141
T_ON    EQU 142
T_WHILE EQU 143
T_WEND  EQU 144
T_POKE  EQU 145
T_DEF   EQU 146
T_CLEAR EQU 147
T_CLS   EQU 148
T_LOAD  EQU 149
T_SAVE  EQU 150
T_MERGE EQU 151
T_CONT  EQU 152
T_TRON  EQU 153
T_TROFF EQU 154
T_FILES EQU 155
T_KILL  EQU 156
T_BYE   EQU 157
T_RANDOM EQU 158
T_SWAP  EQU 159
T_ERROR EQU 160
T_LOCATE EQU 161
T_PAUSE EQU 162
T_OPEN  EQU 163
T_CLOSE EQU 164
T_LINE  EQU 165
T_SHELL EQU 166
T_SCREEN EQU 167
T_COLOR EQU 168
T_PSET  EQU 169
T_PRESET EQU 170
T_CIRCLE EQU 171
T_PAINT EQU 172
T_DRAW  EQU 173
T_GPRINT EQU 174
T_PUT   EQU 175
T_VPOKE EQU 176
T_SOUND EQU 177
T_NOISE EQU 178
T_PLAY  EQU 179
T_SAY   EQU 180
T_SPRPAT EQU 181
T_SPRITE EQU 182
T_TIMER EQU 183
T_STEP  EQU 184
T_TO    EQU 185
T_THEN  EQU 186
T_ELSE  EQU 187
T_GOTO  EQU 188
T_GOSUB EQU 189
T_RESTOR EQU 190
T_RESUME EQU 191
T_RUN   EQU 192
T_LIST  EQU 193
T_DEL   EQU 194
T_RENUM EQU 195
T_AUTO  EQU 196
T_EDIT  EQU 197
T_USING EQU 198
T_TAB   EQU 199
T_SPC   EQU 200
T_NOT   EQU 201
T_AND   EQU 202
T_OR    EQU 203
T_XOR   EQU 204
T_MOD   EQU 205
T_LE    EQU 206
T_NE    EQU 207
T_GE    EQU 208
T_TICK  EQU 209
T_SGN   EQU 210
T_INT   EQU 211
T_ABS   EQU 212
T_FIX   EQU 213
T_SQR   EQU 214
T_SIN   EQU 215
T_COS   EQU 216
T_TAN   EQU 217
T_ATN   EQU 218
T_EXP   EQU 219
T_LOG   EQU 220
T_PEEK  EQU 221
T_VPEEK EQU 222
T_STICK EQU 223
T_STRIG EQU 224
T_POS   EQU 225
T_EOF   EQU 226
T_STRS  EQU 227
T_CHRS  EQU 228
T_HEXS  EQU 229
T_SPACES EQU 230
T_LEN   EQU 231
T_VAL   EQU 232
T_ASC   EQU 233
T_RND   EQU 234
T_POINT EQU 235
T_MEM   EQU 236
T_ERR   EQU 237
T_ERL   EQU 238
T_PI    EQU 239
T_INSTR EQU 240
T_LEFTS EQU 241
T_RIGHTS EQU 242
T_MIDS  EQU 243
T_STRNGS EQU 244
T_INKEYS EQU 245
T_TIMES EQU 246

; THE STATEMENTS
JUMPS   FDB S_END-JUMPS,S_FOR-JUMPS
        FDB S_NEXT-JUMPS,S_DATA-JUMPS
        FDB S_INPUT-JUMPS,S_DIM-JUMPS
        FDB S_READ-JUMPS,S_LET-JUMPS
        FDB S_IF-JUMPS,S_RETURN-JUMPS
        FDB S_REM-JUMPS,S_STOP-JUMPS
        FDB S_PRINT-JUMPS,S_NEW-JUMPS
        FDB S_ON-JUMPS,S_WHILE-JUMPS
        FDB S_WEND-JUMPS,S_POKE-JUMPS
        FDB S_DEF-JUMPS,S_CLEAR-JUMPS
        FDB S_CLS-JUMPS,S_LOAD-JUMPS
        FDB S_SAVE-JUMPS,S_MERGE-JUMPS
        FDB S_CONT-JUMPS,S_TRON-JUMPS
        FDB S_TROFF-JUMPS,S_FILES-JUMPS
        FDB S_KILL-JUMPS,S_BYE-JUMPS
        FDB S_RANDOM-JUMPS,S_SWAP-JUMPS
        FDB S_ERROR-JUMPS,S_LOCATE-JUMPS
        FDB S_PAUSE-JUMPS,S_OPEN-JUMPS
        FDB S_CLOSE-JUMPS,S_LINE-JUMPS
        FDB S_SHELL-JUMPS,S_SCREEN-JUMPS
        FDB S_COLOR-JUMPS,S_PSET-JUMPS
        FDB S_PRESET-JUMPS,S_CIRCLE-JUMPS
        FDB S_PAINT-JUMPS,S_DRAW-JUMPS
        FDB S_GPRINT-JUMPS,S_PUT-JUMPS
        FDB S_VPOKE-JUMPS,S_SOUND-JUMPS
        FDB S_NOISE-JUMPS,S_PLAY-JUMPS
        FDB S_SAY-JUMPS,S_SPRPAT-JUMPS
        FDB E_SYN-JUMPS,S_TIMER-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,S_ELSE-JUMPS
        FDB S_GOTO-JUMPS,S_GOSUB-JUMPS
        FDB S_RESTOR-JUMPS,S_RESUME-JUMPS
        FDB S_RUN-JUMPS,S_LIST-JUMPS
        FDB S_DEL-JUMPS,S_RENUM-JUMPS
        FDB S_AUTO-JUMPS,S_EDIT-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,E_SYN-JUMPS
        FDB E_SYN-JUMPS,S_REM-JUMPS

; THE FUNCTIONS
FUNCS   FDB F_SGN-FUNCS,FINT-FUNCS
        FDB F_ABS-FUNCS,FFIX-FUNCS
        FDB FSQR-FUNCS,FSIN-FUNCS
        FDB FCOS-FUNCS,FTAN-FUNCS
        FDB FATN-FUNCS,FEXP-FUNCS
        FDB FLOG-FUNCS,F_PEEK-FUNCS
        FDB F_VPEEK-FUNCS,F_STICK-FUNCS
        FDB F_STRIG-FUNCS,F_POS-FUNCS
        FDB F_EOF-FUNCS,F_STRS-FUNCS
        FDB F_CHRS-FUNCS,F_HEXS-FUNCS
        FDB F_SPACES-FUNCS,F_LEN-FUNCS
        FDB F_VAL-FUNCS,F_ASC-FUNCS
        FDB F_RND-FUNCS,F_POINT-FUNCS
        FDB F_MEM-FUNCS,F_ERR-FUNCS
        FDB F_ERL-FUNCS,F_PI-FUNCS
        FDB F_INSTR-FUNCS,F_LEFTS-FUNCS
        FDB F_RIGHTS-FUNCS,F_MIDS-FUNCS
        FDB F_STRNGS-FUNCS,F_INKEYS-FUNCS
        FDB F_TIMES-FUNCS

; NAMES BY THEIR FIRST LETTER, EACH ENDS WITH
; ITS TOKEN
KINDEX  FDB KT_A-KINDEX,KT_B-KINDEX,KT_C-KINDEX,KT_D-KINDEX
        FDB KT_E-KINDEX,KT_F-KINDEX,KT_G-KINDEX,KT_H-KINDEX
        FDB KT_I-KINDEX,KT_END-KINDEX,KT_K-KINDEX,KT_L-KINDEX
        FDB KT_M-KINDEX,KT_N-KINDEX,KT_O-KINDEX,KT_P-KINDEX
        FDB KT_END-KINDEX,KT_R-KINDEX,KT_S-KINDEX,KT_T-KINDEX
        FDB KT_U-KINDEX,KT_V-KINDEX,KT_W-KINDEX,KT_X-KINDEX
        FDB KT_END-KINDEX,KT_END-KINDEX
KTAB
KT_A    FCC "ABS",T_ABS
        FCC "AND",T_AND
        FCC "ASC",T_ASC
        FCC "ATN",T_ATN
        FCC "AUTO",T_AUTO
KT_B    FCC "BYE",T_BYE
KT_C    FCC "CHR$",T_CHRS
        FCC "CIRCLE",T_CIRCLE
        FCC "CLEAR",T_CLEAR
        FCC "CLOSE",T_CLOSE
        FCC "CLS",T_CLS
        FCC "COLOR",T_COLOR
        FCC "CONT",T_CONT
        FCC "COS",T_COS
KT_D    FCC "DATA",T_DATA
        FCC "DEF",T_DEF
        FCC "DEL",T_DEL
        FCC "DIM",T_DIM
        FCC "DIR",T_FILES
        FCC "DRAW",T_DRAW
KT_E    FCC "EDIT",T_EDIT
        FCC "ELSE",T_ELSE
        FCC "END",T_END
        FCC "EOF",T_EOF
        FCC "ERL",T_ERL
        FCC "ERR",T_ERR
        FCC "ERROR",T_ERROR
        FCC "EXP",T_EXP
KT_F    FCC "FILES",T_FILES
        FCC "FIX",T_FIX
        FCC "FOR",T_FOR
KT_G    FCC "GOSUB",T_GOSUB
        FCC "GOTO",T_GOTO
        FCC "GPRINT",T_GPRINT
KT_H    FCC "HEX$",T_HEXS
KT_I    FCC "IF",T_IF
        FCC "INKEY$",T_INKEYS
        FCC "INPUT",T_INPUT
        FCC "INSTR",T_INSTR
        FCC "INT",T_INT
KT_K    FCC "KILL",T_KILL
KT_L    FCC "LEFT$",T_LEFTS
        FCC "LEN",T_LEN
        FCC "LET",T_LET
        FCC "LINE",T_LINE
        FCC "LIST",T_LIST
        FCC "LOAD",T_LOAD
        FCC "LOCATE",T_LOCATE
        FCC "LOG",T_LOG
KT_M    FCC "MEM",T_MEM
        FCC "MERGE",T_MERGE
        FCC "MID$",T_MIDS
        FCC "MOD",T_MOD
KT_N    FCC "NEW",T_NEW
        FCC "NEXT",T_NEXT
        FCC "NOISE",T_NOISE
        FCC "NOT",T_NOT
KT_O    FCC "ON",T_ON
        FCC "OPEN",T_OPEN
        FCC "OR",T_OR
KT_P    FCC "PAINT",T_PAINT
        FCC "PAUSE",T_PAUSE
        FCC "PEEK",T_PEEK
        FCC "PI",T_PI
        FCC "PLAY",T_PLAY
        FCC "POINT",T_POINT
        FCC "POKE",T_POKE
        FCC "POS",T_POS
        FCC "PRESET",T_PRESET
        FCC "PRINT",T_PRINT
        FCC "PSET",T_PSET
        FCC "PUT",T_PUT
KT_R    FCC "RANDOMIZE",T_RANDOM
        FCC "READ",T_READ
        FCC "REM",T_REM
        FCC "RENUM",T_RENUM
        FCC "RESTORE",T_RESTOR
        FCC "RESUME",T_RESUME
        FCC "RETURN",T_RETURN
        FCC "RIGHT$",T_RIGHTS
        FCC "RND",T_RND
        FCC "RUN",T_RUN
KT_S    FCC "SAVE",T_SAVE
        FCC "SAY",T_SAY
        FCC "SCREEN",T_SCREEN
        FCC "SGN",T_SGN
        FCC "SHELL",T_SHELL
        FCC "SIN",T_SIN
        FCC "SOUND",T_SOUND
        FCC "SPACE$",T_SPACES
        FCC "SPC",T_SPC
        FCC "SPRITE",T_SPRITE
        FCC "SPRITE$",T_SPRPAT
        FCC "SQR",T_SQR
        FCC "STEP",T_STEP
        FCC "STICK",T_STICK
        FCC "STOP",T_STOP
        FCC "STR$",T_STRS
        FCC "STRIG",T_STRIG
        FCC "STRING$",T_STRNGS
        FCC "SWAP",T_SWAP
        FCC "SYSTEM",T_BYE
KT_T    FCC "TAB",T_TAB
        FCC "TAN",T_TAN
        FCC "THEN",T_THEN
        FCC "TIME$",T_TIMES
        FCC "TIMER",T_TIMER
        FCC "TO",T_TO
        FCC "TROFF",T_TROFF
        FCC "TRON",T_TRON
KT_U    FCC "USING",T_USING
KT_V    FCC "VAL",T_VAL
        FCC "VPEEK",T_VPEEK
        FCC "VPOKE",T_VPOKE
KT_W    FCC "WEND",T_WEND
        FCC "WHILE",T_WHILE
KT_X    FCC "XOR",T_XOR
KT_END  FCC "<=",T_LE
        FCC "<>",T_NE
        FCC ">=",T_GE
        FCC "'",T_TICK

        INCLUDE BMATH
        INCLUDE BTEXT
        INCLUDE BGRAPH
        INCLUDE BSOUND
PEND
