; ASM NAME - ASSEMBLE NAME.ASM TO NAME.CMD
; 6809 INSTRUCTIONS, MOTOROLA SYNTAX.
; DIRECTIVES: ORG EQU SET FCB FCC FDB RMB END
; INCLUDE NAME
; NUMBERS: 10 $0A %1010 'A  * = ADDRESS  + -
; THE NAMES OF THE SYSTEM CALLS ARE KNOWN.

        ORG 0
        FCC "TX"
        FDB PEND,START,$3A00

PASS    EQU 0
PC      EQU 1
SRC     EQU 3            ; SOURCE FILE
OUTER   EQU 4            ; SOURCE AROUND AN INCLUDE
OUT     EQU 5
LINE    EQU 6            ; LINE NUMBER
OLINE   EQU 8
ERRORS  EQU 10
COUNT   EQU 11           ; SYMBOLS
FREEP   EQU 13           ; NEXT FREE SYMBOL
LABEL   EQU 15           ; SYMBOL OF THIS LINE, 0 = NONE
DOUBLE  EQU 17           ; IT HAS BEEN DEFINED BEFORE
VAL     EQU 18           ; RESULT OF EXPR
CONST   EQU 20           ; NUMBERS AND EQU SYMBOLS ONLY
LITERAL EQU 21           ; ONE NUMBER ONLY
SIGN    EQU 22
KIND    EQU 23
OPCODE  EQU 24
PREFIX  EQU 25
INDIR   EQU 26
POST    EQU 27
STACK   EQU 28
BASE    EQU 30
ENDED   EQU 32
QUOTE   EQU 33
NAMES   EQU 34           ; SYSTEM CALL NAMES
TOKLEN  EQU 36
SYMLIM  EQU 38           ; END OF THE ROOM FOR SYMBOLS
SPTR    EQU 50           ; NEXT CHARACTER OF THE SOURCE
SEND    EQU 52           ; END OF THE BUFFER
OPTR    EQU 54           ; THE SAME FOR OUTER
OEND    EQU 56
STARTPC EQU 58           ; * IS THE START OF THE LINE
TOK     EQU 40           ; 8 CHARACTERS
FNAME   EQU $40          ; FILE NAMES
FNAME2  EQU $60
FNAME3  EQU $80

LINBUF  EQU $0100
HASH    EQU $0180        ; 32 LISTS OF SYMBOLS
SYMTAB  EQU $01C0
SYMEND  EQU $287F        ; ROOM FOR 763 OF THEM
BUF1    EQU $2880        ; 2K OF THE SOURCE
BUF2    EQU $3080        ; AND OF AN INCLUDED FILE

; SYMBOL: NEXT, NAME, VALUE, KIND (0 LABEL,
; ELSE PASS OF THE LAST EQU, +$80 FOR SET)
S_NAME  EQU 2
S_VAL   EQU 10
S_KIND  EQU 12
S_SIZE  EQU 13
CHUNK   EQU $0D00        ; 256 MORE

START   STU <BASE
        PSHS X
        JSR SYSTAB
        LDD 2,X
        STD <NAMES
        PULS X
        LEAY SYMTAB,U
        STY <FREEP
        LEAY SYMEND,U
        STY <SYMLIM
        LEAY FNAME,U
        LBSR COPYNM
        LEAX SFX1,PCR
        LBSR APPEND
        LEAX FNAME,U
        LEAY FNAME2,U
        LBSR COPYNM
        LEAX SFX2,PCR
        LBSR APPEND
        STS <STACK
NEXTP   INC <PASS
        LDD #0
        STD <PC
        STD <LINE
        CLR <ENDED
        LEAX FNAME,U
        CLRA
        JSR OPEN
        LBCS SYSERR
        STA <SRC
        LDD #0
        STD <SPTR
        STD <SEND
        LDA <PASS
        CMPA #2
        BNE NEXTL
        LEAX FNAME2,U
        LDA #1
        JSR OPEN
        LBCS SYSERR
        STA <OUT
NEXTL   LDS <STACK
        TST <ENDED
        BNE ENDP
        LBSR GETLN
        BCS ENDP
        LBSR DOLINE
        BRA NEXTL
