; ---- shell ----
; Every console has one. Commands run as programs of their own, the built-in
; ones (but KILL) as well, so that BREAK, & and > work with all of them. SPAWN
; finds out which it is.

SHIN    EQU 0            ; direct page of the shell: file it reads commands from
SHLINE  EQU $20

; DO NAME: one more shell, which takes its commands from NAME.BAT
DOC     LDU #BATTYP
        JSR OPENT
        LBCS FAIL
        BRA SH0

SHELL   LDX #BANNER
        JSR PUTS
        LDX CURP
        LDA P_CON,X      ; the first screen starts with AUTO.BAT
        BNE SH1
        LDX #AUTON
        JSR OPEN
        BCS SH1
SH0     STA <SHIN
SH1     JSR GETCUR       ; prompt on a new line
        TSTB
        BEQ SH2
        JSR PUTNL
SH2     LDX CURP
        LDA P_CON,X
        ADDA #'1
        JSR PUTC
        LDA #32
        JSR PUTC
        LDA P_DRV,X
        ADDA #'0
        JSR PUTC
        LDX #PROMPT
        JSR PUTS
        TFR DP,A
        LDB #SHLINE
        TFR D,X
        LDB <SHIN
        BNE SHBAT
        LDB #80
        JSR GETLIN
        BCS SH1
SHDO    CLRA
        JSR SPAWN
        BCS SHERR
        TSTA
        BEQ SH1
        TSTB
        BNE SHBG
        JSR WAIT
        INCB             ; $FF: stopped by BREAK
        BNE SH1
        LDX #BREAKM
        JSR PUTS
        LDA <SHIN
        BEQ SH1
SHEND   LDA <SHIN        ; end of the file
        JSR CLOSE
        CLR <SHIN
        LDX CURP
        LDA P_SYS,X
        BNE SH1
        RTS
SHERR   JSR PERROR
        BRA SH1
SHBG    PSHS A
        LDX #BGMSG
        JSR PUTS
        CLRA
        PULS B
        JSR PUTDEC
        JSR PUTNL
        BRA SH1
SHBAT   PSHS X
SHB1    LDB <SHIN
        JSR FGETC
        BCS SHB3
        CMPA #10
        BEQ SHB1
        CMPA #13
        BEQ SHB4
        STA ,X+
        TFR X,D
        CMPB #SHLINE+90
        BLO SHB1
        LEAX -1,X
        BRA SHB1
SHB3    CMPX ,S          ; end of the file: nothing more?
        BNE SHB4
        LEAS 2,S
        BRA SHEND
SHB4    CLR ,X
        PULS X
        JSR PUTS
        JSR PUTNL
        LDA ,X
        CMPA #';         ; comment
        LBEQ SH1
        BRA SHDO

BANNER  FCC "TASKDOS 1.4 - TRY HELP OR MC",13,0
PROMPT  FCC ":>",0
BREAKM  FCC "BREAK",13,0
BGMSG   FCC "TASK ",0
AUTON   FCC "0:AUTO.BAT",0
BATTYP  FCC "BAT"

CMDTAB  FCC "DIR  "
        FDB DIR
        FCC "TYPE "
        FDB TYPE
        FCC "COPY "
        FDB COPY
        FCC "DEL  "
        FDB DEL
        FCC "REN  "
        FDB REN
        FCC "ECHO "
        FDB ECHO
        FCC "PS   "
        FDB PS
        FCC "KILL "
        FDB KILLC
        FCC "MEM  "
        FDB MEM
        FCC "TIME "
        FDB TIME
        FCC "CLS  "
        FDB CLS
        FCC "DO   "
        FDB DOC
        FCC "SAY  "
        FDB SAYC
        FCC "HELP "
        FDB HELP
        FCC "BYE  "
        FDB BYE
        FCB 0

; Skip blanks at X > A=next character, zero flag: end of the line
SKIP    LDA ,X+
        CMPA #32
        BEQ SKIP
        LEAX -1,X
        TSTA
        RTS

; Behind the word at X and the blanks after it
SKIPWD  LDA ,X
        CMPA #'!
        BLO SKIP
        LEAX 1,X
        BRA SKIPWD

