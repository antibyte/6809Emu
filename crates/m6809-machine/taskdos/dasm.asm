; DASM NAME        - NAME.CMD AS SOURCE TEXT
; DASM NAME >X.ASM - INTO A FILE, ASM MAKES THE
;                    SAME PROGRAM FROM IT
; DASM NAME /L     - WITH ADDRESSES AND BYTES
; DASM $ADR [$LEN] - MEMORY, ALWAYS LIKE /L
;
; IN A PROGRAM IT FOLLOWS ALL BRANCHES FROM THE
; START. WHAT NOBODY REACHES IS SHOWN AS DATA.

        ORG 0
        FCC "TX"
        FDB PEND,START,$0600

HANDLE  EQU 0
FILE    EQU 1            ; 0 = MEMORY
LIST    EQU 2
CODE    EQU 3            ; THE BYTES
SIZE    EQU 5
ORIGIN  EQU 7            ; ADDRESS OF THE FIRST BYTE
MARKS   EQU 9            ; ONE FLAG BYTE EACH
PC      EQU 11           ; OFFSET
NEXT    EQU 13           ; OFFSET BEHIND THE INSTRUCTION
KIND    EQU 15
OPCODE  EQU 16
PREFIX  EQU 17
ENTRY   EQU 18           ; NAME IN OPTAB, 0 = NO INSTRUCTION
TARGET  EQU 20           ; ADDRESS IN THE OPERAND
REFER   EQU 22           ; 1 DATA, 2 CODE AT TARGET
OUTP    EQU 23           ; IN THE TEXT LINE
CHANGED EQU 25
STOP    EQU 26           ; NOTHING FOLLOWS (RTS, JMP ...)
POST    EQU 27
NAMES   EQU 28
BASE    EQU 30
TEMP    EQU 32
BAD     EQU 34
DIGITS  EQU 35
LINE    EQU $40          ; TEXT, UP TO 100 CHARACTERS
FNAME   EQU $C0

; MARKS
M_CODE  EQU 1            ; AN INSTRUCTION STARTS HERE
M_IN    EQU 2            ; INSIDE AN INSTRUCTION
M_LAB   EQU 4            ; SOMEBODY REFERS TO IT
M_WORD  EQU 8            ; START OF THE HEADER WORDS

START   STU <BASE
        PSHS X
        JSR SYSTAB
        LDD 2,X
        STD <NAMES
        PULS X
        LDA ,X
        LBEQ USAGE
        CMPA #'$
        BNE FROMF

; ---- MEMORY ----
        LBSR HEXNUM
        STD <CODE
        STD <ORIGIN
        LDD #$20
        STD <SIZE
A1      LDA ,X+
        BEQ A2
        CMPA #'$
        BNE A1
        LEAX -1,X
        LBSR HEXNUM
        STD <SIZE
A2      INC <LIST
        LDA #1
        JSR MORE
        LDD #0
        STD <PC
A3      LDD <PC
        CMPD <SIZE
        BHS A4
        LBSR DECODE
        LBSR SHOW
        LDD <NEXT
        STD <PC
        BRA A3
A4      RTS

; ---- FILE ----
FROMF   INC <FILE
        LEAY FNAME,U
        LDB #20
B1      LDA ,X+
        CMPA #'!
        BLO B2
        CMPA #'.
        BEQ B2
        STA ,Y+
        DECB
        BNE B1
B2      LEAX -1,X
        PSHS X
        LEAX SFX,PCR
B3      LDA ,X+
        STA ,Y+
        BNE B3
        PULS X
B4      LDA ,X+
        BEQ B5
        CMPA #'/
        BNE B4
        INC <LIST
B5      LEAX FNAME,U
        CLRA
        JSR OPEN
        BCS ERROR
        STA <HANDLE
        LDD #$4000       ; ONE BLOCK FOR BYTES AND MARKS
        JSR ALLOC
        BCS ERROR
        STX <CODE
        LDY #$1FFF
        LDB <HANDLE
        JSR FREAD
        BCS ERROR
        STY <SIZE
        LDA <HANDLE
        JSR CLOSE
        LDX <CODE
        LEAX $2000,X
        STX <MARKS
        LDY #$2000