ENDP    LDA <SRC
        JSR CLOSE
        TST <ERRORS
        BNE FAILED
        LDA <PASS
        CMPA #2
        BNE NEXTP
        LDA <OUT
        JSR CLOSE
        LBCS SYSERR
        LDD <PC
        JSR PUTDEC
        LEAX DONE1,PCR
        JSR PUTS
        LDD <COUNT
        JSR PUTDEC
        LEAX DONE2,PCR
        JSR PUTS
        RTS
FAILED  LDB <ERRORS
        CLRA
        JSR PUTDEC
        LEAX DONE3,PCR
        JSR PUTS
        LDB #1
        JMP EXIT         ; GIVES UP THE OUTPUT FILE
SYSERR  JSR PERROR
        LDB #1
        JMP EXIT

SFX1    FCC ".ASM",0
SFX2    FCC ".CMD",0
DONE1   FCC " BYTES, ",0
DONE2   FCC " SYMBOLS",13,0
DONE3   FCC " ERROR(S)",13,0

; FILE NAME WITHOUT TYPE FROM X TO Y
COPYNM  LDB #20
CN1     LDA ,X+
        CMPA #'!
        BLO CN2
        CMPA #'.
        BEQ CN2
        STA ,Y+
        DECB
        BNE CN1
CN2     RTS
APPEND  LDA ,X+
        STA ,Y+
        BNE APPEND
        RTS

; NEXT LINE; CARRY: END OF THE SOURCE
GETLN   LDD <LINE
        ADDD #1
        STD <LINE
        LDY <BASE
        LEAY LINBUF,Y
        LDB #127         ; THE REST OF A LONGER LINE IS LOST
        LDX <SPTR
GL1     CMPX <SEND
        BEQ GL4
        LDA ,X+
        CMPA #13
        BEQ GL3
        CMPA #10
        BEQ GL1
        TSTB
        BEQ GL1
        STA ,Y+
        DECB
        BRA GL1
GL3     STX <SPTR
        CLR ,Y
        ANDCC #$FE
        RTS
GL4     PSHS B,Y         ; READ ON
        LDX <BASE
        LEAX BUF1,X
        TST <OUTER
        BEQ GL5
        LEAX $0800,X
GL5     STX <SPTR
        LDY #$0800
        LDB <SRC
        JSR FREAD
        BCS GL6
        TFR Y,D
        ADDD <SPTR
        STD <SEND
        LDX <SPTR
        PULS B,Y
        BRA GL1
GL6     CMPB #1
        LBNE SYSERR
        LDX <SPTR        ; END OF THE FILE
        STX <SEND
        PULS B,Y
        CMPB #127
        BNE GL3          ; LAST LINE WITHOUT RETURN
        LDA <OUTER       ; END OF AN INCLUDED FILE?
        BNE GL7
        ORCC #1
        RTS
GL7     LDA <SRC
        JSR CLOSE
        LDA <OUTER
        STA <SRC
        CLR <OUTER
        LDD <OPTR
        STD <SPTR
        LDD <OEND
        STD <SEND
        LDD <OLINE
        STD <LINE
        LBRA GETLN

; ONE SOURCE LINE
DOLINE  LDD <PC
        STD <STARTPC
        LDD #0
        STD <LABEL
        CLR <DOUBLE
        LDX <BASE
        LEAX LINBUF,X
        LDA ,X
        CMPA #'*
        BEQ DLX
        CMPA #'!
        BLO DL3
        CMPA #';
        BEQ DLX
        LBSR TOKEN       ; LABEL IN THE FIRST COLUMN
        TST <TOKLEN
        LBEQ BADOP
        LDA ,X
        CMPA #':
        BNE DL1
        LEAX 1,X
DL1     LBSR LOOKUP
        BCS DL2
        LDA <PASS
        CMPA #2
        BEQ DL4
        INC <DOUBLE
        BRA DL4
DL2     LBSR INSERT
DL4     STY <LABEL
DL3     LDB #$FF
        STB <KIND        ; NO INSTRUCTION SO FAR
        LBSR SKIP
        BEQ DL5
        LBSR TOKEN
        LBSR FINDOP
        LDA <KIND        ; EQU AND SET CARE FOR THE LABEL
        CMPA #11
        BNE DL5
        LDA <OPCODE
        CMPA #1
        BEQ DL6
        CMPA #2
        BEQ DL6
DL5     TST <DOUBLE
        LBNE DUPLIC
        LDY <LABEL
        BEQ DL7
        LDD S_VAL,Y      ; SAME ADDRESS IN BOTH PASSES?
        CMPD <PC
        LBNE PHASE
