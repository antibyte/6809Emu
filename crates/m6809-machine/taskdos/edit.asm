; EDIT NAME - TEXT EDITOR (TYPE .ASM IF NONE)
; ARROWS MOVE, SHIFT+LEFT ERASES,
; CLEAR+/ SHOWS ALL COMMANDS.
;
; THE TEXT HAS A GAP AT THE CURSOR:
; BUF ... GAP  (FREE)  GAPE ... BEND

        ORG 0
        FCC "TX"
        FDB PEND,START,$0800

BASE    EQU 0
BUF     EQU 2
GAP     EQU 4
GAPE    EQU 6
BEND    EQU 8
TOP     EQU 10           ; FIRST LINE ON THE SCREEN
LNO     EQU 12           ; LINE NUMBER OF THE CURSOR
COL     EQU 14
LEFTC   EQU 16           ; FIRST COLUMN ON THE SCREEN
ROW     EQU 18
WANT    EQU 19           ; COLUMN FOR UP AND DOWN
LAST    EQU 21           ; KEY BEFORE THIS ONE
MOD     EQU 22           ; TEXT NOT SAVED
SCR     EQU 23
HANDLE  EQU 25
CLIPN   EQU 26           ; BYTES IN CLIP
KEYC    EQU 28
LSTART  EQU 29           ; START OF THE CURSOR LINE
COUNT   EQU 31
MSG     EQU 32           ; SHOWN ONCE INSTEAD OF THE NAME
ELINE   EQU 34           ; LINE WHERE BASIC STOPPED
NAME    EQU $40
FTEXT   EQU $60          ; TEXT TO FIND
RUNL    EQU $80          ; COMMAND LINE FOR BASIC
CLIP    EQU $0100        ; LINES CUT
CLIPSZ  EQU $0400
ROWS    EQU 15
MORE2K  EQU $0800

START   STU <BASE
        LDA ,X
        LBEQ USAGE
        LEAY NAME,U
        LDB #20
A1      LDA ,X+
        CMPA #'!
        BLO A2
        STA ,Y+
        CMPA #'.
        BNE A3
        STA <COUNT
A3      DECB
        BNE A1
A2      CLR ,Y
        TST <COUNT
        BNE A5
        LEAX SFX,PCR
A4      LDA ,X+
        STA ,Y+
        BNE A4
A5      LDA #1           ; BREAK IS A KEY LIKE OTHERS
        JSR BREAK
        LDD #$7000       ; ALL MEMORY FIRST
A6      PSHS D
        JSR ALLOC
        PULS D
        BCC A7
        SUBD #MORE2K
        BNE A6
        LDB #10
        LBRA FATAL
A7      STX <BUF
        STX <GAP
        LEAX D,X
        STX <GAPE
        STX <BEND
        LEAX NAME,U
        CLRA
        JSR OPEN
        BCC A8
        CMPB #2
        LBNE FATAL
        LEAX M_NEW,PCR
        STX <MSG
        BRA A9
A8      STA <HANDLE
        LDD <GAPE
        SUBD <BUF
        TFR D,Y
        LDX <BUF
        LDB <HANDLE
        JSR FREAD
        BCC A10
        CMPB #1
        LBNE FATAL
        LDY #0
A10     TFR Y,D
        ADDD <BUF
        STD <GAP
        CMPD <GAPE
        LBHS TOOBIG
        LDA <HANDLE
        JSR CLOSE
A9      LDD <GAP         ; KEEP 2K MORE THAN THE TEXT NEEDS
        SUBD <BUF
        ADDD #MORE2K+$FF
        CLRB
        TFR D,Y
        ADDD <BUF
        CMPD <BEND
        BHS A11
        STD <BEND
        STD <GAPE
        LDX <BUF
        TFR Y,D
        JSR RESIZE
A11     LBSR GOTOP
        LDX <BUF
        STX <TOP

MAIN    JSR KEY          ; NO DISPLAY WHILE KEYS ARE WAITING
        TSTA
        BNE B1
        LBSR SHOW
        JSR GETC
B1      STA <KEYC
        LEAX KEYS,PCR
B2      LDB ,X
        BEQ B4
        CMPA ,X
        BEQ B3
        LEAX 3,X
        BRA B2
B3      LDD 1,X
        LEAX KEYS,PCR
        JSR D,X
        BRA B5
B4      CMPA #32
        BLO B5
        LBSR INSERT
B5      LDA <KEYC
        STA <LAST
        BRA MAIN

