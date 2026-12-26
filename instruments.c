/* LPC1768 virtual instruments. DIP26 = PWM1.1, DIP5 = generator input,
   DIP6 mirrors DIP5, DIP7 goes high after the ESP echo check. */
#define R(x) (*(volatile unsigned *)(x))
#define PWM(x) R(0x40018000u+(x))
#define UART(x) R(0x40010000u+(x))
#define BIT(x) (1u<<(x))
static int exchange(const char *cmd,const char *pattern){
    while (*cmd) {
        while (!(UART(0x14) & BIT(5))) {}
        UART(0) = *cmd++;
    }
    unsigned i=0;
    for(unsigned n=0;n<8000;n++){
        if(UART(0x14)&1){
            char c=UART(0);
            i=(c==pattern[i])?i+1:0;
            if(!pattern[i])return 1;
        }
    }
    return 0;
}
int main(void){
    R(0x2009C000)=BIT(8)|BIT(7);
    R(0x4002C010)=(R(0x4002C010)&~3u)|1u;
    R(0x400FC0C4)|=BIT(6);
    PWM(4)=2;
    PWM(0x0C)=24; /* simulator PWM peripheral clock 25 MHz */
    PWM(0x14)=2;
    PWM(0x18)=20000;
    PWM(0x1C)=1500;
    PWM(0x4C)=BIT(9);
    PWM(0x50)=3;
    PWM(4)=9;
    R(0x4002C000) = (R(0x4002C000) & ~(3u << 30)) | (1u << 30);
    R(0x4002C004) = (R(0x4002C004) & ~3u) | 1u;
    UART(0xC) = 0x83;
    UART(0) = 12;
    UART(4) = 0;
    UART(0x28) = 0xF2; /* 25 MHz PCLK, approximately 115200 baud. */
    UART(0xC) = 3;
    UART(8) = 7; /* Enable and reset both FIFOs. */
    if(exchange("AT+CWMODE=1\r\n","OK") &&
       exchange("AT+CWJAP=\"LAB\",\"\"\r\n","OK") &&
       exchange("AT+CIPSTART=\"TCP\",\"echo.lab\",7\r\n","OK") &&
       exchange("AT+CIPSEND=4\r\n",">") &&
       exchange("PING","+IPD,4:PING")) R(0x2009C018)=BIT(7);
    unsigned last=2;
    for(;;){
        unsigned level=(R(0x2009C014)>>9)&1;
        if(level!=last){
            if(level)R(0x2009C018)=BIT(8);else R(0x2009C01C)=BIT(8);
            PWM(0x1C)=level?2000:1000;
            PWM(0x50)=2;
            last=level;
        }
        for(volatile int i=0;i<60;i++){}
    }
}