B6      CLR ,X+
        LEAY -1,Y
        BNE B6
        LDX <CODE
        LDD ,X
        CMPD #$5458      ; TX
        BNE NOPROG
        LDD <SIZE
        CMPD #8
        BLO NOPROG
        LDD 2,X          ; LENGTH AS IN THE HEADER?
        CMPD <SIZE
        BNE NOPROG
        LDY <MARKS       ; THE HEADER: TEXT AND 3 WORDS
        LDA #M_WORD
        STA 2,Y
        LDD 4,X          ; START ADDRESS
        LDY #2
        LBSR MARK
        LDD 2,X          ; END OF THE PROGRAM
        LDY #1
        LBSR MARK
        BRA TRACE
ERROR   JSR PERROR
        LDB #1
        JMP EXIT
NOPROG  LEAX M_NOPR,PCR
        BRA MSG
USAGE   LEAX M_USE,PCR
MSG     JSR PUTS
        LDB #1
        JMP EXIT
SFX     FCC ".CMD",0
M_NOPR  FCC "NOT A PROGRAM",13,0
M_USE   FCC "DASM NAME [/L] OR $ADR [$LEN]",13,0

; FOLLOW THE PROGRAM UNTIL NOTHING NEW TURNS UP.
; FLAG 2 OF MARK LEAVES $80: TO BE DECODED.
TRACE   CLR <CHANGED
        LDD #0
C1      STD <PC
        CMPD <SIZE
        BHS C4
        LDX <MARKS
        LEAX D,X
        LDA ,X
        BPL C3
        ANDA #$7F
        STA ,X
        BITA #M_CODE+M_IN
        BNE C3
        INC <CHANGED
C2      LBSR DECODE
        LDD <ENTRY
        BEQ C3           ; NO INSTRUCTION: STAYS DATA
        LBSR CLAIM
        BCS C3
        TST <REFER
        BEQ C5
        LDY #0
        LDB <REFER
        LEAY B,Y
        LDD <TARGET
        LBSR MARK
C5      TST <STOP
        BNE C3
        LDD <NEXT        ; AND THE INSTRUCTION BEHIND IT
        CMPD <SIZE
        BHS C3
        STD <PC
        LDX <MARKS
        LDA D,X
        BITA #M_CODE+M_IN+M_WORD
        BEQ C2
C3      LDD <PC
        ADDD #1
        BRA C1
C4      TST <CHANGED
        BNE TRACE

; ---- PRINT THE PROGRAM ----
        TST <LIST
        BEQ E0
        LDA #1
        JSR MORE
E0      LEAX T_ORG,PCR
        TST <LIST
        BNE E1
        JSR PUTS
E1      LDD #0
E2      STD <PC
        CMPD <SIZE
        BHS E9
        LDX <MARKS
        LDA D,X
        BITA #M_CODE
        BNE E3
        LBSR DATA
        BRA E4
E3      LBSR DECODE
        LBSR SHOW
E4      BSR INNER
        LDD <NEXT
        BRA E2
E9      LDX <MARKS       ; A LABEL AT THE VERY END
        LDD <SIZE
        LDA D,X
        BITA #M_LAB
        BEQ E8
        LBSR BEGIN
        LDD <SIZE
        LBSR PLABEL
        LBSR FLUSHL
E8      RTS
T_ORG   FCC "        ORG 0",13,0

; LABELS INSIDE THE INSTRUCTION BECOME EQU
INNER   TST <LIST
        BNE I9
        LDD <PC
I1      ADDD #1
        CMPD <NEXT
        BHS I9
        STD <TEMP
        LDX <MARKS
        LDA D,X
        BITA #M_LAB
        BEQ I2
        LBSR BEGIN
        LDD <TEMP
        LBSR PLABEL
        LEAX T_EQU,PCR
        LBSR PTEXT
        LDD <TEMP
        LBSR PWORD
        LBSR FLUSHL
I2      LDD <TEMP
        BRA I1
I9      RTS
T_EQU   FCC " EQU ",0

; REFERENCE TO ADDRESS D; Y=1 DATA, 2 CODE
MARK    SUBD <ORIGIN
        CMPD <SIZE
        BHI K9
        LDX <MARKS
        LEAX D,X
        LDA ,X
        ORA #M_LAB
        CMPY #2
        BNE K1
        BITA #M_CODE+M_IN
        BNE K1
        ORA #$80
        INC <CHANGED
K1      STA ,X
K9      RTS