DL7     TST <KIND
        BMI DLX
DL6     LBSR SKIP
        LEAY JUMPS,PCR
        LDB <KIND
        ASLB
        LDD B,Y
        JSR D,Y
        LDA ,X           ; NOTHING MAY FOLLOW BUT BLANKS
        CMPA #'!
        BLO DLX
        CMPA #';
        LBNE BADOP
DLX     RTS

JUMPS   FDB INHER-JUMPS,IMMED-JUMPS
        FDB GENER-JUMPS,GENER-JUMPS
        FDB GENER-JUMPS,GENER-JUMPS
        FDB LEA-JUMPS,STACKS-JUMPS
        FDB REGS-JUMPS,SHORT-JUMPS
        FDB LONG-JUMPS,DIRECT-JUMPS

; SKIP BLANKS; ZERO FLAG: END OF LINE OR COMMENT
SKIP    LDA ,X+
        CMPA #32
        BEQ SKIP
        LEAX -1,X
        TSTA
        BEQ SK1
        CMPA #';
SK1     RTS

; NAME AT X > TOK (8 CHARACTERS), TOKLEN
TOKEN   LDD #$2020
        STD <TOK
        STD <TOK+2
        STD <TOK+4
        STD <TOK+6
        LDY <BASE
        LEAY TOK,Y
        CLR <TOKLEN
TK1     LDA ,X
        CMPA #'.
        BEQ TK3
        CMPA #'0
        BLO TK9
        CMPA #'9
        BLS TK3
        CMPA #'?
        BLO TK9
        CMPA #'Z
        BLS TK3
        CMPA #'_
        BEQ TK3
        CMPA #'a
        BLO TK9
        CMPA #'z
        BHI TK9
        SUBA #32
TK3     LEAX 1,X
        LDB <TOKLEN
        INC <TOKLEN
        CMPB #8
        BHS TK1
        STA ,Y+
        BRA TK1
TK9     RTS

; SYMBOL TOK > Y; CARRY: NOT THERE, Y=LIST HEAD
LOOKUP  CLRA
        LDY <BASE
        LEAY TOK,Y
        LDB #8
LU1     ADDA ,Y+
        DECB
        BNE LU1
        ANDA #31
        ASLA
        LDY <BASE
        LEAY HASH,Y
        LEAY A,Y
        PSHS Y
LU2     LDY ,Y
        BEQ LU3
        LDD S_NAME,Y
        CMPD <TOK
        BNE LU2
        LDD 4,Y
        CMPD <TOK+2
        BNE LU2
        LDD 6,Y
        CMPD <TOK+4
        BNE LU2
        LDD 8,Y
        CMPD <TOK+6
        BNE LU2
        LEAS 2,S
        ANDCC #$FE
        RTS
LU3     ORCC #1
        PULS Y,PC

; NEW SYMBOL TOK WITH THE ADDRESS, LIST HEAD Y
INSERT  PSHS X,U
        LDU <FREEP
        CMPU <SYMLIM
        BNE INS1
        PSHS Y
        LDD #CHUNK
        JSR ALLOC
        PULS Y
        BCS FULL
        LEAU ,X
        LEAX CHUNK,X
        STX <SYMLIM
INS1    LDD ,Y
        STD ,U
        STU ,Y
        LDD <TOK
        STD 2,U
        LDD <TOK+2
        STD 4,U
        LDD <TOK+4
        STD 6,U
        LDD <TOK+6
        STD 8,U
        LDD <PC
        STD S_VAL,U
        CLR S_KIND,U
        LEAY ,U
        LEAU S_SIZE,U
        STU <FREEP
        LDD <COUNT
        ADDD #1
        STD <COUNT
        PULS X,U,PC
FULL    PULS X,U
        LEAX M_FULL,PCR
        LBRA ERROR

; INSTRUCTION TOK > KIND, OPCODE, PREFIX
FINDOP  PSHS X
        LEAX OPTAB,PCR
FO1     LDA ,X+
        CMPA #$FF
        BEQ FO9
        TFR A,B
        ANDA #15
        STA <KIND
        CLRA
        ASLB
        BCC FO2
        LDA #$11
FO2     ASLB
        BCC FO3
        LDA #$10