KEYS    FCB 8
        FDB LEFT-KEYS
        FCB 9
        FDB RIGHT-KEYS
        FCB 10
        FDB DOWN-KEYS
        FCB 11
        FDB UP-KEYS
        FCB 13
        FDB NEWLIN-KEYS
        FCB $15          ; SHIFT+LEFT
        FDB RUBOUT-KEYS
        FCB 1            ; CLEAR+A ...
        FDB HOME-KEYS
        FCB 5
        FDB ENDL-KEYS
        FCB 14
        FDB PAGEDN-KEYS
        FCB 16
        FDB PAGEUP-KEYS
        FCB 20
        FDB GOTOP-KEYS
        FCB 2
        FDB GOBOT-KEYS
        FCB 4
        FDB DELETC-KEYS
        FCB 12
        FDB CUT-KEYS
        FCB 25
        FDB PASTE-KEYS
        FCB 6
        FDB FIND-KEYS
        FCB 7
        FDB AGAIN-KEYS
        FCB 23
        FDB TAB-KEYS
        FCB 19
        FDB SAVE-KEYS
        FCB 18
        FDB RUNBAS-KEYS
        FCB 24
        FDB SAVEQ-KEYS
        FCB 17
        FDB QUIT-KEYS
        FCB 3
        FDB QUIT-KEYS
        FCB 15
        FDB HELP-KEYS
        FCB 0

SFX     FCC ".ASM",0
M_NEW   FCC "NEW FILE",0
M_SAVED FCC "SAVED",0
M_NOTF  FCC "NOT FOUND",0
M_MEM   FCC "MEMORY FULL",0
M_CLIP  FCC "TOO MUCH CUT",0
M_BIG   FCC "FILE IS TOO BIG",13,0
M_USE   FCC "EDIT NAME",13,0
M_FIND  FCC "FIND: ",0
M_ASK   FCC "SAVE CHANGES (Y/N)? ",0
M_KEYS  FCC "CLR/=HELP",0
M_BAS   FCC "BASIC /",0
M_NBAS  FCC "NO .BAS FILE",0
M_KEY   FCC "press a key",0
M_HELP  FCC "ARROWS       MOVE",13
        FCC "SHIFT+LEFT   ERASE",13
        FCC "CLEAR+ A E   START, END OF LINE",13
        FCC "       P N   PREVIOUS, NEXT PAGE",13
        FCC "       T B   TOP, BOTTOM",13
        FCC "       D     DELETE CHARACTER",13
        FCC "       L     CUT LINE (OR LINES)",13
        FCC "       Y     PUT THEM BACK HERE",13
        FCC "       F G   FIND, FIND AGAIN",13
        FCC "       W     SPACES TO COLUMN 8",13
        FCC "       S     SAVE",13
        FCC "       R     RUN IT WITH BASIC",13
        FCC "       X     SAVE AND END",13
        FCC "       Q     END (OR BREAK)",13,13
        FCC "CLEAR ALONE  NEXT SCREEN",0

USAGE   LEAX M_USE,PCR
        BRA FATAL1
TOOBIG  LEAX M_BIG,PCR
FATAL1  JSR PUTS
        BRA FATAL2
FATAL   JSR PERROR
FATAL2  LDB #1
        JMP EXIT

; ---- MOVING THE GAP ----
; ONE CHARACTER; CARRY AT THE START OR END
LEFT    LDX <GAP
        CMPX <BUF
        BEQ NOMOVE
        LDY <GAPE
        LDA ,-X
        STA ,-Y
        STX <GAP
        STY <GAPE
        CMPA #13
        BNE MOVED
        LDX <LNO
        LEAX -1,X
        STX <LNO
MOVED   ANDCC #$FE
        RTS
RIGHT   LDX <GAPE
        CMPX <BEND
        BEQ NOMOVE
        LDY <GAP
        LDA ,X+
        STA ,Y+
        STX <GAPE
        STY <GAP
        CMPA #13
        BNE MOVED
        LDX <LNO
        LEAX 1,X
        STX <LNO
        BRA MOVED
NOMOVE  ORCC #1
        RTS

GOTOP   LDX <GAP
        LDY <GAPE
C1      CMPX <BUF
        BEQ C2
        LDA ,-X
        STA ,-Y
        BRA C1
C2      STX <GAP
        STY <GAPE
        LDX #1
        STX <LNO
        RTS

GOBOT   BSR RIGHT
        BCC GOBOT
        RTS

