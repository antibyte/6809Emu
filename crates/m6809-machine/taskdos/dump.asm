; DUMP NAME         - FILE IN HEX AND TEXT
; DUMP $ADR [$LEN]  - MEMORY

        ORG 0
        FCC "TX"
        FDB PEND,START,512

HANDLE  EQU 0
ADDR    EQU 1
COUNT   EQU 3            ; BYTES IN THIS LINE
LEFT    EQU 5            ; MEMORY LEFT
BUFFER  EQU 8

START   LDA #1
        JSR MORE
        LDD #0
        STD <ADDR
        LDA ,X
        CMPA #'$
        BEQ MEMORY
        CLRA
        JSR OPEN
        BCS ERROR
        STA <HANDLE
D1      LEAX BUFFER,U
        LDY #8
        LDB <HANDLE
        JSR FREAD
        BCS D2
        STY <COUNT
        BSR LINE
        BRA D1
D2      CMPB #1          ; END OF FILE
        BEQ DONE
ERROR   JSR PERROR
        LDB #1
        JMP EXIT
DONE    RTS

MEMORY  BSR HEX
        STD <ADDR
        LDY #$70         ; ONE SCREEN
M1      LDA ,X+
        CMPA #32
        BEQ M1
        CMPA #'$
        BNE M2
        LEAX -1,X
        BSR HEX
        TFR D,Y
M2      STY <LEFT
M3      LDD <LEFT
        BEQ DONE
        CMPD #8
        BLO M4
        LDD #8
M4      STD <COUNT
        LDX <ADDR
        BSR LINE
        LDD <LEFT
        SUBD <COUNT
        STD <LEFT
        BRA M3

; $HEX AT X > D
HEX     LDD #0
        PSHS D
        LEAX 1,X
H1      LDA ,X
        SUBA #'0
        CMPA #9
        BLS H2
        SUBA #7
        CMPA #10
        BLO H3
        CMPA #15
        BHI H3
H2      LEAX 1,X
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
        BRA H1
H3      PULS D,PC

; COUNT BYTES AT X, ADDRESS ADDR
LINE    LDA <ADDR
        JSR PUTHEX
        LDA <ADDR+1
        JSR PUTHEX
        PSHS X
        CLRB
L1      BITB #3          ; GAP EVERY 4 BYTES
        BNE L2
        BSR SPACE
L2      CMPB <COUNT+1
        BHS L3
        LDA ,X+
        JSR PUTHEX
        BRA L4
L3      BSR SPACE
        BSR SPACE
L4      INCB
        CMPB #8
        BNE L1
        BSR SPACE
        PULS X
        CLRB
L5      LDA ,X+
        ANDA #$7F
        CMPA #32
        BHS L6
        LDA #'.
L6      JSR PUTC
        INCB
        CMPB <COUNT+1
        BNE L5
        JSR PUTNL
        LDD <ADDR
        ADDD <COUNT
        STD <ADDR
        RTS
SPACE   LDA #32
        JMP PUTC
PEND