FO3     STA <PREFIX
FO4     LDA ,X
        BEQ FO7
        CMPA <TOK
        BNE FO5
        LDD 1,X
        CMPD <TOK+1
        BNE FO5
        LDD 3,X
        CMPD <TOK+3
        BNE FO5
        LDA 5,X
        STA <OPCODE
        LDB <TOKLEN
        CMPB #6
        BLO FO8
        CMPA #8          ; ONLY INCLUDE IS THAT LONG
        BNE FO9
FO8     PULS X,PC
FO5     LEAX 6,X
        BRA FO4
FO7     LEAX 1,X
        BRA FO1
FO9     PULS X
        LEAX M_INST,PCR
        BRA ERROR

; ---- ERRORS ----
DUPLIC  LEAX M_DUP,PCR
        BRA ERROR
PHASE   LEAX M_PHASE,PCR
        BRA ERROR
BADOP   LEAX M_OPER,PCR
        BRA ERROR
TOOBIG  LEAX M_BIG,PCR
        BRA ERROR
TOOFAR  LEAX M_FAR,PCR
ERROR   PSHS X
        LEAX M_LINE,PCR
        JSR PUTS
        LDD <LINE
        JSR PUTDEC
        LDA #':
        JSR PUTC
        LDA #32
        JSR PUTC
        PULS X
        JSR PUTS
        JSR PUTNL
        LDX <BASE
        LEAX LINBUF,X
        JSR PUTS
        JSR PUTNL
        INC <ERRORS
        LDA <ERRORS
        CMPA #8
        LBHS FAILED
        LBRA NEXTL
M_LINE  FCC "LINE ",0
M_INST  FCC "UNKNOWN INSTRUCTION",0
M_DUP   FCC "LABEL DEFINED TWICE",0
M_UNDEF FCC "UNKNOWN NAME",0
M_OPER  FCC "BAD OPERAND",0
M_BIG   FCC "VALUE TOO BIG",0
M_FAR   FCC "BRANCH TOO FAR",0
M_FULL  FCC "TOO MANY NAMES",0
M_PHASE FCC "ADDRESS HAS CHANGED",0

; ---- EXPRESSIONS ----
; TERM +- TERM ... AT X > D AND VAL
EXPR    LDD #0
        PSHS D
        INCB
        STB <CONST
        STB <LITERAL
        CLR <SIGN
        LDA ,X
        CMPA #'-
        BNE EX1
        LEAX 1,X
        INC <SIGN
EX1     BSR TERM
        TST <SIGN
        BEQ EX2
        COMA
        COMB
        ADDD #1
EX2     ADDD ,S
        STD ,S
        CLR <SIGN
        LDA ,X
        CMPA #'+
        BEQ EX3
        CMPA #'-
        BNE EX4
        INC <SIGN
EX3     CLR <LITERAL
        LEAX 1,X
        BRA EX1
EX4     PULS D
        STD <VAL
        RTS

TERM    LDA ,X
        CMPA #'$
        BEQ HEX
        CMPA #'%
        BEQ BIN
        CMPA #'*
        BEQ HERE
        CMPA #''
        BEQ CHAR
        CMPA #'0
        LBLO BADOP
        CMPA #'9
        LBHI SYMBOL
        LDD #0           ; DECIMAL
        PSHS D
TM1     LDB ,X
        SUBB #'0
        CMPB #9
        BHI TM2
        LEAX 1,X
        PSHS B
        LDD 1,S
        ASLB
        ROLA
        ASLB
        ROLA
        ADDD 1,S
        ASLB
        ROLA
        ADDB ,S+
        ADCA #0
        STD ,S
        BRA TM1
TM2     PULS D,PC
HERE    LEAX 1,X
        LDD <STARTPC
        BRA NOCON
CHAR    LDB 1,X
        LEAX 2,X
        CLRA
NOCON   CLR <CONST
        CLR <LITERAL
        RTS
BIN     LDA #1
        BRA HX1
HEX     LDA #4
HX1     CLRB             ; BITS PER DIGIT ON THE STACK
        PSHS D
        CLRA
        PSHS D
        LEAX 1,X
HX2     LDA ,X
        SUBA #'0
        BLO HX5
        CMPA #9
        BLS HX3
        ANDA #$DF
        SUBA #7
        CMPA #10
        BLO HX5
        CMPA #15
        BHI HX5
HX3     LDB 2,S
        CMPB #1
        BNE HX4
        CMPA #1
        BHI HX5
HX4     PSHS B
HX6     ASL 2,S
        ROL 1,S
        DEC ,S
        BNE HX6
        LEAS 1,S
        ORA 1,S
        STA 1,S
        INC 3,S          ; DIGITS
        LEAX 1,X
        BRA HX2