; THE BYTES PC TO NEXT ARE AN INSTRUCTION.
; CARRY: NO, SOME ARE TAKEN OR BEHIND THE END
CLAIM   LDD <NEXT
        CMPD <SIZE
        BHI L8
        SUBD <PC
        LDX <PC
        PSHS B
        LDD <MARKS
        LEAX D,X
        LDB ,S
        PSHS X
L1      LDA ,X+
        BITA #M_CODE+M_IN+M_WORD
        BNE L7
        DECB
        BNE L1
        PULS X
        PULS B
        LDA ,X
        ORA #M_CODE
L2      STA ,X+
        DECB
        BEQ L3
        LDA ,X
        ORA #M_IN
        BRA L2
L3      ANDCC #$FE
        RTS
L7      LEAS 3,S
L8      ORCC #1
        RTS

; ---- DATA ----
DATA    LDD <PC
        LBSR BEGIN
        LDX <MARKS
        LDD <PC
        LEAX D,X
        LDA ,X
        BITA #M_LAB
        BEQ F0
        LDD <PC
        LBSR PLABEL
F0      LDY <CODE
        LDD <PC
        LEAY D,Y
        LDA ,X
        BITA #M_WORD
        BNE F7
        LDB #20          ; TEXT OF AT LEAST 3 CHARACTERS?
        LBSR LIMIT
        STB <DIGITS
        CLRB
F1      LDA B,Y
        LBSR ISTEXT
        BCS F2
        INCB
        CMPB <DIGITS
        BLO F1
F2      CMPB #3
        BHS F9
        LDX <PC          ; THE TX AT THE START
        BNE F4
        CMPB #2
        BNE F4
F9      STB <DIGITS
        LEAX T_FCC,PCR
        LBSR PTEXT
F3      LDA ,Y+
        LBSR PCHAR
        DEC <DIGITS
        BNE F3
        LDA #34
        LBSR PCHAR
        BRA F6
F4      LDB #8           ; BYTES UP TO THE NEXT TEXT
        LBSR LIMIT
        STB <DIGITS
        LEAX T_FCB,PCR
        LBSR PTEXT
F5      LDA ,Y+
        LBSR PBYTE
        DEC <DIGITS
        BEQ F6
        LDA ,Y           ; 3 CHARACTERS AHEAD?
        LBSR ISTEXT
        BCS F8
        LDA 1,Y
        LBSR ISTEXT
        BCS F8
        LDA 2,Y
        LBSR ISTEXT
        BCC F6
F8      LDA #',
        LBSR PCHAR
        BRA F5
F6      TFR Y,D
        SUBD <CODE
        STD <NEXT
        LBRA FLUSHL
F7      LEAX T_FDB,PCR   ; SIZE, START, DATA
        LBSR PTEXT
        LDD ,Y++
        LBSR PADDR
        LDA #',
        LBSR PCHAR
        LDD ,Y++
        LBSR PADDR
        LDA #',
        LBSR PCHAR
        LDD ,Y++
        LBSR PWORD
        BRA F6
T_FCC   FCC " FCC ",34,0
T_FCB   FCC " FCB ",0
T_FDB   FCC " FDB ",0

; B BYTES FROM PC, FEWER UP TO THE NEXT MARK
LIMIT   PSHS B,X
        LDX <PC
        LDB #1
G1      LEAX 1,X
        CMPX <SIZE
        BHS G2
        PSHS B
        LDD <MARKS
        LDA D,X
        PULS B
        BNE G2
        INCB
        CMPB ,S
        BLO G1
G2      LEAS 1,S
        PULS X,PC

; CARRY: A CANNOT STAND IN A TEXT
ISTEXT  CMPA #34
        BEQ H1
        CMPA #32
        BLO H2
        CMPA #$5F
        BHS H1
        ANDCC #$FE
        RTS
H1      ORCC #1
H2      RTS

; ---- ONE INSTRUCTION AS TEXT ----
; THE LINE IS READY AFTER DECODE
SHOW    LDD <ENTRY
        BNE J1
        LBSR BEGIN       ; NO INSTRUCTION
        LBSR LABELP
        LEAX T_FCB,PCR
        LBSR PTEXT
        LDX <CODE
        LDD <PC
        LDA D,X
        LBSR PBYTE
        LDD <PC
        ADDD #1
        STD <NEXT
        BRA FLUSHL
J1      LBSR BUILD
FLUSHL  LDX <OUTP
        CLR ,X
        TST <LIST
        BEQ J3
        LDD <PC          ; ADDRESS AND BYTES
        ADDD <ORIGIN
        JSR PUTHEX
        TFR B,A
        JSR PUTHEX
        LDA #32
        JSR PUTC
        LDX <PC
        LDB #5