HOME    LDX <GAP
        CMPX <BUF
        BEQ C3
        LDA -1,X
        CMPA #13
        BEQ C3
        BSR LEFT
        BRA HOME
C3      RTS

ENDL    LDX <GAPE
        CMPX <BEND
        BEQ C3
        LDA ,X
        CMPA #13
        BEQ C3
        BSR RIGHT
        BRA ENDL

; UP AND DOWN KEEP THE COLUMN
UP      LDB #1
        BRA D1
PAGEUP  LDB #ROWS-1
D1      STB <COUNT
        BSR SETWNT
D2      BSR HOME
        LBSR LEFT
        BCS D3
        DEC <COUNT
        BNE D2
D3      BSR HOME
        BRA GOWANT
DOWN    LDB #1
        BRA D4
PAGEDN  LDB #ROWS-1
D4      STB <COUNT
        BSR SETWNT
D5      BSR ENDL
        LBSR RIGHT
        BCS D3
        DEC <COUNT
        BNE D5
        BRA D3

SETWNT  LDA <LAST
        CMPA #10
        BEQ C3
        CMPA #11
        BEQ C3
        CMPA #14
        BEQ C3
        CMPA #16
        BEQ C3
        BSR LINE0
        PSHS X
        LDD <GAP
        SUBD ,S++
        STD <WANT
        RTS

GOWANT  LDY <WANT
D6      BEQ D7
        LDX <GAPE
        CMPX <BEND
        BEQ D7
        LDA ,X
        CMPA #13
        BEQ D7
        PSHS Y
        LBSR RIGHT
        PULS Y
        LEAY -1,Y
        BRA D6
D7      RTS

; START OF THE CURSOR LINE > X
LINE0   LDX <GAP
; START OF THE LINE THAT HOLDS X-1 > X
LINE1   CMPX <BUF
        BEQ D7
        LDA -1,X
        CMPA #13
        BEQ D7
        LEAX -1,X
        BRA LINE1

; ---- CHANGES ----
NEWLIN  LDA #13
; CHARACTER A; CARRY: NO ROOM
INSERT  LDX <GAP
        CMPX <GAPE
        BNE E1
        PSHS A
        BSR GROW
        PULS A
        BCS E3
        LDX <GAP
E1      STA ,X+
        STX <GAP
        LDB #1
        STB <MOD
        CMPA #13
        BNE E2
        LDX <LNO
        LEAX 1,X
        STX <LNO
E2      ANDCC #$FE
        RTS
E3      LEAX M_MEM,PCR
        STX <MSG
        ORCC #1
        RTS

GROW    LDD <BEND
        SUBD <BUF
        ADDD #MORE2K
        LDX <BUF
        JSR RESIZE
        BCS E5
        LDX <BEND
        LEAY MORE2K,X
        STY <BEND
E4      CMPX <GAPE
        BEQ E6
        LDA ,-X
        STA ,-Y
        BRA E4
E6      STY <GAPE
        ANDCC #$FE
E5      RTS

RUBOUT  LBSR LEFT
        BCS E5
DELETC  LDX <GAPE
        CMPX <BEND
        BEQ E5
        LEAX 1,X
        STX <GAPE
        LDA #1
        STA <MOD
        RTS

TAB     LDA #32
        BSR INSERT
        BCS E5
        LBSR LINE0
        PSHS X
        LDD <GAP
        SUBD ,S++
        ANDB #7
        BNE TAB
        RTS

; CUT THE LINE, MORE AT ONCE BY REPEATING
CUT     LDA <LAST
        CMPA #12
        BEQ F1
        LDD #0
        STD <CLIPN
F1      LBSR HOME
        LDX <GAPE        ; FITS?
F2      CMPX <BEND
        BEQ F3
        LDA ,X+
        CMPA #13
        BNE F2
F3      TFR X,D
        SUBD <GAPE
        BEQ E5
        ADDD <CLIPN
        CMPD #CLIPSZ
        BHI F5
        LDY <BASE
        LEAY CLIP,Y
        PSHS D,X
        LDD <CLIPN
        LEAY D,Y
        LDX <GAPE
F4      LDA ,X+
        STA ,Y+
        CMPX 2,S
        BNE F4
        STX <GAPE
        PULS D,X
        STD <CLIPN
        LDA #1
        STA <MOD
        RTS
F5      LEAX M_CLIP,PCR
        STX <MSG
        RTS

PASTE   LDX <BASE
        LEAX CLIP,X
        LDY <CLIPN
