# AXI4 Master Bridge — RTL & UVM Verification Environment

A parameterizable AXI4 Master Bridge written in Verilog, verified with a class-based UVM testbench, SystemVerilog Assertions (SVA), functional coverage, and testing.

The design converts a simple user-side streaming interface into burst-based AXI4 transactions on all five channels (AW, W, B, AR, R).

## Key Design Features (RTL)

- **Unaligned Address Handling & Dynamic Strobes** — Supports transfers starting at arbitrary byte boundaries (non-zero lower bits of `start_addr`). The write data driver applies the start-offset mask to `WSTRB` on the first beat of a burst to protect adjacent memory locations.
- **Transaction Splitting** — Uses ceiling division to calculate burst lengths and splits large user requests into AXI bursts of at most 256 beats, so no burst crosses a 4KB boundary.
- **Read-After-Write (RAW) Hazard Protection** — An address comparator and a write-active tracker stall `m_axi_arvalid` when a read targets the address of a queued or active write, and release it when the write response arrives.
- **Outstanding Transaction Throttling** — Up/down counters track outstanding read and write address handshakes against responses and stall address issue at `MAX_OUTSTANDING`.
- **Burst Types** — `INCR` and `FIXED` address handling. `WRAP` is passed on `AWBURST`/`ARBURST`, but wrap-boundary address generation is not implemented.
- **First-Word Fall-Through (FWFT) FIFOs** — Internal FIFOs show the head entry combinationally, so data, address and control are valid in the same cycle as their `valid`/`empty` flag. `AWVALID`/`ARVALID` are held once presented, as AXI requires.

---

## Verification Environment

Class-based UVM testbench built from scratch.

- **Driver** — Drives the user-side interface (command, write data, read-data ready) with proper valid/ready handshakes. It also contains a **slave model** for all five AXI channels. Through `config_db` knobs a test controls: ready probability on AW/AR/W, B-response delay, R-start delay and gaps between R beats, how often the user accepts read data, the percentage of OKAY versus SLVERR/DECERR responses, and whether commands are sent back-to-back (several outstanding) or one at a time.
- **Scoreboard (`m_axi_sbd`)** — Passive. It watches each channel on its own handshake and checks:
  - write and read burst address and length against what the splitter should produce for each user command
  - write data in order, and `WLAST` only on the last beat of a burst
  - read data given to the user equals the data on the R channel
  - `write_error` / `read_error` against the responses the slave sent
  - anything left over at the end of the test
- **Sequences** — random read / write / mixed, 4KB-crossing, large transfers (> 1KB), edge sizes, unaligned, same-address read-after-write, and flood sequences for stress.
- **Watchdog** — a stuck test ends with a UVM fatal instead of hanging.

| Test | Purpose |
|---|---|
| `test_wr`, `test_rd` | Basic write and read |
| `test_rand_wr`, `test_rand_rd`, `test_rand_mix` | Constrained random with back-pressure and delays |
| `test_4k` | Bursts that cross a 4KB boundary |
| `test_big` | Transfers larger than 1KB (multiple bursts) |
| `test_edge` | Small and boundary sizes |
| `test_unaligned` | Unaligned start addresses |
| `test_err_resp` | SLVERR / DECERR responses on B and R |
| `test_stress_wr`, `test_stress_rd`, `test_stress_mix` | Many commands outstanding, FIFOs filling |
| `test_raw`, `test_raw_pair`, `test_raw_b2b` | Read after write to the same address |

---

## SystemVerilog Assertions (SVA)

A dedicated module (`m_axi_sva`) is bound inside the DUT (`master_top`):

- **Protocol Handshake Stability** — Once `AWVALID`, `ARVALID`, `WVALID`, `BVALID` or `RVALID` is high, it and its payload stay stable until the matching `READY`.
- **FIFO Safety** — The write command FIFO is never pushed when full or popped when empty.
- **Memory Boundary Protection** — No AW or AR burst crosses a 4KB boundary, checked from the end address of each burst.
- **WLAST Checks** — `WLAST` is asserted on the last beat of every burst (including single-beat bursts), never earlier, and the beat counter clears after the last beat.
- **RAW Hazard Blocking** — A hazard stops a *new* `ARVALID`. Once `ARVALID` is presented it must be held, so a hazard that appears afterwards is not a violation.
- **BREADY Check** — `BREADY` stays high (design intent).
- **Cover Directives** — `cover property` for AW/AR/W/R stalls, RAW hazard, AW command FIFO full and single-beat `WLAST`, so a zero-attempt assertion can be told apart from a scenario that never happened.

