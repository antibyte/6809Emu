; TaskDOS 1.4 - a small multitasking DOS for the 64K CoCo 2
;
; The kernel image fills the system tracks 34 and 33. The DOS command of Disk
; BASIC loads track 34 to $2600 and jumps to $2602; BOOT moves it to $DB00,
; switches the ROMs off and reads track 33 behind it. So everything BOOT needs
; must lie in the first 4608 bytes.
;
; Memory
;   $0100-$0111  interrupt vectors (the ROM jumps there)
;   $0180-$02FF  process table        $0300-$03FF  open files
;   $0400-$0BFF  four text screens
;   $0C00-$D5FF  programs and buffers, handed out in pages of 256 bytes
;   $D600-$DAFF  page map, sector buffer, file tables, consoles, variables, stack
;   $DB00-$FEFF  kernel and shell; programs call it through the table at $DB10
;
; System calls keep all registers except their results. Carry set means an
; error with its number in B.

NPROC   EQU 12
PTAB    EQU $0180
PTEND   EQU $0300
FTAB    EQU $0300
FTEND   EQU $0400
NOPROC  EQU $0140        ; parent of the shells
UMEM    EQU $0C          ; first page for programs
UMEND   EQU $D6          ; first page behind them
MMAP    EQU $D600
SYSBUF  EQU $D700
FATS    EQU $D800        ; granule tables of the four drives, 68 bytes each
CTAB    EQU $D910
KSTACK  EQU $DB00

; Process table entry
P_STAT  EQU 0            ; 0 free, 1 ready, 2 sleeping, 3 waiting, 4 being made
P_EVT   EQU 1            ; what it waits for
P_SP    EQU 2
P_TIME  EQU 4            ; when to wake up
P_CON   EQU 6            ; console 0-3
P_OUT   EQU 7            ; output: 0 console, else file handle
P_PAR   EQU 8            ; parent
P_KILL  EQU 9            ; to be stopped
P_LOCK  EQU 10           ; not to be stopped now
P_DEAD  EQU 11           ; in EXIT
P_SYS   EQU 12           ; 1 shell, cannot be stopped; 2 gets BREAK as a key
P_DRV   EQU 13           ; current drive
P_MORE  EQU 14           ; pause when the screen is full
P_NOUT  EQU 15           ; output of the next child
P_TOP   EQU 16           ; stack start
P_CODE  EQU 18           ; own exit code
P_RC    EQU 19           ; exit code of the last child
P_CPUT  EQU 20           ; CPU time: ticks and seconds
P_CPUS  EQU 21
P_NAME  EQU 23
P_PID   EQU 31

READY   EQU 1
SLEEPS  EQU 2
WAITS   EQU 3
SETUP   EQU 4

EVKEY   EQU 1
EVLOCK  EQU 2
EVCHLD  EQU 3

; Console
C_SCR   EQU 0
C_POS   EQU 2
C_FG    EQU 4            ; foreground process: gets the keys
C_CUR   EQU 5            ; cursor on
C_BLK   EQU 6            ; cursor cell is inverted now
C_WRAP  EQU 7            ; line ended by itself
C_LINE  EQU 8            ; lines since the last key
C_KH    EQU 9
C_KT    EQU 10
C_KQ    EQU 12

; Open file
F_OWN   EQU 0
F_MODE  EQU 1            ; 0 free, 1 read, 2 write
F_DRV   EQU 2
F_GRAN  EQU 3
F_SEC   EQU 4            ; next sector in the granule
F_FRST  EQU 5
F_PTR   EQU 6
F_REM   EQU 8            ; bytes left (read) or free (write) in the buffer
F_LAST  EQU 10           ; bytes in the last sector
F_BUF   EQU 12
F_ERR   EQU 14
F_NAME  EQU 16

; Variables
CURP    EQU $D990        ; running process, 0 = none
LASTP   EQU $D992
CURPID  EQU $D994
ACON    EQU $D995        ; visible console
ACONP   EQU $D996
TICKW   EQU $D998        ; ticks since the start
SUBSEC  EQU $D99A
HOUR    EQU $D99B
MINUTE  EQU $D99C
SECOND  EQU $D99D
LOST    EQU $D99E        ; ticks that passed during a disk transfer
MOTOR   EQU $D99F        ; ticks until the motor stops
LOCKP   EQU $D9A0        ; owner of the disk
CAPS    EQU $D9A1
KPREV   EQU $D9A2        ; keys down at the last tick, by column
KNOW    EQU $D9AA        ; and now (must follow KPREV)
KBTN    EQU $D9B2
SHIFTF  EQU $D9B3
CLRF    EQU $D9B4        ; CLEAR: 1 down, 2 used with another key
KREP    EQU $D9B5
KCODE   EQU $D9B6
KCOL    EQU $D9B7
KMASK   EQU $D9B8
DOP     EQU $D9B9        ; disk request: 0 read, 1 write, 2 write track
DDRV    EQU $D9BA
DTRK    EQU $D9BB
DSEC    EQU $D9BC
DBUF    EQU $D9BD
DSTAT   EQU $D9BF
DRETRY  EQU $D9C0
DLATCH  EQU $D9C1
DHALT   EQU $D9C2
NMIF    EQU $D9C3
TRKTAB  EQU $D9C4        ; head positions
FDRV    EQU $D9C8        ; parsed file name
FNAM    EQU $D9C9
DIRSEC  EQU $D9D4
DIRPTR  EQU $D9D5
FREES   EQU $D9D7        ; first free directory entry
FREEP   EQU $D9D8
NEWNAM  EQU $D9DA
KRAW    EQU $D9E5        ; keyboard rows with all columns low
DSP     EQU $D9E6        ; stack at the start of the transfer
HOOKT   EQU $D9EA        ; 5 hooks: process or 0, its DP, routine
HTICK   EQU $D9FE        ; ticks since the hooks were called

