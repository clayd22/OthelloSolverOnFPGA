# sanity check for the divider module, should take 16 cycles

import cocotb
import os
import random
import sys
from math import log
import logging
from pathlib import Path
from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles, RisingEdge, FallingEdge, ReadOnly,with_timeout
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner

TEST_ITER = 100

async def reset(rst,clk):
    """ Helper function to issue a reset signal to our module """
    rst.value = 1
    await ClockCycles(clk,3)
    rst.value = 0
    await ClockCycles(clk,2)

@cocotb.test()
async def test_divide(dut):
    random.seed(1337)
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())
    await reset(dut.rst_in, dut.clk_in)
    async def test_pair(dividend, divisor):
        await ClockCycles(dut.clk_in, 1)
        await FallingEdge(dut.clk_in)
        divisor = max(divisor, 1)
        dut.dividend_in.value = dividend
        dut.divisor_in.value = divisor
        dut.data_valid_in.value = 1
        count = 0
        expected_q = dividend // divisor
        expected_r = dividend % divisor
        dut._log.info(f"{dividend} / {divisor}, expecting q: {expected_q} r: {expected_r}")
        while count < 20:
            await RisingEdge(dut.clk_in)
            await ReadOnly()
            if dut.data_valid_out.value == 1:
                assert dut.error_out.value == 0, f"did not expect an error on cycle {count}"
                assert dut.quotient_out.value == expected_q, f"got {dut.quotient_out.value.integer} on cycle {count}"
                assert dut.remainder_out.value == expected_r, f"got {dut.remainder_out.value.integer} on cycle {count}"
                await FallingEdge(dut.clk_in)
                dut._log.info(f"Success!")
                await ClockCycles(dut.clk_in, 1)
                return
            await FallingEdge(dut.clk_in)
            if count == 0:
                dut.data_valid_in.value = 0

        assert False, "division took too many cycles"

    for i in range(TEST_ITER):
        x = random.randint(0, 2 ** 31 - 1)
        y = random.randint(0, 2 ** 31 - 1)
        await test_pair(x, y)

def division_runner():
    """Simulate the counter using the Python runner."""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / "divider.sv"]
    build_test_args = ["-Wall"]
    parameters = {'WIDTH': 32} 
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="divider",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="divider",
        test_module="test_divider",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    division_runner()