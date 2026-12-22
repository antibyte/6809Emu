; BACKUP N M - COPIES THE WHOLE DISK IN
; DRIVE N TO THE ONE IN DRIVE M, WHICH
; MUST BE FORMATTED. EMPTY TRACKS ARE
; SKIPPED.

        ORG 0
        FCC "TX"
        FDB PEND,START,$0300

FROM    EQU 0
TO      EQU 1
REQ     EQU 2            ; OPERATION, DRIVE, TRACK, SECTOR, BUFFER
TRACK   EQU 8            ; NEXT ONE TO LOOK AT
BUF     EQU 9
ROOM    EQU 11           ; TRACKS THAT FIT INTO THE MEMORY
COUNT   EQU 12           ; TRACKS IN THE MEMORY
LEFT    EQU 13
BASE    EQU 14
LIST    EQU $20          ; THEIR NUMBERS
FAT     EQU $0100
TRKPG   EQU 18           ; PAGES IN A TRACK

START   STU <BASE
        BSR DIGIT
        STA <FROM
        BSR DIGIT
        STA <TO
        CMPA <FROM
        BEQ USAGE
        LEAX M_ASK1,PCR
        JSR PUTS
        ADDA #'0
        JSR PUTC
        LEAX M_ASK2,PCR
        JSR PUTS
        JSR GETC
        JSR PUTC
        JSR PUTNL
        ANDA #$5F
        CMPA #'Y
        BNE A9
        LDA #9           ; MEMORY FOR AS MANY TRACKS AS POSSIBLE
A1      DECA
        LDB #10
        TSTA
        BEQ FAIL
        STA <ROOM
        LDB #TRKPG
        MUL
        TFR B,A
        CLRB
        JSR ALLOC
        LDA <ROOM
        BCS A1
        STX <BUF
        LDA <FROM        ; WHICH TRACKS ARE USED?
        LDB #17
        STD <REQ+1
        LDA #2
        STA <REQ+3
        LEAX FAT,U
        STX <REQ+4
        LEAX REQ,U
        JSR DISKIO
        BCS FAIL
A2      LBSR LOAD
        TST <COUNT
        BEQ A8
        LBSR STORE
        BRA A2
A8      JSR PUTNL
        LEAX M_DONE,PCR
        JSR PUTS
A9      RTS

; DRIVE NUMBER AT X > A
DIGIT   LDA ,X+
        CMPA #32
        BEQ DIGIT
        SUBA #'0
        CMPA #3
        BHI USAGE
        LDB ,X
        CMPB #':
        BNE B1
        LEAX 1,X
B1      RTS

USAGE   LEAX M_USAGE,PCR
        JSR PUTS
        BRA FAIL1
FAIL    JSR PUTNL
        JSR PERROR
FAIL1   LDB #1
        JMP EXIT

; READ TRACKS UNTIL THE MEMORY IS FULL
LOAD    CLR <COUNT
C1      LDA <COUNT
        CMPA <ROOM
        BEQ C9
        LDA <TRACK
        CMPA #35
        BEQ C9
        INC <TRACK
        CMPA #17         ; THE DIRECTORY ALWAYS
        BEQ C3
        TFR A,B
        BLO C2
        DECB
C2      ASLB             ; ITS TWO GRANULES
        LEAX FAT,U
        ABX
        LDB ,X
        ANDB 1,X
        INCB
        BEQ C1           ; BOTH ARE FREE
C3      LDB <COUNT
        LEAX LIST,U
        STA B,X
        INC <COUNT
        CLR <REQ
        PSHS A
        LDA <FROM
        STA <REQ+1
        PULS A
        BSR ONE
        LDA #'.
        JSR PUTC
        BRA C1
C9      RTS

; WRITE THEM
STORE   CLR <LEFT
D1      LDB <LEFT
        LEAX LIST,U
        LDA B,X
        INC <LEFT
        PSHS A
        LDD #$0100
        STA <REQ
        LDA <TO
        STA <REQ+1
        PULS A
        LDB <LEFT
        BSR ONE1
        LDA #'+
        JSR PUTC
        LDA <LEFT
        CMPA <COUNT
        BNE D1
        RTS

; TRACK A FROM OR TO PLACE COUNT (OR B) IN THE MEMORY
ONE     LDB <COUNT
ONE1    STA <REQ+2
        DECB
        LDA #TRKPG
        MUL
        TFR B,A
        CLRB
        ADDD <BUF
        STD <REQ+4
        LDA #1
        STA <REQ+3
E1      LEAX REQ,U
        JSR DISKIO
        LBCS FAIL
        INC <REQ+4
        INC <REQ+3
        LDA <REQ+3
        CMPA #19
        BNE E1
        RTS

M_USAGE FCC "BACKUP FROM TO (DRIVES 0-3)",13,0
M_ASK1  FCC "ALL FILES IN DRIVE ",0
M_ASK2  FCC " WILL BE",13
        FCC "REPLACED. GO ON (Y/N)? ",0
M_DONE  FCC "DONE",13,0
PEND    EQU *