J2      CMPX <NEXT
        BHS J4
        PSHS B
        LDD <CODE
        LDA D,X
        PULS B
        JSR PUTHEX
        LEAX 1,X
        BRA J5
J4      LDA #32
        JSR PUTC
        JSR PUTC
J5      DECB
        BNE J2
J3      LDX <BASE
        LEAX LINE,X
        JSR PUTS
        JMP PUTNL

; START A LINE
BEGIN   PSHS X
        LDX <BASE
        LEAX LINE,X
        STX <OUTP
        PULS X,PC
; LABEL OF PC IF SOMEBODY REFERS TO IT
LABELP  TST <FILE
        BEQ N1
        LDX <MARKS
        LDD <PC
        LDA D,X
        BITA #M_LAB
        BEQ N1
        LDD <PC
        BRA PLABEL
N1      RTS
PLABEL  PSHS A
        LDA #'L
        BSR PCHAR
        PULS A
        BRA PHEX4
PWORD   PSHS A
        LDA #'$
        BSR PCHAR
        PULS A
PHEX4   BSR PHEX2
        EXG A,B
        BSR PHEX2
        EXG A,B
        RTS
PBYTE   PSHS A
        LDA #'$
        BSR PCHAR
        PULS A
PHEX2   PSHS A
        LSRA
        LSRA
        LSRA
        LSRA
        BSR PHEX1
        LDA ,S
        BSR PHEX1
        PULS A,PC
PHEX1   ANDA #15
        ADDA #$30
        CMPA #$3A
        BLO PCHAR
        ADDA #7
PCHAR   PSHS X
        LDX <OUTP
        STA ,X+
        STX <OUTP
        PULS X,PC
PTEXT   LDA ,X+
        BEQ N1
        BSR PCHAR
        BRA PTEXT

; ADDRESS D: LABEL, SYSTEM CALL OR NUMBER
PADDR   TST <FILE
        BEQ N3
        CMPD <SIZE
        BHI N3
        PSHS D,X
        LDX <MARKS
        LDA D,X
        BITA #M_LAB
        PULS D,X
        BNE PLABEL
N3      CMPD #$DB10
        BLO PWORD
        PSHS D,X,Y
        SUBD #$DB10
        LDY <NAMES
N4      TST ,Y
        BEQ N7
        CMPD #3
        BLO N5
        LEAY 6,Y
        SUBD #3
        BRA N4
N5      TSTB
        BNE N7
        LDB #6
N6      LDA ,Y+
        CMPA #32
        BEQ N8
        BSR PCHAR
        DECB
        BNE N6
N8      PULS D,X,Y,PC
N7      PULS D,X,Y
        LBRA PWORD

; ---- DECODER ----
; INSTRUCTION AT PC > ENTRY, KIND, NEXT, TARGET
DECODE  LDD #0
        STD <ENTRY
        STA <PREFIX
        STA <REFER
        STA <STOP
        STA <BAD
        LDX <CODE
        LDD <PC
        LEAX D,X
        LDA ,X+
        CMPA #$10
        BEQ O1
        CMPA #$11
        BNE O2
O1      STA <PREFIX
        LDA ,X+
O2      STA <OPCODE
        LEAY OPTAB,PCR
O3      LDB ,Y+          ; NEXT GROUP
        CMPB #$FF
        BEQ O9
        PSHS B
        LDA #0
        ASLB
        BCC O4
        LDA #$11
O4      ASLB
        BCC O5
        LDA #$10
O5      PULS B
        ANDB #15
        STB <KIND
        CMPB #11
        BEQ O9
        CMPA <PREFIX
        BEQ O7
O6      LDA ,Y           ; NOT THIS GROUP
        BEQ O8
        LEAY 6,Y
        BRA O6
O7      LDA ,Y
        BEQ O8
        BSR MATCH
        BEQ FOUND
        LEAY 6,Y
        BRA O7
O8      LEAY 1,Y
        BRA O3
O9      LDD <PC
        ADDD #1
        STD <NEXT
        RTS

