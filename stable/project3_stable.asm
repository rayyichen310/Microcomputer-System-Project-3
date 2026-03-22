;  Third Project
;
;
	ORG 	00H
	
	LCD_RS 	EQU 	P1.0 	;0: instruction register, and 1: data register
	LCD_RW 	EQU 	P1.1	;0: Write, 1: Read
	LCD_E 	EQU 	P1.2	;Enable, active high to enable operations.
	LCD_DATA EQU 	P2	;data or instruction
	
	LJMP	MAIN

;ISR for INT0(8 bytes 0003H-000AH)
	ORG	0003H
	LJMP	ISR_INT0

;主程式開始
	ORG	30H

;根據8051 User's Manual, PSW.5是可以提供給User的general purpose使用,
;PSW.1是可以用於User definable flag
;在此程式內我們利用 PSW.5=0 或 PSW.5=1
;來判定 stop-watch 是"paused" 或是"running"
;PSW.5=0 => "paused", PSW.5=1 => "running"
;同時利用PSW.1來避免因User button可能因接觸不良或其他原因在一次按壓中,短時
;間產生多個非預期的interrupt而干擾程式的執行

MAIN:	CLR	PSW.5	;設定PSW.5初始值為0
	CLR	PSW.1	;設定PSW.1初始值為0

;	MOV	B,#30H	;test code  for display interrupt number, removed
	
;設定 External Interrupt0 (INT0)
	SETB TCON.0	;設定INT0 為 edge-triggered interrupt	
	SETB IE.7 	;EA = 1, global enable
	SETB IE.0 	;enable External Interrupt0,INT0 (P3.2)
	
;設定 timer 0
;設定C/T =0, as Timer, input from internal system clock
;設定GATE =0, the timer is enabled whenever the TR0 control bit is set
;設定 M1=0, M0=1 => Timer 0 為Mode 1
	MOV	TMOD,#00000001B	;TIMER 0, MODE 1, GATE = 0,C/T = 0
	CLR	TF0		;Clear timer 0 flag
	
;設定 1602 LCD Display	
	CLR 	LCD_RW 		;ground the RW pin in LCD 	
	MOV 	A, #00111000B 	;設定"Function Set" instruction
	CALL 	WR_IR 		;LCD為8 bits,2 lines display,5x8 font 
	MOV 	A, #00001100B 	;設定"Display On/Off Control" instruction
	CALL 	WR_IR 		;D=1 =>display on,C=0 =>cursor off,
				;B=0 =>cursor blink off
	MOV 	A, #00000110B 	;設定"Entry Mode Set" instruction
	CALL 	WR_IR 		;I/D=1 =>寫入資料到LCD時,Cursor向右移動
				;S=0 =>no display shift
	MOV 	A, #00000001B 	;設定"Clear Display" instrustion
	CALL 	WR_IR		;clear LCD display,LCD DDRAM address=OOH,
				;cursor位置為line one最左邊
	MOV	R5,#1		;延遲一些時間使LCD達穩定狀態
	CALL	DELAY

;將00:00:00顯示在LCD bottom line最右邊
	MOV 	A,#11001000B 	;設定DDRAM address為48H
	CALL 	WR_IR
	MOV	A,#30H	
	CALL	WR_DR		;顯示0xxxxxxx
	MOV	A,#30H
	CALL	WR_DR		;顯示00xxxxxx
	MOV	A,#':'
	CALL	WR_DR		;顯示00:xxxxx
	MOV	A,#30H
	CALL	WR_DR		;顯示00:0xxxx
	MOV	A,#30H
	CALL	WR_DR		;顯示00:00xxx
	MOV	A,#':'
	CALL	WR_DR		;顯示00:00:xx
	MOV	A,#30H
	CALL	WR_DR		;顯示00:00:0x
	MOV	A,#30H
	CALL	WR_DR		;顯示00:00:00

;Start running stop-watch
;設定R0為處理1/100秒位置的顯示數目的暫存器
;以此類推R1為處理1/10秒位置的顯示數目的暫存器
;以此類推R2為處理個位數秒位置的顯示數目的暫存器
;以此類推R3為處理十位數秒位置的顯示數目的暫存器
;以此類推R4為處理個位數分鐘的位置的顯示數目的暫存器
;設定R0,R1,R2,R3,R4,A初始值為30H,即顯示數字'0'
START:	MOV	R0,#30H		
	MOV	R1,#30H
	MOV	R2,#30H
	MOV	R3,#30H
	MOV	R4,#30H

;1/100秒 = 0.01ms = 10000微秒
;1 machine cycle ~ 1.085微秒(assume F=11.0592 MHz)
;N = 10000/1.085 = 9216
;所以 Timer 0 number of count = 65535-N+1 = 65535-9216+1 = 56320
;56320 = DC00H
;Timer 0, TH0= DCH, TL0 = 00H
	
LOOP:	MOV TH0, #0DCH 	; TH0 = DCH, high byte
	MOV TL0, #00H 	; TL0 = 00H, low byte
	SETB TR0 	; 啟動 Timer 0	
