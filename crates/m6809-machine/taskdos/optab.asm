; INSTRUCTIONS OF THE 6809 FOR ASM AND DASM
; GROUPS: KIND, THEN NAME AND OPCODE, THEN 0
; KIND  0 NO OPERAND      1 #BYTE
;       2 #BYTE OR MEMORY 3 #WORD OR MEMORY
;       4 MEMORY          5 MEMORY, SHIFTS ETC.
;       6 LEA  7 STACK  8 REGISTERS
;       9 BRANCH  10 LONG BRANCH  11 DIRECTIVE
; +$40 PREFIX $10, +$80 PREFIX $11, $FF END

OPTAB   FCB 0
        FCC "NOP  ",$12
        FCC "SYNC ",$13
        FCC "DAA  ",$19
        FCC "SEX  ",$1D
        FCC "RTS  ",$39
        FCC "ABX  ",$3A
        FCC "RTI  ",$3B
        FCC "MUL  ",$3D
        FCC "SWI  ",$3F
        FCC "NEGA ",$40
        FCC "COMA ",$43
        FCC "LSRA ",$44
        FCC "RORA ",$46
        FCC "ASRA ",$47
        FCC "ASLA ",$48
        FCC "LSLA ",$48
        FCC "ROLA ",$49
        FCC "DECA ",$4A
        FCC "INCA ",$4C
        FCC "TSTA ",$4D
        FCC "CLRA ",$4F
        FCC "NEGB ",$50
        FCC "COMB ",$53
        FCC "LSRB ",$54
        FCC "RORB ",$56
        FCC "ASRB ",$57
        FCC "ASLB ",$58
        FCC "LSLB ",$58
        FCC "ROLB ",$59
        FCC "DECB ",$5A
        FCC "INCB ",$5C
        FCC "TSTB ",$5D
        FCC "CLRB ",$5F
        FCB 0,$40
        FCC "SWI2 ",$3F
        FCB 0,$80
        FCC "SWI3 ",$3F
        FCB 0,1
        FCC "ORCC ",$1A
        FCC "ANDCC",$1C
        FCC "CWAI ",$3C
        FCB 0,2
        FCC "SUBA ",$80
        FCC "CMPA ",$81
        FCC "SBCA ",$82
        FCC "ANDA ",$84
        FCC "BITA ",$85
        FCC "LDA  ",$86
        FCC "EORA ",$88
        FCC "ADCA ",$89
        FCC "ORA  ",$8A
        FCC "ADDA ",$8B
        FCC "SUBB ",$C0
        FCC "CMPB ",$C1
        FCC "SBCB ",$C2
        FCC "ANDB ",$C4
        FCC "BITB ",$C5
        FCC "LDB  ",$C6
        FCC "EORB ",$C8
        FCC "ADCB ",$C9
        FCC "ORB  ",$CA
        FCC "ADDB ",$CB
        FCB 0,3
        FCC "SUBD ",$83
        FCC "CMPX ",$8C
        FCC "LDX  ",$8E
        FCC "ADDD ",$C3
        FCC "LDD  ",$CC
        FCC "LDU  ",$CE
        FCB 0,$43
        FCC "CMPD ",$83
        FCC "CMPY ",$8C
        FCC "LDY  ",$8E
        FCC "LDS  ",$CE
        FCB 0,$83
        FCC "CMPU ",$83
        FCC "CMPS ",$8C
        FCB 0,4
        FCC "STA  ",$87
        FCC "STB  ",$C7
        FCC "STX  ",$8F
        FCC "STD  ",$CD
        FCC "STU  ",$CF
        FCC "JSR  ",$8D
        FCB 0,$44
        FCC "STY  ",$8F
        FCC "STS  ",$CF
        FCB 0,5
        FCC "NEG  ",$00
        FCC "COM  ",$03
        FCC "LSR  ",$04
        FCC "ROR  ",$06
        FCC "ASR  ",$07
        FCC "ASL  ",$08
        FCC "LSL  ",$08
        FCC "ROL  ",$09
        FCC "DEC  ",$0A
        FCC "INC  ",$0C
        FCC "TST  ",$0D
        FCC "JMP  ",$0E
        FCC "CLR  ",$0F
        FCB 0,6
        FCC "LEAX ",$30
        FCC "LEAY ",$31
        FCC "LEAS ",$32
        FCC "LEAU ",$33
        FCB 0,7
        FCC "PSHS ",$34
        FCC "PULS ",$35
        FCC "PSHU ",$36
        FCC "PULU ",$37
        FCB 0,8
        FCC "EXG  ",$1E
        FCC "TFR  ",$1F
        FCB 0,9
        FCC "BRA  ",$20
        FCC "BRN  ",$21
        FCC "BHI  ",$22
        FCC "BLS  ",$23
        FCC "BCC  ",$24
        FCC "BHS  ",$24
        FCC "BCS  ",$25
        FCC "BLO  ",$25
        FCC "BNE  ",$26
        FCC "BEQ  ",$27
        FCC "BVC  ",$28
        FCC "BVS  ",$29
        FCC "BPL  ",$2A
        FCC "BMI  ",$2B
        FCC "BGE  ",$2C
        FCC "BLT  ",$2D
        FCC "BGT  ",$2E
        FCC "BLE  ",$2F
        FCC "BSR  ",$8D
        FCB 0,10
        FCC "LBRA ",$16
        FCC "LBSR ",$17
        FCB 0,$4A
        FCC "LBRN ",$21
        FCC "LBHI ",$22
        FCC "LBLS ",$23
        FCC "LBCC ",$24
        FCC "LBHS ",$24
        FCC "LBCS ",$25
        FCC "LBLO ",$25
        FCC "LBNE ",$26
        FCC "LBEQ ",$27
        FCC "LBVC ",$28
        FCC "LBVS ",$29
        FCC "LBPL ",$2A
        FCC "LBMI ",$2B
        FCC "LBGE ",$2C
        FCC "LBLT ",$2D
        FCC "LBGT ",$2E
        FCC "LBLE ",$2F
        FCB 0,11
        FCC "ORG  ",0
        FCC "EQU  ",1
        FCC "SET  ",2
        FCC "FCB  ",3
        FCC "FCC  ",4
        FCC "FDB  ",5
        FCC "RMB  ",6
        FCC "END  ",7
        FCC "INCLU",8
        FCB 0,$FF

; REGISTERS: NAME, STACK BIT, TFR CODE
REGTAB  FCC "D ",6,0
        FCC "X ",$10,1
        FCC "Y ",$20,2
        FCC "U ",$40,3
        FCC "S ",$40,4
        FCC "PC",$80,5
        FCC "A ",2,8
        FCC "B ",4,9
        FCC "CC",1,10
        FCC "DP",8,11
        FCB 0