UPPER   CMPA #96
        BLO UP1
        SUBA #32
UP1     RTS

; Number at X > D; carry: there is none
GETNUM  LDA ,X
        SUBA #'0
        CMPA #9
        BHI GN2
        LDD #0
        PSHS D
GN1     LDB ,X
        SUBB #'0
        CMPB #9
        BHI GN3
        LEAX 1,X
        PSHS B
        LDD 1,S          ; times ten
        ASLB
        ROLA
        ASLB
        ROLA
        ADDD 1,S
        ASLB
        ROLA
        ADDB ,S+
        ADCA #0
        STD ,S
        BRA GN1
GN3     ANDCC #$FE
        PULS D,PC
GN2     ORCC #1
        RTS

; D with at least three places
PUT3    PSHS A
        CMPD #100
        BHS PU2
        CMPD #10
        BHS PU1
        LDA #32
        JSR PUTC
PU1     LDA #32
        JSR PUTC
PU2     PULS A
        JMP PUTDEC

; End with the error B
FAIL    JSR PERROR
        LDB #1
        JMP EXIT

; ---- directory search (FFIRST, FNEXT) ----
; Uses the first 20 bytes of the direct page and the page behind it.
DVDRV   EQU 0
DVPAT   EQU 1            ; name with ?
DVREQ   EQU 12           ; disk request: operation, drive, track, sector, buffer
DVSEC   EQU 15
DVBUF   EQU 16
DVIDX   EQU 18
DVCNT   EQU 19

; X=arguments > X behind the name; no name at all means all files
FFIRST  PSHS D,X,Y
        JSR LOCK
        JSR PARSNM
        PSHS CC,B
        STX 4,S
        LDX #FDRV
        TFR DP,A
        CLRB
        TFR D,Y
        LDB #12
DI1     LDA ,X+
        STA ,Y+
        DECB
        BNE DI1
        LEAY -12,Y
        PULS CC,B
        JSR UNLOCK
        BCC DI3
        STB 1,S
        LDA <DVPAT
        CMPA #32
        ORCC #1
        BNE DI4
        LEAY DVPAT,Y
        LDD #$3F0B       ; 11 question marks
DI2     STA ,Y+
        DECB
        BNE DI2
DI3     CLR <DVREQ
        LDA <DVDRV
        LDB #17
        STD <DVREQ+1
        LDA #2
        STA <DVSEC
        TFR DP,A
        INCA
        CLRB
        STD <DVBUF
        STB <DVCNT
        LDB #8
        STB <DVIDX
        ANDCC #$FE
DI4     PULS D,X,Y,PC

FNEXT   PSHS D,Y
        BSR DIRNXT
        BCC DI5
        STB 1,S
DI5     PULS D,Y,PC

; Next matching file > X=directory entry; carry: B=0 no more, else error
DIRNXT  LDB <DVIDX
        CMPB #8
        BLO DN1
        INC <DVSEC
        LDA <DVSEC
        CMPA #12
        BEQ DN5
        TFR DP,A
        LDB #DVREQ
        TFR D,X
        JSR DISKIO
        BCS DN6
        CLRB
DN1     TFR B,A
        INCA
        STA <DVIDX
        LDA #32
        MUL
        ADDD <DVBUF
        TFR D,X
        LDA ,X
        BEQ DIRNXT
        CMPA #$FF
        BEQ DN5
        TFR DP,A
        LDB #DVPAT
        TFR D,Y
        LDB #11
        PSHS X
DN2     LDA ,Y+
        CMPA ,X+
        BEQ DN3
        CMPA #'?
        BNE DN4
DN3     DECB
        BNE DN2
        INC <DVCNT
        ANDCC #$FE
        PULS X,PC
DN4     PULS X
        BRA DIRNXT
DN5     CLRB
        ORCC #1
DN6     RTS

; For the commands: errors end the program.
DIRINI  JSR FFIRST
        BCC DN6
        JMP FAIL
DIRNEX  BSR DIRNXT
        BCC DN6
        TSTB
        BNE DN7
        COMA             ; carry
        RTS