F6      BEQ F7
        LDA ,X+
        PSHS X,Y
        LBSR INSERT
        PULS X,Y
        BCS F7
        LEAY -1,Y
        BRA F6
F7      RTS

; ---- FIND ----
FIND    LBSR PROMPT
        LEAX M_FIND,PCR
        JSR PUTS
        LDX <BASE
        LEAX FTEXT,X
        LDB #24
        JSR GETLIN
        BCS F7
AGAIN   LDX <BASE
        LDA FTEXT,X
        BEQ F7
        LDX <GAPE
        CMPX <BEND
        BEQ G9
        LEAX 1,X         ; NOT THE PLACE WE ARE AT
G1      LDY <BASE
        LEAY FTEXT,Y
        LDA ,Y+
G2      CMPX <BEND
        BHS G9
        CMPA ,X+
        BNE G2
        PSHS X
G3      LDA ,Y+
        BEQ G5
        CMPX <BEND
        BHS G4
        CMPA ,X+
        BEQ G3
G4      PULS X
        BRA G1
G5      PULS X
        LEAX -1,X
        PSHS X
G6      LBSR RIGHT
        LDX <GAPE
        CMPX ,S
        BNE G6
        PULS X,PC
G9      LEAX M_NOTF,PCR
        STX <MSG
        RTS

; EMPTY LAST ROW, CURSOR AT ITS START
PROMPT  LDX <SCR
        LEAX $01E0,X
        LDY #16
        LDD #$6060
H1      STD ,X++
        LEAY -1,Y
        BNE H1
        LDD #$0F00
        JMP SETCUR

; ---- SAVE AND END ----
SAVEQ   BSR SAVE
        BCS I5
        BRA LEAVE
QUIT    TST <MOD
        BEQ LEAVE
        BSR PROMPT
        LEAX M_ASK,PCR
        JSR PUTS
        JSR GETC
        ANDA #$5F
        CMPA #'N
        BEQ LEAVE
        CMPA #'Y
        BEQ SAVEQ
I5      RTS
LEAVE   LDA #12
        JSR PUTC
        CLRB
        JMP EXIT

SAVE    LDX <BASE
        LEAX NAME,X
        LDA #1
        JSR OPEN
        BCS I9
        STA <HANDLE
        LDX <BUF
        LDD <GAP
        SUBD <BUF
        TFR D,Y
        LDB <HANDLE
        JSR FWRITE
        LDX <GAPE
        LDD <BEND
        SUBD <GAPE
        TFR D,Y
        LDB <HANDLE
        JSR FWRITE
        LDA <HANDLE      ; TELLS ERRORS OF FWRITE, TOO
        JSR CLOSE
        BCS I9
        CLR <MOD
        LEAX M_SAVED,PCR
        STX <MSG
        RTS
I9      PSHS B
        BSR PROMPT
        PULS B
        JSR PERROR
        JSR GETC
        ORCC #1
        RTS

; ---- RUN A BASIC PROGRAM ----
RUNBAS  LDX <BASE        ; NAME.BAS?
        LEAX NAME,X
R1      LDA ,X+
        BEQ R2
        CMPA #'.
        BNE R1
        LDD ,X
        ANDA #$5F
        ANDB #$5F
        CMPD #$4241      ; BA
        BNE R2
        LDA 2,X
        ANDA #$5F
        CMPA #'S
        BEQ R3
R2      LEAX M_NBAS,PCR
        STX <MSG
        RTS
R3      TST <MOD         ; IT READS THE FILE
        BEQ R4
        LBSR SAVE
        BCC R4
        RTS
R4      LDX <BASE        ; BASIC /ADDRESS NAME
        LEAX RUNL,X
        LEAY M_BAS,PCR
R5      LDA ,Y+
        STA ,X+
        BNE R5
        LEAX -1,X
        LDD #0
        STD <ELINE
        LDD <BASE
        ADDD #ELINE
        LBSR LETTS
        TFR B,A
        LBSR LETTS
        LDA #32
        STA ,X+
        LDY <BASE
        LEAY NAME,Y
R6      LDA ,Y+
        STA ,X+
        BNE R6
        LDA #12
        JSR PUTC
        LDX <BASE
        LEAX RUNL,X
        CLRA
        JSR SPAWN
        BCC R7
        JSR PERROR
        BRA R8
R7      JSR WAIT
R8      JSR GETCUR
        TSTB
        BEQ R9
        JSR PUTNL
R9      LEAX M_KEY,PCR
        JSR PUTS
        JSR GETC
        LDD <ELINE       ; GO TO THE BAD LINE
        BEQ R14
        LBSR GOTOP