; Error numbers
E_EOF   EQU 1
E_FIND  EQU 2
E_NAME  EQU 3
E_USE   EQU 4
E_FULL  EQU 5
E_DFULL EQU 6
E_WP    EQU 7
E_IO    EQU 8
E_NODSK EQU 9
E_MEM   EQU 10
E_FILES EQU 11
E_TASKS EQU 12
E_PROG  EQU 13
E_HAND  EQU 14
E_EXIST EQU 15
E_NOTSK EQU 16

        ORG $DB00
KBASE   FCC "OS"
        LBRA BOOT
        FCC "TASKDOS 1.4"

; ---- system calls (names in SYSNAM, same order) ----
JTAB    JMP EXIT         ; B=code: end the program
        JMP PUTC         ; A=character
        JMP PUTS         ; X=text up to a zero byte
        JMP PUTNL
        JMP PUTHEX       ; A=byte
        JMP PUTDEC       ; D=number
        JMP GETC         ; > A=key, waits
        JMP KEY          ; > A=key or 0
        JMP GETLIN       ; X=buffer, B=size > B=length, carry: BREAK
        JMP SETCUR       ; A=row, B=column
        JMP GETCUR       ; > A=row, B=column
        JMP SCREEN       ; > X=address of the text screen
        JMP MORE         ; A=1: pause when the screen is full
        JMP OPEN         ; X=name, A=0 read / 1 write / 2 append > A=handle
        JMP CLOSE        ; A=handle
        JMP FGETC        ; B=handle > A=byte
        JMP FPUTC        ; B=handle, A=byte
        JMP FREAD        ; B=handle, X=buffer, Y=count > Y=count
        JMP FWRITE       ; B=handle, X=buffer, Y=count
        JMP DELETE       ; X=name
        JMP RENAME       ; X=old name, Y=new name
        JMP DISKIO       ; X=operation, drive, track, sector, buffer address
        JMP SPAWN        ; X=command line, A=0 foreground / 1 background
                         ; > A=id (0: done already), B=1 if in the background
        JMP WAIT         ; A=id
        JMP KILL         ; A=id
        JMP SLEEP        ; D=ticks (1/60 s, up to 32767)
        JMP YIELD
        JMP ALLOC        ; D=bytes > X=address
        JMP FREE         ; X=address
        JMP RESIZE       ; X=address, D=bytes: change a block where it lies
        JMP TICKS        ; > D
        JMP GETTIM       ; X=buffer for hour, minute, second
        JMP SETTIM       ; X=hour, minute, second
        JMP PERROR       ; B=error number: print the message
        JMP BREAK        ; A=1: BREAK is key 3 and does not end the program
        JMP SYSTAB       ; > X=table of addresses: JTAB, SYSNAM, PTAB, CTAB, MMAP
        JMP DRIVE        ; A=0-3: new current drive > A=current drive
        JMP ABORT        ; A=handle: give up a file that was opened for writing
        JMP FFIRST       ; X=name with * and ?: start a search
        JMP FNEXT        ; > X=directory entry; carry: B=0 no more, else error
                         ; both use DP:0-19 and the page behind DP
        JMP VOPEN        ; X=values of the registers 0-7: take the video chip
        JMP VCLOSE
        JMP VREG         ; A=value, B=register
        JMP VWRITE       ; X=memory, U=video address, Y=count
        JMP VREAD        ; U=video address, X=memory, Y=count
        JMP VFILL        ; X=video address, Y=count, A=byte
        JMP VSYNC        ; > A=status
        JMP HELD         ; > A=1 up, 2 down, 4 left, 8 right, 16 space
        JMP AOPEN        ; take the sound chip
        JMP ACLOSE
        JMP AREG         ; A=value, B=register
        JMP SAY          ; X=text to be spoken
        JMP TALKS        ; > A=0: silent
        JMP HOOK         ; X=routine called 60 times per second, 0: none any more
JTEND

; ---- interrupts ----

IRQ     LDA $FF03
        BMI IRQ1
        LDA $FF00        ; not the field sync
        RTI
IRQ1    LDX CURP
        BEQ IRQ2
        STS P_SP,X
IRQ2    LDS #KSTACK
        LDA $FF02        ; acknowledge
        JSR TICK

; Run the next ready process. Interrupts are masked.
SCHED   LDS #KSTACK
        LDX LASTP
        LDB #NPROC
