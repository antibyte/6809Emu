
; ---- processes ----

; B=id > X=process table entry
PROCAD  PSHS D
        DECB
        LDA #32
        MUL
        ADDD #PTAB
        TFR D,X
        PULS D,PC

; Reserve a process table entry > Y; console and drive come from the parent
NEWPID  PSHS CC,D,X
        ORCC #$50
        LDY #PTAB
NP1     LDA P_STAT,Y
        BEQ NP2
        LEAY 32,Y
        CMPY #PTEND
        BLO NP1
NPFULL  PULS CC,D,X
        LDB #E_TASKS
        ORCC #1
        RTS
NP2     LDA 1,S          ; in the background: one place must stay free,
        BEQ NP5          ; or no command would run any more
        LEAX ,Y
NP4     LEAX 32,X
        CMPX #PTEND
        BHS NPFULL
        LDA P_STAT,X
        BNE NP4
NP5     LDB #P_PID       ; clear all but the id
        LEAX ,Y
NP3     CLR ,X+
        DECB
        BNE NP3
        LDA #SETUP
        STA P_STAT,Y
        LDX CURP
        LDA P_CON,X
        STA P_CON,Y
        LDA P_DRV,X
        STA P_DRV,Y
        LDA P_PID,X
        STA P_PAR,Y
        PULS CC,D,X
        ANDCC #$FE
        RTS

; Name of process Y from the text at U
SETNAM  PSHS D,X,U
        LEAX P_NAME,Y
        LDB #8
SN1     LDA ,U
        CMPA #'!
        BLO SN2
        LEAU 1,U
        BRA SN3
SN2     LDA #32
SN3     STA ,X+
        DECB
        BNE SN1
        PULS D,X,U,PC

; Clear the data area of process Y and build its first stack frame.
; X=data area, A=its pages, U=arguments; P_SP holds the start address.
; The program starts with X=arguments, U=data area, DP=first page of it.
SETPRC  PSHS D,X,Y,U
        LDU #0
SP1     LDB #128
SP2     STU ,X++
        DECB
        BNE SP2
        DECA
        BNE SP1
        LEAX -96,X       ; room for the arguments
        PSHS X
        LDU 8,S
SP3     LDA ,U+
        CMPA #32
        BEQ SP3
        LEAU -1,U
        LDB #95
SP4     LDA ,U+
        STA ,X+
        BEQ SP5
        DECB
        BNE SP4
SP5     PULS U
        LEAX -2,U
        LDD #EXITOK      ; RTS ends a program, too
        STD ,X
        STX P_TOP,Y
        LDD P_SP,Y       ; PC
        STD ,--X
        LDD 2,S          ; U
        STD ,--X
        LDD #0           ; Y
        STD ,--X
        STU ,--X         ; X
        LDA 2,S          ; DP
        STA ,-X
        LDD #0           ; A and B
        STD ,--X
        LDA #$C0         ; CC: complete frame, FIRQ masked
        STA ,-X
        STX P_SP,Y
        PULS D,X,Y,U,PC

; Let process Y run: A=0 in the foreground, 1 in the background > A=id
START   PSHS CC,B,X,U
        ORCC #$50
        LDX CURP
        LDB P_NOUT,X     ; it gets the redirected output
        BEQ ST1
        STB P_OUT,Y
        CLR P_NOUT,X
        JSR SLOTAD
        LDB P_PID,Y
        STB F_OWN,U
ST1     TSTA
        BNE ST2
        LDB P_CON,Y
        JSR CONADR
        LDA P_PID,Y
        STA C_FG,U
ST2     LDA #READY
        STA P_STAT,Y
        LDA P_PID,Y
        PULS CC,B,X,U,PC

; Run the command line X: a built-in command or a program, perhaps with >FILE
; or >>FILE and & at the end. A=0 foreground, 1 background > A=id, B=1 background.
; A=0: there was nothing to run, like in "1:".
SPAWN   PSHS D,X,Y,U
        LDU CURP         ; do not stop the parent half way
        INC P_LOCK,U
        LEAS -96,S       ; work on a copy
        LEAU ,S
        LDB #95
SW1     LDA ,X+
        STA ,U+
        BEQ SW2
        DECB
        BNE SW1
        CLR ,U
SW2     LEAX ,S
        JSR SKIP
        BEQ SWNONE
        LEAU ,X          ; U = start of the command
SW3     LDA ,X+
        BEQ SW4
        CMPA #'&
        BNE SW3
        PSHS X
        JSR SKIP         ; only at the end of the line
        PULS X
        BNE SW3
        JSR SWCUT
        LDA #1
        STA 96,S