**Vacuous assertions:** `assert_b_stability` can never trigger because `BREADY` is tied to 1 in the RTL. It is kept in the module because a design with a back-pressuring `BREADY` needs it.

---

## Functional Coverage Model

A UVM subscriber (`m_axi_cov`) holds the covergroup.

**Coverpoints:**
- Read vs. write direction
- Burst type (`FIXED`, `INCR`, `WRAP`)
- Payload size ranges: tiny, small, medium, large,jumbo (4097–8192)
- Write response code (sampled for writes only) and read response code (sampled for reads only): `OKAY`, `SLVERR`, `DECERR`
- Start address alignment
- 4KB boundary crossing
- Write strobe pattern (all bytes / partial / none)

**Crosses:** direction × burst, direction × size, direction × 4KB-crossing, burst × 4KB-crossing, write × bresp, read × rresp.
---

## Coverage Results
<img width="1661" height="925" alt="{5DD69F08-D9E6-4F82-A20D-1B7DD798F542}" src="https://github.com/user-attachments/assets/2860ae8e-df8d-40a9-a752-a9a45911be34" />

Code coverage is collected on the DUT only; the testbench is compiled without coverage.

**Toggle coverage:** Toggle coverage checks that every bit of every signal has gone from 0 to 1 and back to 0. The 74.79% is lower than the other numbers because some bits can never change, whatever the test. Examples from the report:

| Signal | Why it never toggles |
|---|---|
| `burst_bytes[11-31]` | The signal is 32 bits wide, but a burst is capped at 1024 bytes, so only bits 0 to 10 are ever used. |
| `rem_bytes[13-31]` | Also 32 bits wide, but the tests send at most 8192 bytes, so the top bits stay 0. |
| `cmd_offset[2]` | The signal is 3 bits wide, but it is driven from `start_addr[1:0]`, so bit 2 is always 0. |
| `i[0-31]` in `sync_fifo` | A loop variable in the reset code, not a hardware signal, so it changes in zero time. |

These are some unused bits of wide signals, not missing tests, so they were not forced with extra stimulus or RTL changes. The rest of the toggle misses (627 bins in total) have not been analysed individually.
---

## Testing

Coverage shows that scenarios ran, not that the testbench would notice a wrong result. To check the checkers, bugs were planted in a copy of the RTL using `` `ifdef BUG_n `` and the regression was run with `+define+BUG_n`. A mutant is **detected** if any run reports a UVM error, an SVA error, or a timeout, and **escaped** if every run passes.

With no `BUG_n` defined, the RTL is unchanged and the baseline passes.

| ID | Bug planted | Test used |
|---|---|---|
 BUG_1 | 4KB clamp removed from the splitter | `test_4k` | 
| BUG_2 | `WLAST` asserted one beat early | `test_wr` | 
| BUG_3 | W data popped when `WREADY` is low | `test_rand_mix` | 
| BUG_4 | FIFO read pointer advances when empty | `test_rand_mix` |
| BUG_6 | `write_error` set only for DECERR | `test_err_resp` | 

(`BUG_5`, a RAW-hazard , was not run: the RAW back-to-back test fails on the unmodified design, see Known Limitations.)

Result: **[5 of 5] detected.** testing here also led to replacing the first scoreboard, which reported errors on a bug-free design, with the current one.

---


## Known Limitations

- **RAW hazard** — The RTL keeps one active-write address register, so read-after-write protection is only guaranteed with one write in flight. With several outstanding writes, a read can be issued before an older write to its address completes (`test_raw_b2b` reports this).
- **Unaligned transfers** — `AxLEN` does not include the start offset, and the scoreboard only checks aligned transfers.
- **Serial monitor** — The old monitor used for coverage handles one transaction at a time, so functional coverage is sampled from the serial tests, not the stress tests.

