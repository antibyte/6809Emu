; FORMAT N     - FORMAT THE DISK IN DRIVE N
; FORMAT N /S  - AND MAKE IT START TASKDOS

        ORG 0
        FCC "TX"
        FDB PEND,START,$1C00

REQ     EQU 0            ; DISK REQUEST: OPERATION,
DRIVE   EQU 1            ; DRIVE, TRACK, SECTOR,
TRACK   EQU 2            ; BUFFER
SECTOR  EQU 3
BUFFER  EQU 4
SYSTEM  EQU 6
POS     EQU 7
DATA    EQU $0100        ; TRACK IMAGE, 6400 BYTES

KERNEL  EQU $DB00

START   LDA ,X+
        SUBA #'0
        CMPA #3
        BHI USAGE
        STA <DRIVE
F1      LDA ,X+          ; /S
        BEQ F2
        CMPA #'S
        BNE F1
        INC <SYSTEM
F2      LEAX ASK,PCR
        JSR PUTS
        LDA <DRIVE
        ADDA #'0
        JSR PUTC
        LEAX ASK2,PCR
        JSR PUTS
        JSR GETC
        JSR PUTC
        JSR PUTNL
        ANDA #$5F
        CMPA #'Y
        BNE QUIT
        CLR <TRACK
F3      LBSR IMAGE       ; WRITE THE TRACK
        LDA #2
        STA <REQ
        LBSR DISK
        LBSR VERIFY
        LDA #'.
        JSR PUTC
        INC <TRACK
        LDA <TRACK
        CMPA #35
        BNE F3
        JSR PUTNL
        TST <SYSTEM
        BEQ F4
        BSR SYSGEN
F4      LEAX OK,PCR
        JSR PUTS
QUIT    RTS
USAGE   LEAX HOW,PCR
        JSR PUTS
        LDB #1
        JMP EXIT

; KERNEL TO TRACKS 34 AND 33, GRANULES 64-67 TAKEN
SYSGEN  LDX #KERNEL
        STX <BUFFER
        LDA #1
        STA <REQ
        LDA #34
        BSR WRTRK
        LDA #33
        BSR WRTRK
        LEAX DATA,U
        STX <BUFFER
        LDB #68
        LDA #$FF
G1      STA ,X+
        DECB
        BNE G1
        LDD #$C9C9
        STD -4,X
        STD -2,X
        LDB #188
G2      CLR ,X+
        DECB
        BNE G2
        LDA #17
        STA <TRACK
        LDA #2
        STA <SECTOR
        BRA DISK
WRTRK   STA <TRACK
        LDA #1
W1      STA <SECTOR
        BSR DISK
        INC <BUFFER
        LDA <SECTOR
        INCA
        CMPA #19
        BNE W1
        RTS

DISK    LEAX REQ,U
        JSR DISKIO
        BCS ERROR
        RTS
ERROR   JSR PUTNL
        JSR PERROR
        LDB #1
        JMP EXIT

; READ BACK EVERY SECOND SECTOR, THEN THE OTHERS
VERIFY  CLR <REQ
        CLR <POS
V1      LEAY ORDER,PCR
        LDB <POS
        LDA B,Y
        STA <SECTOR
        BSR DISK
        LDB <POS
        ADDB #2
        STB <POS
        CMPB #18
        BLO V1
        BHI V2
        LDB #1
        STB <POS
        BRA V1
V2      RTS

; ALL BYTES OF TRACK <TRACK
IMAGE   LEAX DATA,U
        STX <BUFFER
        LDD #$4E20       ; GAP: 32 TIMES $4E
        BSR FILL
        CLR <POS
I1      LDD #$0008
        BSR FILL
        LDD #$F503       ; SYNC MARKS
        BSR FILL
        LDA #$FE         ; SECTOR ID
        STA ,X+
        LDA <TRACK
        CLRB
        STD ,X++
        LEAY ORDER,PCR
        LDB <POS
        LDA B,Y
        LDB #1
        STD ,X++
        LDD #$F701       ; CHECKSUM
        BSR FILL
        LDD #$4E16
        BSR FILL
        LDD #$000C
        BSR FILL
        LDD #$F503
        BSR FILL
        LDD #$FB01       ; DATA, 256 TIMES $FF
        BSR FILL
        LDD #$FF00
        BSR FILL
        LDD #$F701
        BSR FILL
        LDD #$4E18
        BSR FILL
        INC <POS
        LDA <POS
        CMPA #18
        BNE I1
        LDD #$4EFF       ; UP TO THE INDEX HOLE
        BSR FILL
; B TIMES A, B = 0: 256 TIMES
FILL    STA ,X+
        DECB
        BNE FILL
        RTS

ORDER   FCB 1,12,5,16,9,2,13,6,17
        FCB 10,3,14,7,18,11,4,15,8
ASK     FCC "ERASE THE DISK IN DRIVE ",0
ASK2    FCC " (Y/N)? ",0
OK      FCC "FORMATTED",13,0
HOW     FCC "FORMAT N [/S]",13,0
PEND