SW4     LEAX ,U
SW5     LDA ,X+
        BEQ SW6
        CMPA #'>
        BNE SW5
        JSR SWCUT
        LDA #1
        LDB ,X
        CMPB #'>         ; >> appends
        BNE SW16
        LEAX 1,X
        INCA
SW16    JSR OPEN
        BCS SWERR
        LDX CURP
        STA P_NOUT,X
SW6     LDD 1,U          ; n: changes the drive
        CMPA #':
        BNE SW7
        CMPB #'!
        BHS SW7
        LDA ,U
        SUBA #'0
        LDB #E_NAME
        CMPA #3
        BHI SWERR
        JSR DRIVE
SWNONE  CLR 96,S
        BRA SWOK
SW7     LDY #CMDTAB
SW8     LEAX ,U
        LDB #5
        PSHS Y
SW9     LDA ,X
        CMPA #'!
        BHS SW10
        LDA #32
        BRA SW11
SW10    LEAX 1,X
        JSR UPPER
SW11    CMPA ,Y+
        BNE SW12
        DECB
        BNE SW9
        LDA ,X
        CMPA #'!
        BLO SW13
SW12    PULS Y
        LEAY 7,Y
        LDA ,Y
        BNE SW8
        LEAX ,U          ; a program on the disk
        LDA 96,S
        JSR SPROG
        BCC SWRUN
SWERR   STB 97,S
        LDX CURP         ; give up the output file
        LDB P_NOUT,X
        BEQ SWNO
        CLR P_NOUT,X
        JSR SLOTAD
        JSR LOCK
        JSR ABORTF
        JSR UNLOCK
SWNO    LEAS 96,S
        LDU CURP
        DEC P_LOCK,U
        ORCC #1
        PULS D,X,Y,U,PC
SWRUN   LDB 96,S
        STD 96,S
SWOK    LEAS 96,S
        LDU CURP
        DEC P_LOCK,U
        ANDCC #$FE
        PULS D,X,Y,U,PC
SW13    LDD ,Y           ; built-in: X=arguments, U=name
        PULS Y
        CMPD #KILLC
        BEQ SWKILL
        PSHS D
        LDA 98,S
        JSR NEWPID
        BCS SW15
        JSR SETNAM
        LEAU ,X
        LDD ,S
        STD P_SP,Y
        LDA #5
        LDB P_PID,Y
        JSR ALLOCP
        BCS SW14
        JSR SETPRC
        PULS D
        LDA 96,S
        JSR START
        BRA SWRUN
SW14    CLR P_STAT,Y
        LDB #E_MEM
SW15    PULS X
        BRA SWERR
KILLC                    ; needs neither a free task nor memory
SWKILL  JSR SKIP
        JSR GETNUM
        BCS SWNOT
        TSTA
        BNE SWNOT
        TFR B,A
        JSR KILL
        LBCS SWERR
        JMP SWNONE
SWNOT   LDB #E_NOTSK
        JMP SWERR

; The command at U ends before X-1, without the blanks there.
SWCUT   PSHS X,U
        LEAX -1,X
SWC1    CLR ,X
        CMPX 2,S
        BLS SWC2
        LDA ,-X
        CMPA #32
        BEQ SWC1
SWC2    PULS X,U,PC

; Open file X for reading > A=handle, Y behind the name. U=its type if none is
; given. Without a drive in the name, drive 0 is searched, too.
OPENT   PSHS D,X,Y,U
        JSR LOCK
        JSR PARSNM
        BCS OT3
        STX 4,S
        LDA FNAM+8
        CMPA #32
        BNE OT1
        LDD ,U
        STD FNAM+8
        LDA 2,U
        STA FNAM+10
OT1     JSR OPENR
        BCC OT2
        TST FDRV
        BEQ OT3
        LDX 2,S
        LDA 1,X
        CMPA #':
        BEQ OT3
        CLR FDRV
        BRA OT1
OT2     STA ,S
        JSR UNLOCK
        PULS D,X,Y,U,PC
OT3     STB 1,S
        JSR UNLOCK
        ORCC #1
        PULS D,X,Y,U,PC

; Start the program X, A=1 in the background > A=id
; A program file starts with "TX", its length, the offset of the first
; instruction and the size of the data area with the stack.
SPROG   PSHS D,X,Y,U
        LEAS -16,S       ; 0 header, 8 arguments, 10 handle, 11 data pages,
        JSR NEWPID       ; 12 address, 14 process
        LBCS SPNO
        STY 14,S
        LEAU ,X
        LDA 1,X
        CMPA #':
        BNE SPA1
        LEAU 2,X
SPA1    JSR SETNAM
        LDU #CMDTYP
        BSR OPENT
        LBCS SPFREE
        STY 8,S
        STA 10,S
        LEAX ,S
        LDY #8
        TFR A,B
        JSR FREAD
        CMPY #8
        LBNE SPBAD
        LDD ,S
        CMPD #$5458      ; "TX"
        BNE SPBAD
        LDD 6,S
        CMPA #$C0
        BHS SPMEM
        ADDD #255
        TSTA
        BNE SPA3
        INCA
