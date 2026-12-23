; MC - MIDNIGHT COMMANDER FOR TASKDOS
; TWO WINDOWS WITH FILES AND A COMMAND
; LINE. 1 SHOWS ALL KEYS, 0 ENDS.
;
; WHILE THE COMMAND LINE IS EMPTY, THE
; DIGITS WORK LIKE FUNCTION KEYS.

        ORG 0
        FCC "TX"
        FDB PEND,START,$0E00

; DIRECT PAGE. FFIRST AND FNEXT USE 0-19
; AND THE PAGE BEHIND IT.
PATT    EQU 1            ; THEIR PATTERN, 11 CHARACTERS
BASE    EQU 20
SCR     EQU 22
CUR     EQU 24           ; ACTIVE WINDOW
PTR     EQU 26
SIZE    EQU 28           ; 3 BYTES
CMDN    EQU 31           ; LENGTH OF THE COMMAND LINE

; THE TWO WINDOWS
PANL    EQU $20
PANR    EQU $30
W_DRV   EQU 0
W_ERR   EQU 1            ; DISK NOT READABLE
W_NUM   EQU 2            ; FILES
W_TOP   EQU 3            ; FIRST ONE ON THE SCREEN
W_POS   EQU 4            ; THE BAR
W_FREE  EQU 5            ; K FREE
W_MRK   EQU 6            ; MARKED FILES
W_COL   EQU 7
W_LIST  EQU 8            ; ADDRESS OF THE ENTRIES

; ENTRY: NAME AND TYPE (11), MARK, SIZE (3), SIZE IN K
E_MARK  EQU 11
E_SIZE  EQU 12
E_K     EQU 15

NAME1   EQU $40          ; "N:NAME.TYP"
NAME2   EQU $50
REQ     EQU $60          ; FOR DISKIO
ROWP    EQU $66
IDX     EQU $68
CNT     EQU $69
NOZERO  EQU $6A
DIV     EQU $6B
SORTM   EQU $6C          ; 0 NAME, 1 TYPE, 2 SIZE, 3 NONE
MSG     EQU $6D          ; SHOWN ONCE
MOVE    EQU $6F          ; 1: MOVE, 0: COPY
YESALL  EQU $70
HIN     EQU $71
HOUT    EQU $72
BUFP    EQU $73
BUFN    EQU $75
DONLY   EQU $77          ; ONLY A DRIVE WAS GIVEN
VBEG    EQU $78          ; VIEW: TEXT IN MEMORY
VEND    EQU $7A
VTOP    EQU $7C
VLAST   EQU $7E
CMDL    EQU $80          ; COMMAND LINE
CMDMAX  EQU 60
INBUF   EQU $C0          ; ANSWERS
INMAX   EQU 24
INLEN   EQU $D9
VHEX    EQU $DA
VCUT    EQU $DB
INPOS   EQU $DC
RUNL    EQU $E0          ; COMMAND MADE FROM A FILE NAME
LISTL   EQU $0200
LISTSZ  EQU $0480        ; 72 ENTRIES OF 16 BYTES
FATBUF  EQU $0B00
ROWS    EQU 12

START   STU <BASE
        LDA #1           ; BREAK IS A KEY LIKE OTHERS
        JSR BREAK
        JSR SCREEN
        STX <SCR
        LEAY LISTL,U
        STY <PANL+W_LIST
        LEAY LISTSZ,Y
        STY <PANR+W_LIST
        LDA #16
        STA <PANR+W_COL
        LDA #$FF
        JSR DRIVE
        STA <PANL+W_DRV
        LDB #1           ; THE OTHER WINDOW: ANOTHER DISK
        TSTA
        BEQ A1
        CLRB
A1      STB <PANR+W_DRV
        LEAU PANR,U
        LBSR RDPAN
        TST W_ERR,U
        BEQ A2
        LDA <PANL+W_DRV
        STA W_DRV,U
        LBSR RDPAN
A2      LEAU PANL-PANR,U
        STU <CUR
        LBSR RDPAN

MAIN    LDU <CUR
        LDA W_DRV,U
        JSR DRIVE
        JSR KEY          ; NO DISPLAY WHILE KEYS ARE WAITING
        TSTA
        BNE B1
        LBSR SHOW
        JSR GETC
B1      LEAX KEYS,PCR
        TST <CMDN
        BNE B2
        LEAX KEYS0,PCR
B2      LDB ,X
        BEQ B4
        CMPA ,X
        BEQ B3
        LEAX 3,X
        BRA B2
B3      LDD 1,X
        LEAX KEYS,PCR
        JSR D,X
        BRA MAIN
B4      CMPA #32
        BLO MAIN
        LBSR ADDCMD
        BRA MAIN

; KEYS WHILE THE COMMAND LINE IS EMPTY ...
KEYS0   FCB 32
        FDB MARK-KEYS
        FCB '1
        FDB HELP-KEYS
        FCB '2
        FDB CHDRV-KEYS
        FCB '3
        FDB VIEW-KEYS
        FCB '4
        FDB EDITF-KEYS
        FCB '5
        FDB COPYF-KEYS
        FCB '6
        FDB MOVEF-KEYS
        FCB '7
        FDB ASMF-KEYS
        FCB '8
        FDB DELF-KEYS
        FCB '9
        FDB CHSORT-KEYS
        FCB '0
        FDB QUIT-KEYS
        FCB '+
        FDB MARKP-KEYS
        FCB '-
        FDB UNMARK-KEYS
        FCB '*
        FDB INVMRK-KEYS
        FCB 8
        FDB GOLEFT-KEYS
        FCB 3
        FDB QUIT-KEYS