DN7     JMP FAIL

; ---- DIR ----
DRFAT   EQU 20

DIR     LDA #1
        JSR MORE
        BSR DIRINI
        LDA <DVPAT+8     ; DIR NAME means NAME.*
        CMPA #32
        BNE DR1
        LDD #$3F3F
        STD <DVPAT+8
        STA <DVPAT+10
DR1     TFR DP,A         ; granule table behind the directory buffer
        INCA
        INCA
        CLRB
        STD <DRFAT
        STD <DVBUF
        TFR DP,A
        LDB #DVREQ
        TFR D,X
        JSR DISKIO
        LBCS FAIL
        LDD <DRFAT
        DECA
        STD <DVBUF
        LDX #DIRM1
        JSR PUTS
        LDA <DVDRV
        ADDA #'0
        JSR PUTC
        LDX #DIRM2
        JSR PUTS
DR2     BSR DIRNEX
        BCS DR6
        LDB #8
        BSR DRNAME
        LDA #'.
        JSR PUTC
        LDB #3
        BSR DRNAME
        LDA 2,X          ; first granule: count sectors
        CLRB
        LDX <DRFAT
DR3     CMPA #68
        BHS DR4
        LDA A,X
        CMPA #68
        BHS DR4
        INCB
        CMPB #68
        BLO DR3
DR4     ANDA #15
        PSHS A
        LDA #9
        MUL
        ADDB ,S+
        ADCA #0
        ADDD #3
        LSRA
        RORB
        LSRA
        RORB
        JSR PUT3
        LDA #32
        JSR PUTC
        BRA DR2
DRNAME  LDA ,X+
        JSR PUTC
        DECB
        BNE DRNAME
        RTS
DR6     JSR GETCUR
        TSTB
        BEQ DR7
        JSR PUTNL
DR7     LDB <DVCNT
        CLRA
        JSR PUTDEC
        LDX #DIRM3
        JSR PUTS
        LDX <DRFAT       ; free granules
        LDD #$4400
DR8     TST ,X+
        BPL DR9
        PSHS A
        LDA -1,X
        INCA
        PULS A
        BNE DR9
        INCB
DR9     DECA
        BNE DR8
        LDA #9
        MUL
        LSRA
        RORB
        LSRA
        RORB
        JSR PUTDEC
        LDX #DIRM4
        JSR PUTS
        RTS
DIRM1   FCC "DRIVE ",0
DIRM2   FCC ", SIZES IN K",13,0
DIRM3   FCC " FILES, ",0
DIRM4   FCC "K FREE",13,0

; ---- TYPE ----
TYPE    CLRA
        JSR OPEN
        LBCS FAIL
        TFR A,B
        LDA #1
        JSR MORE
TY1     JSR FGETC
        BCS TY2
        JSR PUTC
        BRA TY1
TY2     CMPB #E_EOF
        LBNE FAIL
        RTS

; ---- COPY ----
CPDST   EQU 20           ; destination
CPBUF   EQU 22
CPIN    EQU 24
CPOUT   EQU 25
CPMODE  EQU 26           ; 1: only a drive is given
CPNAM   EQU $20          ; "n:NAME.TYP" of the source and the copy
CPNAM2  EQU $30

COPY    JSR DIRINI
        JSR SKIP
        LDB #E_NAME
        TSTA
        LBEQ FAIL
        STX <CPDST
        CLR <CPMODE
        LDA 1,X
        CMPA #':
        BNE CO1
        LDA 2,X
        CMPA #'!
        BHS CO1
        INC <CPMODE
CO1     LDD #4096
        JSR ALLOC
        LBCS FAIL
        STX <CPBUF
CO2     JSR DIRNEX
        BCS CO8
        LDA <DVDRV
        ADDA #'0
        LDB #CPNAM
        BSR CPNAME
        LDY <CPDST
        LDA ,Y
        LDB #CPNAM2
        BSR CPNAME
        LDB #CPNAM
        BSR CPADR
        JSR PUTS
        JSR PUTNL
        CLRA
        JSR OPEN
        LBCS FAIL
        STA <CPIN
        LDX <CPDST
        TST <CPMODE
        BEQ CO4
        LDB #CPNAM2
        BSR CPADR