SCH1    LEAX 32,X
        CMPX #PTEND
        BLO SCH2
        LDX #PTAB
SCH2    LDA P_STAT,X
        CMPA #READY
        BEQ SCH3
        DECB
        BNE SCH1
        LDX #0           ; nobody: wait for the next tick
        STX CURP
        CLR CURPID
        ANDCC #$EF
        SYNC
        ORCC #$50
        BRA SCHED
SCH3    STX LASTP
        STX CURP
        LDA P_PID,X
        STA CURPID
        LDA P_KILL,X
        BEQ SCH4
        LDA P_LOCK,X
        BNE SCH4
        CLR P_KILL,X     ; stop it
        INC P_DEAD,X
        LDS P_TOP,X
        ANDCC #$EF
        LDB #$FF
        JMP EXIT
SCH4    LDS P_SP,X
        RTI

; Leave the processor; the caller has masked interrupts and set P_STAT.
; It continues behind the JSR.
SWITCH  PSHS CC,D,DP,X,Y,U
        LDA ,S
        ORA #$80         ; a complete interrupt frame
        STA ,S
        LDX CURP
        STS P_SP,X
        BRA SCHED

YIELD   PSHS CC
        ORCC #$50
        BSR SWITCH
        PULS CC,PC

; Wait for event A. The caller has masked interrupts.
BLOCK   PSHS A,X
        LDX CURP
        STA P_EVT,X
        LDA #WAITS
BLOCK1  TST P_KILL,X
        BEQ BLOCK2
        TST P_LOCK,X
        BNE BLOCK2
        LDA #READY       ; about to be stopped: SCHED does it
BLOCK2  STA P_STAT,X
        BSR SWITCH
        PULS A,X,PC

; D=ticks. Without a process (at boot) it counts field syncs itself.
SLEEP   PSHS CC,D,X
        ORCC #$50
        LDX CURP
        BEQ SLP2
        ADDD TICKW
        STD P_TIME,X
        LDA #SLEEPS
        BSR SLP1
        PULS CC,D,X,PC
SLP1    PSHS A,X
        BRA BLOCK1
SLP2    LDX 1,S
SLP3    LDA $FF03
        BPL SLP3
        LDA $FF02
        LEAX -1,X
        BNE SLP3
        PULS CC,D,X,PC

; Make everybody ready who waits for event A.
WAKE    PSHS B,X
        LDX #PTAB
WK1     LDB P_STAT,X
        CMPB #WAITS
        BNE WK2
        CMPA P_EVT,X
        BNE WK2
        LDB #READY
        STB P_STAT,X
WK2     LEAX 32,X
        CMPX #PTEND
        BLO WK1
        PULS B,X,PC

; One program at a time uses the disk and the file tables.
LOCK    PSHS CC,A,X
        ORCC #$50
        LDX CURP
        BEQ LK3
LK1     LDA LOCKP
        BEQ LK2
        LDA #EVLOCK
        BSR BLOCK
        BRA LK1
LK2     LDA CURPID
        STA LOCKP
        INC P_LOCK,X
LK3     PULS CC,A,X,PC

UNLOCK  PSHS CC,A,X
        ORCC #$50
        LDX CURP
        BEQ LK3
        CLR LOCKP
        DEC P_LOCK,X
        LDA #EVLOCK
        BSR WAKE
        PULS CC,A,X,PC

NMI     LDA NMIF
        BEQ NMI1
        CLR NMIF
        LDA $FF48        ; end of the transfer in DRUN
        STA DSTAT
        LDS DSP
        RTS
NMI1    RTI

; SWI, SWI2, SWI3: stop the program.
TRAP    ANDCC #$EF
        LDX #TRAPM
        JSR PUTS
        LDX 10,S
        TFR X,D
        JSR PUTHEX
        TFR B,A
        JSR PUTHEX
        JSR PUTNL
        LDB #$FE
        JMP EXIT
TRAPM   FCC "SWI BEFORE ",0

; ---- 60 times per second ----

TICK    LDB LOST
        CLR LOST
        INCB
        STB HTICK
        PSHS B
        CLRA
        ADDD TICKW
        STD TICKW
        LDX CURP         ; CPU time of the running process
        BEQ TK1
        INC P_CPUT,X
        LDA P_CPUT,X
        CMPA #60
        BLO TK1
        CLR P_CPUT,X
        LDD P_CPUS,X
        ADDD #1
        STD P_CPUS,X
TK1     PULS A           ; time of day
        ADDA SUBSEC
        CMPA #60
        BLO TK3
        SUBA #60
        INC SECOND
        LDB SECOND
        CMPB #60
        BLO TK3
        CLR SECOND
        ADDA #5          ; a minute has 3595 fields, not 3600
        INC MINUTE
        LDB MINUTE
        CMPB #60
        BLO TK3
        CLR MINUTE
        INC HOUR
        LDB HOUR
        CMPB #24
        BLO TK3
        CLR HOUR
TK3     STA SUBSEC
        LDA MOTOR
        BEQ TK4
        DECA
        STA MOTOR
        BNE TK4
        STA $FF40        ; motor off
