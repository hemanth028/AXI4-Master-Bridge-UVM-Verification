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

<<<<<<< HEAD
- **Protocol Handshake Stability** — Once `AWVALID`, `ARVALID`, `WVALID`, `BVALID`, or `RVALID` goes high, it (and its payload) remains asserted and stable until the corresponding `READY` signal handshakes.
- **FIFO Safety** — Internal command FIFOs never overflow (pushed when full) or underflow (popped when empty).
- **Memory Boundary Protection** — No AXI burst crosses a 4KB boundary, verified by calculating the exact end address of each burst.
- **Strobe Masking** — The DUT correctly applies the starting offset mask to `m_axi_wstrb` on the first beat of unaligned transfers.
- **RAW Hazard Blocking** — The AR channel remains stalled during active address hazards.
- **W-Channel Stability** — `WDATA`, `WSTRB` and `WLAST` stay stable while `WVALID && !WREADY`.
- **AR 4KB Boundary Check** — The 4KB end-address check is now applied to the read address channel as well as the write address channel.
- **WLAST Checking** — `WLAST` must be asserted on the last beat of a burst (including single-beat bursts), must not be asserted on any earlier beat, and the W beat counter must clear after the last beat is accepted.
- **RAW Hazard Antecedent Refined** — A hazard must block a *new* `ARVALID`. Once `ARVALID` has already been presented it has to be held until `ARREADY` (AXI rule), so a hazard that appears while an AR is already pending is not treated as a violation.
  
**Vacuous assertions (intentional):** Two assertions, the **B-channel stability** and **R-channel stability** checks, are reported as vacuous (zero attempts). Their antecedents (`BVALID && !BREADY`, `RVALID && !RREADY`) can never occur in this testbench because the ready signals are hardwired and no `r_stall` ever happens. These conditions were deliberately **left in the SVA module** because they are required to catch real violations in a real system where the interconnect can back-pressure these channels.
=======
- **Protocol Handshake Stability** — Once `AWVALID`, `ARVALID`, `WVALID`, `BVALID` or `RVALID` is high, it and its payload stay stable until the matching `READY`.
- **FIFO Safety** — The write command FIFO is never pushed when full or popped when empty.
- **Memory Boundary Protection** — No AW or AR burst crosses a 4KB boundary, checked from the end address of each burst.
- **WLAST Checks** — `WLAST` is asserted on the last beat of every burst (including single-beat bursts), never earlier, and the beat counter clears after the last beat.
- **RAW Hazard Blocking** — A hazard stops a *new* `ARVALID`. Once `ARVALID` is presented it must be held, so a hazard that appears afterwards is not a violation.
- **BREADY Check** — `BREADY` stays high (design intent).
- **Cover Directives** — `cover property` for AW/AR/W/R stalls, RAW hazard, AW command FIFO full and single-beat `WLAST`, so a zero-attempt assertion can be told apart from a scenario that never happened.

**Vacuous assertions:** `assert_b_stability` can never trigger because `BREADY` is tied to 1 in the RTL. It is kept in the module because a design with a back-pressuring `BREADY` needs it.
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)

---

## Functional Coverage Model

A UVM subscriber (`m_axi_cov`) holds the covergroup.

**Coverpoints:**
- Read vs. write direction
<<<<<<< HEAD
- Burst types (`FIXED`, `INCR`, `WRAP`)
- Unaligned address starting offsets (`0`, `1`, `2`, `3`)
- Transfer payload size ranges 
- Physical AXI burst lengths (`AWLEN` ranges)
- AXI bus write/read response codes (`OKAY`, `SLVERR`, `DECERR`)
- DUT sticky error outputs (`write_error`, `read_error`)
- **Crosses**  and so on...
<img width="1664" height="639" alt="{7BF8DFDD-92CD-4308-944F-CA2D53D7F5EF}" src="https://github.com/user-attachments/assets/0afb3766-f126-4147-b02a-104188024a89" />

**Note on the report image:** The misses shown are expected, not missing stimulus. There is no `r_stall` scenario because the corresponding ready signal is hardwired in the testbench, so the `r_stall` cover directive can never be hit, and the two stability assertions tied to those hardwired signals stay vacuous. The checks are kept in the design because they are needed for real-system scenarios, so these items are documented as waived rather than removed.
=======
- Burst type (`FIXED`, `INCR`, `WRAP`)
- Payload size ranges: tiny, small, medium, large, xl (129–1024), huge (1025–4096), jumbo (4097–8192)
- Write response code (sampled for writes only) and read response code (sampled for reads only): `OKAY`, `SLVERR`, `DECERR`
- Start address alignment
- 4KB boundary crossing
- Write strobe pattern (all bytes / partial / none)

**Crosses:** direction × burst, direction × size, direction × 4KB-crossing, burst × 4KB-crossing, write × bresp, read × rresp.

Functional coverage: 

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
- **WRAP bursts** — Address wrap boundaries are not implemented.
- **Scoreboard scope** — It does not check write strobes, `AxSIZE`/`AxBURST`, the outstanding limit, or RAW ordering.
- **Serial monitor** — The old monitor used for coverage handles one transaction at a time, so functional coverage is sampled from the serial tests, not the stress tests.
>>>>>>> 3a8f800 (Testing has been done with bug insertions and tb has been improvized with the assistance of ai)