HX5     TST 3,S
        LBEQ BADOP
        PULS D
        LEAS 2,S
        RTS

SYMBOL  LBSR TOKEN
        TST <TOKLEN
        LBEQ BADOP
        CLR <LITERAL
        LBSR LOOKUP
        BCS SY2
        LDA S_KIND,Y
        ANDA #3
        CMPA <PASS       ; EQU ABOVE THIS LINE?
        BEQ SY1
        CLR <CONST
SY1     LDD S_VAL,Y
        RTS
SY2     CLR <CONST
        LDD <TOK+6       ; A SYSTEM CALL?
        CMPD #$2020
        BNE SY5
        LDY <NAMES
        LDD #$DB10
SY3     PSHS D
        LDA ,Y
        BEQ SY4
        LDD ,Y
        CMPD <TOK
        BNE SY6
        LDD 2,Y
        CMPD <TOK+2
        BNE SY6
        LDD 4,Y
        CMPD <TOK+4
        BEQ SY7
SY6     LEAY 6,Y
        PULS D
        ADDD #3
        BRA SY3
SY7     PULS D,PC
SY4     LEAS 2,S
SY5     LDA <PASS
        CMPA #2
        BEQ SY8
        LDD #0           ; PASS 1: MAY COME LATER
        RTS
SY8     LEAX M_UNDEF,PCR
        LBRA ERROR

; VAL AS ONE BYTE > B
BYTE    LDD <VAL
        TSTA
        BEQ BY1
        INCA
        LBNE TOOBIG
        TSTB
        LBPL TOOBIG
BY1     RTS

; ---- OUTPUT ----
OUTOP   TST <PREFIX      ; OPCODE A WITH PREFIX
        BEQ OUTB
        PSHS A
        LDA <PREFIX
        BSR OUTB
        PULS A
OUTB    PSHS D,X         ; BYTE A
        LDX <PC
        LEAX 1,X
        STX <PC
        LDB <PASS
        CMPB #2
        BNE OB1
        LDB <OUT
        JSR FPUTC
        LBCS SYSERR
OB1     PULS D,X,PC
OUTD    BSR OUTB
        EXG A,B
        BSR OUTB
        EXG A,B
        RTS

; ---- KINDS OF INSTRUCTIONS ----
INHER   LDA <OPCODE
        BRA OUTOP

IMMED   LDA ,X+
        CMPA #'#
        LBNE BADOP
        LDA <OPCODE
        BSR OUTOP
        LBSR EXPR
        BSR BYTE
        TFR B,A
        BRA OUTB

GENER   LDA ,X
        LBEQ BADOP
        CMPA #'#
        BNE GE2
        LEAX 1,X
        LDB <KIND
        CMPB #4
        LBHS BADOP
        LBSR EXPR
        LDA <OPCODE
        BSR OUTOP
        LDB <KIND
        CMPB #2
        BNE GE1
        BSR BYTE
        TFR B,A
        BRA OUTB
GE1     LDD <VAL
        BRA OUTD
GE2     BSR ISIDX
        BNE GE3
        LDB #2
        BSR MODE
        LBRA INDEX
GE3     LDA ,X
        CMPA #'<
        BEQ GE4
        CMPA #'>
        BEQ GE5
        LBSR EXPR
        TST <LITERAL
        BEQ GE6
        TST <VAL
        BEQ GE7
        BRA GE6
GE4     LEAX 1,X         ; DIRECT
        LBSR EXPR
GE7     LDB #1
        BSR MODE
        LDA <VAL+1
        LBRA OUTB
GE5     LEAX 1,X         ; EXTENDED
        LBSR EXPR
GE6     LDB #3
        BSR MODE
        LDD <VAL
        LBRA OUTD

; OPCODE FOR MODE B: 1 DIRECT, 2 INDEXED, 3 EXTENDED
MODE    LDA <KIND
        CMPA #5
        BNE MD1
        LEAY MODES,PCR
        LDA B,Y
        BRA MD2
MD1     LDA #16
        MUL
        TFR B,A
MD2     ADDA <OPCODE
        LBRA OUTOP
MODES   FCB 0,0,$60,$70

; ZERO FLAG: THE OPERAND IS INDEXED
ISIDX   PSHS X
        LDA ,X
        CMPA #'[
        BEQ IS9