TK4     LDX #PTAB        ; wake the sleepers
TK5     LDA P_STAT,X
        CMPA #SLEEPS
        BNE TK6
        LDD TICKW
        SUBD P_TIME,X
        BMI TK6
        LDA #READY
        STA P_STAT,X
TK6     LEAX 32,X
        CMPX #PTEND
        BLO TK5
        CLR $FF02        ; what DRTICK compares with; a key that goes down
        LDA $FF00        ; from here on is new for it
        STA KRAW
        BSR KSCAN
        LDY #HOOKT       ; routines of the programs
TK8     LDD ,Y
        TSTA
        BEQ TK9
        TFR B,DP
        LDA HTICK
        PSHS Y
        JSR [2,Y]
        PULS Y
TK9     LEAY 4,Y
        CMPY #HOOKT+20
        BNE TK8
        LDU ACONP        ; blink the cursor
        LDA C_CUR,U
        BEQ TK7
        LDA TICKW+1
        ANDA #15
        BNE TK7
CURINV  LDA [C_POS,U]
        EORA #$40
        STA [C_POS,U]
        COM C_BLK,U
TK7     RTS

; Undo the inverted cursor cell of console U.
CUROFF  TST C_BLK,U
        BEQ TK7
        PSHS A
        BSR CURINV
        PULS A,PC

; ---- keyboard ----

KSCAN   LDA #$FF         ; no column: only joystick buttons pull rows low
        STA $FF02
        LDA $FF00
        COMA
        STA KBTN
        LDU #KNOW
        LDB #$FE
KS1     STB $FF02
        LDA $FF00
        ORA KBTN
        COMA
        ANDA #$7F
        STA ,U+
        ORCC #1
        ROLB
        BCS KS1
        LDA KNOW+7
        TFR A,B
        ANDB #$40
        STB SHIFTF
        ANDA #$3F
        STA KNOW+7
        LDU #KPREV       ; keys that went down since the last tick
        CLRB
KS2     LDA ,U
        COMA
        ANDA 8,U
        BEQ KS5
        STB KCOL
        PSHS B
        LDB #1
        STB KMASK
        LDB ,S
KS3     LSRA
        BCS KS4
        ASL KMASK
        ADDB #8
        BRA KS3
KS4     PSHS U
        BSR KEYHIT
        PULS U
        PULS B
KS5     LDA 8,U
        STA ,U+
        INCB
        CMPB #8
        BNE KS2
        LDA CLRF         ; CLEAR released alone: next console
        BEQ KS6
        LDB KPREV+1
        ANDB #$40
        BNE KS6
        CLR CLRF
        DECA
        BNE KS6
        LDA ACON
        INCA
        ANDA #3
        JMP SETCON
KS6     LDA KREP         ; auto repeat
        BEQ KS8
        LDX #KPREV
        LDB KCOL
        ABX
        LDB KMASK
        ANDB ,X
        BNE KS7
        STB KREP
        RTS
KS7     DECA
        STA KREP
        BNE KS8
        LDA #4
        STA KREP
        LDA KCODE
        BRA KENQ
KS8     RTS

; Key number B went down.
KEYHIT  CMPB #49
        BNE KH1
        LDA SHIFTF
        BNE KH1
        LDA #1
        STA CLRF
        RTS
KH1     LDX #KEYTAB
        ABX
        LDA ,X
        LDB SHIFTF
        BEQ KH2
        LDA 51,X
KH2     TST CLRF
        BEQ KH5
        LDB #2           ; CLEAR and another key
        STB CLRF
        CMPA #'1
        BLO KH3
        CMPA #'4
        BHI KH3
        SUBA #'1
        BRA SETCON
KH3     ANDA #$1F        ; control code
        BRA KH7
KH5     CMPA #$12        ; SHIFT 0
        BNE KH6
        COM CAPS
        RTS
KH6     CMPA #'A
        BLO KH7
        CMPA #'Z
        BHI KH7
        LDB CAPS         ; lower case (shown inverse) with SHIFT or without CAPS
        BEQ KH7
        TST SHIFTF
        BNE KH7
        ADDA #32
KH7     STA KCODE
        LDB #30
        STB KREP

; Give key A to the visible console.
KENQ    TSTA
        BEQ KS8
        LDU ACONP
        CMPA #3
        BNE KQ1
        LDB C_FG,U       ; BREAK stops the foreground program
        JSR PROCAD
        TST P_SYS,X
        BNE KQ1
        LDB C_KT,U
        STB C_KH,U
        JMP KILL1
KQ1     LDB C_KT,U
        LEAX C_KQ,U
        ABX
        STA ,X
        INCB
        ANDB #15
        CMPB C_KH,U
        LBEQ KS8          ; full
        STB C_KT,U
        LDA #EVKEY
        JMP WAKE

; Show console A.
SETCON  LDU ACONP
        JSR CUROFF
        STA ACON
        TFR A,B
        JSR CONADR
        STU ACONP
        LDA C_SCR,U
        LSRA
        LDX #$FFC6       ; display address in the SAM
        LDB #7
SC1     LSRA
        BCS SC2
        STA ,X
        BRA SC3
SC2     STA 1,X
SC3     LEAX 2,X
        DECB
        BNE SC1
        RTS