; ... AND ALWAYS
KEYS    FCB 11
        FDB UP-KEYS
        FCB 10
        FDB DOWN-KEYS
        FCB '_           ; SHIFT+UP, SHIFT+DOWN
        FDB PAGEUP-KEYS
        FCB '[
        FDB PAGEDN-KEYS
        FCB 9
        FDB GORIGHT-KEYS
        FCB 13
        FDB ENTER-KEYS
        FCB '@
        FDB ADDNAM-KEYS
        FCB 8
        FDB RUBCMD-KEYS
        FCB $15          ; SHIFT+LEFT
        FDB CLRCMD-KEYS
        FCB 3
        FDB CLRCMD-KEYS
        FCB 20           ; CLEAR+T, B, R
        FDB TOP-KEYS
        FCB 2
        FDB BOTTOM-KEYS
        FCB 18
        FDB RDALL-KEYS
        FCB 0

QUIT    LDA #12
        JSR PUTC
        CLRB
        JMP EXIT

; ---- READING A DISK ----
RDALL   LDX <BASE
        LEAU PANL,X
        BSR RDPAN
        LEAU PANR-PANL,U
        BSR RDPAN
        LDU <CUR
        RTS

; WINDOW U: FREE SPACE AND FILES
RDPAN   CLR W_NUM,U
        CLR W_ERR,U
        CLR W_MRK,U
        CLR W_FREE,U
        LDX <BASE
        LEAX REQ,X
        CLR ,X           ; THE GRANULE TABLE
        LDA W_DRV,U
        STA 1,X
        LDD #$1102
        STD 2,X
        LDD <BASE
        ADDD #FATBUF
        STD 4,X
        STD <PTR
        JSR DISKIO
        LBCS C9
        LDX <PTR
        LDD #$4400       ; COUNT FREE ONES
C1      PSHS A
        LDA ,X+
        INCA
        BNE C2
        INCB
C2      PULS A
        DECA
        BNE C1
        LDA #9           ; 2.25K EACH
        MUL
        LSRA
        RORB
        LSRA
        RORB
        STB W_FREE,U
        LDX <BASE
        LEAX NAME1,X
        LDA W_DRV,U
        ADDA #'0
        LDB #':
        STD ,X
        CLR 2,X
        JSR FFIRST
        BCS C9
        LDY W_LIST,U
C3      LDA W_NUM,U
        CMPA #72
        BHS C8
        JSR FNEXT
        BCS C7
        INC W_NUM,U
        BSR ADDENT
        BRA C3
C7      TSTB             ; 0: NO MORE FILES
        BEQ C8
C9      INC W_ERR,U
        CLR W_NUM,U
C8      LBSR SORT
        LDA W_NUM,U      ; THE BAR STAYS IF IT CAN
        BEQ C10
        DECA
C10     CMPA W_POS,U
        BHS C11
        STA W_POS,U
C11     RTS

; DIRECTORY ENTRY X TO LIST ENTRY Y > Y BEHIND IT
ADDENT  PSHS X
        LDB #11
D1      LDA ,X+
        STA ,Y+
        DECB
        BNE D1
        CLR ,Y+
        CLR ,Y
        CLR 1,Y
        CLR 2,Y
        LDX ,S
        LDA 13,X         ; FIRST GRANULE
        LDX <PTR
        PSHS Y
        LDY #-9          ; SECTORS
D2      LEAY 9,Y
        CMPA #68
        BHS D3
        LDA A,X
        CMPY #612
        BLO D2
D3      ANDA #15         ; THE LAST ONE IS NOT FULL
        SUBA #9
        LEAY A,Y
        TFR Y,D
        PULS Y
        TSTA
        BPL D5
        LDD #0           ; DAMAGED
D5      EQU *
        PSHS D
        ADDD #3
        LSRA
        RORB
        LSRA
        RORB
        STB 3,Y
        PULS D
        SUBD #1
        BLO D4
        STD ,Y           ; ALL SECTORS BUT THE LAST ARE FULL
        LDX ,S
        LDD 14,X
        ADDD 1,Y
        STD 1,Y
        BCC D4
        INC ,Y
D4      LEAY 4,Y
        PULS X,PC

; ---- SORTING ----
CHSORT  LDA <SORTM
        INCA
        ANDA #3
        STA <SORTM
        LEAX M_SORT0,PCR
        BEQ E1
        LEAX M_SORT1,PCR
        DECA
        BEQ E1
        LEAX M_SORT2,PCR
        DECA
        BEQ E1
        LEAX M_SORT3,PCR
E1      STX <MSG
        LBRA RDALL

SORT    LDA <SORTM
        CMPA #3
        BEQ E6
        LDA W_NUM,U
        CMPA #2
        BLO E6
        DECA
        STA <IDX
        LDX W_LIST,U
E2      LDA <IDX
        STA <CNT
        LEAY ,X
E3      LEAY 16,Y
        BSR ORDER
        BCC E5
        LDB #16          ; EXCHANGE THEM
E4      DECB
        LDA B,X
        PSHS A
        LDA B,Y
        STA B,X
        PULS A
        STA B,Y
        TSTB
        BNE E4
E5      DEC <CNT
        BNE E3
        LEAX 16,X
        DEC <IDX
        BNE E2
E6      RTS

; CARRY: ENTRY Y COMES BEFORE X
ORDER   PSHS X,Y
        LDA <SORTM
        BEQ F2
        DECA
        BEQ F1
        LDD E_SIZE,X     ; BIG ONES FIRST
        CMPD E_SIZE,Y
        BNE F3
        LDA E_SIZE+2,X
        CMPA E_SIZE+2,Y
        BNE F3
        BRA F2
