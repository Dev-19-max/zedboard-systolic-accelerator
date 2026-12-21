/******************************************************************************
 * File: main.c
 * Description:
 *   Vitis PS-PL bare-metal C application for ZedBoard (Zynq-7000).
 *   Reads user-defined 8-bit matrix operands (a00..a11, b00..b11) directly from
 *   the ZedBoard slide switches (SW7..SW0) and pushbuttons via AXI GPIO, sends
 *   them to the 2x2 Systolic Array in PL (systolic_axi_lite), waits for
 *   hardware computation (done = 1), and prints the resulting C matrix over UART.
 ******************************************************************************/

#include <stdio.h>
#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"
#include "xgpio.h"
#include "sleep.h"
#include "xuartps_hw.h"

/* Base address for systolic_axi_lite_0 (0x40000000 in Vivado Address Editor) */
#ifdef XPAR_SYSTOLIC_AXI_LITE_0_BASEADDR
#define SYSTOLIC_BASEADDR XPAR_SYSTOLIC_AXI_LITE_0_BASEADDR
#else
#define SYSTOLIC_BASEADDR 0x40000000U
#endif

/* Register byte offsets matching systolic_axi_lite.v */
#define REG_CTRL   0x00U
#define REG_STATUS 0x04U
#define REG_A00    0x08U
#define REG_A01    0x0CU
#define REG_A10    0x10U
#define REG_A11    0x14U
#define REG_B00    0x18U
#define REG_B01    0x1CU
#define REG_B10    0x20U
#define REG_B11    0x24U
#define REG_C00    0x28U
#define REG_C01    0x2CU
#define REG_C10    0x30U
#define REG_C11    0x34U

/* Separate AXI GPIO output connected to the eight ZedBoard LEDs. */
static XGpio led_gpio;
#if defined(XPAR_AXI_GPIO_1_BASEADDR)
#define LED_GPIO_BASEADDR XPAR_AXI_GPIO_1_BASEADDR
#elif defined(XPAR_XGPIO_1_BASEADDR)
#define LED_GPIO_BASEADDR XPAR_XGPIO_1_BASEADDR
#else
#error "Add a second AXI GPIO for LEDs and check its base address in xparameters.h"
#endif

static XGpio gpio;      /* axi_gpio_0: channel 1 = switches, channel 2 = buttons */

static int init_gpios(void)
{
    int status;

#ifdef XPAR_AXI_GPIO_0_BASEADDR
    status = XGpio_Initialize(&gpio, XPAR_AXI_GPIO_0_BASEADDR);
#elif defined(XPAR_XGPIO_0_BASEADDR)
    status = XGpio_Initialize(&gpio, XPAR_XGPIO_0_BASEADDR);
#elif defined(XPAR_GPIO_0_DEVICE_ID)
    status = XGpio_Initialize(&gpio, XPAR_GPIO_0_DEVICE_ID);
#else
#error "AXI GPIO 0 not found in xparameters.h; check the Vitis platform"
#endif

    if (status != XST_SUCCESS) {
        xil_printf("ERROR: AXI GPIO init failed!\r\n");
        return XST_FAILURE;
    }

    status = XGpio_Initialize(&led_gpio, LED_GPIO_BASEADDR);
    if (status != XST_SUCCESS) {
        xil_printf("ERROR: LED GPIO init failed!\r\n");
        return XST_FAILURE;
    }
    XGpio_SetDataDirection(&led_gpio, 1, 0x00000000U);
    XGpio_DiscreteWrite(&led_gpio, 1, 0U);

    /* One AXI GPIO block: channel 1 is switches; channel 2 is buttons. */
    XGpio_SetDataDirection(&gpio, 1, 0xFFFFFFFFU);
    XGpio_SetDataDirection(&gpio, 2, 0xFFFFFFFFU);
    return XST_SUCCESS;
}
/* Enter a decimal value in the serial terminal and press Enter, or set
 * switches SW7..SW0 and press any PL pushbutton to confirm.
 * STDIN_BASEADDRESS is the UART selected for stdin in the BSP.
 */
#define CENTER_BUTTON_MASK 0x01U
#define INPUT_BUTTON_MASK 0x1EU
static u8 read_element_from_board(const char *elem_name)
{
    u32 last_sw = 0xFFFFFFFFU;
    unsigned int value = 0, digits = 0;

    xil_printf("\r\n%s: type 0..255 and press Enter, or set switches and press BTNR.\r\n", elem_name);
    while ((XGpio_DiscreteRead(&gpio, 2) & INPUT_BUTTON_MASK) != 0U)
        usleep(10000);

    for (;;) {
        u32 sw = XGpio_DiscreteRead(&gpio, 1) & 0xFFU;
        if (sw != last_sw) {
            xil_printf("  [SW] %u\r\n", (unsigned int)sw);
            last_sw = sw;
        }
        if (XUartPs_IsReceiveData(STDIN_BASEADDRESS)) {
            char ch = (char)XUartPs_RecvByte(STDIN_BASEADDRESS);
            if (ch >= '0' && ch <= '9') {
                unsigned int next = value * 10U + (unsigned int)(ch - '0');
                if (digits < 3U && next <= 255U) {
                    value = next;
                    digits++;
                    xil_printf("%c", ch);
                }
            } else if ((ch == '\r' || ch == '\n') && digits != 0U) {
                xil_printf("\r\n  Locked %s = %u\r\n", elem_name, value);
                return (u8)value;
            } else if ((ch == '\b' || ch == 127) && digits != 0U) {
                value /= 10U;
                digits--;
                xil_printf("\b \b");
            }
        }
        if ((XGpio_DiscreteRead(&gpio, 2) & INPUT_BUTTON_MASK) != 0U) {
            usleep(30000);
            if ((XGpio_DiscreteRead(&gpio, 2) & INPUT_BUTTON_MASK) != 0U) {
                sw = XGpio_DiscreteRead(&gpio, 1) & 0xFFU;
                while ((XGpio_DiscreteRead(&gpio, 2) & INPUT_BUTTON_MASK) != 0U)
                    usleep(10000);
                usleep(20000);
                xil_printf("\r\n  Locked %s = %u\r\n", elem_name, (unsigned int)sw);
                return (u8)sw;
            }
        }
        usleep(1000);
    }
}
/* ZedBoard board interface: button bit 0 = BTNC. */