IS1     LDA ,X+
        CMPA #',
        BEQ IS9
        CMPA #'!
        BHS IS1
        ANDCC #$FB
IS9     PULS X,PC

LEA     BSR ISIDX
        LBNE BADOP
        LDA <OPCODE
        LBSR OUTOP

; INDEXED OPERAND; THE OPCODE IS WRITTEN ALREADY
INDEX   CLR <INDIR
        LDA ,X
        CMPA #'[
        BNE IN1
        LEAX 1,X
        LDA #$10
        STA <INDIR
IN1     LDA ,X
        CMPA #',
        LBEQ IN20
        LDB 1,X
        CMPB #',
        BNE IN5
        ANDA #$DF        ; A,R  B,R  D,R
        LDB #$86
        CMPA #'A
        BEQ IN4
        DECB
        CMPA #'B
        BEQ IN4
        LDB #$8B
        CMPA #'D
        BNE IN5
IN4     STB <POST
        LEAX 2,X
        LBSR XREG
        ORA <POST
IN9     ORA <INDIR
        LBSR OUTB
CLOSEB  TST <INDIR       ; CLOSING BRACKET
        BEQ CB1
        LDA ,X+
        CMPA #93
        LBNE BADOP
CB1     RTS
IN5     LBSR EXPR
        LDA ,X
        CMPA #',
        BEQ IN6
        TST <INDIR       ; [ADDRESS]
        LBEQ BADOP
        LDA #$9F
IN10    LBSR OUTB
        LDD <VAL
        LBSR OUTD
        BRA CLOSEB
IN6     LEAX 1,X
        LDA ,X
        ANDA #$DF
        CMPA #'P
        BEQ IN15
        LBSR XREG
        STA <POST
        TST <CONST
        BEQ IN8
        LDD <VAL
        TST <INDIR
        BNE IN7
        CMPD #15         ; 5 BITS
        BGT IN7
        CMPD #-16
        BLT IN7
        TFR B,A
        ANDA #31
        ORA <POST
        BRA IN9
IN7     CMPD #127        ; 8 BITS
        BGT IN8
        CMPD #-128
        BLT IN8
        LDA #$88
IN11    ORA <POST
        ORA <INDIR
        LBSR OUTB
        LDA <VAL+1
        LBSR OUTB
        BRA CLOSEB
IN8     LDA #$89         ; 16 BITS
        ORA <POST
        ORA <INDIR
        BRA IN10
IN15    LEAX 1,X         ; N,PCR OR N,PC
        LDA ,X+
        ANDA #$DF
        CMPA #'C
        LBNE BADOP
        LDA ,X
        ANDA #$DF
        CMPA #'R
        BNE IN16
        LEAX 1,X
IN16    CLR <POST
        TST <LITERAL
        BEQ IN17
        LDD <VAL
        SUBD <PC
        SUBD #2
        CMPD #127
        BGT IN17
        CMPD #-128
        BLT IN17
        STD <VAL
        LDA #$8C
        BRA IN11
IN17    LDD <VAL
        SUBD <PC
        SUBD #3
        STD <VAL
        LDA #$8D
        ORA <INDIR
        LBRA IN10
IN20    LEAX 1,X         ; ,R ,R+ ,R++ ,-R ,--R
        LDB #$84
        LDA ,X
        CMPA #'-
        BNE IN21
        LDB #$82
        LEAX 1,X
        LDA ,X
        CMPA #'-
        BNE IN21
        INCB
        LEAX 1,X
IN21    STB <POST
        BSR XREG
        LDB ,X
        CMPB #'+
        BNE IN22
        LDB <POST
        CMPB #$84
        LBNE BADOP
        LEAX 1,X
        LDB #$80
        STB <POST
        LDB ,X
        CMPB #'+
        BNE IN22
        LEAX 1,X
        INC <POST
IN22    ORA <POST
        TST <INDIR
        LBEQ IN9
        BITA #4          ; NOT WITH A SINGLE + OR -
        LBNE IN9
        BITA #1
        LBEQ BADOP
        LBRA IN9

; X Y U S > A=0 $20 $40 $60
XREG    LDB ,X+
        ANDB #$DF
        CLRA
        CMPB #'X
        BEQ XR1
        LDA #$20
        CMPB #'Y
        BEQ XR1
        LDA #$40
        CMPB #'U
        BEQ XR1
        LDA #$60
        CMPB #'S
        LBNE BADOP
