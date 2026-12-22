; CLOCK - TIME OF DAY IN THE UPPER RIGHT CORNER
; CLOCK & RUNS BESIDE EVERYTHING ELSE

        ORG 0
        FCC "TX"
        FDB PEND,START,256

NOW     EQU 0            ; HOUR, MINUTE, SECOND

START   JSR SCREEN
        LEAY 24,X
LOOP    LEAX NOW,U
        JSR GETTIM
        LDA ,X
        BSR TWO
        LDA #$3A         ; INVERSE COLON
        STA 2,Y
        LDA 1,X
        LEAY 3,Y
        BSR TWO
        LDA #$3A
        STA 2,Y
        LDA 2,X
        LEAY 3,Y
        BSR TWO
        LEAY -6,Y
        LDD #20
        JSR SLEEP
        BRA LOOP
TWO     LDB #$2F         ; TENS
T1      INCB
        SUBA #10
        BCC T1
        ADDA #$3A        ; ONES, INVERSE DIGITS
        STB ,Y
        STA 1,Y
        RTS
PEND
