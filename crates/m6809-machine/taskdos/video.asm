
; ---- video display processor TMS9918A ----
; $FF70 moves data, $FF71 takes addresses and registers and gives the status.
; One program at a time has it; the picture goes off when that program ends.

VDATA   EQU $FF70
VCTRL   EQU $FF71
VOWN    EQU $D9E8        ; id of the program that has it
E_NOVDP EQU 17

; Clear the video memory, then set the registers 0-7 from X.
VOPEN   PSHS CC,D,X,Y
        ORCC #$50
        LDB #E_USE
        LDA VOWN
        BEQ VO1
        CMPA CURPID
        BNE VO4
VO1     LDA VCTRL        ; the next byte is a first one
        LDX #0
        JSR VSETW
        LDD #$A55A       ; is there any video memory?
        STA VDATA
        NOP
        STB VDATA
        JSR VSETR
        LDB #E_NOVDP
        CMPA VDATA
        BNE VO4
        LDA VDATA
        CMPA #$5A
        BNE VO4
        LDA CURPID
        STA VOWN
        PULS CC
        LDD #$8001       ; no picture meanwhile
        BSR VREG
        CLRA
        LDY #$4000
        BSR VFILL
        LDX 2,S
        CLRB
VO2     LDA ,X+
        BSR VREG
        INCB
        CMPB #8
        BNE VO2
        ANDCC #$FE
        PULS D,X,Y,PC
VO4     STB 2,S
        PULS CC
        ORCC #1
        PULS D,X,Y,PC

; A=value for register B
VREG    PSHS B
        STA VCTRL
        ORB #$80
        STB VCTRL
        PULS B,PC

; Give it back: picture off.
VCLOSE  PSHS D
        LDA VOWN
        CMPA CURPID
        BNE VC1
        CLR VOWN
        LDD #$8001
        BSR VREG
VC1     PULS D,PC

; Y bytes from memory at X to the video memory at U
VWRITE  PSHS A,X,Y
        EXG X,U
        BSR VSETW
        EXG X,U
VW1     LDA ,X+
        STA VDATA
        LEAY -1,Y
        BNE VW1
        PULS A,X,Y,PC

; Y bytes from the video memory at U to X
VREAD   PSHS A,X,Y
        EXG X,U
        BSR VSETR
        EXG X,U
VR1     LDA VDATA
        STA ,X+
        LEAY -1,Y
        BNE VR1
        PULS A,X,Y,PC

; Y times byte A into the video memory at X
VFILL   PSHS Y
        BSR VSETW
VF1     STA VDATA
        LEAY -1,Y
        BNE VF1
        PULS Y,PC

; Set the video address X to write or to read there.
VSETW   PSHS D
        TFR X,D
        ORA #$40
VSET1   STB VCTRL
        STA VCTRL
        PULS D,PC
VSETR   PSHS D
        TFR X,D
        ANDA #$3F
        BRA VSET1

; Wait for the end of the picture; others run meanwhile. Reading the status
; clears it, so what the earlier looks have seen is added.
VSYNC   CLR ,-S
VS1     LDA VCTRL
        ORA ,S
        STA ,S
        BMI VS2
        JSR YIELD
        BRA VS1
VS2     PULS A,PC

; Keys held down now. Carry: the program is not the one in front on the
; visible screen, the keys are not for it.
HELD    PSHS CC,B,X,U
        JSR MYCON
        CLRA
        CMPU ACONP
        BNE KY2
        LDB CURPID
        CMPB C_FG,U
        BNE KY2
        LDX #KPREV+8     ; the keys are in row 3 of the columns 3-7
KY1     LDB ,-X
        LSRB
        LSRB
        LSRB
        LSRB
        ROLA
        CMPX #KPREV+3
        BNE KY1
        PULS CC,B,X,U
        ANDCC #$FE
        RTS
KY2     PULS CC,B,X,U
        ORCC #1
        RTS

; ---- sound chip AY-3-8910 ----
; $FF60 takes the number of a register, $FF61 its value. One program at a time
; has the chip; it falls silent when that program ends.

AADDR   EQU $FF60
ADATA   EQU $FF61
AOWN    EQU $D9E9        ; id of the program that has it
E_NOAY  EQU 18

; Take it, with all voices off.
AOPEN   PSHS CC,D
        ORCC #$50
        LDB #E_USE
        LDA AOWN
        BEQ AO1
        CMPA CURPID
        BNE AO3
AO1     LDD #$A50B       ; is there one? This register keeps all bits
        BSR AREG
        LDB #E_NOAY
        CMPA ADATA
        BNE AO3
        COMA
        STA ADATA
        CMPA ADATA
        BNE AO3
        LDA CURPID
        STA AOWN
        BSR ASTILL
        PULS CC,D
        ANDCC #$FE
        RTS
AO3     STB 2,S
        PULS CC,D
        ORCC #1
        RTS

; Give it back.
ACLOSE  PSHS D
        LDA AOWN
        CMPA CURPID
        BNE AC1
        CLR AOWN
        BSR ASTILL
AC1     PULS D,PC

; Registers 0-13 to 0, all voices off
ASTILL  LDD #13
AS1     BSR AREG
        DECB
        BPL AS1
        LDD #$3F07

; A=value for register B
AREG    STB AADDR
        STA ADATA
        RTS

; ---- speech synthesizer: CTS256A-AL2 with SP0256-AL2 ----
; Like a printer it is for all programs. $FF52 takes text, $FF50 single sounds.

SDATA   EQU $FF50        ; bit 1: silent
STEXT   EQU $FF52
SSTAT   EQU $FF53        ; bit 0: still working on the text
E_NOSAY EQU 19

; Speak text X when the last one is finished.
SAY     PSHS CC,D,X
SAY1    ORCC #$50
        LDA SSTAT
        ANDA #$FC
        BNE SAY4
        BSR TALKS
        BEQ SAY2
        LDD #2
        JSR SLEEP
        BRA SAY1
SAY2    LDA ,X+
        BEQ SAY3
        STA STEXT
        BRA SAY2
SAY3    LDA #13
        STA STEXT
        PULS CC
        ANDCC #$FE
        PULS D,X,PC
SAY4    LDB #E_NOSAY
        STB 2,S
        PULS CC
        ORCC #1
        PULS D,X,PC

TALKS   LDA SSTAT        ; $FF: there is no chip
        BITA #$FC
        BNE TA2
        LSRA
        BCS TA1
        LDA SDATA
        BITA #2
        BNE TA2
TA1     LDA #1
        RTS
TA2     CLRA
        RTS

; ---- routines called 60 times per second ----
; Call X from the interrupt, with DP as now and A = ticks since the last time.
HOOK    PSHS CC,D,Y
        ORCC #$50
        BSR UNHOOK
        LEAX ,X
        BEQ HK2
        CLRA
        BSR HKFIND
        BCS HK3
        LDA CURPID
        TFR DP,B
        STD ,Y
        STX 2,Y
HK2     PULS CC
        ANDCC #$FE
        PULS D,Y,PC
HK3     LDB #E_TASKS
        STB 2,S
        PULS CC
        ORCC #1
        PULS D,Y,PC

UNHOOK  LDA CURPID
        BSR HKFIND
        BCS HKF2
        CLR ,Y
        RTS
; Entry of program A > Y; carry: there is none
HKFIND  LDY #HOOKT
HKF1    CMPA ,Y
        BEQ HKF2
        LEAY 4,Y
        CMPY #HOOKT+20
        BNE HKF1
        ORCC #1
HKF2    RTS
KEND