; ZERO: OPCODE BELONGS TO THE ENTRY Y
MATCH   LDA <OPCODE
        LDB <KIND
        CMPB #2
        BLO Q3
        CMPB #4
        BLO Q1
        BEQ Q2
        CMPB #5
        BNE Q3
        CMPA #$10        ; 0- 6- 7-
        BLO Q3
        SUBA #$60
        BLO Q4
        CMPA #$20
        BHS Q4
        ANDA #15
        BRA Q3
Q2      BITA #$30        ; STORES HAVE NO IMMEDIATE
        BEQ Q4
Q1      ANDA #$CF
Q3      CMPA 5,Y
        RTS
Q4      ANDCC #$FB
        RTS

FOUND   STY <ENTRY
        LDB <KIND
        ASLB
        LEAY OPERS,PCR
        LDD B,Y
        JSR D,Y          ; X BEHIND THE OPERAND
        TFR X,D
        SUBD <CODE
        STD <NEXT
        TST <BAD
        BEQ R1
        LDD #0
        STD <ENTRY
R1      RTS
OPERS   FDB V_INH-OPERS,V_BYTE-OPERS
        FDB V_MEM-OPERS,V_MEM-OPERS
        FDB V_MEM-OPERS,V_MEM-OPERS
        FDB V_IDX-OPERS,V_STK-OPERS
        FDB V_REG-OPERS,V_BRA-OPERS
        FDB V_LBR-OPERS

V_INH   LDA <OPCODE      ; RTS AND RTI END A PATH
        CMPA #$39
        BEQ R2
        CMPA #$3B
        BNE R1
R2      INC <STOP
        RTS
V_BYTE  LEAX 1,X
        RTS
V_REG   LDA ,X           ; BOTH REGISTERS MUST EXIST
        LBSR REGNUM
        BNE BADR
        LDA ,X+
        LSRA
        LSRA
        LSRA
        LSRA
        LBSR REGNUM
        BEQ R1
BADR    INC <BAD
        RTS
V_STK   LDA ,X+          ; PULS PC ENDS A PATH
        BEQ BADR
        BPL R1
        LDB <OPCODE
        ANDB #1
        BNE R2
        RTS

V_BRA   LDB ,X+
        SEX
        BRA V_REL
V_LBR   LDD ,X++
V_REL   PSHS X
        ADDD ,S++
        SUBD <CODE
        ADDD <ORIGIN
        STD <TARGET
        LDA #2
        STA <REFER
        LDA <OPCODE
        LDB <KIND
        CMPB #10
        BEQ V_L1
        CMPA #$20        ; BRA
        BEQ R2
        RTS
V_L1    CMPA #$16        ; LBRA
        BEQ R2
        RTS

V_MEM   LBSR MODE
        BEQ V_IMM
        DECB
        BEQ V_DIR
        DECB
        BEQ V_IDX
        LDD ,X++         ; EXTENDED
        STD <TARGET
        CMPD #$DB10      ; EXIT DOES NOT RETURN
        BNE V_ST
        INC <STOP
        RTS
V_DIR   LEAX 1,X         ; DIRECT
        BRA V_ST
V_IMM   LEAX 1,X
        LDB <KIND
        CMPB #3
        BNE R9
        LEAX 1,X
R9      RTS

; JMP ENDS A PATH
V_ST    LDA <OPCODE
        LDB <KIND
        CMPB #5
        BNE R9
        CMPA #$7E
        LBEQ R2
        CMPA #$6E
        LBEQ R2
        CMPA #$0E
        LBEQ R2
        RTS

V_IDX   BSR V_ST
        LDA ,X+
        BPL R9           ; 5 BITS
        TFR A,B
        ANDB #$1F
        CMPB #$1F
        BEQ V_I6
        ANDB #15
        BITA #$10        ; INDIRECT?
        BEQ V_I1
        TSTB             ; NOT WITH ,R+ AND ,-R
        BEQ BADJ
        CMPB #2
        BEQ BADJ
V_I1    CMPB #7
        BEQ BADJ
        CMPB #10
        BEQ BADJ
        CMPB #14
        BHS BADJ
        CMPB #8
        BEQ V_I8
        CMPB #9
        BEQ V_I16
        CMPB #12
        BEQ V_P8
        CMPB #13
        BEQ V_P16
        RTS
BADJ    INC <BAD
        RTS
V_I6    CMPA #$9F        ; [ADDRESS]
        BNE BADJ
V_I16   LEAX 2,X
        RTS
V_I8    LDB ,X+          ; ASM TAKES 5 BITS IF THEY DO
        BITA #$10
        BNE R9
        CMPB #15
        BGT R9
        CMPB #-16
        BLT R9
        BRA BADJ