AGAIN: 	JNB TF0,AGAIN 	; 檢查 timer 0 flag 是否為1
	CLR TR0 	; 若為1,停止 Timer 0
	CLR TF0 	; 設定timer 0 flag為0 for 下一次1/100秒的計算

;檢查PSW.5 bit是否為1
;若為1 => stop-watch is running
;若為0 => stop-watch is paused

LOOP1:	JB	PSW.5,LOOP2	;若為1 => stop-watch is running
	MOV	R7,#20
	DJNZ	R7,$		;產生一些延遲穩定系統
;因在interrupt ISR內設定PSW.1=1去避免很短時間內產生非預期的interrupt干擾
;所以在下面程式內(paused狀態)設定PSW.1=0以便可以再次接受預期的interrupt	
	CLR	PSW.1
	JNB	PSW.5,LOOP1	;若為0 => stop-watch is paused
				;並繼續檢查值到PSW.5經由按下user button
				;產生 interrupt,改變PSW.5的值為1為止	
LOOP2:	MOV	B,#30H	;test code to display interrupt 次數in short time

;以下處理1/100秒位置的數字顯示	
	MOV 	A,#0CFH ;設定LCD DDRAM ADDR 為 4FH(1/100秒位置)	
	ACALL 	WR_IR
	INC	R0	;R0初始值=30H,R0=R0+1=>31H,32H,33H......,39H
	MOV	A,R0
	ACALL	WR_DR	;顯示LCD位置4FH(1/100秒位置)的數字為1,2,3,,.......,9

;因在interrupt ISR內設定PSW.1=1去避免很短時間內產生非預期的interrupt干擾
;所以在下面程式內(running狀態)設定PSW.1=0以接受預期的interrupt
	CLR	PSW.1		;設定設定PSW.1=0以便可以再次接受預期的
				;interrupt,stop-watch在running狀態下
	CJNE	R0,#3AH,LOOP	;當顯示數字不為9時,跳回LOOP,重新再算下一個
				;1/100秒位置的顯示數字
				;當為9時程式往下執行處理進位(1/10秒)事宜
					
	MOV 	A, #0CFH ;設定LCD DDRAM ADDR 為 4FH(1/100秒位置)	
	ACALL 	WR_IR
	MOV	A,#30H	;將1/100秒位置歸0,並顯示出來
	ACALL	WR_DR
	MOV	R0,#30H	;將R0設回初始值30H,以便1/100秒位置的顯示能再從1開始顯示

;以下處理1/10秒位置的數字顯示	
	MOV	A, #0CEH ;設定LCD DDRAM ADDR 為 4EH(1/10秒位置)
	ACALL 	WR_IR
	INC	R1	;R1初始值=30H,R1=R1+1=>31H,32H,33H......,39H
	MOV	A,R1
	ACALL	WR_DR	;顯示LCD位置4EH(1/10秒位置)的數字為1,2,3,,.......,9
	CJNE	R1,#3AH,LOOP	;當顯示數字不為9時,跳回LOOP,重新再算下一個
				;1/10秒位置的顯示數字
				;當顯示數字為9時程式往下執行處理進位(個位數秒位置)事宜
	MOV	A, #0CEH ;設定LCD DDRAM ADDR 為 4EH(1/10秒位置)
	ACALL 	WR_IR
	MOV	A,#30H	 ;將1/10秒位置歸0,並顯示出來
	ACALL	WR_DR
	MOV	R1,#30H	 ;將R1設回初始值30H,以便1/10秒位置的顯示能再從1開始顯示

;以下處理個位數秒位置的數字顯示
	MOV	A, #0CCH ;設定LCD DDRAM ADDR 為 4CH(個位數秒位置)
	ACALL 	WR_IR
	INC	R2	 ;R2初始值=30H,R2=R2+1=>31H,32H,33H......,39H
	MOV	A,R2
	ACALL	WR_DR	 ;顯示LCD位置4CH(秒位置)的數字為1,2,3,,.......,9
	CJNE	R2,#3AH,LOOP	;當顯示數字不為9時,跳回LOOP,重新再算下一個
				;個位數秒位置的顯示數字
				;當顯示數字為9時程式往下執行處理進位(十位數秒位置)事宜	
	MOV	A, #0CCH ;設定LCD DDRAM ADDR 為 4CH(個位數秒位置)
	ACALL 	WR_IR
	MOV	A,#30H	 ;將個位數秒位置歸0,並顯示出來
	ACALL	WR_DR
	MOV	R2,#30H	 ;將R2設回初始值30H,以便個位數秒位置的顯示能再從1開始顯示

