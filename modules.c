/* OM11043 lab: all pin numbers refer to the module sockets in Hardware.
   LCD RS E D4 D5 D6 D7 -> P5..P10. SEG A..F -> P26..P21, G -> P29.
   R G B -> P27 P28 P30. KEY R1 C1 -> P11 P12. POT OUT -> P15.
   Scope CH1 -> P27, CH2 -> P30. Key 1 is active low. */
#define REG(a) (*(volatile unsigned *)(a))
#define BIT(n) (1u<<(n))
#define SET REG(0x2009C018)
#define CLR REG(0x2009C01C)
#define ADC REG(0x40034000)
#define LCDMASK (BIT(9)|BIT(8)|BIT(7)|BIT(6)|3u)
static void nibble(unsigned n, unsigned rs) {
    CLR = LCDMASK;
    SET = (rs<<9) | ((n&1)<<7) | ((n&2)<<5) | ((n&12)>>2);
    SET = BIT(8);
    CLR = BIT(8);
}
static void send(unsigned data,unsigned rs){
    nibble(data>>4,rs);
    nibble(data,rs);
}
int main(void){
    REG(0x2009C000) = LCDMASK | BIT(18) | BIT(11) | BIT(10) | BIT(4) | BIT(5);
    REG(0x2009C040) = 63;
    REG(0x2009C058) = 63; /* zero */
    REG(0x4001000C)=0x83;
    REG(0x40010000)=125;
    REG(0x40010004)=0;
    REG(0x40010028)=0x41; /* 9600 at PCLK 24 MHz */
    REG(0x4001000C)=3;
    REG(0x400FC0C4) |= BIT(12);
    REG(0x4002C004) = (REG(0x4002C004)&~(3u<<14)) | BIT(14);
    nibble(2,0);
    send(0x28,0); send(0x0C,0); send(1,0);
    const char *s = "LPC1768 LAB";
    while(*s) send(*s++,1);
    for(unsigned phase=0;;phase^=1){
        ADC=BIT(21)|BIT(24)|(7u<<8)|1;
        unsigned data;
        do {data=REG(0x40034004);}while(!(data&BIT(31)));
        ADC=BIT(21)|(7u<<8)|1;
        unsigned code=(data>>4)&4095u;
        send(0xC0,0);
        const char *digits="0123456789ABCDEF";
        send(digits[code>>8],1);send(digits[(code>>4)&15],1);send(digits[code&15],1);
        if(code>=2048)SET=BIT(10);else CLR=BIT(10);
        if(REG(0x2009C014)&BIT(17)) CLR=BIT(4);else SET=BIT(4);
        if(phase)SET=BIT(11)|BIT(5);else CLR=BIT(11)|BIT(5);
        for(volatile unsigned i=0;i<42000;i++){}
    }
}