V_P8    BITA #$60
        BNE BADJ
        LDB ,X+
        SEX
        BRA V_P
V_P16   BITA #$60
        BNE BADJ
        LDD ,X++
V_P     PSHS X
        ADDD ,S++
        SUBD <CODE
        ADDD <ORIGIN
        STD <TARGET
        LDA #1           ; DATA, BUT JSR AND JMP: CODE
        STA <REFER
        LDA <OPCODE
        CMPA #$AD
        BEQ V_P1
        CMPA #$6E
        LBNE R9
V_P1    INC <REFER
        RTS

; B AND ZERO FLAG: 0 IMMEDIATE 1 DIRECT 2 INDEXED 3 EXTENDED
MODE    LDB <OPCODE
        LDA <KIND
        CMPA #5
        BNE W1
        LSRB
        LSRB
        LSRB
        LSRB
        BEQ W2
        SUBB #4
        RTS
W2      INCB
        RTS
W1      LSRB
        LSRB
        LSRB
        LSRB
        ANDB #3
        RTS

; ZERO: THE LOW HALF, OR THE HIGH ONE, OF A IS A REGISTER
REGNUM  ANDA #15
        CMPA #12
        BHS W4
        CMPA #6
        BLO W3
        CMPA #8
        BLO W4
W3      ORCC #4
        RTS
W4      ANDCC #$FB
        RTS

; ---- TEXT OF AN INSTRUCTION ----
BUILD   LBSR BEGIN
        LBSR LABELP
        LDA #32
        LBSR PCHAR
        LDY <ENTRY
        LDB #5
X1      LDA ,Y+
        CMPA #32
        BEQ X2
        LBSR PCHAR
        DECB
        BNE X1
X2      LDA <KIND
        BEQ X9
        LDA #32
        LBSR PCHAR
        LDY <CODE        ; Y = OPERAND
        LDD <PC
        LEAY D,Y
        LEAY 1,Y
        TST <PREFIX
        BEQ X3
        LEAY 1,Y
X3      LDB <KIND
        ASLB
        LEAX TEXTS,PCR
        LDD B,X
        JMP D,X
X9      RTS
TEXTS   FDB X9-TEXTS,Y_BYTE-TEXTS
        FDB Y_MEM-TEXTS,Y_MEM-TEXTS
        FDB Y_MEM-TEXTS,Y_MEM-TEXTS
        FDB Y_IDX-TEXTS,Y_STK-TEXTS
        FDB Y_REG-TEXTS,Y_REL-TEXTS
        FDB Y_REL-TEXTS

Y_REL   LDD <TARGET
        LBRA PADDR
Y_BYTE  LDA #'#
        LBSR PCHAR
        LDA ,Y
        LBRA PBYTE
Y_MEM   LBSR MODE
        BEQ Y_IMM
        DECB
        BEQ Y_DIR
        DECB
        LBEQ Y_IDX
        LDA ,Y           ; ELSE ASM WOULD MAKE IT DIRECT
        BNE Y_M3
        LDA #'>
        LBSR PCHAR
Y_M3    LDD ,Y
        LBRA PADDR
Y_IMM   LDB <KIND
        CMPB #2
        BEQ Y_BYTE
        LDA #'#
        LBSR PCHAR
        LDD ,Y
        LBRA PWORD
Y_DIR   LDA #'<
        LBSR PCHAR
        LDA ,Y
        LBRA PBYTE

; REGISTERS OF PSHS AND PULS
Y_STK   LDA ,Y
        STA <POST
        LEAX STKREG,PCR
Y_S1    LSR <POST
        BCC Y_S3
        LDA ,X
        CMPA #'U
        BNE Y_S2
        LDB <OPCODE      ; PSHU AND PULU TAKE S
        CMPB #$36
        BLO Y_S2
        LDA #'S
Y_S2    LBSR PCHAR
        LDA 1,X
        CMPA #32
        BEQ Y_S4
        LBSR PCHAR
Y_S4    TST <POST
        BEQ Y_S9
        LDA #',
        LBSR PCHAR
Y_S3    LEAX 2,X
        TST <POST
        BNE Y_S1
Y_S9    RTS
STKREG  FCC "CCA B DPX Y U PC"