SPA3    STA 11,S
        LDD 2,S
        CMPA #$C0
        BHS SPMEM
        ADDD #255
        ADDA 11,S
        BCS SPMEM
        LDY 14,S
        LDB P_PID,Y
        JSR ALLOCP
        BCS SPMEM
        STX 12,S
        LDD ,S
        STD ,X++
        LDD 2,S
        STD ,X++
        LDD 4,S
        STD ,X++
        LDD 6,S
        STD ,X++
        LDD 2,S
        SUBD #8
        TFR D,Y
        LDB 10,S
        PSHS Y
        JSR FREAD
        CMPY ,S++
        BNE SPBAD
        LDA 10,S
        JSR CLOSE
        LDY 14,S
        LDX 12,S
        LDD 4,S
        LEAU D,X
        STU P_SP,Y
        LDD 2,S
        ADDD #255
        CLRB
        LEAX D,X
        LDU 8,S
        LDA 11,S
        JSR SETPRC
        LDA 16,S
        JSR START
        STA 16,S
        LEAS 16,S
        ANDCC #$FE
        PULS D,X,Y,U,PC
SPMEM   LDB #E_MEM
        BRA SPCLS
SPBAD   LDB #E_PROG
SPCLS   PSHS B
        LDA 11,S
        JSR CLOSE
        PULS B
SPFREE  LDY 14,S
        LDA P_PID,Y
        BSR FREEPR
        CLR P_STAT,Y
SPNO    LEAS 16,S
        STB 1,S
        ORCC #1
        PULS D,X,Y,U,PC
CMDTYP  FCC "CMD"

; Free all pages of process A
FREEPR  PSHS CC,D,X
        ORCC #$50
        LDX #MMAP+UMEM
FP1     LDB ,X+
        ANDB #$7F
        CMPB 1,S
        BNE FP2
        CLR -1,X
FP2     CMPX #MMAP+UMEND
        BNE FP1
        PULS CC,D,X,PC

; Wait until child A has ended > B=its exit code (if it had the foreground)
WAIT    PSHS CC,D,X
        ORCC #$50
        TFR A,B
        JSR PROCAD
WT1     LDB P_STAT,X
        BEQ WT2
        LDB P_PAR,X
        CMPB CURPID
        BNE WT2
        LDA #EVCHLD
        JSR BLOCK
        BRA WT1
WT2     LDX CURP
        LDB P_RC,X
        STB 2,S
        PULS CC,D,X,PC

KILL    PSHS CC,D,X
        ORCC #$50
        TFR A,B
        DECB
        CMPB #NPROC
        BHS KLNO
        INCB
        JSR PROCAD
        TST P_STAT,X
        BEQ KLNO
        BSR KILL1
        BCS KLNO
        PULS CC
        ANDCC #$FE
        PULS D,X,PC
KLNO    PULS CC
        PULS D,X
        LDB #E_NOTSK
        ORCC #1
        RTS

; Stop process X; carry: it is a shell
KILL1   LDA P_SYS,X
        DECA
        BEQ KL9
        TST P_DEAD,X
        BNE KL8
        LDA #1
        STA P_KILL,X
        LDA P_STAT,X
        CMPA #SETUP
        BEQ KL8
        TST P_LOCK,X
        BNE KL8
        LDA #READY
        STA P_STAT,X
KL8     ANDCC #$FE
        RTS
KL9     ORCC #1
        RTS

; End the running program. With B=0 its files are closed, otherwise files it
; was writing are given up.
EXITOK  CLRB
EXIT    LDX CURP
        LDA #1
        STA P_DEAD,X
        CLR P_KILL,X
        CLR P_OUT,X
        STB P_CODE,X
        LDU #FTAB
EX1     LDA F_MODE,U
        BEQ EX3
        LDA F_OWN,U
        CMPA CURPID
        BNE EX3
        JSR LOCK
        LDX CURP
        LDA P_CODE,X
        BNE EX2
        JSR CLOSEF
        JSR UNLOCK
        BCC EX3
        JSR PERROR
        BRA EX3
EX2     JSR ABORTF
        JSR UNLOCK
EX3     LEAU 32,U
        CMPU #FTEND
        BNE EX1
        JSR VCLOSE
        JSR ACLOSE
        ORCC #$50
        JSR UNHOOK
        LDX CURP
        LDS #KSTACK      ; its own stack is freed now
        LDA CURPID
        JSR FREEPR
        LDB P_PAR,X      ; its children go to its parent
        LDU #PTAB