; Characters of the keys 0-50, without and with SHIFT
KEYTAB  FCC "@ABCDEFGHIJKLMNOPQRSTUVWXYZ",11,10,8,9,32
        FCC "0123456789:;,-./",13,0,3
        FCC "@ABCDEFGHIJKLMNOPQRSTUVWXYZ_[",$15,93,32
        FCB $12
        FCC "!",34,35,36,37,38,39,40,41,42,43
        FCC "<=>?",13,92,3

; ---- consoles ----

; B=console > U
CONADR  PSHS D
        LDA #32
        MUL
        ADDD #CTAB
        TFR D,U
        PULS D,PC

; Console of the running process > U, process > X
MYCON   PSHS B
        LDX CURP
        LDB P_CON,X
        BSR CONADR
        PULS B,PC

; Character A on console U; interrupts are masked.
CHROUT  JSR CUROFF
        CMPA #32
        BLO CHCTL
        CLR C_WRAP,U
        CMPA #$80
        BHS CH3
        CMPA #$40
        BHS CH1
        ADDA #$40
        BRA CH3
CH1     CMPA #$60
        BLO CH3
        SUBA #$60        ; lower case: inverse capitals
CH3     LDX C_POS,U
        STA ,X+
        STX C_POS,U
        TFR X,D
        BITB #31
        BNE CHR
        INC C_WRAP,U
CHLINE  INC C_LINE,U
        LDD C_SCR,U
        ADDD #512
        CMPD C_POS,U
        BNE CHR
        LDX C_SCR,U      ; scroll
        LEAY 32,X
CH5     LDD ,Y++
        STD ,X++
        CMPY C_POS,U
        BNE CH5
        STX C_POS,U
        LDY #16
CHFILL  LDD #$6060
CH6     STD ,X++
        LEAY -1,Y
        BNE CH6
CHR     RTS
CHCTL   CMPA #13
        BEQ CHNL
        CMPA #8
        BEQ CHBS
        CMPA #12
        BNE CHR
        LDX C_SCR,U
        STX C_POS,U
        CLR C_LINE,U
        CLR C_WRAP,U
        LDY #256
        BRA CHFILL
CHNL    LDA C_WRAP,U
        CLR C_WRAP,U
        TSTA
        BNE CHR          ; the line is full and has already ended
        LDD C_POS,U
        ORB #31
        ADDD #1
        STD C_POS,U
        BRA CHLINE
CHBS    LDX C_POS,U
        CMPX C_SCR,U
        BEQ CHR
        CLR C_WRAP,U
        LEAX -1,X
        LDA #$60
        STA ,X
        STX C_POS,U
        RTS

; Character on the own console, whatever the output is.
PUTCON  PSHS CC,D,X,Y,U
        ORCC #$50
        JSR MYCON
        JSR CHROUT
        PULS CC,D,X,Y,U,PC

PUTNL   PSHS A
        LDA #13
        BSR PUTC
        PULS A,PC

PUTC    PSHS CC,D,X,Y,U
        LDX CURP
        LDB P_OUT,X
        BNE PC2
        BSR PUTCON
        LDA P_MORE,X
        BEQ PC1
        JSR MYCON
        LDA C_LINE,U
        CMPA #15
        BLO PC1
        LDA C_FG,U
        CMPA CURPID
        BNE PC1
        LDX #MOREM       ; the screen is full
PC3     LDA ,X+
        BEQ PC4
        BSR PUTCON
        BRA PC3
PC4     JSR GETC
        ORCC #$50
        LDD C_POS,U
        ANDB #$E0
        TFR D,X
        STX C_POS,U
        LDY #4
        JSR CHFILL
PC1     PULS CC,D,X,Y,U,PC
PC2     JSR FPUTC        ; output goes to a file
        BCC PC1
        CLR P_OUT,X
        JSR PERROR
        JMP EXIT
MOREM   FCC "-more-",0

PUTS    PSHS A,X
PUS1    LDA ,X+
        BEQ PUS2
        BSR PUTC
        BRA PUS1
PUS2    PULS A,X,PC

PUTHEX  PSHS A
        LSRA
        LSRA
        LSRA
        LSRA
        BSR PH1
        LDA ,S
        ANDA #15
        BSR PH1
        PULS A,PC
PH1     ADDA #'0
        CMPA #'9
        BLS PH2
        ADDA #7
PH2     BRA PUTC

PUTDEC  PSHS D,X
        CLR ,-S          ; digits so far
        LDX #POWERS
PD1     CLR ,-S          ; this digit
PD2     SUBD ,X
        BCS PD3
        INC ,S
        BRA PD2
PD3     ADDD ,X++
        PSHS D
        LDA 2,S
        ORA 3,S
        STA 3,S
        BEQ PD4          ; leading zero
        LDA 2,S
        ADDA #'0
        JSR PUTC
PD4     PULS D
        LEAS 1,S
        CMPX #POWERS+8
        BNE PD1
        LEAS 1,S
        TFR B,A
        ADDA #'0
        JSR PUTC
        PULS D,X,PC
POWERS  FDB 10000,1000,100,10

