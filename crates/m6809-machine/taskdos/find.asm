; FIND TEXT FILES - SHOWS ALL LINES WITH
; THIS TEXT. FIND "TWO WORDS" *.TXT
; WITHOUT FILES ALL TEXTS ARE SEARCHED.

        ORG 0
        FCC "TX"
        FDB PEND,START,$0500

; FFIRST AND FNEXT USE 0-19 AND PAGE 1
BASE    EQU 20
HANDLE  EQU 22
LINENO  EQU 23
BUF     EQU 25           ; 4K FOR READING
BPTR    EQU 27
BEND    EQU 29
LPTR    EQU 31
LINES   EQU 33           ; RESULTS
FILES   EQU 35
SHOWN   EQU 37           ; NAME OF THE FILE IS PRINTED
FIRST   EQU 38
NAME    EQU $30          ; "N:NAME.TYP"
TEXT    EQU $40
LINE    EQU $0200        ; ONE LINE, UP TO 250 CHARACTERS
BUFSZ   EQU 4096

START   STU <BASE
        LEAY TEXT,U
        LDA ,X
        LBEQ USAGE
        CMPA #34         ; TEXT IN QUOTES
        BNE A2
        LEAX 1,X
A1      LDA ,X+
        BEQ A3
        CMPA #34
        BEQ A4
        LBSR ADDC
        BRA A1
A2      LDA ,X+
        CMPA #33
        BLO A3
        LBSR ADDC
        BRA A2
A3      LEAX -1,X
A4      CLR ,Y
        LDA TEXT,U
        LBEQ USAGE
        STA <FIRST
A5      LDA ,X+          ; THE FILES
        CMPA #32
        BEQ A5
        LEAX -1,X
        JSR FFIRST
        LBCS FAIL
        LDD #BUFSZ
        JSR ALLOC
        LBCS FAIL
        STX <BUF
        LDA #1
        JSR MORE

NEXTF   JSR FNEXT
        BCC B1
        TSTB             ; 0: THAT WERE ALL
        LBNE FAIL
        LDD <LINES
        JSR PUTDEC
        LEAX M_LINES,PCR
        JSR PUTS
        LDD <FILES
        JSR PUTDEC
        LEAX M_FILES,PCR
        JSR PUTS
        RTS
B1      LDA 12,X         ; ONLY TEXTS
        BEQ NEXTF
        BSR MKNAME
        LEAX NAME,U
        CLRA
        JSR OPEN
        LBCS FAIL
        STA <HANDLE
        LDD #0
        STD <LINENO
        STD <BPTR
        STD <BEND
        CLR <SHOWN
B2      LBSR GETLN
        BCS B3
        LBSR SEARCH
        BNE B2
        LBSR RESULT
        BRA B2
B3      LDA <HANDLE
        JSR CLOSE
        BRA NEXTF

; CHARACTER A TO THE TEXT AS A CAPITAL
ADDC    PSHS D
        TFR Y,D
        CMPB #TEXT+40
        BHS C1
        LDA ,S
        BSR CAPITAL
        STA ,Y+
C1      PULS D,PC
CAPITAL CMPA #97
        BLO C2
        CMPA #122
        BHI C2
        SUBA #32
C2      RTS

; NAME OF THE DIRECTORY ENTRY X
MKNAME  LDU <BASE
        LEAY NAME,U
        LDA <0
        ADDA #'0
        LDB #':
        STD ,Y++
        LDB #8
        BSR D1
        LDA #'.
        STA ,Y+
        LDB #3
        BSR D1
        CLR ,Y
        RTS
D1      LDA ,X+
        CMPA #32
        BEQ D2
        STA ,Y+
D2      DECB
        BNE D1
        RTS

; NEXT LINE OF THE FILE TO LINE; CARRY: NO MORE
GETLN   LDY <BASE
        LEAY LINE,Y
        CLRB             ; ITS LENGTH
        LDX <LINENO
        LEAX 1,X
        STX <LINENO
        LDX <BPTR
E1      CMPX <BEND
        BNE E3
        PSHS B,Y         ; READ MORE
        LDX <BUF
        LDY #BUFSZ
        LDB <HANDLE
        JSR FREAD
        BCS E5
        TFR Y,D
        LEAY D,X
        STY <BEND
        PULS B,Y
E3      LDA ,X+
        CMPA #13
        BEQ E4
        CMPB #250
        BHS E1
        STA B,Y
        INCB
        BPL E1
        LEAY 128,Y       ; B,Y IS SIGNED
        SUBB #128
        BRA E1
E4      STX <BPTR
        CLR B,Y
        ANDCC #$FE
        RTS
E5      TFR B,A          ; END OF THE FILE
        PULS B,Y
        CMPA #1
        BEQ E6
        TFR A,B
        LBRA FAIL
E6      CLR B,Y
        LDX <BASE        ; A LAST LINE WITHOUT RETURN?
        LEAX LINE,X
        STX <LPTR
        LDX <BUF
        STX <BPTR
        STX <BEND
        LEAY B,Y
        CMPY <LPTR
        BEQ E7
        ANDCC #$FE
        RTS
E7      ORCC #1
        RTS

; ZERO FLAG: THE TEXT IS IN THE LINE
SEARCH  LDX <BASE
        LEAX LINE,X
F1      LDA ,X+
        BEQ F5
        LBSR CAPITAL
        CMPA <FIRST
        BNE F1
        PSHS X
        LDY <BASE
        LEAY TEXT+1,Y
F2      LDB ,Y+
        BEQ F4
        LDA ,X+
        LBSR CAPITAL
        PSHS B
        CMPA ,S+
        BEQ F2
        PULS X
        BRA F1
F4      PULS X
        CLRA
        RTS
F5      LDA #1
        RTS

RESULT  TST <SHOWN
        BNE G1
        INC <SHOWN
        LDX <FILES
        LEAX 1,X
        STX <FILES
        LDX <BASE
        LEAX NAME,X
        JSR PUTS
        JSR PUTNL
G1      LDX <LINES
        LEAX 1,X
        STX <LINES
        LDD <LINENO
        JSR PUTDEC
        LDA #32
        JSR PUTC
        LDX <BASE
        LEAX LINE,X
        JSR PUTS
        JMP PUTNL

USAGE   LEAX M_USAGE,PCR
        JSR PUTS
        BRA FAIL1
FAIL    JSR PERROR
FAIL1   LDB #1
        JMP EXIT

M_USAGE FCC "FIND TEXT [FILES]",13,0
M_LINES FCC " LINES IN ",0
M_FILES FCC " FILES",13,0
PEND    EQU *