EX4     CMPA P_PAR,U
        BNE EX5
        STB P_PAR,U
EX5     LEAU 32,U
        CMPU #PTEND
        BNE EX4
        LDB P_CON,X
        JSR CONADR
        CMPA C_FG,U
        BNE EX6
        JSR CUROFF
        CLR C_CUR,U
        LDB P_PAR,X
        STB C_FG,U
        LDA P_CODE,X
        LEAU ,X
        JSR PROCAD
        STA P_RC,X
        LEAX ,U
EX6     CLR P_STAT,X
        LDX #0
        STX CURP
        CLR CURPID
        LDA #EVCHLD
        JSR WAKE
        LDA #EVKEY
        JSR WAKE
        JMP SCHED

; ---- file system (that of Disk BASIC) ----
; Track 17 holds the granule table (sector 2) and the directory (sectors 3-11).
; A granule is half a track, 9 sectors. The routines down to OPEN are called
; with the disk locked.

RDDIR   CLR DOP
RDDIR1  STA DSEC
        LDA #17
        STA DTRK
        LDA FDRV
        STA DDRV
        LDD #SYSBUF
        STD DBUF
        JMP DSKX
WRDIR   LDB #1
        STB DOP
        BRA RDDIR1

; Granule table of drive FDRV > X
FATADR  PSHS D
        LDB FDRV
        LDA #68
        MUL
        ADDD #FATS
        TFR D,X
        PULS D,PC

; Read the granule table unless an open file keeps it valid.
MOUNT   LDX #FTAB
MN1     LDA F_MODE,X
        BEQ MN2
        LDA F_DRV,X
        CMPA FDRV
        BEQ MN9
MN2     LEAX 32,X
        CMPX #FTEND
        BNE MN1
        LDA #2
        BSR RDDIR
        BCS MNR
        BSR FATADR
        LDY #SYSBUF
        LDB #68
MN3     LDA ,Y+
        STA ,X+
        DECB
        BNE MN3
MN9     CLRB
MNR     RTS

WRFAT   BSR FATADR
        LDY #SYSBUF
        LDB #68
WF1     LDA ,X+
        STA ,Y+
        DECB
        BNE WF1
WF2     CLR ,Y+
        CMPY #SYSBUF+256
        BNE WF2
        LDA #2
        BRA WRDIR

; Find file FNAM > DIRPTR in SYSBUF, DIRSEC; notes the first free entry
FIND    LDA #3
        STA DIRSEC
        CLR FREES
FD1     LDA DIRSEC
        JSR RDDIR
        BCS MNR
        LDX #SYSBUF
FD2     LDA ,X
        BEQ FD5
        CMPA #$FF
        BEQ FD6
        LDY #FNAM
        LDB #11
        STX DIRPTR
FD3     LDA ,Y+
        CMPA ,X+
        BEQ FD4
        CMPA #'?
        BNE FD7
FD4     DECB
        BNE FD3
        RTS              ; carry is clear after the comparison
FD7     LDX DIRPTR
        BRA FD8
FD5     BSR FDFREE
FD8     LEAX 32,X
        CMPX #SYSBUF+256
        BNE FD2
        INC DIRSEC
        LDA DIRSEC
        CMPA #12
        BNE FD1
        BRA FD9
FD6     BSR FDFREE       ; end of the directory
FD9     LDB #E_FIND
        ORCC #1
        RTS
FDFREE  TST FREES
        BNE FDF1
        LDA DIRSEC
        STA FREES
        STX FREEP
FDF1    RTS

; Carry: the file with the first granule A on drive FDRV is open
INUSE   PSHS A,X
        LDX #FTAB
IU1     LDB F_MODE,X
        BEQ IU2
        LDB F_DRV,X
        CMPB FDRV
        BNE IU2
        CMPA F_FRST,X
        BNE IU2
        LDB #E_USE
        ORCC #1
        PULS A,X,PC
IU2     LEAX 32,X
        CMPX #FTEND
        BNE IU1
        ANDCC #$FE
        PULS A,X,PC

; B=handle > U
SLOTAD  PSHS D
        DECB
        LDA #32
        MUL
        ADDD #FTAB
        TFR D,U
        PULS D,PC

; B=handle > U; carry: it is not an open file of this program
FSLOT   PSHS D
        DECB
        CMPB #8
        BHS FSL1
        LDA #32
        MUL
        ADDD #FTAB
        TFR D,U
        LDA F_MODE,U
        BEQ FSL1
        LDA F_OWN,U
        CMPA CURPID
        BNE FSL1
        ANDCC #$FE
        PULS D,PC
FSL1    PULS D
BADHAN  LDB #E_HAND
        ORCC #1
        RTS

; New file table entry with a buffer > U, A=handle; keeps Y
NEWF    LDU #FTAB
        LDA #1
