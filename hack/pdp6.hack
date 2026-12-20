; The instruction names of the PDP-6, as DDT has them: the table of
; DDT X40 (MIT, reconstructed by aap), the text between each HACK [
; and its ] as it stands there.

;INITIAL DISPATCH
63^. FLO/ HAK/ ACCP/ BOOLE/ H HWT/ T ACBM/ . 

;BYTE AND FLOATING INST
FLO: 33^ ... BYTE/ FAD A/ FSB A/ FMP A/ FDV A:
 21^ LMB/ R LMB: 02^ . L:L. M:M. B:B. BYTE: 03^ .. 
 FS C/ IB P: P. I LD/ LD: LD B/ I DP/ DP: DP B/

;FWT, FIXED POINT ARITH, MISC.
HAK: 33^ MV/ MV: MOV MO/ ML/ DV/ SH/ H1/ JP/
 21^ ADD IMB/ SU BIMB: B IMB: 02^ . I:I. M/ B/ MO: 22^
 EIMS: E IMS/ S IMS/ N IMS/ M IMS: 02^ . I/ M/ S: S. 
 ML: 21^ I ML1/ ML1: MUL IMB/ DV: 21^ I DV1/ DV1:
 DI DV2: V IMB/ H1: 03^ EXC S3/ BL T: T. AO/ AO: AOBJ
 AOB/ JRS T/ JFC L/ XC T/ . AOB: 01^ P/ N/
 JP: 03^ PU/ PU: PUSH PUS/ PO/ PO: POP POP/ JSR. 
 JS P/ JS PA: A. JR PA/ PUS: 01^  J: J.. POP:
 01^ . J/  SH: 02^ A S2/ ROT S1/ L S2: S S3: H S1/ . 
 S1: 21^ . C: C. 

;ARITH COMP, SKIP, JUMP
ACCP: 42^ CA CA1/ SJ/ A JS/ S JS: O 31^
 J COMP/ S COMP/ CA1: 31^ I COMP/ M COMP/
  SJ: 31^ JUM PSJ/ SKI PSJ: P COMP:
 03^ . L/ E: E. L E/ PA/ G E/ N: N. G. 

;BOOLEAN
BOOLE: 24^ ST/ AN: AND B2/ AN/ ST/ AN/ ST/
 X OR: OR B2/ I OR/ AN/ EQ DV2/ ST/ OR/ ST/ OR/ OR/
 ST: SET B2: 24^ Z IMB/ IMB/ CA: C TA/ TM: M IMB/
 CM: C TM/ TA: A IMB/ IMB/ IMB/ CB: C BIMB/ IMB/ CA/
 CA/ CM/ CM/ CB/ O IMB/ 

;HALF WORDS
HWT: 51^ HW1/ 21^ R HW2/ L HW2: R HW3/ HW1:
 21^ L HW4/ R HW4: L HW3: 32^ IMS/ Z IMS/ O IMS/
 EIMS/ 

;TEST INST
ACBM: 31^ AC1/ 01^ D AC2/ S AC2/ AC1: 01^ R AC2/ L 
 AC2: 42^ N EAN/ Z EAN/ C EAN/ O EAN: 12^ . E/ PA/ N/ 