Y_REG   LDA ,Y
        LSRA
        LSRA
        LSRA
        LSRA
        BSR PREG
        LDA #',
        LBSR PCHAR
        LDA ,Y
        ANDA #15
PREG    LEAX TFRREG,PCR
        ASLA
        LEAX A,X
        LDA ,X
        LBSR PCHAR
        LDA 1,X
        CMPA #32
        BEQ Y_S9
        LBRA PCHAR
TFRREG  FCC "D X Y U S PC    A B CCDP"

; INDEXED
Y_IDX   LDA ,Y+
        STA <POST
        BMI Y_I1
        TFR A,B          ; 5 BITS, SIGNED
        ANDB #31
        CMPB #16
        BLO Y_I0
        SUBB #32
Y_I0    LBSR PSIGN
        BRA Y_R
Y_I1    BITA #$10
        BEQ Y_I2
        LDA #'[
        LBSR PCHAR
Y_I2    LDB <POST
        ANDB #15
        ASLB
        LEAX IDXT,PCR
        LDD B,X
        JSR D,X
        LDA <POST
        BITA #$10
        BEQ Y_S9
        LDA #93
        LBRA PCHAR
IDXT    FDB Y_P1-IDXT,Y_P2-IDXT,Y_M1-IDXT
        FDB Y_M2-IDXT,Y_R-IDXT,Y_B-IDXT
        FDB Y_A-IDXT,Y_R-IDXT,Y_8-IDXT
        FDB Y_16-IDXT,Y_R-IDXT,Y_D-IDXT
        FDB Y_PC-IDXT,Y_PC-IDXT,Y_R-IDXT
        FDB Y_EXT-IDXT
Y_P2    BSR Y_P1
        BRA Y_PL
Y_P1    BSR Y_R
Y_PL    LDA #'+
        LBRA PCHAR
Y_M1    BSR Y_CO
        BRA Y_MI
Y_M2    BSR Y_CO
        LDA #'-
        LBSR PCHAR
Y_MI    LDA #'-
        LBSR PCHAR
        BRA Y_RN
Y_A     LDA #'A
        BRA Y_ACC
Y_B     LDA #'B
        BRA Y_ACC
Y_D     LDA #'D
Y_ACC   LBSR PCHAR
Y_R     BSR Y_CO
Y_RN    LDA <POST
        ANDA #$60
        LSRA
        LSRA
        LSRA
        LSRA
        LSRA
        LEAX XREGS,PCR
        LDA A,X
        LBRA PCHAR
Y_CO    LDA #',
        LBRA PCHAR
Y_8     LDB ,Y
        BSR PSIGN
        BRA Y_R
Y_16    LDD ,Y
        BSR LONGN
        BRA Y_R
; A PLAIN NUMBER IN A 16 BIT OFFSET COULD BECOME
; 8 BITS, *-$1234 DOES NOT
LONGN   TST <LIST
        LBNE PWORD
        PSHS D
        LDA #'*
        LBSR PCHAR
        LDA #'-
        LBSR PCHAR
        LDD <PC
        SUBD ,S++
        LBRA PWORD
Y_PC    LDA <POST
        ANDA #15
        CMPA #12
        BNE Y_PC2
        LDD <TARGET      ; 8 BITS: ONLY WITH A NUMBER
        LBSR PWORD
        BRA Y_PC1
Y_PC2   LDD <TARGET
        TST <FILE
        BEQ Y_PC3
        CMPD <SIZE
        BHI Y_PC3
        LBSR PLABEL
        BRA Y_PC1
Y_PC3   BSR LONGN
Y_PC1   LEAX T_PCR,PCR
        LBRA PTEXT
Y_EXT   LDD ,Y
        LBRA PADDR
XREGS   FCC "XYUS"
T_PCR   FCC ",PCR",0

; SIGNED BYTE B
PSIGN   TSTB
        BPL PS1
        LDA #'-
        LBSR PCHAR
        NEGB
PS1     TFR B,A
        LBRA PBYTE

; $HEX AT X > D
HEXNUM  LDD #0
        PSHS D
        LEAX 1,X
Z1      LDA ,X
        SUBA #$30
        CMPA #9
        BLS Z2
        SUBA #7
        CMPA #10
        BLO Z3
        CMPA #15
        BHI Z3
Z2      LEAX 1,X
        PSHS A
        LDD 1,S
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        ORB ,S+
        STD ,S
        BRA Z1
Z3      PULS D,PC

        INCLUDE OPTAB
PEND