;以下處理十位數秒位置的數字顯示
	MOV	A, #0CBH ;設定LCD DDRAM ADDR 為 4BH(十位數秒位置)
	ACALL 	WR_IR
	INC	R3	 ;R3初始值=30H,R3=R3+1=>31H,32H,33H...,36H
	MOV	A,R3
	ACALL	WR_DR	 ;顯示LCD位置4BH(十位數秒位置)的數字為1,2,3,4,5,6
	CJNE	R3,#36H,LOOP	;當顯示數字不為9時,跳回LOOP,重新再算下一個
				;十位數秒位置的顯示數字
				;當顯示數字為6時程式往下執行處理進位(個位數分鐘位置)事宜	
	MOV	A, #0CBH ;設定LCD DDRAM ADDR 為 4BH(十位數秒位置)
	ACALL 	WR_IR
	MOV	A,#30H	 ;將十個位數秒位置歸0,並顯示出來
	ACALL	WR_DR
	MOV	R3,#30H	 ;將R3設回初始值30H,以便位十數秒位置的顯示能再從1開始顯示

;以下處理個位數鐘分鐘位置的數字顯示
	MOV	A, #0C9H ;設定LCD DDRAM ADDR 為 49H(個位數分鐘位置)
	ACALL 	WR_IR
	INC	R4	 ;R4初始值=30H,R4=R4+1=>31H,32H,33H(roject要求:Up to 3 minutes)
	MOV	A,R4
	ACALL	WR_DR	 ;顯示LCD位置49H(個位數分鐘位置)的數字為1,2,3
	CJNE	R4,#33H,LOOP	;當顯示數字不為9時,跳回LOOP,重新再算下一個
				;個位數分鐘位置的顯示數字
				;當顯示數字為3時,stop-watch結束running
				
	JMP	$

;寫入"instruction"到LCD的Subroutine
;寫入"Data"到LCD DDRAM(Display Data RAM)的Subroutine
;需設定 P1.2(E)=1, P1.0(RS)=0, P1.1(R/W)=0
;LCD_RS EQU P1.0 ,0: instruction register, and 1: data register
;LCD_RW EQU P1.1 ,0: Write, 1: Read
;LCD_E 	EQU P1.2, ;Enable, active high to enable operations.
;LCD_DATA EQU P2, data or instruction
WR_IR: 	CLR 	LCD_RS	;LCD_RS=0: instruction register	
	SETB 	LCD_E	;LCD_E=1: enable operation
	MOV 	LCD_DATA, A	;output instruction to LCD
	MOV	R7,#50
	DJNZ	R7,$	;產生一些延遲穩定系統
	CLR 	LCD_E 	;產生falling edge signal on pin Enable 
	MOV	R7,#60
	DJNZ	R7,$	;產生一些延遲穩定系統	
	RET

;寫入"Data"到LCD DDRAM(Display Data RAM)的Subroutine
;需設定 P1.2(E)=1, P1.0(RS)=1, P1.1(R/W)=0
;LCD_RS EQU P1.0, 0: instruction register, and 1: data register
;LCD_RW EQU P1.1, 0: Write, 1: Read
;LCD_E 	EQU P1.2, Enable, active high to enable operations.
;LCD_DATA EQU P2, data or instruction
WR_DR: 	SETB 	LCD_RS	;LCD_RS=1: data register
	SETB 	LCD_E	;LCD_E=1: enable operation
	MOV 	LCD_DATA,A	;output data to LCD
	MOV	R7,#50
	DJNZ	R7,$	;產生一些延遲穩定系統
	CLR 	LCD_E 	;產生falling edge signal on pin Enable 
	MOV	R7,#50
	DJNZ	R7,$	;產生一些延遲穩定系統
	RET

;此Subroutine設定總延遲時間為 0.0202秒 x (R5)
;延遲時間計算如下:
;1 machine cycle約1.085微秒(假設系統F=11.0592 MHz)
;延遲時間=>2 machine cycle x 100(R7) = 2x1.085微秒x100 = 0.000217秒
;延遲時間=>0.000217秒+1.085微秒x2(2指令:MOV,DJNZ)=(0.000217秒+0.000002.17秒)x92(R6)=0.0202秒
DELAY:	MOV	R6,#92
DEL:	MOV	R7,#100
	DJNZ	R7,$		;產生0.000217秒的延遲
	DJNZ	R6,DEL		;產生0.0202秒的延遲
	DJNZ	R5,DELAY	;產生0.0202秒x(R5)的延遲
	RET


	ORG 200H
ISR_INT0:
;在interrupt ISR內設定PSW.1=1去避免很短時間內產生非預期的interrupt干擾
;當PSW.1=1時表示目前預期中的interrupt正在執行中,若有非預期的
;interrupt進來則直接執行RETI,直到PSW.1被設定為0時,才開始接受
;新產生的預期的interrupt,這樣可避免因User button可能因接觸不良或其他
;原因在一次按壓中,短時間產生多個interrupt而干擾程式的執行
	JB	PSW.1,OUT ;當PSW.1=1時直接執行RETI
	SETB	PSW.1	;設定PSW.1=1避免很短時間內產生非預期的interrupt干擾

	CPL	PSW.5	;在每次按壓user button產生interrupt後,變更PSW.5的值,
			;使running狀態變為pasused狀態
			;或pasused狀態變為running狀態
	MOV	R5,#15
	CALL	DELAY	;產生一些延遲穩定系統
OUT:	RETI
	
	END
	