F1      LEAX 8,X
        LEAY 8,Y
        LDB #3
        BSR F4
        BNE F3
        LDX ,S
        LDY 2,S
F2      LDB #11
        BSR F4
F3      PULS X,Y,PC
F4      LDA ,Y+
        CMPA ,X+
        BNE F5
        DECB
        BNE F4
F5      RTS

; ---- MOVING THE BAR ----
UP      LDA W_POS,U
        BEQ F5
        DECA
        BRA G2
DOWN    LDA W_POS,U
        INCA
        BRA G1
PAGEDN  LDA W_POS,U
        ADDA #ROWS
        CMPA W_NUM,U
        BLO G2
BOTTOM  LDA W_NUM,U
        BEQ G3
        DECA
        BRA G2
G1      CMPA W_NUM,U
        BHS G3
G2      STA W_POS,U
G3      RTS
PAGEUP  LDA W_POS,U
        SUBA #ROWS
        BHS G2
TOP     CLRA
        BRA G2

GOLEFT  LDB #PANL
        BRA G4
GORIGHT LDB #PANR
G4      LDA <BASE
        STD <CUR
        RTS

; ---- MARKS ----
; ENTRY UNDER THE BAR > X; CARRY: THERE IS NONE
ENTRY   LDB W_POS,U
        CMPB W_NUM,U
        BHS H1
; ENTRY B > X
ENTRYB  LDA #16
        MUL
        ADDD W_LIST,U
        TFR D,X
        ANDCC #$FE
        RTS
H1      ORCC #1
        RTS

MARK    BSR ENTRY
        BCS G3
        BSR H2
        BRA DOWN
; CHANGE THE MARK OF X
H2      LDA E_MARK,X
        EORA #1
        STA E_MARK,X
        BEQ H3
        INC W_MRK,U
        RTS
H3      DEC W_MRK,U
        RTS

INVMRK  CLRB
H4      CMPB W_NUM,U
        BHS G3
        PSHS B
        BSR ENTRYB
        BSR H2
        PULS B
        INCB
        BRA H4

UNMARK  CLRB
        CLR W_MRK,U
H5      CMPB W_NUM,U
        BHS H8
        PSHS B
        BSR ENTRYB
        CLR E_MARK,X
        PULS B
        INCB
        BRA H5

; MARK WHAT FITS A PATTERN
MARKP   LDX <BASE
        LEAX INBUF,X
        LDD #$2A2E       ; *.*
        STD ,X
        LDD #$2A00
        STD 2,X
        LBSR CLINFO
        LEAX M_MARK,PCR
        LBSR OUTS
        LBSR ASK
        BCS H8
        LDX <BASE        ; FFIRST MAKES THE PATTERN
        LEAX INBUF,X
        JSR FFIRST
        LBCS ERROR
        CLRB
H6      CMPB W_NUM,U
        BHS H8
        PSHS B
        BSR ENTRYB
        LDA E_MARK,X
        BNE H7
        BSR FITS
        BNE H7
        BSR H2
H7      PULS B
        INCB
        BRA H6
H8      RTS
; ZERO FLAG: NAME X FITS THE PATTERN
FITS    PSHS X,U
        LDU <BASE
        LEAU PATT,U
        LDB #11
H9      LDA ,U+
        CMPA #'?
        BEQ H10
        CMPA ,X
        BNE H11
H10     LEAX 1,X
        DECB
        BNE H9
H11     PULS X,U,PC

; THE MARKED FILES ONE BY ONE, OR ELSE THE ONE UNDER
; THE BAR > X; CARRY: NO MORE. SET IDX TO 0 BEFORE.
NEXT    LDB <IDX
        TST W_MRK,U
        BNE I2
        TSTB
        BNE I3
        INC <IDX
        LBRA ENTRY
I2      CMPB W_NUM,U
        BHS I3
        INC <IDX
        LBSR ENTRYB
        LDA E_MARK,X
        BEQ NEXT
        ANDCC #$FE
        RTS
I3      ORCC #1
        RTS

; "N:NAME.TYP" OF ENTRY X, DRIVE A, TO THE DIRECT PAGE AT B > X
MKNAME  PSHS X,Y
        PSHS A
        LDA <BASE
        TFR D,Y
        PULS A
        PSHS Y
        ADDA #'0
        LDB #':
        STD ,Y++
        LDB #8
        BSR I5
        LDA #'.
        STA ,Y+
        LDB #3
        BSR I5
        CLR ,Y
        PULS X           ; ITS ADDRESS
        LEAS 2,S
        PULS Y,PC
I5      LDA ,X+
        CMPA #32
        BEQ I6
        STA ,Y+
I6      DECB
        BNE I5
        RTS

; ---- COMMAND LINE ----
ADDCMD  LDB <CMDN
        CMPB #CMDMAX
        BHS I7
        LDX <BASE
        LEAX CMDL,X
        ABX
        STA ,X
        CLR 1,X
        INC <CMDN
I7      RTS
RUBCMD  DEC <CMDN
        RTS
CLRCMD  CLR <CMDN
        RTS

; @: NAME OF THE FILE TO THE COMMAND LINE
ADDNAM  LBSR ENTRY
        BCS I7
        LDA W_DRV,U
        LDB #NAME1
        BSR MKNAME
        LEAY ,X
I8      LDA ,Y+
        BEQ I9
        BSR ADDCMD
        BRA I8
I9      LDA #32
        BRA ADDCMD

ENTER   LDB <CMDN
        BEQ J1
        LDX <BASE
        LEAX CMDL,X
        ABX
        CLR ,X
        LDX <BASE
        LEAX CMDL,X
        BSR RUN
        CLR <CMDN
        RTS