static void wait_for_center_press(void)
{
    while ((XGpio_DiscreteRead(&gpio, 2) & CENTER_BUTTON_MASK) != 0U)
        usleep(10000);
    for (;;) {
        if ((XGpio_DiscreteRead(&gpio, 2) & CENTER_BUTTON_MASK) != 0U) {
            usleep(30000);
            if ((XGpio_DiscreteRead(&gpio, 2) & CENTER_BUTTON_MASK) != 0U) {
                while ((XGpio_DiscreteRead(&gpio, 2) & CENTER_BUTTON_MASK) != 0U)
                    usleep(10000);
                usleep(20000);
                return;
            }
        }
        usleep(1000);
    }
}

static void browse_results(u32 c00, u32 c01, u32 c10, u32 c11)
{
    const u32 values[4] = {c00, c01, c10, c11};
    const char *names[4] = {"C00", "C01", "C10", "C11"};
    unsigned int i;
    for (i = 0; i < 4; ++i) {
        XGpio_DiscreteWrite(&led_gpio, 1, values[i] & 0xFFU);
        xil_printf("LEDs: %s = %u (low 8 bits). Press BTNC for %s.\r\n",
                   names[i], (unsigned int)values[i],
                   i == 3 ? "new multiplication" : "next result");
        wait_for_center_press();
    }
}
static void run_systolic_hw(u8 a00, u8 a01, u8 a10, u8 a11,
                            u8 b00, u8 b01, u8 b10, u8 b11)
{
    u32 c00, c01, c10, c11;

    /* 1. Write user-entered A and B operands to PL registers */
    Xil_Out32(SYSTOLIC_BASEADDR + REG_A00, a00);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_A01, a01);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_A10, a10);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_A11, a11);

    Xil_Out32(SYSTOLIC_BASEADDR + REG_B00, b00);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_B01, b01);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_B10, b10);
    Xil_Out32(SYSTOLIC_BASEADDR + REG_B11, b11);

    /* 2. Trigger hardware start pulse (auto-clears in 1 PL clock cycle) */
    Xil_Out32(SYSTOLIC_BASEADDR + REG_CTRL, 0x01U);

    /* 3. Poll hardware done flag (REG_STATUS bit 0) */
    while ((Xil_In32(SYSTOLIC_BASEADDR + REG_STATUS) & 0x01U) == 0U) {
        /* Wait for PL systolic array */
    }

    /* 4. Read hardware-computed results from PE00..PE11 */
    c00 = Xil_In32(SYSTOLIC_BASEADDR + REG_C00);
    c01 = Xil_In32(SYSTOLIC_BASEADDR + REG_C01);
    c10 = Xil_In32(SYSTOLIC_BASEADDR + REG_C10);
    c11 = Xil_In32(SYSTOLIC_BASEADDR + REG_C11);

    /* Show the low eight bits of C00 on LD7..LD0. */
    XGpio_DiscreteWrite(&led_gpio, 1, c00 & 0xFFU);
    xil_printf("\r\n================ RESULT ================\r\n");
    xil_printf("A = [[%3u, %3u], [%3u, %3u]]\r\n", a00, a01, a10, a11);
    xil_printf("B = [[%3u, %3u], [%3u, %3u]]\r\n", b00, b01, b10, b11);
    xil_printf("C (computed by PL hardware) = [[%u, %u], [%u, %u]]\r\n",
               (unsigned int)c00, (unsigned int)c01,
               (unsigned int)c10, (unsigned int)c11);
    xil_printf("========================================\r\n");
    browse_results(c00, c01, c10, c11);
}

int main(void)
{
    u8 a00, a01, a10, a11;
    u8 b00, b01, b10, b11;

    xil_printf("\r\n========================================================\r\n");
    xil_printf("2x2 Output-Stationary Systolic Array (ZedBoard PS-PL)\r\n");
    xil_printf("Enter Matrix A & B using UART or switches + buttons!\r\n");
    xil_printf("========================================================\r\n");

    if (init_gpios() != XST_SUCCESS) {
        return XST_FAILURE;
    }

    /* Soft-reset the systolic array once at startup */
    Xil_Out32(SYSTOLIC_BASEADDR + REG_CTRL, 0x02U);

    while (1) {
        xil_printf("\r\n--- New 2x2 Matrix Multiplication ---\r\n");
        a00 = read_element_from_board("a00");
        a01 = read_element_from_board("a01");
        a10 = read_element_from_board("a10");
        a11 = read_element_from_board("a11");

        b00 = read_element_from_board("b00");
        b01 = read_element_from_board("b01");
        b10 = read_element_from_board("b10");
        b11 = read_element_from_board("b11");

        run_systolic_hw(a00, a01, a10, a11, b00, b01, b10, b11);
    }
    return 0;
}






