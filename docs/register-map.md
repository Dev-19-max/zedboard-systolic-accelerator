# Register reference

The accelerator occupies a 4 KB AXI address range starting at `0x40000000` in the exported design. Offsets below are bytes and accesses use 32-bit words.

| Offset | Access | Register | Meaning |
| --- | --- | --- | --- |
| `0x00` | Write | CTRL | Bit 0 pulses start, bit 1 pulses software reset |
| `0x04` | Read | STATUS | Bit 0 indicates done |
| `0x08` | Read/write | A00 | Low 8 bits of A row 0, column 0 |
| `0x0C` | Read/write | A01 | Low 8 bits of A row 0, column 1 |
| `0x10` | Read/write | A10 | Low 8 bits of A row 1, column 0 |
| `0x14` | Read/write | A11 | Low 8 bits of A row 1, column 1 |
| `0x18` | Read/write | B00 | Low 8 bits of B row 0, column 0 |
| `0x1C` | Read/write | B01 | Low 8 bits of B row 0, column 1 |
| `0x20` | Read/write | B10 | Low 8 bits of B row 1, column 0 |
| `0x24` | Read/write | B11 | Low 8 bits of B row 1, column 1 |
| `0x28` | Read | C00 | 32-bit result |
| `0x2C` | Read | C01 | 32-bit result |
| `0x30` | Read | C10 | 32-bit result |
| `0x34` | Read | C11 | 32-bit result |

## GPIO

| Peripheral | Base address | Channel |
| --- | --- | --- |
| AXI GPIO 0 | `0x41200000` | 1 for switches, 2 for buttons |
| AXI GPIO 1 | `0x41210000` | 1 for eight LEDs |

The application uses button bit 0 for BTNC and the remaining button bits for confirming switch input. The LED GPIO receives `result & 0xFF`. Use the generated BSP `xparameters.h` as the authority if you change the address assignments.
