# ZedBoard Systolic Matrix Accelerator

I built a complete Zynq-7000 system that multiplies two 2×2 matrices in FPGA logic and lets me explore the results directly on a ZedBoard. A four-element, output-stationary systolic array performs the multiply-accumulate operations, while a bare-metal Cortex-A9 application handles interaction over UART, switches, buttons, and LEDs.

The project connects custom Verilog to a real embedded software workflow: AXI4-Lite registers, a Vivado block design, a hardware handoff, and a Vitis application. The full result appears in the serial terminal, and the board LEDs show one result at a time.

## What I can demonstrate

- Enter eight unsigned values from 0 to 255 through PuTTY or the board switches and pushbuttons.
- Run the multiplication in programmable logic and read four 32-bit results from the processor.
- Press the center button to step through C00, C01, C10, and C11 on the eight LEDs.
- Press the center button once more to begin entering a new pair of matrices.

## Architecture

![ZedBoard system architecture](docs/images/architecture.svg)

```mermaid
flowchart LR
    PC[PuTTY / serial terminal] <-->|USB UART| PS[Zynq Cortex-A9 PS]
    SW[SW7–SW0] --> IN[AXI GPIO 0, channel 1]
    BTN[Pushbuttons] --> IN2[AXI GPIO 0, channel 2]
    PS <-->|AXI4-Lite via SmartConnect| ACC[Systolic AXI wrapper]
    PS <-->|AXI| IN
    PS <-->|AXI| IN2
    ACC --> ARRAY[2×2 output-stationary array]
    PS -->|AXI| OUT[AXI GPIO 1]
    OUT --> LED[LD7–LD0]
```

The PS writes the two matrices into accelerator registers, issues a start pulse, polls the done bit, and reads the four result registers. The controller staggers the row and column inputs. Each processing element forwards operands to its neighbor and accumulates its own products. The controller uses four compute cycles, including a flush cycle.

For example, C00 = A00 × B00 + A01 × B10. The other three processing elements calculate the corresponding row and column products.

## Repository layout

| Path | Contents |
| --- | --- |
| `rtl/pe.v` | Multiply-accumulate processing element with registered forwarding |
| `rtl/systolic_controller.v` | Control state machine and skewed input schedule |
| `rtl/systolic_array_2x2.v` | Four processing elements and their connections |
| `rtl/systolic_axi_lite.v` | Memory-mapped AXI4-Lite register interface |
| `vivado/design_1.tcl` | Vivado block-design reconstruction script |
| `vivado/create_project.tcl` | Project and HDL wrapper creation script |
| `software/main.c` | Vitis bare-metal application, UART and GPIO interaction |
| `hardware/design_1_wrapper.xsa` | Exported hardware handoff with bitstream |
| `hardware/design_1_wrapper.bit` | FPGA bitstream from the hardware build |
| `docs/` | Register map and operating notes |

## Target and tools

- Avnet ZedBoard, Zynq-7000 `xc7z020clg484-1`
- AMD Vivado 2026.2 with Avnet ZedBoard board part `avnet.com:zedboard:part0:1.4`
- AMD Vitis 2026.2, embedded development tools and standalone BSP for `ps7_cortexa9_0`
- Board power supply, USB PROG/JTAG cable and USB UART cable
- Any serial terminal configured for 115200 baud, 8 data bits, no parity, 1 stop bit

## Recreate the hardware

The exported XSA can be used directly for software development. To modify the hardware, recreate the Vivado project:

1. Install the ZedBoard board files matching the board part above. Vivado must recognize that board part.
2. Open Vivado's Tcl console and source `vivado/create_project.tcl` using its absolute path.
3. If the board files are in a custom repository, set the `ZEDBOARD_BOARD_REPO` environment variable to the board repository directory before launching Vivado.
4. Open `design_1`, validate the design, and generate the bitstream. The script creates the project under `build/vivado` and sets `design_1_wrapper` as top.
5. Export Hardware with the bitstream included if the hardware changes.

The block-design Tcl was exported from Vivado 2026.2. It uses the ZedBoard board interfaces for switch, button, and LED pin assignments. The separate PL system clock is unused because the design uses the PS fabric clock.

## Run the application

1. In Vitis Unified IDE, create a platform component from `hardware/design_1_wrapper.xsa`. Choose the standalone OS and `ps7_cortexa9_0`, then build the platform.
2. Create an application component targeting that platform and its standalone domain. Add `software/main.c` as the only application C source containing `main()`.
3. Build the application. Check `xparameters.h` if the address assignments differ from the map in [the register reference](docs/register-map.md).
4. Connect PROG/JTAG and UART, power the board, and open the UART COM port in PuTTY or the Vitis serial terminal.
5. Run the application on hardware from Vitis. The terminal prompts for each element of A and B in row-major order.

## Demo

The terminal below shows a run with the full result and the LED result prompt.

![Successful matrix multiplication in PuTTY](docs/images/terminal-results.png)

Enter `A = [[1, 2], [3, 4]]` and `B = [[5, 6], [7, 8]]`.

At each prompt, type a decimal value and press Enter. Alternatively, set SW7–SW0 to the binary value and press BTNR. After the eighth entry, the terminal prints:

```text
C (computed by PL hardware) = [[19, 22], [43, 50]]
```

The LEDs initially show 19 (`00010011`). Press and release BTNC to show 22, then 43, then 50. Press BTNC once more to start a new input sequence. The LEDs display the low eight bits of each result, so values above 255 wrap on the LEDs. The terminal retains the full 32-bit result.

## Design scope

This is a fixed 2×2 unsigned matrix demonstrator with 8-bit operands and 32-bit accumulators. It is designed to make the hardware and software interaction visible on a physical board. The included handoff targets the ZedBoard configuration used for this project; regenerate it when changing the block design or address map.