XR1     RTS

; PSHS A,B,X ...
STACKS  LDA <OPCODE
        LBSR OUTOP
        CLR <POST
ST1     BSR REGIST
        LDA 2,Y
        ORA <POST
        STA <POST
        LDA ,X
        CMPA #',
        BNE ST2
        LEAX 1,X
        BRA ST1
ST2     LDA <POST
        LBRA OUTB

; TFR, EXG
REGS    LDA <OPCODE
        LBSR OUTOP
        BSR REGIST
        LDA 3,Y
        ASLA
        ASLA
        ASLA
        ASLA
        STA <POST
        LDA ,X+
        CMPA #',
        LBNE BADOP
        BSR REGIST
        LDA 3,Y
        ORA <POST
        LBRA OUTB

; REGISTER NAME AT X > Y=ENTRY IN REGTAB
REGIST  LBSR TOKEN
        LEAY REGTAB,PCR
RG1     LDD ,Y
        TSTA
        LBEQ BADOP
        CMPD <TOK
        BEQ RG2
        LEAY 4,Y
        BRA RG1
RG2     RTS

SHORT   LDA <OPCODE
        LBSR OUTOP
        LBSR EXPR
        LDD <VAL
        SUBD <PC
        SUBD #1
        STD <VAL
        LDB <PASS
        CMPB #2
        BNE SH1
        LDD <VAL
        CMPD #127
        LBGT TOOFAR
        CMPD #-128
        LBLT TOOFAR
SH1     LDA <VAL+1
        LBRA OUTB

LONG    LDA <OPCODE
        LBSR OUTOP
        LBSR EXPR
        LDD <VAL
        SUBD <PC
        SUBD #2
        LBRA OUTD

; ---- DIRECTIVES ----
DIRECT  LEAY DJUMPS,PCR
        LDB <OPCODE
        ASLB
        LDD B,Y
        JMP D,Y
DJUMPS  FDB ORG-DJUMPS,EQU-DJUMPS
        FDB SET-DJUMPS,FCB-DJUMPS
        FDB FCC-DJUMPS,FDB-DJUMPS
        FDB RMB-DJUMPS,END-DJUMPS
        FDB INCL-DJUMPS

ORG     LBSR EXPR
        STD <PC
        RTS

EQU     TST <DOUBLE
        LBNE DUPLIC
        CLRB
        BRA SET1
SET     LDB #$80
SET1    PSHS B
        LDY <LABEL
        LBEQ BADOP
        PSHS Y
        LBSR EXPR
        PULS Y
        STD S_VAL,Y
        PULS B
        ORB <PASS
        STB S_KIND,Y
        RTS

FCB     LBSR EXPR
        LBSR BYTE
        TFR B,A
        LBSR OUTB
        BSR COMMA
        BEQ FCB
        RTS

FDB     LBSR EXPR
        LBSR OUTD
        BSR COMMA
        BEQ FDB
        RTS

COMMA   LDA ,X
        CMPA #',
        BNE CM1
        LEAX 1,X
        CLRA
CM1     RTS

FCC     LDA ,X+
        LBEQ BADOP
        STA <QUOTE
FC1     LDA ,X+
        LBEQ BADOP
        CMPA <QUOTE
        BEQ FC2
        LBSR OUTB
        BRA FC1
FC2     BSR COMMA
        BEQ FCB
        RTS

RMB     LBSR EXPR
        LDY <VAL
RM1     BEQ RM2
        CLRA
        LBSR OUTB
        LEAY -1,Y
        BRA RM1
RM2     RTS

END     INC <ENDED
        RTS

INCL    TST <OUTER       ; ONE LEVEL DEEP
        LBNE BADOP
        LDY <BASE
        LEAY FNAME3,Y
        PSHS Y
        LBSR COPYNM
        LEAX SFX1,PCR
        LBSR APPEND
        PULS X
        CLRA
        JSR OPEN
        LBCS SYSERR
        LDB <SRC
        STB <OUTER
        STA <SRC
        LDD <LINE
        STD <OLINE
        LDD <SPTR
        STD <OPTR
        LDD <SEND
        STD <OEND
        LDD #0
        STD <LINE
        STD <SPTR
        STD <SEND
        LDX <BASE        ; THIS LINE IS DONE
        LEAX LINBUF,X
        CLR ,X
        RTS

        INCLUDE OPTAB
PEND