R10     LDX <GAPE        ; ITS NUMBER
        LDD #0
        STD <WANT
R11     CMPX <BEND
        BHS R13
        LDB ,X+
        CMPB #32
        BEQ R11
R12     SUBB #'0
        CMPB #9
        BHI R13
        PSHS B
        LDD <WANT        ; TIMES TEN
        ASLB
        ROLA
        STD <WANT
        ASLB
        ROLA
        ASLB
        ROLA
        ADDD <WANT
        ADDB ,S+
        ADCA #0
        STD <WANT
        LDB ,X+
        BRA R12
R13     LDD <WANT
        CMPD <ELINE
        BEQ R14
        LBSR ENDL
        LBSR RIGHT
        BCC R10
        LBSR GOTOP
R14     RTS
; A AS TWO LETTERS FROM A TO P AT X
LETTS   PSHS A
        LSRA
        LSRA
        LSRA
        LSRA
        ADDA #'A
        STA ,X+
        PULS A
        ANDA #15
        ADDA #'A
        STA ,X+
        RTS

HELP    LDA #12
        JSR PUTC
        LEAX M_HELP,PCR
        JSR PUTS
        JSR GETC
        RTS

; ---- DISPLAY ----
SHOW    LBSR LINE0
        STX <LSTART
        LDD <GAP
        SUBD <LSTART
        STD <COL
        LDY #0           ; WHICH COLUMNS?
        CMPD #32
        BLO J1
        SUBD #24
        ANDB #$F8
        TFR D,Y
J1      STY <LEFTC
        LDD <LSTART      ; WHICH LINES?
        CMPD <TOP
        BHS J2
        STD <TOP
J2      LDX <TOP
        CLRB
J3      CMPX <LSTART
        BHS J6
J4      LDA ,X+
        CMPA #13
        BNE J4
        INCB
        CMPB #ROWS
        BLO J3
        LDX <LSTART      ; CURSOR TO THE LAST ROW
        LDB #ROWS-1
J5      LEAX -1,X
        LBSR LINE1
        DECB
        BNE J5
        STX <TOP
        LDB #ROWS-1
J6      STB <ROW

        JSR SCREEN
        STX <SCR
        TFR X,Y
        LDX <TOP
        LDA #ROWS
        STA <COUNT
K1      LDB #32          ; ONE ROW
        LDU <LEFTC
        BEQ K3
K2      LBSR NEXTC
        BCS K7
        LEAU -1,U
        CMPU #0
        BNE K2
K3      CMPX <GAP
        BNE K4
        LDX <GAPE
K4      CMPX <BEND
        BHS K7
        LDA ,X+
        CMPA #13
        BEQ K7
        CMPA #$40        ; SCREEN CODES
        BHS K5
        ADDA #$40
        BRA K6
K5      CMPA #$60
        BLO K6
        SUBA #$60
K6      STA ,Y+
        DECB
        BNE K3
K61     BSR NEXTC        ; SKIP THE REST OF THE LINE
        BCC K61
        BRA K8
K7      LDA #$60
K71     STA ,Y+
        DECB
        BNE K71
K8      DEC <COUNT
        BNE K1

        LDU <BASE        ; STATUS LINE
        LBSR PROMPT
        LDX <MSG
        BNE L1
        LEAX NAME,U
L1      JSR PUTS
        LDX #0
        STX <MSG
        LDD #$0F0E
        JSR SETCUR
        LDA #32
        TST <MOD
        BEQ L2
        LDA #'*
L2      JSR PUTC
        LDD <LNO
        JSR PUTDEC
        LDA #':
        JSR PUTC
        LDD <COL
        ADDD #1
        JSR PUTDEC
        LDD #$0F16
        JSR SETCUR
        LEAX M_KEYS,PCR
        JSR PUTS
        LDX <SCR         ; INVERSE
        LEAX $01E0,X
        LDB #32
L3      LDA ,X
        EORA #$40
        STA ,X+
        DECB
        BNE L3
        LDB <COL+1
        SUBB <LEFTC+1
        LDA <ROW
        JMP SETCUR

; NEXT CHARACTER AT X; CARRY: END OF THE LINE
NEXTC   CMPX <GAP
        BNE L4
        LDX <GAPE
L4      CMPX <BEND
        BHS L5
        LDA ,X+
        CMPA #13
        BEQ L5
        ANDCC #$FE
        RTS
L5      ORCC #1
        RTS
PEND
