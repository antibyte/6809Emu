; PRIMES - PRINT PRIME NUMBERS UNTIL BREAK
; TRY PRIMES & OR PRIMES 500 >P.TXT &

        ORG 0
        FCC "TX"
        FDB PEND,START,256

LIMIT   EQU 0
NUMBER  EQU 2
DIVISOR EQU 4

START   LDD #0
        STD <LIMIT
S1      LDB ,X+          ; LIMIT AS DECIMAL NUMBER
        SUBB #'0
        CMPB #9
        BHI S2
        PSHS B
        LDD <LIMIT
        ASLB             ; TIMES 10
        ROLA
        ASLB
        ROLA
        ADDD <LIMIT
        ASLB
        ROLA
        ADDB ,S+
        ADCA #0
        STD <LIMIT
        BRA S1
S2      LDD #2
P1      STD <NUMBER
        LDX #2
P2      STX <DIVISOR
        LDD <NUMBER
        CMPX <NUMBER
        BEQ FOUND
P3      SUBD <DIVISOR    ; REMAINDER BY SUBTRACTION
        BEQ NEXT
        BCC P3
        LEAX 1,X
        BRA P2
FOUND   JSR PUTDEC
        LDA #32
        JSR PUTC
NEXT    LDD <NUMBER
        ADDD #1
        LDX <LIMIT       ; 0 = NO LIMIT
        BEQ P1
        CMPD <LIMIT
        BLS P1
        JSR PUTNL
        RTS
PEND