J1      LBSR ENTRY       ; NO COMMAND: OPEN THE FILE
        BCS I7
        LDD 8,X
        CMPD #$434D      ; CM
        BNE J2
        LDA 10,X
        CMPA #'D
        BNE J2
        LEAY M_NONE,PCR
        BRA RUNFIL
J2      CMPD #$4241      ; BA
        LBNE VIEW
        LDA 10,X
        LEAY M_DO,PCR
        CMPA #'T
        BEQ RUNFIL
        LEAY M_BAS,PCR
        CMPA #'S
        BEQ RUNFIL
        LBRA VIEW

EDITF   LEAY M_EDIT,PCR
        BRA J3
ASMF    LEAY M_ASM,PCR
J3      LBSR ENTRY
        BCS I7
; RUN COMMAND Y WITH THE NAME OF ENTRY X
RUNFIL  LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        PSHS X
        LDX <BASE
        LEAX RUNL,X
J4      LDA ,Y+
        STA ,X+
        BNE J4
        LEAX -1,X
        PULS Y
J5      LDA ,Y+
        STA ,X+
        BNE J5
        LDX <BASE
        LEAX RUNL,X
; RUN THE COMMAND LINE X, THEN READ THE DISKS AGAIN
RUN     LDA #12
        JSR PUTC
        LDA #'>
        JSR PUTC
        JSR PUTS
        JSR PUTNL
        CLRA
        JSR SPAWN
        BCS J8
        TSTA
        BEQ J9           ; NOTHING WAS STARTED
        TSTB
        BNE J7
        JSR WAIT
        LDA ,X           ; THE EDITOR NEEDS NO PAUSE
        CMPA #'E
        BNE J6
        LDA 1,X
        CMPA #'D
        BNE J6
        TSTB
        BEQ J9
J6      JSR GETCUR
        TSTB
        BEQ J10
        JSR PUTNL
J10     LEAX M_KEY,PCR
        JSR PUTS
        JSR GETC
        BRA J9
J7      LEAX M_TASK,PCR  ; IT RUNS IN THE BACKGROUND
        STX <MSG
        BRA J9
J8      JSR PERROR
        BRA J6
J9      LDA #$FF         ; "1:" CHANGES THE DRIVE
        JSR DRIVE
        STA W_DRV,U
        LBRA RDALL

; ---- 2: OTHER DRIVE ----
CHDRV   LBSR CLINFO
        LEAX M_DRIVE,PCR
        LBSR OUTS
        LBSR GETKEY
        SUBA #'0
        CMPA #3
        BHI J11
        STA W_DRV,U
        CLR W_POS,U
        LBRA RDPAN
J11     RTS

; ---- 8: DELETE ----
DELF    LBSR ENTRY
        BCS J11
        LBSR CLINFO
        LEAX M_DEL,PCR
        LBSR OUTS
        LBSR WHAT
        LEAX M_YN,PCR
        LBSR OUTS
        LBSR GETKEY
        CMPA #'Y
        BNE J11
        CLR <IDX
K1      LBSR NEXT
        LBCS RDALL
        LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        JSR DELETE
        BCC K1
        LBRA FAILED

; ---- 5: COPY, 6: MOVE OR RENAME ----
COPYF   CLR <MOVE
        BRA K2
MOVEF   LDA #1
        STA <MOVE
K2      LBSR ENTRY
        BCS J11
        CLR <YESALL
        LBSR CLINFO
        LEAX M_COPY,PCR
        TST <MOVE
        BEQ K3
        LEAX M_MOVE,PCR
K3      LBSR OUTS
        LBSR WHAT
        LEAX M_TO,PCR
        LBSR OUTS
        LBSR OTHER       ; SUGGEST THE OTHER DRIVE
        LDB #INBUF
        CMPA W_DRV,U
        BEQ K4
        LDX <BASE
        ABX
        ADDA #'0
        LDB #':
        STD ,X
        CLR 2,X
        BRA K5
K4      PSHS A           ; OR A NEW NAME ON THE SAME ONE
        LBSR ENTRY
        PULS A
        LDB #INBUF
        LBSR MKNAME
K5      LBSR ASK
        LBCS J11
        LDX <BASE        ; ONLY A DRIVE?
        LEAX INBUF,X
        CLR <DONLY
        LDD ,X
        CMPB #':
        BNE K6
        LDB 2,X
        BNE K6
        INC <DONLY
K6      LDB 1,X
        CMPB #':
        BEQ K7
        LDA W_DRV,U
        ADDA #'0
K7      SUBA #'0
        STA <CNT         ; DESTINATION DRIVE
        LDA <DONLY
        BNE K8
        LDA W_MRK,U
        CMPA #2
        BHS K9
        LDA <MOVE        ; ON THE SAME DRIVE A MOVE IS A NEW NAME
        BEQ K10
        LDA <CNT
        CMPA W_DRV,U
        BNE K10
        CLR <IDX
        LBSR NEXT
        LDB #NAME1
        LDA W_DRV,U
        LBSR MKNAME
        LDY <BASE
        LEAY INBUF,Y
        JSR RENAME
        BCS FAILED
        LBRA RDALL
K8      LDA <CNT
        CMPA W_DRV,U
        BNE K10
        LEAX M_SAME,PCR
        STX <MSG
        RTS
K9      LEAX M_ONE,PCR   ; ONE NAME IS NOT ENOUGH
        STX <MSG
        RTS
K10     LDD #$1000       ; SMALL BLOCKS, SO THAT BREAK WORKS SOON
K11     STD <BUFN
        JSR ALLOC
        BCC K12
        LDD <BUFN
        SUBD #$0400
        BNE K11
        LDB #10
FAILED  BSR ERROR
        LBRA RDALL