GETC    PSHS CC,B,X,U
        JSR MYCON
        ORCC #$50
GC1     LDA CURPID
        CMPA C_FG,U      ; only the foreground program gets keys
        BNE GC2
        BSR KEYGET
        BNE GC3
        LDA #1
        STA C_CUR,U
GC2     LDA #EVKEY
        JSR BLOCK
        BRA GC1
GC3     CLR C_CUR,U
        JSR CUROFF
        CLR C_LINE,U
        PULS CC,B,X,U,PC

KEY     PSHS CC,B,X,U
        JSR MYCON
        ORCC #$50
        CLRA
        LDB CURPID
        CMPB C_FG,U
        BNE KEY1
        BSR KEYGET
KEY1    PULS CC,B,X,U,PC

KEYGET  CLRA
        LDB C_KH,U
        CMPB C_KT,U
        BEQ KG1
        PSHS X
        LEAX C_KQ,U
        ABX
        LDA ,X
        INCB
        ANDB #15
        STB C_KH,U
        PULS X
KG1     TSTA
        RTS

; Read a line. UP repeats the old contents of the buffer.
GETLIN  PSHS D,X,Y,U
        LDY 2,S          ; next character
        CLR ,S           ; length
GL1     BSR GETC
        CMPA #13
        BEQ GL8
        CMPA #3
        BEQ GL7
        CMPA #8
        BEQ GL4
        CMPA #$15
        BEQ GL5
        CMPA #11
        BEQ GL6
        CMPA #32
        BLO GL1
        BSR GLADD
        BRA GL1
GL4     BSR GLDEL
        BRA GL1
GL5     TST ,S
        BEQ GL1
        BSR GLDEL
        BRA GL5
GL6     TST ,S
        BNE GL1
GL9     LDA ,Y
        BEQ GL1
        BSR GLADD
        BCC GL9
        BRA GL1
GL7     BSR CNEWL
        CLR [2,S]
        CLR 1,S
        ORCC #1
        PULS D,X,Y,U,PC
GL8     BSR CNEWL
        CLR ,Y
        LDA ,S
        STA 1,S
        ANDCC #$FE
        PULS D,X,Y,U,PC
GLADD   LDB 2,S
        INCB
        CMPB 3,S
        BHS GLA1
        STB 2,S
        STA ,Y+
        JSR PUTCON
        ANDCC #$FE
        RTS
GLA1    ORCC #1
        RTS
GLDEL   TST 2,S
        BEQ GLA1
        DEC 2,S
        LEAY -1,Y
        LDA #8
        JMP PUTCON
CNEWL   LDA #13
        JMP PUTCON

SETCUR  PSHS CC,D,X,U
        ORCC #$50
        JSR MYCON
        JSR CUROFF
        LDB #32
        MUL
        ADDB 2,S
        ADCA #0
        ADDD C_SCR,U
        STD C_POS,U
        CLR C_WRAP,U
        PULS CC,D,X,U,PC

GETCUR  PSHS X,U
        JSR MYCON
        LDD C_POS,U
        SUBD C_SCR,U
        PSHS B
        ASLB
        ROLA
        ASLB
        ROLA
        ASLB
        ROLA
        PULS B
        ANDB #31
        PULS X,U,PC

SCREEN  PSHS U
        JSR MYCON
        LDX C_SCR,U
        PULS U,PC

MORE    PSHS X
        LDX CURP
        STA P_MORE,X
        PULS X,PC

BREAK   PSHS A,X
        LDX CURP
        ASLA
        STA P_SYS,X
        PULS A,X,PC

DRIVE   PSHS X
        LDX CURP
        CMPA #3
        BHI DRV1
        STA P_DRV,X
DRV1    LDA P_DRV,X
        ANDCC #$FE
        PULS X,PC

; ---- floppy disks (WD1793, interrupt driven end of command) ----

; Carry out the request DOP...DBUF; B=error
DSKX    PSHS A,X,Y,U
        LDA #6
        STA DRETRY
DX1     BSR DSEL
        JSR DSEEK
        BCS DXNO
        BSR DXFER
        LDA DSTAT
        BMI DXNO
        LDB DOP
        BEQ DX2
        LDB #E_WP
        BITA #$40
        BNE DXERR
DX2     ANDA #$1C        ; not found, CRC, lost data
        BEQ DXOK
        LDB #E_IO
        DEC DRETRY
        BEQ DXERR
        LDA DRETRY
        LSRA
        BCS DX1
        LDX #TRKTAB      ; every second time the head starts from track 0
        LDB DDRV
        ABX
        LDA #$FF
        STA ,X
        BRA DX1
DXNO    LDB #E_NODSK
DXERR   ORCC #1
        PULS A,X,Y,U,PC
DXOK    CLRB
        PULS A,X,Y,U,PC

; Motor and drive on. Others run while the disk gets up to speed.
DSEL    LDX #DRVBIT
        LDB DDRV
        ANDB #3
        STB DDRV
        ABX
        LDA ,X
        ORA #$08
        STA DLATCH
        LDB MOTOR
        LDA #240
        STA MOTOR
        LDA DLATCH
        STA $FF40
        TSTB
        BNE DSEL1
        LDD #30
        JSR SLEEP
