/* Exercise the native C entry point and initialized data. */
volatile unsigned char value = 41;

void main(void)
{
    ++value;
}