K12     STX <BUFP
        CLR <IDX
K13     LBSR NEXT
        BCS K14
        BSR COPY1
        BCC K13
        LDX <BUFP
        JSR FREE
        TSTB             ; 0: STOPPED WITH BREAK
        BNE FAILED
        LEAX M_STOP,PCR
        STX <MSG
        LBRA RDALL
K14     LDX <BUFP
        JSR FREE
        LBRA RDALL

; MESSAGE FOR ERROR B, WAITS FOR A KEY
ERROR   PSHS B
        LBSR CLINFO
        LDD #$0D00
        JSR SETCUR
        PULS B
        JSR PERROR
        JSR GETC
        RTS

; DRIVE OF THE OTHER WINDOW > A
OTHER   LDA <PANR+W_DRV
        LDB <CUR+1
        CMPB #PANL
        BEQ K15
        LDA <PANL+W_DRV
K15     RTS

; COPY ENTRY X; CARRY: STOP, B=ERROR OR 0
COPY1   LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        LBSR CLINFO      ; SHOW WHAT IS GOING ON
        LBSR OUTS
        LDB <IDX
        DECB
        TST W_MRK,U
        BNE L1
        LDB W_POS,U
L1      LBSR ENTRYB
        TST <DONLY
        BEQ L2
        LDA <CNT
        LDB #NAME2
        LBSR MKNAME
        BRA L3
L2      LDX <BASE
        LEAX INBUF,X
L3      STX <PTR
        LEAX M_ARROW,PCR
        LBSR OUTS
        LDX <PTR
        LBSR OUTS
        LDX <BASE
        LEAX NAME1,X
        CLRA
        JSR OPEN
        LBCS L9
        STA <HIN
        LDA <YESALL      ; IS THERE SUCH A FILE?
        BNE L5
        LDX <PTR
        CLRA
        JSR OPEN
        BCS L5
        JSR CLOSE
        LBSR CLINFO
        LDX <PTR
        LBSR OUTS
        LEAX M_OVER,PCR
        LBSR OUTS
        LBSR GETKEY
        CMPA #'Y
        BEQ L5
        CMPA #'A
        BEQ L4
        LDB <HIN
        BSR CLOSEB
        CMPA #3
        BEQ L10
        ANDCC #$FE       ; NOT THIS ONE
        RTS
L4      STA <YESALL
L5      LDX <PTR
        LDA #1
        JSR OPEN
        BCS L8
        STA <HOUT
L6      LDX <BUFP
        LDY <BUFN
        LDB <HIN
        JSR FREAD
        BCS L7
        LDB <HOUT
        JSR FWRITE
        BCS L11
        JSR KEY
        CMPA #3
        BNE L6
        CLRB             ; BREAK
        BRA L11
L7      CMPB #1          ; END OF THE FILE
        BNE L11
        LDB <HIN
        BSR CLOSEB
        LDA <HOUT
        JSR CLOSE
        BCS L9
        LDA <MOVE
        BEQ L12
        LDX <BASE        ; MOVED: THE OLD ONE GOES
        LEAX NAME1,X
        JSR DELETE
        BCS L9
L12     ANDCC #$FE
        RTS
L11     LDA <HOUT        ; NO HALF FILES
        PSHS B
        JSR ABORT
        PULS B
L8      PSHS B
        LDB <HIN
        BSR CLOSEB
        PULS B
L9      ORCC #1
        RTS
L10     CLRB
        ORCC #1
        RTS
CLOSEB  PSHS A
        TFR B,A
        JSR CLOSE
        PULS A,PC

; ---- 3: VIEW ----
VIEW    LBSR ENTRY
        BCS L12
        PSHS X
        LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        CLRA
        JSR OPEN
        PULS Y
        LBCS ERROR
        STA <HIN
        LDD #$7000       ; AS MUCH AS POSSIBLE
N1      STD <BUFN
        JSR ALLOC
        BCC N2
        LDD <BUFN
        SUBD #$0400
        BNE N1
        LDB <HIN
        BSR CLOSEB
        LDB #10
        LBRA ERROR
N2      STX <VBEG
        STX <VTOP
        LDY <BUFN
        LDB <HIN
        JSR FREAD
        BCC N3
        LDY #0
N3      TFR Y,D
        LEAX D,X
        STX <VEND
        CLR <VCUT
        CMPD <BUFN
        BNE N4
        INC <VCUT        ; PERHAPS NOT ALL OF IT
N4      LDB <HIN
        BSR CLOSEB
        CLR <VHEX
        LDX <VBEG        ; TEXT OR NOT? LOOK AT THE START
        LDB #64
N5      CMPX <VEND
        BHS N8
        LDA ,X+
        CMPA #13
        BEQ N6
        CMPA #10
        BEQ N6
        CMPA #32
        BLO N7
        CMPA #127
        BHS N7
N6      DECB
        BNE N5
        BRA N8
N7      INC <VHEX
N8      LBSR VSHOW
        LDA #15
        LDB #31
        JSR SETCUR
        LBSR GETKEY
        LEAX VKEYS,PCR
N9      LDB ,X
        BEQ N11
        CMPA ,X
        BEQ N10
        LEAX 3,X
        BRA N9
N10     LDD 1,X
        LEAX VKEYS,PCR
        JSR D,X
        BRA N8
N11     LDX <VBEG        ; ANY OTHER KEY ENDS IT
        JSR FREE
        RTS