DSEL1   RTS
DRVBIT  FCB 1,2,4,$40
DCMDS   FCB $80,$A0,$F0

; One transfer with interrupts masked. The controller ends it with an NMI.
DXFER   PSHS CC
        ORCC #$50
        LDA DTRK
        STA $FF49
        LDB #$20         ; double density, NMI
        CMPA #22
        BLO DXF1
        ORB #$10         ; write precompensation
DXF1    ORB DLATCH
        LDA DSEC
        STA $FF4A
        LDA $FF48        ; clear an old interrupt request
        STB $FF40
        ORB #$80
        STB DHALT
        LDX #DCMDS
        LDB DOP
        ABX
        LDB ,X
        LDX DBUF
        LDA #1
        STA NMIF
        BSR DRUN
        LDA DLATCH
        STA $FF40
        PULS CC,PC

; Wait for the first byte. Meanwhile count the field syncs, so that the clock
; stays right, and look for keys. Then HALT keeps CPU and disk in step.
DRUN    STS DSP
        STB $FF48
        LDY #100         ; 1.7 s
        LDB #12
DRDEL   DECB
        BNE DRDEL
        LDA #2
        TST DOP
        BNE DRW
DRR     BITA $FF48
        BNE DRR1
        LDB $FF03
        BPL DRR
        BSR DRTICK
        BNE DRR
DRTIME  CLR NMIF         ; no disk
        LDA #$D0
        STA $FF48
        LDA #$80
        STA DSTAT
        RTS
DRTICK  LDB $FF02
        INC LOST
        CLR $FF02
        LDB $FF00
        CMPB KRAW
        BEQ DRT1         ; as fast as this: 32 us later the byte is lost
        STB KRAW
        PSHS A,X,Y
        JSR KSCAN
        PULS A,X,Y
DRT1    LEAY -1,Y
        RTS
DRR1    LDB $FF4B
        STB ,X+
        LDA DHALT
        STA $FF40
DRR2    LDB $FF4B
        STB ,X+
        BRA DRR2
DRW     BITA $FF48
        BNE DRW1
        LDB $FF03
        BPL DRW
        BSR DRTICK
        BNE DRW
        BRA DRTIME
DRW1    LDB ,X+
        STB $FF4B
        LDA DHALT
        STA $FF40
DRW2    LDB ,X+
        STB $FF4B
        BRA DRW2

; Move the head to DTRK; carry: the controller does not answer
DSEEK   LDX #TRKTAB
        LDB DDRV
        ABX
        LDA ,X
        CMPA #$FF
        BNE DSK1
        LDB #0           ; restore
        BSR DCMD
        BCS DSK3
        CLRA
        STA ,X
DSK1    CMPA DTRK
        BEQ DSK2
        STA $FF49
        LDA DTRK
        STA $FF4B
        LDB #$10         ; seek
        BSR DCMD
        BCS DSK3
        LDA DTRK
        STA ,X
        LDD #2           ; let the head settle
        JSR SLEEP
DSK2    ANDCC #$FE
DSK3    RTS
DCMD    STB $FF48
        LDB #120
DC1     PSHS B
        LDD #1
        JSR SLEEP
        PULS B
        LDA $FF48
        LSRA
        BCC DC2
        DECB
        BNE DC1
        LDA #$D0
        STA $FF48
        ORCC #1
DC2     RTS

; ---- memory ----

; A=pages, B=owner > X=address; from the bottom up
ALLOCP  PSHS CC,D,Y
        ORCC #$50
        LDX #MMAP+UMEM
AP1     TFR X,Y
        LDB 1,S
AP2     CMPX #MMAP+UMEND
        BHS AP9
        LDA ,X+
        BNE AP1
        DECB
        BNE AP2
        LDA 2,S
        ORA #$80         ; mark the first page
        LDB 1,S
        TFR Y,X
AP3     STA ,X+
        ANDA #$7F
        DECB
        BNE AP3
AP4     TFR Y,D
        TFR B,A
        CLRB
        TFR D,X
        PULS CC
        ANDCC #$FE
        PULS D,Y,PC
AP9     PULS CC
        ORCC #1
        PULS D,Y,PC

; One page for owner B, from the top down
ALLOC1  PSHS CC,D,Y
        ORCC #$50
        LDY #MMAP+UMEND
AL1     CMPY #MMAP+UMEM
        BEQ AP9
        LDA ,-Y
        BNE AL1
        ORB #$80
        STB ,Y
        BRA AP4

ALLOC   PSHS D
        ADDD #255
        BCS ALC2
        TSTA
        BNE ALC1
        INCA
ALC1    LDB CURPID
        BSR ALLOCP
        BCS ALC2
        PULS D,PC
ALC2    PULS D
        LDB #E_MEM
        ORCC #1
        RTS

FREE    PSHS CC,D,X
        ORCC #$50
        LDA #$D6         ; high byte of MMAP
        LDB 3,S
        TFR D,X
        LDA ,X
        BPL FRE9
        CMPA #$FF
        BEQ FRE9
        ANDA #$7F
        CLR ,X+