NF1     LDB F_MODE,U
        BEQ NF2
        INCA
        LEAU 32,U
        CMPU #FTEND
        BNE NF1
        LDB #E_FILES
        ORCC #1
        RTS
NF2     LDB CURPID
        STB F_OWN,U
        JSR ALLOC1
        LDB #E_MEM
        BCS NF3
        STX F_BUF,U
        STX F_PTR,U
        CLR F_ERR,U
        LDB FDRV
        STB F_DRV,U
NF3     RTS

OPENR   JSR MOUNT
        BCS NF3
        JSR FIND
        BCS NF3
        LDY DIRPTR
        BSR NEWF
        BCS NF3
        LDB 13,Y
        STB F_FRST,U
        STB F_GRAN,U
        LDX 14,Y
        STX F_LAST,U
        CLR F_SEC,U
        LDX #0
        STX F_REM,U
        LDB #1
        STB F_MODE,U
        ANDCC #$FE
        RTS

OPENW   LDX #FNAM        ; no wild cards in a new name
        LDB #11
OW1     LDA ,X+
        CMPA #'?
        BEQ OW3
        DECB
        BNE OW1
        JSR MOUNT
        BCS NF3
        BSR NEWF
        BCS NF3
        LDX #FNAM
        LEAY F_NAME,U
        LDB #11
OW2     PSHS A
        LDA ,X+
        STA ,Y+
        PULS A
        DECB
        BNE OW2
        LDX #$FF09       ; no granule yet
        STX F_GRAN,U
        LDB #$FF
        STB F_FRST,U
        LDX #256
        STX F_REM,U
        LDB #2
        STB F_MODE,U
        ANDCC #$FE
        RTS
OW3     LDB #E_NAME
        ORCC #1
        RTS

; Disk request for the next sector of file U
FILSEC  LDB #1
        LDA F_GRAN,U
        LSRA
        BCC GS1
        LDB #10
GS1     CMPA #17
        BLO GS2
        INCA
GS2     ADDB F_SEC,U
        STA DTRK
        STB DSEC
        LDA F_DRV,U
        STA DDRV
        LDX F_BUF,U
        STX DBUF
        RTS

; Granule table for file U > X
FILFAT  LDA F_DRV,U
        STA FDRV
        JMP FATADR

; Read the next sector of file U; carry: B=1 end of file or error
FILL    PSHS X,Y
FL1     BSR FILFAT
        LDB F_GRAN,U
        CMPB #68
        BHS FLIO
        LDA B,X
        CMPA #$C0
        BHS FL2
        LDB F_SEC,U
        LDY #256
        CMPB #9
        BNE FL3
        STA F_GRAN,U     ; next granule
        CLR F_SEC,U
        BRA FL1
FL2     ANDA #$3F        ; last granule: sectors used
        CMPA F_SEC,U
        BLS FLEOF
        DECA
        LDY #256
        CMPA F_SEC,U
        BNE FL3
        LDY F_LAST,U
        CMPY #256
        BHI FLIO
FL3     CLR DOP
        BSR FILSEC
        JSR DSKX
        BCS FL9
        INC F_SEC,U
        STX F_PTR,U
        STY F_REM,U
        BEQ FL1          ; empty sector
        ANDCC #$FE
FL9     PULS X,Y,PC
FLEOF   LDB #E_EOF
        FCB $8C          ; CMPX #: skip two bytes
FLIO    LDB #E_IO
        ORCC #1
        PULS X,Y,PC

; Write the buffer of file U as its next sector
FLUSH   PSHS X,Y
        LDB F_ERR,U
        BNE FS8
        BSR FILFAT
        LDA F_SEC,U
        CMPA #9
        BNE FS5
        LDB F_GRAN,U     ; find a free granule behind the last one
        BPL FS1
        LDB #33
FS1     LDY #68
FS2     INCB
        CMPB #68
        BLO FS3
        CLRB
FS3     LDA B,X
        CMPA #$FF
        BEQ FS4
        LEAY -1,Y
        BNE FS2
        LDB #E_FULL
        BRA FS7
FS4     LDA F_GRAN,U
        BPL FS6
        STB F_FRST,U
        BRA FS9
FS6     STB A,X          ; link it to the last one
FS9     STB F_GRAN,U
        CLR F_SEC,U
        LDA #$C0
        STA B,X
FS5     LDA #1
        STA DOP
        LEAY ,X
        JSR FILSEC
        JSR DSKX
        BCS FS7
        INC F_SEC,U
        LDA F_GRAN,U
        LDB F_SEC,U
        ORB #$C0
        STB A,Y
        BSR FSBUF
        ANDCC #$FE
        PULS X,Y,PC