VKEYS   FCB 10
        FDB VDOWN-VKEYS
        FCB 11
        FDB VUP-VKEYS
        FCB 32
        FDB VPGDN-VKEYS
        FCB 9
        FDB VPGDN-VKEYS
        FCB '[
        FDB VPGDN-VKEYS
        FCB 8
        FDB VPGUP-VKEYS
        FCB '_
        FDB VPGUP-VKEYS
        FCB 'T
        FDB VTOPP-VKEYS
        FCB 'B
        FDB VBOT-VKEYS
        FCB 'H
        FDB VMODE-VKEYS
        FCB 0

VDOWN   LDX <VLAST
        CMPX <VEND
        BHS O2
        LDX <VTOP
        LBSR VNEXT
        BRA O1
VPGDN   LDX <VLAST
        CMPX <VEND
        BLO O1
O2      RTS
VTOPP   LDX <VBEG
O1      STX <VTOP
        RTS
VUP     LDX <VTOP
        BSR VPREV
        BRA O1
VPGUP   LDX <VTOP
        BRA O3
VBOT    LDX <VEND
O3      LDB #15
O4      PSHS B
        BSR VPREV
        PULS B
        DECB
        BNE O4
        BRA O1
VMODE   LDA <VHEX
        EORA #1
        STA <VHEX
        BEQ O5
        LDD <VTOP        ; HEX: MULTIPLES OF 8
        SUBD <VBEG
        ANDB #$F8
        ADDD <VBEG
        STD <VTOP
        RTS
O5      LDX <VTOP        ; TEXT: START OF THE LINE
        BSR VLINE
        BRA O1

; START OF THE LINE THAT HOLDS X
VLINE   CMPX <VBEG
        BLS O6
        LDA -1,X
        CMPA #13
        BEQ O6
        LEAX -1,X
        BRA VLINE
O6      RTS

; ROW BEFORE THE ONE AT X > X
VPREV   CMPX <VBEG
        BLS O6
        LDA <VHEX
        BEQ O7
        TFR X,D
        SUBD <VBEG
        SUBD #1
        ANDB #$F8
        ADDD <VBEG
        TFR D,X
        RTS
O7      PSHS X
        LEAX -1,X
        BSR VLINE
O8      PSHS X
        BSR VNEXT
        CMPX 2,S
        BHS O9
        LEAS 2,S
        BRA O8
O9      PULS X
        LEAS 2,S
        RTS

; ROW BEHIND THE ONE AT X > X
VNEXT   LDA <VHEX
        BEQ P2
        LEAX 8,X
        CMPX <VEND
        BLS P1
        LDX <VEND
P1      RTS
P2      LDB #32
P3      CMPX <VEND
        BHS P1
        LDA ,X+
        CMPA #13
        BEQ P1
        DECB
        BNE P3
        CMPX <VEND       ; THE LINE MAY JUST FILL THE ROW
        BHS P1
        LDA ,X
        CMPA #13
        BNE P1
        LEAX 1,X
        RTS

VSHOW   LDY <SCR
        LDX <VTOP
        LDA #15
        STA <CNT
Q1      PSHS X,Y
        LBSR BLANKS
        LDX ,S
        LBSR VNEXT
        STX <VLAST
        PULS X,Y
        LDA <VHEX
        BNE Q4
Q2      CMPX <VLAST
        BHS Q7
        LDA ,X+
        CMPA #13
        BEQ Q3
        LBSR OUTC
Q3      BRA Q2
Q4      CMPX <VEND
        BHS Q7
        TFR X,D          ; ADDRESS, 8 BYTES, 8 CHARACTERS
        SUBD <VBEG
        PSHS X
        LBSR OUTHEX
        TFR B,A
        LBSR OUTHEX
        LEAY 1,Y
Q5      LDA ,X+
        LBSR OUTHEX
        CMPX <VLAST
        BLO Q5
        TFR Y,D
        ANDB #$E0
        ADDB #22
        TFR D,Y
        PULS X
Q6      LDA ,X+
        LBSR OUTC
        CMPX <VLAST
        BLO Q6
Q7      LDA #15          ; NEXT ROW
        SUBA <CNT
        INCA
        LDB #32
        MUL
        ADDD <SCR
        TFR D,Y
        LDX <VLAST
        DEC <CNT
        BNE Q1
        BSR BLANKS       ; LAST ROW
        LDX <BASE
        LEAX NAME1,X
        LBSR OUTS
        LDD <SCR
        ADDD #$01EF
        TFR D,Y
        LEAX M_CUT,PCR
        LDD <VLAST
        CMPD <VEND
        BLO Q8
        TST <VCUT
        BNE Q9
        LEAX M_END,PCR
        BRA Q9
Q8      LEAX M_MORE,PCR
Q9      LBSR OUTS
        LEAX M_VKEYS,PCR
        LBRA OUTS

; EMPTY ROW AT Y
BLANKS  PSHS D,Y
        LDD #$6060
Q10     STD ,Y++
        STD ,Y++
        PSHS D
        TFR Y,D
        BITB #31
        PULS D
        BNE Q10
        PULS D,Y,PC

; ---- 1: HELP ----
HELP    LDA #12
        JSR PUTC
        LEAX M_HELP,PCR
        JSR PUTS
        JSR GETC
        RTS

; ---- QUESTIONS ----
; TEXT FOR "FILE NAME" OR "N FILES"
WHAT    LDB W_MRK,U
        BNE R1
        LBSR ENTRY
        LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        LBRA OUTS
R1      CLR <SIZE
        CLR <SIZE+1
        STB <SIZE+2
        LBSR OUTNUM
        LEAX M_FILES,PCR
        LBRA OUTS

; KEY > A AS A CAPITAL
GETKEY  JSR GETC
        CMPA #'A+32
        BLO R2
        CMPA #'Z+32
        BHI R2
        SUBA #32
R2      RTS