CO4     LDA #1
        JSR OPEN
        LBCS FAIL
        STA <CPOUT
CO5     LDX <CPBUF
        LDY #4096
        LDB <CPIN
        JSR FREAD
        BCS CO6
        LDB <CPOUT
        JSR FWRITE
        LBCS FAIL
        BRA CO5
CO6     CMPB #E_EOF
        LBNE FAIL
        LDA <CPIN
        JSR CLOSE
        LDA <CPOUT
        JSR CLOSE
        LBCS FAIL
        TST <CPMODE      ; a new name is good for one file only
        BNE CO2
CO8     LDB #E_FIND
        TST <DVCNT
        LBEQ FAIL
        RTS
CPADR   TFR DP,A
        TFR D,X
        RTS

; "n:NAME.TYP" of the directory entry X in the direct page at B; A=drive
CPNAME  PSHS A,X
        TFR DP,A
        TFR D,Y
        LDA ,S
        STA ,Y+
        LDA #':
        STA ,Y+
        LDB #8
        BSR CN1
        LDA #'.
        STA ,Y+
        LDB #3
        BSR CN1
        CLR ,Y
        PULS A,X,PC
CN1     LDA ,X+
        CMPA #32
        BEQ CN2
        STA ,Y+
CN2     DECB
        BNE CN1
        RTS

; ---- DEL, REN ----
DEL     STX <0
DE1     LDA ,X+
        BEQ DE3
        CMPA #'*
        BEQ DE2
        CMPA #'?
        BNE DE1
DE2     LDX #DELM1       ; several files: ask
        JSR PUTS
        JSR GETC
        JSR PUTC
        JSR PUTNL
        JSR UPPER
        CMPA #'Y
        BNE DE6
DE3     CLR <2
DE4     LDX <0
        JSR DELETE
        BCS DE5
        INC <2
        BRA DE4
DE5     CMPB #E_FIND
        LBNE FAIL
        TST <2
        LBEQ FAIL
        LDB <2
        CLRA
        JSR PUTDEC
        LDX #DELM2
        JMP PUTS
DE6     RTS
DELM1   FCC "DELETE THESE FILES (Y/N)? ",0
DELM2   FCC " FILE(S) DELETED",13,0

REN     STX <0
        JSR SKIPWD
        LDB #E_NAME
        TSTA
        LBEQ FAIL
        LEAY ,X
        LDX <0
        JSR RENAME
        LBCS FAIL
        RTS

ECHO    JSR PUTS
        JMP PUTNL

SAYC    JSR SAY
        LBCS PERROR
        RTS

CLS     LDA #12
        JMP PUTC

; ---- PS, KILL, MEM ----
PS      LDX #PSM
        JSR PUTS
        LDY #PTAB
PS1     LDA P_STAT,Y
        BEQ PS8
        LDB P_PID,Y
        CMPB #10
        BHS PS2
        BSR SPACE
PS2     CLRA
        JSR PUTDEC
        BSR SPACE
        LEAX P_NAME,Y
        LDB #8
        JSR DRNAME
        BSR SPACE
        LDA P_CON,Y
        ADDA #'1
        JSR PUTC
        BSR SPACE
        LDA P_STAT,Y
        LDB #0
        CMPA #SLEEPS
        BLO PS4
        LDB #5
        CMPA #WAITS
        BNE PS4
        LDA P_EVT,Y
        LDB #5
        MUL
        ADDB #5
PS4     LDX #STATES
        ABX
        LDB #5
        JSR DRNAME
        BSR SPACE
        LDD P_CPUS,Y
        JSR PUT3
        LDA #'S
        JSR PUTC
        BSR SPACE
        LDA P_PID,Y      ; count its pages
        LDX #MMAP+UMEM
        CLR ,-S
PS5     LDB ,X+
        ANDB #$7F
        PSHS A
        CMPB ,S+
        BNE PS6
        INC ,S
PS6     CMPX #MMAP+UMEND
        BNE PS5
        PULS B
        CLRA
        ADDD #3
        LSRB
        LSRB
        JSR PUT3
        LDA #'K
        JSR PUTC
        JSR PUTNL
