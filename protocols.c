/* OM11043. I2C2 SDA/SCL: P28/P27. SPI via SSP1 CLK/SO/SI/CS:
   P7/P6/P5/P8. CAN1 peer TX/RX: P9/P10. Send CAN 0x321 from Buses. */
#define R(a) (*(volatile unsigned *)(a))
#define I(o) R(0x400A0000u+(o))
#define S(o) R(0x40030000u+(o))
#define C(o) R(0x40044000u+(o))
#define LED(n) R(0x2009C038u)=(1u<<(n))
static int ready(unsigned expected){
    for(unsigned i=0;i<10000;i++)
        if(I(0)&8)return I(4)==expected;
    return 0;
}
static int send(unsigned v,unsigned status){
    I(8)=v; I(24)=0x28; return ready(status);
}
static int eeprom(void){
    I(16)=125; I(20)=125; I(0)=0x60;
    if(!ready(8)||!send(0xA0,0x18)||!send(0x12,0x28)||!send(0x5A,0x28))return 0;
    I(0)=16; I(24)=8;
    I(0)=32;
    if(!ready(8)||!send(0xA0,0x18)||!send(0x12,0x28))return 0;
    I(0)=32; I(24)=8;
    if(!ready(16)||!send(0xA1,0x40))return 0;
    I(24)=12;
    if(!ready(0x58))return 0;
    unsigned result=I(8);
    I(0)=16; I(24)=8;
    return result==0x5A;
}
static unsigned xfer(unsigned b){
    S(8)=b;
    for(unsigned i=0;i<10000;i++)if(S(12)&4)return S(8);
    return 0x100;
}
static int memory(void){
    R(0x2009C018)=64; R(0x2009C000)|=64;
    S(0)=7; S(16)=10; S(4)=2;
    R(0x2009C01C)=64;
    xfer(2); xfer(0); xfer(0x20); xfer(0xA5);
    R(0x2009C018)=64;
    R(0x2009C01C)=64;
    xfer(3); xfer(0); xfer(0x20);
    unsigned result=xfer(0);
    R(0x2009C018)=64;
    return result==0xA5;
}
static void transmit(unsigned id,unsigned word){
    C(0x30)=4u<<16; C(0x34)=id; C(0x38)=word; C(4)=0x21;
}
int main(void){
    R(0x400FC0C4)|=(1u<<26)|(1u<<10)|(1u<<13);
    R(0x4002C000)=5|(2u<<14)|(2u<<16)|(2u<<18)|(2u<<20)|(2u<<22);
    R(0x2009C020)|=(1u<<18)|(1u<<20)|(1u<<21)|(1u<<23);
    if(eeprom()) LED(18);
    if(memory()) LED(20);
    C(0)=1; C(0x14)=0x001C0003; R(0x4003C000)=2; C(0)=0;
    C(0x10)=2; /* Capture completion of transmit buffer 1 in ICR. */
    transmit(0x123,0x44332211);
    if(C(12)&2) LED(21);
    for(;;){
        if(C(8)&1){
            unsigned id=C(0x24),word=C(0x28);
            C(4)=4;
            if(id==0x321){
                transmit(0x322,word^0xFFFFFFFFu);
                LED(23);
            }
        }
        for(volatile int i=0;i<200;i++){}
    }
}