FS7     STB F_ERR,U
FS8     BSR FSBUF
        ORCC #1
        PULS X,Y,PC
FSBUF   LDX F_BUF,U
        STX F_PTR,U
        LDX #256
        STX F_REM,U
        RTS

; Free the granules from A on, drive FDRV
FRCHN   JSR FATADR
FC1     CMPA #68
        BHS FC2
        LDB A,X
        PSHS B
        LDB #$FF
        STB A,X
        PULS A
        BRA FC1
FC2     RTS

; Close file U. A new file enters the directory now and replaces an old one.
CLOSEF  LDA F_MODE,U
        CMPA #2
        LBNE CFREL
        LDB F_ERR,U
        LBNE CFERR
        LDD #256
        SUBD F_REM,U
        BNE CF1
        LDX #256         ; the last sector is full
        STX F_LAST,U
        LDB F_GRAN,U
        CMPB #$FF
        BNE CF2
        LDD #0           ; an empty file still has a sector
CF1     STD F_LAST,U
        JSR FLUSH
        LBCS CFERR
CF2     LDA F_DRV,U
        STA FDRV
        LEAX F_NAME,U
        LDY #FNAM
        LDB #11
CF3     LDA ,X+
        STA ,Y+
        DECB
        BNE CF3
        JSR FIND
        BCS CF4
        LDX DIRPTR
        LDA 13,X
        JSR INUSE
        BCS CFERR
        BSR FRCHN
        LDX DIRPTR
        BRA CF5
CF4     CMPB #E_FIND
        BNE CFERR
        LDB #E_DFULL
        LDA FREES
        BEQ CFERR
        STA DIRSEC
        JSR RDDIR
        BCS CFERR
        LDX FREEP
CF5     LEAY F_NAME,U
        LDB #11
CF6     LDA ,Y+
        STA ,X+
        DECB
        BNE CF6
        LDA -3,X         ; CMD and BIN are machine code, the rest is text
        CMPA #'C
        BEQ CF7
        LDD -2,X
        CMPD #$494E      ; "IN"
        BNE CF8
CF7     LDD #$0200
        BRA CF9
CF8     LDD #$03FF
CF9     STD ,X++
        LDA F_FRST,U
        STA ,X+
        LDD F_LAST,U
        STD ,X++
        LDB #16
CF10    CLR ,X+
        DECB
        BNE CF10
        LDA DIRSEC
        JSR WRDIR
        BCS CFERR
        JSR WRFAT
        BCS CFERR
CFREL   LDX F_BUF,U
        JSR FREE
        CLR F_MODE,U
        CLR F_OWN,U
        CLRB
        RTS
CFERR   PSHS B
        BSR ABORTF
        PULS B
        ORCC #1
        RTS

; Give up file U
ABORTF  LDA F_MODE,U
        CMPA #2
        BNE CFREL
        LDA F_DRV,U
        STA FDRV
        LDA F_FRST,U
        CMPA #$FF
        BEQ CFREL
        JSR FRCHN
        JSR WRFAT
        BRA CFREL

; Parse [drive:]name[.type] at X > FDRV, FNAM, X behind it
PARSNM  PSHS A,Y
PN1     LDA ,X+
        CMPA #32
        BEQ PN1
        LEAX -1,X
        LDY CURP
        LDB P_DRV,Y
        STB FDRV
        LDY #FNAM
        LDB #11
        LDA #32
PN2     STA ,Y+
        DECB
        BNE PN2
        LDA ,X
        BEQ PNBAD
        LDB 1,X
        CMPB #':
        BNE PN3
        SUBA #'0
        CMPA #3
        BHI PNBAD
        STA FDRV
        LEAX 2,X
PN3     LDY #FNAM
        LDB #8
        BSR PNPART
        BCS PNBAD
        CMPA #'.
        BEQ PN4
        CMPA #'/
        BNE PN5
PN4     LEAX 1,X
        LDY #FNAM+8
        LDB #3
        BSR PNPART
        BCS PNBAD
PN5     LDA FNAM
        CMPA #32
        BEQ PNBAD
        ANDCC #$FE
        PULS A,Y,PC
PNBAD   LDB #E_NAME
        ORCC #1
        PULS A,Y,PC
PNPART  LDA ,X
        CMPA #'!
        BLO PP4
        CMPA #'.
        BEQ PP4
        CMPA #'/
        BEQ PP4
        CMPA #',
        BEQ PP4
        LEAX 1,X
        CMPA #'*
        BEQ PP3
        TSTB
        BEQ PP5
        CMPA #96
        BLO PP1
        SUBA #32
PP1     STA ,Y+
        DECB
        BRA PNPART
PP3     TSTB             ; * fills up with ?
        BEQ PNPART
        LDA #'?
        STA ,Y+
        DECB
        BRA PP3
