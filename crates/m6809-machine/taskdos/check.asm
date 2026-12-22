; CHECK N - LOOKS FOR ERRORS IN THE FILE
; TABLES OF THE DISK IN DRIVE N.
; /F  SETS LOST SPACE FREE AGAIN
; /R  READS EVERY SECTOR, TOO

        ORG 0
        FCC "TX"
        FDB PEND,START,$0500

; FFIRST AND FNEXT USE 0-19 AND PAGE 1
BASE    EQU 20
REQ     EQU 22           ; OPERATION, DRIVE, TRACK, SECTOR, BUFFER
FIX     EQU 28
READ    EQU 29
FILES   EQU 30
USED    EQU 31           ; GRANULES IN USE
LOST    EQU 32
BAD     EQU 33           ; ERRORS
DRV     EQU 34
ENT     EQU 35           ; DIRECTORY ENTRY
NAME    EQU $30          ; "N:"
FAT     EQU $0200        ; GRANULE TABLE
OWNER   EQU $0300        ; FILE NUMBER OF EVERY GRANULE

START   STU <BASE
        LDA #$FF         ; NO NUMBER: THE CURRENT DRIVE
        JSR DRIVE
        STA <DRV
A1      LDA ,X+
        BEQ A5
        CMPA #32
        BEQ A1
        CMPA #':
        BEQ A1
        CMPA #'/
        BEQ A2
        SUBA #'0
        CMPA #3
        LBHI USAGE
        STA <DRV
        BRA A1
A2      LDA ,X+
        ANDA #$5F
        CMPA #'F
        BNE A3
        INC <FIX
        BRA A1
A3      CMPA #'R
        LBNE USAGE
        INC <READ
        BRA A1

A5      LBSR TABLE
        JSR DISKIO
        LBCS FAIL
        LDA <DRV
        ADDA #'0
        LDB #':
        STD <NAME
        LEAX NAME,U
        JSR FFIRST
        LBCS FAIL
B1      JSR FNEXT
        BCC B2
        TSTB
        LBNE FAIL
        BRA C1
B2      INC <FILES
        STX <ENT
        LDA 13,X         ; FOLLOW ITS GRANULES
B3      CMPA #68
        BHS B5
        LEAY OWNER,U
        LEAY A,Y
        LDB ,Y
        BNE B6           ; BELONGS TO A FILE ALREADY
        LDB <FILES
        STB ,Y
        INC <USED
        LEAY FAT,U
        LDA A,Y
        CMPA #$C0
        BLO B3
        CMPA #$C9        ; $C0-$C9: THE LAST ONE
        BLS B1
        LEAX M_END,PCR
        BRA B7
B5      LEAX M_CHAIN,PCR
        BRA B7
B6      LEAX M_SHARE,PCR
B7      INC <BAD
        PSHS X
        LDX <ENT
        LDB #8
        BSR B8
        LDA #'.
        JSR PUTC
        LDB #3
        BSR B8
        PULS X
        JSR PUTS
        BRA B1
B8      LDA ,X+
        JSR PUTC
        DECB
        BNE B8
        RTS

; GRANULES IN USE THAT NO FILE HAS
C1      LBSR SYSTEM
        LDB #67
C3      LEAY FAT,U
        LEAY B,Y
        LDA ,Y
        INCA
        BEQ C4           ; FREE
        LEAX OWNER,U
        LDA B,X
        BNE C4
        INC <LOST
        LDA #$FF
        STA ,Y
C4      DECB
        BPL C3
        LDA <LOST
        BEQ D1
        TFR A,B
        LBSR PUTK
        LEAX M_LOST,PCR
        JSR PUTS
        LDA <FIX
        BEQ C5
        BSR TABLE
        INC <REQ
        JSR DISKIO
        LBCS FAIL
        LEAX M_FIXED,PCR
        JSR PUTS
        BRA D1
C5      INC <BAD
        LEAX M_HOW,PCR
        JSR PUTS

D1      LDA <READ
        LBNE SCAN
D2      LDB <FILES
        CLRA
        JSR PUTDEC
        LEAX M_FILES,PCR
        JSR PUTS
        LDB <USED
        BSR PUTK
        LEAX M_USED,PCR
        JSR PUTS
        LEAX M_OK,PCR
        LDA <BAD
        BEQ D3
        TFR A,B
        CLRA
        JSR PUTDEC
        LEAX M_BAD,PCR
D3      JSR PUTS
        LDB <BAD
        JMP EXIT

; B GRANULES IN K
PUTK    LDA #9
        MUL
        LSRA
        RORB
        LSRA
        RORB
        JMP PUTDEC

; REQUEST FOR THE GRANULE TABLE > X
TABLE   LDA <DRV
        LDB #17
        STD <REQ+1
        LDA #2
        STA <REQ+3
        LEAX FAT,U
        STX <REQ+4
        LEAX REQ,U
        CLR ,X
        RTS

; TRACKS 33 AND 34 MAY HOLD TASKDOS
SYSTEM  LDX #$2201       ; TRACK 34, SECTOR 1
        STX <REQ+2
        BSR BUFFER
        LEAX REQ,U
        CLR ,X
        JSR DISKIO
        BCS E2
        LDX <REQ+4
        LDD ,X
        CMPD #$4F53      ; "OS"
        BNE E2
        LDD #$4040       ; NOT LOST
        LEAX OWNER+64,U
        STD ,X
        STD 2,X
E2      RTS
; BUFFER: THE DIRECTORY PAGE IS NOT NEEDED ANY MORE
BUFFER  LEAX $0100,U
        STX <REQ+4
        RTS

; READ ALL SECTORS
SCAN    LEAX M_READ,PCR
        JSR PUTS
        BSR BUFFER
        CLR <REQ
        LDD #$0001
        STD <REQ+2
F1      LEAX REQ,U
        JSR DISKIO
        BCC F2
        INC <BAD
        LEAX M_TRACK,PCR
        JSR PUTS
        LDB <REQ+2
        CLRA
        JSR PUTDEC
        LEAX M_SECT,PCR
        JSR PUTS
        LDB <REQ+3
        JSR PUTDEC
        JSR PUTNL
F2      INC <REQ+3
        LDA <REQ+3
        CMPA #19
        BNE F1
        LDA #1
        STA <REQ+3
        INC <REQ+2
        LDA <REQ+2
        CMPA #35
        BNE F1
        LBRA D2

USAGE   LEAX M_USAGE,PCR
        JSR PUTS
        BRA FAIL1
FAIL    JSR PERROR
FAIL1   LDB #1
        JMP EXIT

M_USAGE FCC "CHECK DRIVE [/F] [/R]",13,0
M_CHAIN FCC " BAD LINK",13,0
M_SHARE FCC " SHARES SPACE",13,0
M_END   FCC " HAS NO END",13,0
M_LOST  FCC "K BELONG TO NO FILE",13,0
M_FIXED FCC "THEY ARE FREE NOW",13,0
M_HOW   FCC "/F SETS THEM FREE",13,0
M_READ  FCC "READING ALL SECTORS",13,0
M_TRACK FCC "BAD: TRACK ",0
M_SECT  FCC " SECTOR ",0
M_FILES FCC " FILES, ",0
M_USED  FCC "K USED",13,0
M_OK    FCC "NO ERRORS",13,0
M_BAD   FCC " ERRORS",13,0
PEND    EQU *
