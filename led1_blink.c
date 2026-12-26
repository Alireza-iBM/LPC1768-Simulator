#define REG(a) (*(volatile unsigned int *)(a))
#define DIR REG(0x2009C020u)
#define SET REG(0x2009C038u)
#define CLR REG(0x2009C03Cu)
#define LED1 (1u << 18)
static void delay(void) {
    for (volatile unsigned i = 0; i < 100000; ++i) {}
}
int main(void) {
    DIR |= LED1;
    for (;;) {
        SET = LED1;
        delay();
        CLR = LED1;
        delay();
    }
}