PP4     ANDCC #$FE
        RTS
PP5     ORCC #1
        RTS

; ---- system calls for files ----

OPEN    PSHS D,X,Y,U
        JSR LOCK
        JSR PARSNM
        BCS OP2
        LDA ,S
        BNE OP1
        JSR OPENR
        BRA OP2
OP1     JSR OPENW
OP2     JSR UNLOCK
        BCS OPERR
        LDB ,S
        STA ,S
        CMPB #2
        BNE OP6
        LDX 2,S          ; append: copy the old file to the new one
        CLRA
        BSR OPEN
        BCS OP5
        PSHS A
OP3     LDB ,S
        BSR FGETC
        BCS OP4
        LDB 1,S
        BSR FPUTC        ; CLOSE tells its errors
        BRA OP3
OP4     PULS A
        BSR CLOSE
        CMPB #E_EOF
        BEQ OP6
OP5     CMPB #E_FIND     ; there is no old file
        BEQ OP6
        LDA ,S
        BSR ABORT
        BRA OPERR
OP6     ANDCC #$FE
        PULS D,X,Y,U,PC
OPERR   STB 1,S
        ORCC #1
        PULS D,X,Y,U,PC

CLOSE   PSHS D,X,Y,U
        TFR A,B
        JSR FSLOT
        BCS OPERR
        JSR LOCK
        JSR CLOSEF
OPEND   JSR UNLOCK
        BCS OPERR
        PULS D,X,Y,U,PC

ABORT   PSHS D,X,Y,U
        TFR A,B
        JSR FSLOT
        BCS OPERR
        JSR LOCK
        JSR ABORTF
        BRA OPEND

FGETC   PSHS B,X,U
        JSR FSLOT
        BCS FG3
        LDA F_MODE,U
        DECA
        BNE FG4
FG1     LDD F_REM,U
        BEQ FG2
        SUBD #1
        STD F_REM,U
        LDX F_PTR,U
        LDA ,X+
        STX F_PTR,U
        ANDCC #$FE
        PULS B,X,U,PC
FG2     JSR LOCK
        JSR FILL
        JSR UNLOCK
        BCC FG1
FG3     STB ,S
        PULS B,X,U,PC
FG4     JSR BADHAN
        BRA FG3

FPUTC   PSHS D,X,Y,U
        JSR FSLOT
        BCS OPERR
        LDB F_MODE,U
        CMPB #2
        BNE FPC2
        LDX F_PTR,U
        STA ,X+
        STX F_PTR,U
        LDD F_REM,U
        SUBD #1
        STD F_REM,U
        BNE FPC1
        JSR LOCK
        JSR FLUSH
        BRA OPEND
FPC1    ANDCC #$FE
        PULS D,X,Y,U,PC
FPC2    JSR BADHAN
        JMP OPERR

FREAD   PSHS D,X,Y,U
        LDD #0
        PSHS D           ; 0 bytes read, 2 A, 3 B, 4 X, 6 Y, 8 U
        LDB 3,S
        JSR FSLOT
        BCS FR9
        LDA F_MODE,U
        DECA
        BEQ FR1
        JSR BADHAN
        BRA FR9
FR1     LDD 6,S
        SUBD ,S
        BEQ FR8
        LDX F_REM,U
        BNE FR2
        JSR LOCK
        JSR FILL
        JSR UNLOCK
        BCC FR1
        LDX ,S
        BEQ FR9
        CMPB #E_EOF
        BEQ FR8
FR9     STB 3,S
        ORCC #1
        BRA FR7
FR8     ANDCC #$FE
FR7     PSHS CC
        LDD 5,S          ; the buffer address as it was
        SUBD 1,S
        STD 5,S
        LDD 1,S
        STD 7,S
        PULS CC
        LEAS 2,S
        PULS D,X,Y,U,PC
FR2     CMPD F_REM,U     ; copy what is wanted and there
        BLS FR3
        LDD F_REM,U
FR3     PSHS D
        LDX F_PTR,U
        LDY 6,S
FR4     LDA ,X+
        STA ,Y+
        DECB
        BNE FR4
        STX F_PTR,U
        STY 6,S
        LDD F_REM,U
        SUBD ,S
        STD F_REM,U
        LDD ,S++
        ADDD ,S
        STD ,S
        BRA FR1

FWRITE  PSHS D,X,Y
FW1     CMPY #0
        BEQ FW2
        LDA ,X+
        JSR FPUTC
        BCS FW3
        LEAY -1,Y
        BRA FW1
FW2     ANDCC #$FE
        PULS D,X,Y,PC
FW3     STB 1,S
        PULS D,X,Y,PC