; EDIT INBUF IN ROW 14; CARRY: BREAK OR EMPTY
ASK     LDX <BASE
        LEAX INBUF,X
        CLRB
R3      TST ,X+
        BEQ R4
        INCB
        BRA R3
R4      STB <INLEN
R5      LDY <SCR
        LEAY $01C0,Y
        LBSR BLANKS
        LDX <BASE
        LEAX INBUF,X
        LDB <INLEN
        CLR B,X
        LBSR OUTS
        LDA #14
        LDB <INLEN
        JSR SETCUR
        JSR GETC
        CMPA #3
        BEQ R9
        CMPA #13
        BEQ R8
        LDB <INLEN
        CMPA #8
        BEQ R6
        CMPA #$15
        BEQ R7
        CMPA #32
        BLO R5
        CMPB #INMAX
        BHS R5
        LDX <BASE
        LEAX INBUF,X
        STA B,X
        INC <INLEN
        BRA R5
R6      TSTB
        BEQ R5
        DEC <INLEN
        BRA R5
R7      CLR <INLEN
        BRA R5
R8      LDB <INLEN
        BEQ R9
        ANDCC #$FE
        RTS
R9      ORCC #1
        RTS

; ---- DISPLAY ----
SHOW    LDX <BASE
        LEAU PANL,X
        LBSR SHPAN
        LEAU PANR-PANL,U
        LBSR SHPAN
        LDX <SCR         ; LINE BETWEEN THE WINDOWS
        LEAX 15,X
        LDY #ROWS+1
        LDD #$8560
S1      STA ,X
        STB 16,X         ; THE LAST COLUMN IS EMPTY
        LEAX 32,X
        LEAY -1,Y
        BNE S1
        LDU <CUR
        LBSR CLINFO      ; ROW 13: MESSAGE, MARKS OR FILE
        LDX <MSG
        BEQ S2
        LBSR OUTS
        LDX #0
        STX <MSG
        BRA S5
S2      LDA W_MRK,U
        BEQ S3
        LBSR MRKSUM
        BRA S5
S3      LBSR ENTRY
        BCS S5
        LDD E_SIZE,X
        STD <SIZE
        LDA E_SIZE+2,X
        STA <SIZE+2
        LDA W_DRV,U
        LDB #NAME1
        LBSR MKNAME
        LBSR OUTS
        LDA #32
        LBSR OUTC
        LBSR OUTNUM
        LEAX M_BYTES,PCR
        LBSR OUTS
S5      LDY <SCR         ; ROW 14: COMMAND LINE
        LEAY $01C0,Y
        LBSR BLANKS
        LDA W_DRV,U
        ADDA #'0
        LBSR OUTC
        LEAX M_PROM,PCR
        LBSR OUTS
        LDX <BASE
        LEAX CMDL,X
        LDB <CMDN
        CLR B,X
        CMPB #28         ; ITS END IF IT IS TOO LONG
        BLS S6
        SUBB #28
        ABX
        LDB #28
S6      PSHS B
        LBSR OUTS
        LDY <SCR         ; ROW 15: KEYS
        LEAY $01E0,Y
        LEAX M_KEYS,PCR
        LBSR OUTS
        PULS B
        ADDB #3
        LDA #14
        JMP SETCUR

; WINDOW U
SHPAN   LDB W_COL,U
        LDX <SCR
        ABX
        STX <ROWP
        LEAY ,X
        LDA W_DRV,U
        ADDA #'0
        LBSR OUTC
        LDA #':
        LBSR OUTC
        LDB W_NUM,U
        LBSR OUT3
        LDA #'F
        LBSR OUTC
        LDB W_FREE,U
        LBSR OUT3
        LEAX M_FREE,PCR
        LBSR OUTS
        CMPU <CUR
        BNE T1
        LBSR INVERT
T1      LDA W_POS,U      ; KEEP THE BAR VISIBLE
        CMPA W_TOP,U
        BHS T2
        STA W_TOP,U
T2      SUBA #ROWS-1
        BLO T3
        CMPA W_TOP,U
        BLS T3
        STA W_TOP,U
T3      LDA W_TOP,U
        STA <IDX
        LDA #ROWS
        STA <CNT
T4      LDX <ROWP
        LEAX 32,X
        STX <ROWP
        LEAY ,X
        LDB <IDX
        CMPB W_NUM,U
        BHS T8
        LBSR ENTRYB
        LDB #8
        LBSR OUTN
        LDA #32
        TST E_MARK-8,X
        BEQ T5
        LDA #'*
T5      LBSR OUTC
        LDB #3
        LBSR OUTN
        LDB E_K-11,X
        LBSR OUT3
        CMPU <CUR
        BNE T7
        LDA <IDX
        CMPA W_POS,U
        BNE T7
        BSR INVERT
T7      INC <IDX
        DEC <CNT
        BNE T4
        RTS
T8      LDB #15          ; NOTHING IN THIS ROW
        LDA #$60
T9      STA ,Y+
        DECB
        BNE T9
        LDA <CNT
        CMPA #ROWS-1
        BNE T7
        TST W_NUM,U
        BNE T7
        LDY <ROWP
        LEAX M_EMPTY,PCR
        TST W_ERR,U
        BEQ T10
        LEAX M_NODSK,PCR
T10     BSR OUTS
        BRA T7

INVERT  LDX <ROWP
        LDB #15
U1      LDA ,X
        EORA #$40
        STA ,X+
        DECB
        BNE U1
        RTS

; EMPTY ROW 13, OUTPUT GOES THERE
CLINFO  PSHS D
        LDY <SCR
        LEAY $01A0,Y
        LBSR BLANKS
        LDD #$0D1F
        JSR SETCUR
        PULS D,PC

