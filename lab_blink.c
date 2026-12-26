#define REG(a) (*(volatile unsigned int *)(a))
#define DIR REG(0x2009C000u)
#define SET REG(0x2009C018u)
#define CLR REG(0x2009C01Cu)
#define DIP5 (1u << 9)
static void delay(void) {
    for (volatile unsigned i = 0; i < 100000; ++i) {}
}
int main(void) {
    DIR |= DIP5;
    for (;;) {
        SET = DIP5;
        delay();
        CLR = DIP5;
        delay();
    }
}