PS8     LEAY 32,Y
        CMPY #PTEND
        LBNE PS1
        RTS
SPACE   LDA #32
        JMP PUTC
PSM     FCC "ID TASK     C STATE  CPU  MEM",13,0
STATES  FCC "RUN  SLEEPKEY  DISK TASK "

MEM     LDX #MMAP+UMEM
        CLR <0           ; free pages
        CLR <1           ; largest block
        CLR <2
ME1     LDA ,X+
        BEQ ME2
        CLR <2
        BRA ME3
ME2     INC <0
        INC <2
        LDA <2
        CMPA <1
        BLS ME3
        STA <1
ME3     CMPX #MMAP+UMEND
        BNE ME1
        LDB <0
        BSR ME4
        LDX #MEMM1
        JSR PUTS
        LDB <1
        BSR ME4
        LDX #MEMM2
        JMP PUTS
ME4     LSRB
        LSRB
        CLRA
        JMP PUTDEC
MEMM1   FCC "K FREE, LARGEST BLOCK ",0
MEMM2   FCC "K",13,0

; ---- TIME ----
TIME    TST ,X
        BEQ TI5
        LDY #24
        BSR TINUM
        STB <0
        LDA ,X+
        CMPA #':
        BNE TI9
        LDY #60
        BSR TINUM
        STB <1
        LDA ,X
        CMPA #':
        BNE TI4
        LEAX 1,X
        BSR TINUM
        STB <2
TI4     BSR TIBUF
        JMP SETTIM
TI5     BSR TIBUF
        JSR GETTIM
        LDB <0
        BSR TI7
        BSR TI6
        LDB <1
        BSR TI7
        BSR TI6
        LDB <2
        BSR TI7
        JMP PUTNL
TI6     LDA #':
        JMP PUTC
TI7     CLRA
        CMPB #10
        BHS TI8
        LDA #'0
        JSR PUTC
        CLRA
TI8     JMP PUTDEC
TI9     LDB #E_NAME
        JMP FAIL
TIBUF   TFR DP,A
        CLRB
        TFR D,X
        RTS
TINUM   PSHS Y           ; number below Y
        JSR GETNUM
        BCS TI9
        CMPD ,S++
        BHS TI9
        RTS

; ---- HELP, BYE ----
HELP    LDA #1
        JSR MORE
        LDX #HELPM
        JMP PUTS
HELPM   FCC "DIR [N:][NAME]  LIST FILES",13
        FCC "TYPE NAME       SHOW A TEXT",13
        FCC "COPY NAME N:    OR A NEW NAME",13
        FCC "DEL NAME        * ? ALLOWED",13
        FCC "REN OLD NEW     RENAME",13
        FCC "N:              CHANGE DRIVE",13
        FCC "PS  KILL ID     TASKS",13
        FCC "MEM  TIME [HH:MM]  ECHO TEXT",13
        FCC "CLS  BYE        LEAVE TASKDOS",13
        FCC "NAME            RUN NAME.CMD",13
        FCC "...&            IN BACKGROUND",13
        FCC "...>FILE        OUTPUT, >> ADDS",13
        FCC "CLEAR           NEXT SCREEN",13
        FCC "BREAK           STOP PROGRAM",13
        FCC "DO NAME         RUN NAME.BAT",13
        FCC "SAY TEXT        SPEAK",13
        FCC "BASIC [NAME]    PROGRAMMING",13
        FCC "MC              TWO WINDOWS",13
        FCC "MUNCH  BLOCKS   GAMES",13
        FCC "TYPE README.TXT ABOUT THE REST",13,0

BYE     ORCC #$50        ; back to BASIC from code below the ROMs
        CLRA
        TFR A,DP
        STA $FF40
        STA $0071
        LDX #$0120
        LDD #$B7FF       ; STA $FFDE
        STD ,X
        LDD #$DE6E       ; JMP [$FFFE]
        STD 2,X
        LDD #$9FFF
        STD 4,X
        LDA #$FE
        STA 6,X
        JMP ,X