FRE1    CMPA ,X
        BNE FRE9
        CLR ,X+
        BRA FRE1
FRE9    PULS CC,D,X,PC

RESIZE  PSHS CC,D,X
        ORCC #$50
        ADDD #255
        BCS RSZ8
        TSTA
        BNE RSZ1
        INCA
RSZ1    PSHS A           ; pages wanted; 1 CC, 2 D, 4 X
        LDA #$D6         ; high byte of MMAP
        LDB 4,S
        TFR D,X
        LDA ,X+
        ANDA #$7F
        LDB ,S
RSZ2    DECB
        BEQ RSZ6
        CMPA ,X+
        BEQ RSZ2
        LEAX -1,X        ; the block ends here: are the next B pages free?
        PSHS B,X
RSZ3    CMPX #MMAP+UMEND
        BHS RSZ7
        TST ,X+
        BNE RSZ7
        DECB
        BNE RSZ3
        PULS B,X
RSZ4    STA ,X+
        DECB
        BNE RSZ4
        BRA RSZ9
RSZ5    CLR ,X+          ; free what is too much
RSZ6    CMPA ,X
        BEQ RSZ5
RSZ9    LEAS 1,S
        PULS CC
        ANDCC #$FE
        PULS D,X,PC
RSZ7    LEAS 4,S
RSZ8    LDB #E_MEM
        STB 2,S
        PULS CC
        ORCC #1
        PULS D,X,PC

; ---- start ----

BOOT    ORCC #$50
        STA $FFDF        ; RAM instead of the ROMs
        LEAX KBASE,PCR
        LDU #KBASE
BT1     LDD ,X++
        STD ,U++
        CMPU #KBASE+4608
        BNE BT1
        JMP BOOT2
BOOT2   LDS #KSTACK
        CLRA
        TFR A,DP
        LDX #$0112       ; clear tables and variables
BT2     CLR ,X+
        CMPX #$0400
        BNE BT2
        LDX #MMAP
BT3     CLR ,X+
        CMPX #KSTACK-64
        BNE BT3
        LDX #$0100
        LDY #VECTS
        LDB #18
BT4     LDA ,Y+
        STA ,X+
        DECB
        BNE BT4
        LDX #$FF00       ; PIAs: keyboard, field sync interrupt, text mode
        CLR 1,X
        CLR ,X
        LDA #$34
        STA 1,X
        CLR 3,X
        LDA #$FF
        STA 2,X
        LDA #$35
        STA 3,X
        LDA $FF22
        ANDA #7
        STA $FF22
        STA $FFC0
        STA $FFC2
        STA $FFC4
        LDA #$34         ; cartridge interrupt off
        STA $FF23
        LDX #MMAP        ; pages outside the program area are taken
        CLRB
BT5     CMPB #UMEM
        BLO BT6
        CMPB #UMEND
        BLO BT7
BT6     LDA #$FF
        STA B,X
BT7     INCB
        CMPB #128
        BNE BT5
        LDX #MMAP+128
        LDB #128
BT8     CMPB #UMEND
        BLO BT9
        LDA #$FF
        STA ,X
BT9     LEAX 1,X
        INCB
        BNE BT8
        LDX #PTAB
        LDA #1
BT10    STA P_PID,X
        INCA
        LEAX 32,X
        CMPX #PTEND
        BNE BT10
        LDD #$FFFF
        STD TRKTAB
        STD TRKTAB+2
        LDD #$0400
        LDU #CTAB
BT11    STD C_SCR,U
        PSHS D
        LDA #12
        JSR CHROUT
        PULS D
        ADDA #2
        LEAU 32,U
        CMPA #$0C
        BNE BT11
        LDU #CTAB
        STU ACONP
        CLRA
        JSR SETCON
        LDA #1           ; the rest of the kernel: track 33
        STA DSEC
        LDA #33
        STA DTRK
        LDD #KBASE+4608
        STD DBUF
BT12    JSR DSKX
        BCS BTERR
        INC DBUF
        INC DSEC
        LDA DSEC
        CMPA #19
        BNE BT12
        LDX #NOPROC      ; one shell on each console
        STX CURP
BT13    BSR NEWPID
        LDX CURP
        LDU #SHELL
        STU P_SP,Y
        INC P_SYS,Y
        LDA #3
        LDB P_PID,Y
        JSR ALLOCP
        LDU #SHELLN
        JSR SETPRC
        LDU #SHELLN
        JSR SETNAM
        CLRA
        JSR START
        LDX CURP
        INC P_CON,X
        LDA P_CON,X
        CMPA #4
        BNE BT13
        LDX #PTEND-32
        STX LASTP
        JMP SCHED
BTERR   LDX #BTERRM
        LDY #$0400
BT14    LDA ,X+
        BEQ BT15
        STA ,Y+
        BRA BT14
BT15    BRA BT15
BTERRM  FCC "DISK`ERROR",0
VECTS   JMP TRAP         ; SWI3
        JMP TRAP         ; SWI2
        JMP TRAP         ; SWI
        JMP NMI
        JMP IRQ
        FCB $3B,0,0      ; FIRQ is not used
SHELLN  FCC "SHELL",0