; "N FILES MARKED, NK"
MRKSUM  LBSR WHAT
        LEAX M_MRKD,PCR
        BSR OUTS
        LDD #0
        STD <SIZE
        STA <SIZE+2
        CLR <IDX
U2      LBSR NEXT
        BCS U4
        LDB E_K,X
        CLRA
        ADDD <SIZE+1
        STD <SIZE+1
        BRA U2
U4      BSR OUTNUM
        LDA #'K
        BRA OUTC

; OUTPUT TO THE SCREEN AT Y, WITHOUT THE KERNEL
; B CHARACTERS AT X
OUTN    LDA ,X+
        BSR OUTC
        DECB
        BNE OUTN
        RTS
; TEXT AT X UP TO A ZERO BYTE
OUTS    PSHS A,X
U5      LDA ,X+
        BEQ U6
        BSR OUTC
        BRA U5
U6      PULS A,X,PC
; CHARACTER A; SMALL LETTERS ARE INVERSE
OUTC    PSHS A
        ANDA #$7F
        CMPA #32
        BHS U7
        LDA #'.
U7      CMPA #64
        BLO U8
        CMPA #96
        BLO U9
        SUBA #160
U8      ADDA #64
U9      STA ,Y+
        PULS A,PC
; BYTE A
OUTHEX  PSHS A
        LSRA
        LSRA
        LSRA
        LSRA
        BSR V1
        LDA ,S
        ANDA #15
        BSR V1
        PULS A,PC
V1      ADDA #'0
        CMPA #'9
        BLS OUTC
        ADDA #7
        BRA OUTC
; B WITH THREE PLACES
OUT3    CLR <NOZERO
        LDA #100
        BSR V2
        LDA #10
        BSR V2
        TFR B,A
        BRA V6
V2      STA <DIV
        CLRA
V3      SUBB <DIV
        BCS V4
        INCA
        BRA V3
V4      ADDB <DIV
        TSTA
        BNE V5
        TST <NOZERO
        BNE V6
        LDA #32
        BRA OUTC
V5      INC <NOZERO
V6      ADDA #'0
        BRA OUTC
; THE NUMBER IN SIZE (3 BYTES)
OUTNUM  PSHS D,X
        CLR <NOZERO
        LEAX POWERS,PCR
V7      CLR <DIV
V8      LDD <SIZE+1
        SUBD 1,X
        PSHS D
        LDA <SIZE
        SBCA ,X
        BCS V9
        STA <SIZE
        PULS D
        STD <SIZE+1
        INC <DIV
        BRA V8
V9      PULS D
        LDA <DIV
        BNE V10
        TST <NOZERO
        BEQ V11
V10     INC <NOZERO
        ADDA #'0
        LBSR OUTC
V11     LEAX 3,X
        LDA 2,X
        BNE V7
        LDA <SIZE+2
        ADDA #'0
        LBSR OUTC
        PULS D,X,PC
POWERS  FCB 1,$86,$A0,0,$27,$10,0,3,$E8,0,0,100,0,0,10,0,0,0

M_FREE  FCC "K FREE",0
M_EMPTY FCC " NO FILES",0
M_NODSK FCC " NO DISK",0
M_BYTES FCC " BYTES",0
M_PROM  FCC ":>",0
M_KEYS  FCC "1?2drv3view4edt5cpy6ren8del0end",0
M_FILES FCC " FILES",0
M_MRKD  FCC " MARKED, ",0
M_MARK  FCC "MARK WHICH FILES?",0
M_DRIVE FCC "SHOW WHICH DRIVE (0-3)?",0
M_DEL   FCC "DELETE ",0
M_YN    FCC " (Y/N)?",0
M_COPY  FCC "COPY ",0
M_MOVE  FCC "MOVE ",0
M_TO    FCC " TO:",0
M_ARROW FCC " > ",0
M_OVER  FCC " EXISTS: Y/N/ALL?",0
M_STOP  FCC "STOPPED",0
M_SAME  FCC "THEY ARE ON THAT DRIVE",0
M_ONE   FCC "MANY FILES NEED A DRIVE: N:",0
M_KEY   FCC "press a key",0
M_TASK  FCC "STARTED IN THE BACKGROUND",0
M_SORT0 FCC "SORTED BY NAME",0
M_SORT1 FCC "SORTED BY TYPE",0
M_SORT2 FCC "SORTED BY SIZE",0
M_SORT3 FCC "NOT SORTED",0
M_NONE  FCB 0
M_DO    FCC "DO ",0
M_BAS   FCC "BASIC ",0
M_EDIT  FCC "EDIT ",0
M_ASM   FCC "ASM ",0
M_MORE  FCC "more",0
M_END   FCC "end ",0
M_CUT   FCC "cut ",0
M_VKEYS FCC " H=HEX 0=END",0
M_HELP  FCC "ARROWS       FILE AND WINDOW",13
        FCC "SHIFT+UP,DN  PAGE",13
        FCC "ENTER        RUN OR SHOW FILE",13
        FCC "SPACE        MARK   * INVERT",13
        FCC "+ -          MARK *.*, NONE",13
        FCC "2 DRIVE      3 VIEW   4 EDIT",13
        FCC "5 COPY       6 MOVE OR RENAME",13
        FCC "7 ASSEMBLE   8 DELETE",13
        FCC "9 SORT       0 END",13
        FCC "CLEAR+ T B   FIRST, LAST FILE",13
        FCC "       R     READ DISKS AGAIN",13
        FCC "@            NAME TO COMMAND",13,13
        FCC "LETTERS START A COMMAND LINE,",13
        FCC "DIGITS ARE NORMAL IN IT THEN.",0
PEND    EQU *