DELETE  PSHS D,X,Y,U
        JSR LOCK
        JSR PARSNM
        BCS DLR
        JSR MOUNT
        BCS DLR
        JSR FIND
        BCS DLR
        LDX DIRPTR
        LDA 13,X
        JSR INUSE
        BCS DLR
        CLR ,X
        PSHS A
        LDA DIRSEC
        JSR WRDIR
        PULS A
        BCS DLR
        JSR FRCHN
        JSR WRFAT
DLR     JMP OPEND

RENAME  PSHS D,X,Y,U
        JSR LOCK
        LDX 4,S
        JSR PARSNM
        BCS DLR
        LDX #FNAM
        LDY #NEWNAM
        LDB #11
RN1     LDA ,X+
        STA ,Y+
        CMPA #'?
        BEQ RNBAD
        DECB
        BNE RN1
        LDX 2,S
        JSR PARSNM
        BCS DLR
        JSR MOUNT
        BCS DLR
        BSR RNSWAP       ; the new name must be free
        JSR FIND
        BCC RNOLD
        CMPB #E_FIND
        BNE RNERR
        BSR RNSWAP
        JSR FIND
        BCS DLR
        LDX DIRPTR
        LDA 13,X
        JSR INUSE
        BCS DLR
        LDY #NEWNAM
        LDB #11
RN2     LDA ,Y+
        STA ,X+
        DECB
        BNE RN2
        LDA DIRSEC
        JSR WRDIR
        BRA DLR
RNBAD   LDB #E_NAME
        FCB $8C          ; skip two bytes
RNOLD   LDB #E_EXIST
RNERR   ORCC #1
        BRA DLR
RNSWAP  LDX #FNAM
        LDY #NEWNAM
        LDB #11
RN3     LDA ,X
        PSHS A
        LDA ,Y
        STA ,X+
        PULS A
        STA ,Y+
        DECB
        BNE RN3
        RTS

DISKIO  PSHS D,X,Y,U
        JSR LOCK
        LDU #DOP
        LDD ,X
        STD ,U
        LDD 2,X
        STD 2,U
        LDD 4,X
        STD 4,U
        JSR DSKX
        JMP DLR

; ---- time and tables ----

TICKS   LDD TICKW
        RTS

GETTIM  PSHS CC,D
        ORCC #$50
        LDD HOUR
        STD ,X
        LDA SECOND
        STA 2,X
        PULS CC,D,PC

SETTIM  PSHS CC,D
        ORCC #$50
        LDD ,X
        STD HOUR
        LDA 2,X
        STA SECOND
        CLR SUBSEC
        PULS CC,D,PC

SYSTAB  LDX #SYST
        RTS
SYST    FDB JTAB,SYSNAM,PTAB,CTAB,MMAP

SYSNAM  FCC "EXIT  PUTC  PUTS  PUTNL PUTHEXPUTDECGETC  KEY   GETLIN"
        FCC "SETCURGETCURSCREENMORE  OPEN  CLOSE FGETC FPUTC FREAD FWRITE"
        FCC "DELETERENAMEDISKIOSPAWN WAIT  KILL  SLEEP YIELD ALLOC FREE  RESIZE"
        FCC "TICKS GETTIMSETTIMPERRORBREAK SYSTAB"
        FCC "DRIVE ABORT FFIRSTFNEXT "
        FCC "VOPEN VCLOSEVREG  VWRITEVREAD VFILL VSYNC HELD  "
        FCC "AOPEN ACLOSEAREG  SAY   TALKS HOOK  ",0

; Print the message for error B
PERROR  PSHS D,X
        LDX #ERRM
        JSR PUTS
        DECB
        CMPB #19
        BLO PE1
        INCB             ; a program's own number
        CLRA
        JSR PUTDEC
        BRA PE4
PE1     LDX #ERRS
PE2     TSTB
        BEQ PE3
PE5     LDA ,X+
        BNE PE5
        DECB
        BRA PE2
PE3     JSR PUTS
PE4     JSR PUTNL
        PULS D,X,PC
ERRM    FCC "ERROR: ",0
ERRS    FCC "END OF FILE",0
        FCC "NOT FOUND",0
        FCC "BAD NAME OR VALUE",0
        FCC "IN USE",0
        FCC "DISK FULL",0
        FCC "DIRECTORY FULL",0
        FCC "WRITE PROTECTED",0
        FCC "DISK I/O",0
        FCC "NO DISK",0
        FCC "OUT OF MEMORY",0
        FCC "TOO MANY FILES",0
        FCC "TOO MANY TASKS",0
        FCC "NOT A PROGRAM",0
        FCC "BAD HANDLE",0
        FCC "FILE EXISTS",0
        FCC "NO SUCH TASK",0
        FCC "NO VIDEO CHIP",0
        FCC "NO SOUND CHIP",0
        FCC "NO SPEECH CHIP",0
